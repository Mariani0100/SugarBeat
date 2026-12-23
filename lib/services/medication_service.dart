import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/medication_model.dart';
import '../models/adherence_log_model.dart';
import 'notification_service.dart';

class SkippedDoseInfo {
  final String medicationId;
  final String medName;
  final int doseNumber;
  final String scheduledTimeLabel;

  SkippedDoseInfo({
    required this.medicationId,
    required this.medName,
    required this.doseNumber,
    required this.scheduledTimeLabel,
  });
}

class MedicationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static bool _autoSkipRunning = false;

  static String doseStatusKey(String medicationId, int doseNumber) =>
      '${medicationId}_$doseNumber';

  static String _docIdForDose(
      String medicationId, String dateStr, int doseNumber) {
    if (doseNumber == 3) return '${medicationId}_${dateStr}_3';
    if (doseNumber == 2) return '${medicationId}_${dateStr}_2';
    return '${medicationId}_$dateStr';
  }

  static int _doseNumberFromDoc(Map<String, dynamic> data, String docId) {
    final stored = (data['doseNumber'] as num?)?.toInt();
    if (stored != null && stored >= 1 && stored <= 3) return stored;
    if (docId.endsWith('_3')) return 3;
    if (docId.endsWith('_2')) return 2;
    return 1;
  }

  // 1. Add a new medication and return its generated ID
  Future<String> addMedication(MedicationModel med) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return '';

    final docRef = _firestore
        .collection('users')
        .doc(user.uid)
        .collection('medications')
        .doc();

    await docRef.set(med.toMap()).timeout(const Duration(seconds: 3));
    return docRef.id;
  }

  // 2. Edit an existing medication
  Future<void> updateMedication(MedicationModel med) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || med.id == null || med.id!.isEmpty) return;

    await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('medications')
        .doc(med.id)
        .set(med.toMap(), SetOptions(merge: true))
        .timeout(const Duration(seconds: 3));
  }

  // 3. Soft delete medication: stops notifications immediately, retains adherence history
  Future<void> softDeleteMedication(String medicationId) async {
    await NotificationService().cancelMedicationReminders(medicationId);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || medicationId.isEmpty) return;

    await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('medications')
        .doc(medicationId)
        .set({
      'isActive': false,
      'deletedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true))
        .timeout(const Duration(seconds: 3));
  }

  // 4. Stream active medications (optionally filtered by active condition(s))
  Stream<List<MedicationModel>> getMedications({
    bool? isHypertensionActive,
    bool? isDiabetesActive,
  }) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const Stream.empty();

    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('medications')
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => MedicationModel.fromMap(doc.data(), doc.id))
          .toList();

      if (isHypertensionActive == null && isDiabetesActive == null) {
        return list;
      }

      final showBp = isHypertensionActive ?? false;
      final showGlu = isDiabetesActive ?? false;

      return list.where((med) {
        if (med.medCondition == 'Hypertension') return showBp;
        if (med.medCondition == 'Diabetes') return showGlu;
        return showBp || showGlu;
      }).toList();
    });
  }

  // 5. Log adherence for a specific dose (Dose 1, Dose 2, or Dose 3)
  Future<void> logAdherence({
    required String medicationId,
    required String medName,
    required String status, // 'Taken', 'Missed', 'Skipped'
    int doseNumber = 1,
    String? scheduledTimeLabel,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final deterministicDocId =
    _docIdForDose(medicationId, todayStr, doseNumber);

    final log = AdherenceLogModel(
      id: deterministicDocId,
      userId: user.uid,
      medicationId: medicationId,
      medName: medName,
      scheduledDate: DateTime.now(),
      status: status,
      acknowledgedAt: DateTime.now(),
    );

    await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('adherence_logs')
        .doc(deterministicDocId)
        .set({
      ...log.toMap(),
      'doseNumber': doseNumber,
      if (scheduledTimeLabel != null) 'scheduledTimeLabel': scheduledTimeLabel,
    }, SetOptions(merge: true));
  }

  // 6. Undo / Reset today's status for a specific dose
  Future<void> resetTodayAdherence(
      String medicationId, {
        int doseNumber = 1,
      }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final docId = _docIdForDose(medicationId, todayStr, doseNumber);

    final prefs = await SharedPreferences.getInstance();
    final key = 'med_autoskip_override_$todayStr';
    final overridden = prefs.getStringList(key) ?? [];
    if (!overridden.contains(docId)) {
      overridden.add(docId);
      await prefs.setStringList(key, overridden);
    }

    await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('adherence_logs')
        .doc(docId)
        .delete();
  }

  // 7. Automatically mark overdue scheduled doses as 'Skipped' (2-hour grace window)
  //    AND notify the user via push banner + in-app notification history!
  Future<void> autoSkipOverdueDoses({
    bool? isHypertensionActive,
    bool? isDiabetesActive,
  }) async {
    if (_autoSkipRunning) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _autoSkipRunning = true;
    try {
      final now = DateTime.now();
      final todayStr = DateFormat('yyyy-MM-dd').format(now);
      final prefs = await SharedPreferences.getInstance();
      final overriddenToday =
      (prefs.getStringList('med_autoskip_override_$todayStr') ?? [])
          .toSet();

      final medsSnap = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('medications')
          .where('isActive', isEqualTo: true)
          .get()
          .timeout(const Duration(seconds: 4));

      if (medsSnap.docs.isEmpty) return;

      final activeMeds = medsSnap.docs
          .map((d) => MedicationModel.fromMap(d.data(), d.id))
          .where((med) {
        if (isHypertensionActive == null && isDiabetesActive == null) {
          return true;
        }
        final showBp = isHypertensionActive ?? false;
        final showGlu = isDiabetesActive ?? false;
        if (med.medCondition == 'Hypertension') return showBp;
        if (med.medCondition == 'Diabetes') return showGlu;
        return showBp || showGlu;
      }).toList();

      if (activeMeds.isEmpty) return;

      final eightDaysAgoIso = DateTime(now.year, now.month, now.day)
          .subtract(const Duration(days: 8))
          .toIso8601String();
      final logsSnap = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('adherence_logs')
          .where('scheduledDate', isGreaterThanOrEqualTo: eightDaysAgoIso)
          .get()
          .timeout(const Duration(seconds: 4));

      final existingLogIds = logsSnap.docs.map((d) => d.id).toSet();
      final batch = _firestore.batch();
      int pendingWrites = 0;

      final List<_AutoSkipNotifyItem> todayAutoSkippedToNotify = [];

      for (final med in activeMeds) {
        if (med.id == null || med.id!.isEmpty) continue;

        final List<(int, String)> doseSlots = [(1, med.medReminderTime)];
        if (med.doseCount >= 2 &&
            med.medSecondReminderTime != null &&
            med.medSecondReminderTime!.trim().isNotEmpty) {
          doseSlots.add((2, med.medSecondReminderTime!.trim()));
        }
        if (med.doseCount >= 3 &&
            med.medThirdReminderTime != null &&
            med.medThirdReminderTime!.trim().isNotEmpty) {
          doseSlots.add((3, med.medThirdReminderTime!.trim()));
        }

        final DateTime todayDateOnly = DateTime(now.year, now.month, now.day);
        final DateTime createdDateOnly = med.createdAt != null
            ? DateTime(
            med.createdAt!.year, med.createdAt!.month, med.createdAt!.day)
            : todayDateOnly.subtract(const Duration(days: 1));

        for (final slot in doseSlots) {
          final int doseNum = slot.$1;
          final String timeLabel = slot.$2;
          final reminderHm = _parseReminderHourMinute(timeLabel);
          final int hour = reminderHm.$1;
          final int minute = reminderHm.$2;

          for (int offset = 0; offset <= 7; offset++) {
            final checkDate = todayDateOnly.subtract(Duration(days: offset));
            if (checkDate.isBefore(createdDateOnly)) break;

            final weekdayShort = _weekdayShort(checkDate.weekday);
            if (med.medDays.isNotEmpty && !med.medDays.contains(weekdayShort)) {
              continue;
            }

            final dateStr = DateFormat('yyyy-MM-dd').format(checkDate);
            final docId = _docIdForDose(med.id!, dateStr, doseNum);

            if (existingLogIds.contains(docId)) continue;
            if (offset == 0 && overriddenToday.contains(docId)) continue;

            final scheduledDt = DateTime(
              checkDate.year,
              checkDate.month,
              checkDate.day,
              hour,
              minute,
            );

            // Today: auto-skip only if >= 2 hours past scheduled time
            if (offset == 0 &&
                now.difference(scheduledDt) < const Duration(hours: 2)) {
              continue;
            }

            final autoSkippedLog = AdherenceLogModel(
              id: docId,
              userId: user.uid,
              medicationId: med.id!,
              medName: med.medName,
              scheduledDate: scheduledDt,
              status: 'Skipped',
              acknowledgedAt: scheduledDt.add(const Duration(hours: 2)),
            );

            final docRef = _firestore
                .collection('users')
                .doc(user.uid)
                .collection('adherence_logs')
                .doc(docId);

            batch.set(docRef, {
              ...autoSkippedLog.toMap(),
              'doseNumber': doseNum,
              'scheduledTimeLabel': timeLabel,
              'isAutoSkipped': true,
            }, SetOptions(merge: true));
            pendingWrites++;

            if (offset == 0) {
              await NotificationService().acknowledgeMedicationDose(
                med.id!,
                doseNumber: doseNum,
              );
              final notifiedKey = 'auto_skip_notified_$docId';
              if (!(prefs.getBool(notifiedKey) ?? false)) {
                todayAutoSkippedToNotify.add(_AutoSkipNotifyItem(
                  docId: docId,
                  medicationId: med.id!,
                  medName: med.medName,
                  scheduledTimeLabel: timeLabel,
                  doseNumber: doseNum,
                ));
              }
            }
          }
        }
      }

      if (pendingWrites > 0) {
        await batch.commit().timeout(const Duration(seconds: 4));
      }

      // Send push + in-app notification for newly auto-skipped doses today
      for (final item in todayAutoSkippedToNotify) {
        await NotificationService().sendMedicationAutoSkippedAlert(
          medicationId: item.medicationId,
          medName: item.medName,
          scheduledTimeLabel: item.scheduledTimeLabel,
          doseNumber: item.doseNumber,
          showPushBanner: true,
        );
        await prefs.setBool('auto_skip_notified_${item.docId}', true);
      }
    } catch (e) {
      debugPrint('--> [DEBUG] Auto-skip check skipped (offline/timeout): $e');
    } finally {
      _autoSkipRunning = false;
    }
  }

  (int, int) _parseReminderHourMinute(String raw) {
    final upper = raw.trim().toUpperCase();
    final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(upper);
    if (match == null) return (8, 0);
    int hour = int.tryParse(match.group(1)!) ?? 8;
    int minute = int.tryParse(match.group(2)!) ?? 0;
    if (upper.contains('PM') && hour < 12) hour += 12;
    if (upper.contains('AM') && hour == 12) hour = 0;
    return (hour.clamp(0, 23), minute.clamp(0, 59));
  }

  String _weekdayShort(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'Mon';
      case DateTime.tuesday:
        return 'Tue';
      case DateTime.wednesday:
        return 'Wed';
      case DateTime.thursday:
        return 'Thu';
      case DateTime.friday:
        return 'Fri';
      case DateTime.saturday:
        return 'Sat';
      case DateTime.sunday:
        return 'Sun';
      default:
        return 'Mon';
    }
  }

  // 8. Stream today's per-dose status map: { "${medId}_1": "Taken", "${medId}_2": "Skipped", "${medId}_3": "Taken" }
  Stream<Map<String, String>> getTodayDoseStatusMap() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value({});

    final now = DateTime.now();
    final todayStartIso = DateTime(now.year, now.month, now.day).toIso8601String();
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('adherence_logs')
        .where('scheduledDate', isGreaterThanOrEqualTo: todayStartIso)
        .snapshots()
        .map((snapshot) {
      final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final Map<String, String> statusMap = {};

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final scheduledDate = data['scheduledDate']?.toString() ?? '';
        if (scheduledDate.startsWith(todayStr) || doc.id.contains(todayStr)) {
          final medId = data['medicationId']?.toString() ?? '';
          final status = data['status']?.toString() ?? '';
          final int doseNum = _doseNumberFromDoc(data, doc.id);
          if (medId.isNotEmpty) {
            statusMap[doseStatusKey(medId, doseNum)] = status;
          }
        }
      }
      return statusMap;
    });
  }

  // Backward-compatible stream of today's Dose 1 statuses { medId: status }
  Stream<Map<String, String>> getTodayStatusMap() {
    return getTodayDoseStatusMap().map((doseMap) {
      final Map<String, String> simple = {};
      doseMap.forEach((key, val) {
        if (key.endsWith('_1')) {
          simple[key.substring(0, key.length - 2)] = val;
        }
      });
      return simple;
    });
  }

  // 9. Stream today's Skipped doses (so UI banners immediately alert the user)
  Stream<List<SkippedDoseInfo>> streamTodaySkippedDoses() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value([]);

    final now = DateTime.now();
    final todayStartIso = DateTime(now.year, now.month, now.day).toIso8601String();
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('adherence_logs')
        .where('scheduledDate', isGreaterThanOrEqualTo: todayStartIso)
        .snapshots()
        .map((snapshot) {
      final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final List<SkippedDoseInfo> skipped = [];

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final scheduledDate = data['scheduledDate']?.toString() ?? '';
        final status = data['status']?.toString() ?? '';
        if (status == 'Skipped' &&
            (scheduledDate.startsWith(todayStr) || doc.id.contains(todayStr))) {
          final int doseNum = _doseNumberFromDoc(data, doc.id);
          final timeStr = data['scheduledTimeLabel']?.toString() ??
              _formatFallbackTime(scheduledDate);
          skipped.add(SkippedDoseInfo(
            medicationId: data['medicationId']?.toString() ?? '',
            medName: data['medName']?.toString() ?? 'Medication',
            doseNumber: doseNum,
            scheduledTimeLabel: timeStr,
          ));
        }
      }
      return skipped;
    });
  }

  String _formatFallbackTime(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    return DateFormat('h:mm a').format(dt);
  }

  // 10. Stream last 30 days of adherence logs
  Stream<List<AdherenceLogModel>> streamAdherenceLogsLast30Days() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value([]);

    final cutoffIso = DateTime.now()
        .subtract(const Duration(days: 30))
        .toIso8601String();
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('adherence_logs')
        .where('scheduledDate', isGreaterThanOrEqualTo: cutoffIso)
        .snapshots()
        .map((snapshot) {
      final cutoff = DateTime.now().subtract(const Duration(days: 30));
      final logs = snapshot.docs
          .map((doc) => AdherenceLogModel.fromMap(doc.data(), doc.id))
          .where((log) => !log.scheduledDate.isBefore(cutoff))
          .toList();
      logs.sort((a, b) => a.scheduledDate.compareTo(b.scheduledDate));
      return logs;
    });
  }

  // 11. Calculate total adherence percentage
  Stream<double> getAdherenceRate() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value(100.0);

    final cutoffIso = DateTime.now()
        .subtract(const Duration(days: 30))
        .toIso8601String();
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('adherence_logs')
        .where('scheduledDate', isGreaterThanOrEqualTo: cutoffIso)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isEmpty) return 100.0;

      int taken = 0;
      int total = snapshot.docs.length;

      for (var doc in snapshot.docs) {
        if (doc.data()['status'] == 'Taken') {
          taken++;
        }
      }
      return (taken / total) * 100.0;
    });
  }
}

class _AutoSkipNotifyItem {
  final String docId;
  final String medicationId;
  final String medName;
  final String scheduledTimeLabel;
  final int doseNumber;

  _AutoSkipNotifyItem({
    required this.docId,
    required this.medicationId,
    required this.medName,
    required this.scheduledTimeLabel,
    required this.doseNumber,
  });
}