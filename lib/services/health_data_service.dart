import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/health_record_model.dart';
import 'sqlite_service.dart';
import 'clinical_risk_engine.dart';

class HealthDataService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SqliteService _sqliteService = SqliteService();

  // 1. Save Record (Offline Cache + Firestore Sync) & return saved model
  Future<HealthRecordModel> saveHealthRecord({
    int? systolic,
    int? diastolic,
    int? pulse,
    double? glucoseValue,
    String? glucoseType,
    required String period,
    bool evaluateBp = true,
    bool evaluateGlucose = true,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("User not logged in");

    final int? activeSystolic = evaluateBp ? systolic : null;
    final int? activeDiastolic = evaluateBp ? diastolic : null;
    final int? activePulse = evaluateBp ? pulse : null;
    final double? activeGlucose = evaluateGlucose ? glucoseValue : null;
    final String? activeGlucoseType =
    (evaluateGlucose && activeGlucose != null) ? glucoseType : null;

    final recordDoc = _firestore
        .collection('users')
        .doc(user.uid)
        .collection('health_records')
        .doc();
    final recordId = recordDoc.id;

    final assessment = ClinicalRiskEngine.evaluate(
      systolic: activeSystolic,
      diastolic: activeDiastolic,
      glucose: activeGlucose,
      glucoseType: activeGlucoseType,
      evaluateBp: evaluateBp,
      evaluateGlucose: evaluateGlucose,
    );

    final calculatedRisk = assessment.combinedRisk == RiskLevel.unknown
        ? 'Pending'
        : assessment.combinedRisk.name.toUpperCase();

    final record = HealthRecordModel(
      id: recordId,
      userId: user.uid,
      recordTime: DateTime.now(),
      period: period,
      systolic: activeSystolic,
      diastolic: activeDiastolic,
      pulse: activePulse,
      glucoseValue: activeGlucose,
      glucoseType: activeGlucoseType,
      riskLevel: calculatedRisk,
      isSynced: false,
    );

    await _sqliteService.insertRecord(record);

    try {
      final cloudRecord = HealthRecordModel(
        id: record.id,
        userId: record.userId,
        recordTime: record.recordTime,
        period: record.period,
        systolic: record.systolic,
        diastolic: record.diastolic,
        pulse: record.pulse,
        glucoseValue: record.glucoseValue,
        glucoseType: record.glucoseType,
        riskLevel: record.riskLevel,
        isSynced: true,
      );

      await recordDoc
          .set(cloudRecord.toMap())
          .timeout(const Duration(seconds: 2));

      await _sqliteService.markRecordAsSynced(record.id!);
      return cloudRecord;
    } catch (e) {
      debugPrint(
          "--> [DEBUG] Device offline. Saved locally in SQLite (isSynced = 0): $e");
      return record;
    }
  }

  // 1b. Update Existing Health Record (CRUD - Update)
  Future<HealthRecordModel> updateHealthRecord(
      HealthRecordModel existing, {
        int? systolic,
        int? diastolic,
        int? pulse,
        double? glucoseValue,
        String? glucoseType,
        required String period,
        bool evaluateBp = true,
        bool evaluateGlucose = true,
      }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("User not logged in");
    if (existing.id == null || existing.id!.isEmpty) {
      throw Exception("Missing record ID for update.");
    }

    final int? activeSystolic = evaluateBp ? systolic : null;
    final int? activeDiastolic = evaluateBp ? diastolic : null;
    final int? activePulse = evaluateBp ? pulse : null;
    final double? activeGlucose = evaluateGlucose ? glucoseValue : null;
    final String? activeGlucoseType =
    (evaluateGlucose && activeGlucose != null) ? glucoseType : null;

    final assessment = ClinicalRiskEngine.evaluate(
      systolic: activeSystolic,
      diastolic: activeDiastolic,
      glucose: activeGlucose,
      glucoseType: activeGlucoseType,
      evaluateBp: evaluateBp,
      evaluateGlucose: evaluateGlucose,
    );

    final calculatedRisk = assessment.combinedRisk == RiskLevel.unknown
        ? 'Pending'
        : assessment.combinedRisk.name.toUpperCase();

    final localUpdated = HealthRecordModel(
      id: existing.id,
      userId: user.uid,
      recordTime: existing.recordTime,
      period: period,
      systolic: activeSystolic,
      diastolic: activeDiastolic,
      pulse: activePulse,
      glucoseValue: activeGlucose,
      glucoseType: activeGlucoseType,
      riskLevel: calculatedRisk,
      isSynced: false,
    );

    await _sqliteService.updateRecord(localUpdated);

    try {
      final cloudUpdated = HealthRecordModel(
        id: existing.id,
        userId: user.uid,
        recordTime: existing.recordTime,
        period: period,
        systolic: activeSystolic,
        diastolic: activeDiastolic,
        pulse: activePulse,
        glucoseValue: activeGlucose,
        glucoseType: activeGlucoseType,
        riskLevel: calculatedRisk,
        isSynced: true,
      );

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('health_records')
          .doc(existing.id)
          .set(cloudUpdated.toMap(), SetOptions(merge: true))
          .timeout(const Duration(seconds: 3));

      await _sqliteService.markRecordAsSynced(existing.id!);
      return cloudUpdated;
    } catch (e) {
      debugPrint("--> [DEBUG] Update saved locally (offline): $e");
      return localUpdated;
    }
  }

  // 1c. Delete Health Record (CRUD - Delete)
  Future<void> deleteHealthRecord(String recordId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("User not logged in");
    if (recordId.isEmpty) return;

    await _sqliteService.deleteRecord(recordId);

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('health_records')
          .doc(recordId)
          .delete()
          .timeout(const Duration(seconds: 3));
      await _sqliteService.removePendingDelete(recordId);
    } catch (e) {
      await _sqliteService.addPendingDelete(recordId, user.uid);
      debugPrint("--> [DEBUG] Firestore delete queued offline: $e");
    }
  }

  // 2. Stream all health records in real-time (Charts & Reading History)
  Stream<List<HealthRecordModel>> streamHealthRecords(
      {bool descending = false}) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const Stream.empty();

    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('health_records')
        .orderBy('recordTime', descending: descending)
        .snapshots()
        .map((snapshot) => snapshot.docs
        .map((doc) => HealthRecordModel.fromMap(doc.data(), docId: doc.id))
        .toList());
  }

  // 3. One-shot fetch for PDF Export (with local SQLite fallback when offline)
  Future<List<HealthRecordModel>> fetchRecordsForRange({
    DateTime? startDate,
    DateTime? endDate,
    bool descending = true,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];

    List<HealthRecordModel> records = [];
    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('health_records')
          .orderBy('recordTime', descending: descending);

      final snapshot = await query.get().timeout(const Duration(seconds: 4));
      records = snapshot.docs
          .map((doc) => HealthRecordModel.fromMap(doc.data(), docId: doc.id))
          .toList();

      final unsynced = await _sqliteService.getUnsyncedRecords(user.uid);
      final existingIds = records.map((r) => r.id).toSet();
      for (final local in unsynced) {
        if (!existingIds.contains(local.id)) {
          records.add(local);
        }
      }
    } catch (e) {
      debugPrint("--> [DEBUG] Falling back to SQLite records: $e");
      records = await _sqliteService.getLocalRecords(user.uid);
    }

    final pendingDeleteIds =
        (await _sqliteService.getPendingDeletes(user.uid)).toSet();

    if (pendingDeleteIds.isNotEmpty) {
      records = records
          .where((r) => r.id == null || !pendingDeleteIds.contains(r.id))
          .toList();
    }

    if (startDate != null || endDate != null) {
      records = records.where((r) {
        if (startDate != null && r.recordTime.isBefore(startDate)) {
          return false;
        }
        if (endDate != null && r.recordTime.isAfter(endDate)) {
          return false;
        }
        return true;
      }).toList();
    }

    records.sort((a, b) => descending
        ? b.recordTime.compareTo(a.recordTime)
        : a.recordTime.compareTo(b.recordTime));

    return records;
  }

  // 4. Filter records so only entries relevant to active condition(s) appear
  static List<HealthRecordModel> filterByActiveConditions(
      List<HealthRecordModel> records, {
        required bool isHypertensionActive,
        required bool isDiabetesActive,
      }) {
    if (!isHypertensionActive && !isDiabetesActive) return [];
    return records.where((r) {
      final hasBp = r.systolic != null && r.diastolic != null;
      final hasGlu = r.glucoseValue != null;
      if (isHypertensionActive && isDiabetesActive) {
        return hasBp || hasGlu;
      } else if (isHypertensionActive) {
        return hasBp;
      } else {
        return hasGlu;
      }
    }).toList();
  }

  // 5. Evaluate a past/current record against the currently active conditions
  static ClinicalAssessment assessForActiveConditions(
      HealthRecordModel record, {
        required bool isHypertensionActive,
        required bool isDiabetesActive,
      }) {
    return ClinicalRiskEngine.evaluate(
      systolic: record.systolic,
      diastolic: record.diastolic,
      glucose: record.glucoseValue,
      glucoseType: record.glucoseType,
      evaluateBp: isHypertensionActive,
      evaluateGlucose: isDiabetesActive,
    );
  }

  // 6. Automatically sync pending offline SQLite deletes & records to Firestore
  Future<int> syncPendingOfflineRecords() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 0;

    int syncedCount = 0;

    // Process pending deletes first so deleted records are purged before re-syncing
    final pendingDeletes = await _sqliteService.getPendingDeletes(user.uid);
    for (final deleteId in pendingDeletes) {
      try {
        await _firestore
            .collection('users')
            .doc(user.uid)
            .collection('health_records')
            .doc(deleteId)
            .delete()
            .timeout(const Duration(seconds: 3));
        await _sqliteService.removePendingDelete(deleteId);
        syncedCount++;
      } catch (e) {
        debugPrint("Pending delete sync failed for record $deleteId: $e");
        break;
      }
    }

    final pendingRecords = await _sqliteService.getUnsyncedRecords(user.uid);
    if (pendingRecords.isEmpty) return syncedCount;

    for (var record in pendingRecords) {
      try {
        final recordDoc = _firestore
            .collection('users')
            .doc(user.uid)
            .collection('health_records')
            .doc(record.id);

        final syncedRecord = HealthRecordModel(
          id: record.id,
          userId: record.userId,
          recordTime: record.recordTime,
          period: record.period,
          systolic: record.systolic,
          diastolic: record.diastolic,
          pulse: record.pulse,
          glucoseValue: record.glucoseValue,
          glucoseType: record.glucoseType,
          riskLevel: record.riskLevel,
          isSynced: true,
        );

        await recordDoc
            .set(syncedRecord.toMap(), SetOptions(merge: true))
            .timeout(const Duration(seconds: 3));
        await _sqliteService.markRecordAsSynced(record.id!);
        syncedCount++;
      } catch (e) {
        debugPrint("Re-sync attempt failed for record ${record.id}: $e");
        break;
      }
    }
    return syncedCount;
  }
}