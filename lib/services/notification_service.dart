import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/notification_model.dart';

class MedicationReminderTapPayload {
  final String medicationId;
  final String medName;
  final String dosage;
  final int doseNumber;
  final String scheduledTimeLabel;
  final DateTime tappedAt;

  MedicationReminderTapPayload({
    required this.medicationId,
    required this.medName,
    required this.dosage,
    required this.doseNumber,
    required this.scheduledTimeLabel,
    required this.tappedAt,
  });

  String toJsonString() {
    return jsonEncode({
      'type': 'med_reminder',
      'medicationId': medicationId,
      'medName': medName,
      'dosage': dosage,
      'doseNumber': doseNumber,
      'scheduledTimeLabel': scheduledTimeLabel,
    });
  }

  static MedicationReminderTapPayload? fromPayload(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map || map['type'] != 'med_reminder') return null;
      final medId = (map['medicationId'] ?? '').toString();
      if (medId.isEmpty) return null;
      return MedicationReminderTapPayload(
        medicationId: medId,
        medName: (map['medName'] ?? 'Medication').toString(),
        dosage: (map['dosage'] ?? '').toString(),
        doseNumber: (map['doseNumber'] as num?)?.toInt() ?? 1,
        scheduledTimeLabel: (map['scheduledTimeLabel'] ?? '').toString(),
        tappedAt: DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
  FlutterLocalNotificationsPlugin();

  final StreamController<MedicationReminderTapPayload> _tapStreamController =
  StreamController<MedicationReminderTapPayload>.broadcast();
  MedicationReminderTapPayload? _pendingTap;

  Stream<MedicationReminderTapPayload> get medicationTapStream =>
      _tapStreamController.stream;

  MedicationReminderTapPayload? consumePendingMedicationTap() {
    final pending = _pendingTap;
    _pendingTap = null;
    return pending;
  }

  bool _isInitialized = false;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _doctorAlertsSub;

  // Channel IDs
  static const String _alertsChannelId = 'high_risk_alerts_channel';
  static const String _remindersChannelId = 'med_reminders_channel';
  static const int _dailyLogNotificationId = 99999;

  // Deterministic FNV-1a 32-bit hash (stable across Dart builds & restarts)
  static int _fnv1a32(String input) {
    int hash = 0x811c9dc5;
    for (int i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  // Allocates 72 deterministic notification IDs per medication:
  // doseIndex (0..2) * 24 + daySlot (0 = daily, 1..7 = Mon..Sun) * 3 + kind (0=main, 1=30m, 2=2h)
  int _doseBaseNotificationId(String medicationId) {
    return 200000 + (_fnv1a32(medicationId) % 20000000) * 72;
  }

  int _notificationIdForSlot(int baseId, int doseNumber, int daySlot, int kind) {
    final doseIndex = (doseNumber - 1).clamp(0, 2);
    return baseId + (doseIndex * 24) + (daySlot * 3) + kind;
  }

  int? _weekdayFromShortName(String day) {
    switch (day.trim()) {
      case 'Mon':
        return DateTime.monday;
      case 'Tue':
        return DateTime.tuesday;
      case 'Wed':
        return DateTime.wednesday;
      case 'Thu':
        return DateTime.thursday;
      case 'Fri':
        return DateTime.friday;
      case 'Sat':
        return DateTime.saturday;
      case 'Sun':
        return DateTime.sunday;
      default:
        return null;
    }
  }

  void _handleNotificationPayload(String? rawPayload) {
    final parsed = MedicationReminderTapPayload.fromPayload(rawPayload);
    if (parsed != null) {
      _pendingTap = parsed;
      _tapStreamController.add(parsed);
    }
  }

  // 1. Initialize FCM, Local Notifications & Malaysia Timezone
  Future<void> initialize({bool isBackground = false}) async {
    if (_isInitialized) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kuala_Lumpur'));

    const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings =
    InitializationSettings(android: androidInit, iOS: iosInit);

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        debugPrint("--> [NOTIFICATION TAPPED] Payload: ${response.payload}");
        _handleNotificationPayload(response.payload);
      },
    );

    if (!isBackground) {
      try {
        final launchDetails =
        await _localNotifications.getNotificationAppLaunchDetails();
        if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
          _handleNotificationPayload(
              launchDetails.notificationResponse?.payload);
        }
      } catch (_) {}
    }

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _alertsChannelId,
        'High-Risk Health Alerts',
        description: 'Critical health alerts and doctor review updates',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );

    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _remindersChannelId,
        'Medication & Logging Reminders',
        description: 'Scheduled daily reminders',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );

    _isInitialized = true;

    if (!isBackground) {
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();

      NotificationSettings settings = await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint("--> [FCM] Permission: ${settings.authorizationStatus}");

      try {
        String? token =
        await _fcm.getToken().timeout(const Duration(seconds: 5));
        debugPrint("--> [FCM] Device Token: $token");
        await _saveFcmTokenToUser(token);
      } catch (e) {
        debugPrint("--> [FCM] Token error (likely offline): $e");
      }

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final title = message.notification?.title ?? 'SugarBeat Alert';
        final body = message.notification?.body ?? '';
        showInstantNotification(title: title, body: body, isHighPriority: true);
      });

      await syncDailyLoggingReminderFromPrefs();
      _setupDoctorAlertReviewWatcher();
    }
  }

  void _setupDoctorAlertReviewWatcher() {
    _authSub?.cancel();
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      _doctorAlertsSub?.cancel();
      _doctorAlertsSub = null;
      if (user != null) {
        _listenToDoctorAlertReviews(user.uid);
      }
    });
  }

  void _listenToDoctorAlertReviews(String uid) {
    _doctorAlertsSub = _firestore
        .collection('doctor_alerts')
        .where('patientId', isEqualTo: uid)
        .snapshots()
        .listen((snapshot) async {
      final prefs = await SharedPreferences.getInstance();
      final List<String> alreadyNotified =
          prefs.getStringList('notified_reviewed_alerts') ?? [];
      bool prefsChanged = false;

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final status = (data['status'] ?? '').toString();
        if ((status == 'Reviewed' || status == 'Resolved') &&
            !alreadyNotified.contains(doc.id)) {
          final doctorName = (data['doctorName'] ?? 'Your doctor').toString();
          final note = (data['doctorNotes'] ?? '').toString().trim();
          final title = 'Doctor Alert $status';
          final body = note.isNotEmpty
              ? '$doctorName marked your high-risk alert as $status: "$note"'
              : '$doctorName has $status your high-risk health alert.';

          await showInstantNotification(
            title: title,
            body: body,
            isHighPriority: true,
          );

          try {
            final noti = NotificationModel(
              userId: uid,
              relatedRecordId: data['recordId']?.toString(),
              notiType: 'DoctorAlert',
              notiTitle: title,
              notiMessage: body,
              createdAt: DateTime.now(),
            );
            await _firestore
                .collection('users')
                .doc(uid)
                .collection('notifications')
                .add(noti.toMap())
                .timeout(const Duration(seconds: 2));
          } catch (_) {}

          alreadyNotified.add(doc.id);
          prefsChanged = true;
        }
      }

      if (prefsChanged) {
        await prefs.setStringList('notified_reviewed_alerts', alreadyNotified);
      }
    }, onError: (e) {
      debugPrint("--> [DEBUG] Doctor alert watcher error: $e");
    });
  }

  Future<void> _saveFcmTokenToUser(String? token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && token != null) {
      try {
        await _firestore.collection('users').doc(user.uid).set({
          'fcmToken': token,
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }

  // 2. Display an Instant System Banner Notification
  Future<void> showInstantNotification({
    required String title,
    required String body,
    bool isHighPriority = false,
    int? customId,
    String? payload,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final playSound = prefs.getBool('noti_sound') ?? true;
    final enableVibration = prefs.getBool('noti_vibration') ?? true;

    final androidDetails = AndroidNotificationDetails(
      isHighPriority ? _alertsChannelId : _remindersChannelId,
      isHighPriority
          ? 'High-Risk Health Alerts'
          : 'Medication & Logging Reminders',
      channelDescription:
      'Critical health alerts and daily self-management reminders',
      importance: Importance.max,
      priority: Priority.high,
      playSound: playSound,
      enableVibration: enableVibration,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(presentSound: playSound),
    );

    final id =
        customId ?? DateTime.now().millisecondsSinceEpoch.remainder(100000);
    await _localNotifications.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  // Test scheduled notification 10 seconds in the future
  Future<void> schedule10SecondBackgroundTest() async {
    final now = tz.TZDateTime.now(tz.local);
    final testTime = now.add(const Duration(seconds: 10));

    await _safeZonedSchedule(
      id: 88888,
      title: 'SugarBeat Background Test',
      body: 'Success! Scheduled notifications work even outside the app.',
      scheduledDate: testTime,
      repeatDaily: false,
    );
    debugPrint("--> [TEST] Notification scheduled for $testTime");
  }

  // 3. Log & Push Immediate Abnormal Reading Alert
  Future<void> sendAbnormalReadingAlert({
    required String recordId,
    required String issueDescription,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final highRiskEnabled = prefs.getBool('noti_high_risk') ?? true;

    const title = 'Abnormal Health Reading Alert';
    final body =
        'Your $issueDescription reading is abnormal. Please rest and seek medical attention if symptoms persist.';

    if (highRiskEnabled) {
      await showInstantNotification(
          title: title, body: body, isHighPriority: true);
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final noti = NotificationModel(
      userId: user.uid,
      relatedRecordId: recordId,
      notiType: 'AbnormalReading',
      notiTitle: title,
      notiMessage: body,
      createdAt: DateTime.now(),
    );

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .add(noti.toMap())
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint("--> [DEBUG] Offline: notification logged later: $e");
    }
  }

  // 3b. Notify Patient When High-Risk Alert is Submitted to Doctor
  Future<void> sendDoctorAlertSubmittedNotification({
    required String recordId,
    required String doctorName,
  }) async {
    const title = 'Alert Sent to Doctor';
    final body =
        'Your high-risk reading has been submitted to $doctorName. You will be notified once reviewed.';

    await showInstantNotification(
        title: title, body: body, isHighPriority: true);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final noti = NotificationModel(
      userId: user.uid,
      relatedRecordId: recordId,
      notiType: 'DoctorAlert',
      notiTitle: title,
      notiMessage: body,
      createdAt: DateTime.now(),
    );

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .add(noti.toMap())
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint("--> [DEBUG] Offline: doctor alert confirmation not logged: $e");
    }
  }

  // 3c. Notify Patient When an Overdue Dose Was Automatically Marked as Skipped
  Future<void> sendMedicationAutoSkippedAlert({
    required String medicationId,
    required String medName,
    required String scheduledTimeLabel,
    int doseNumber = 1,
    bool showPushBanner = true,
  }) async {
    final title = 'Medication Auto-Skipped: $medName';
    final body =
        'Your $scheduledTimeLabel dose (Dose $doseNumber) of $medName was automatically marked as Skipped after 2 hours. Tap to confirm Taken or Missed.';

    if (showPushBanner) {
      final payload = MedicationReminderTapPayload(
        medicationId: medicationId,
        medName: medName,
        dosage: '',
        doseNumber: doseNumber,
        scheduledTimeLabel: scheduledTimeLabel,
        tappedAt: DateTime.now(),
      ).toJsonString();

      await showInstantNotification(
        title: title,
        body: body,
        isHighPriority: true,
        payload: payload,
      );
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final noti = NotificationModel(
      userId: user.uid,
      relatedMedicationId: medicationId,
      notiType: 'MissedDose',
      notiTitle: title,
      notiMessage: body,
      createdAt: DateTime.now(),
    );

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .add(noti.toMap())
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint("--> [DEBUG] Offline: auto-skip notification not logged: $e");
    }
  }

  String _formatHourMinute12h(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final mStr = minute.toString().padLeft(2, '0');
    return '$h12:$mStr $period';
  }

  // 4. Schedule Medication Reminder(s) (Supports Once daily, Twice daily, 3 times daily, and weekday subsets)
  Future<void> scheduleMedicationWithFollowUp({
    required String medicationId,
    required String medName,
    required String dosage,
    required int hour,
    required int minute,
    int? secondHour,
    int? secondMinute,
    int? thirdHour,
    int? thirdMinute,
    List<String>? medDays,
    bool logAuditEntry = true,
  }) async {
    await cancelMedicationReminders(medicationId);

    final prefs = await SharedPreferences.getInstance();
    final medRemindersEnabled = prefs.getBool('noti_med_reminders') ?? true;
    final missedDoseEnabled = prefs.getBool('noti_missed_dose') ?? true;

    if (!medRemindersEnabled) return;

    final int baseId = _doseBaseNotificationId(medicationId);
    final bool hasSecond = secondHour != null && secondMinute != null;
    final bool hasThird =
        hasSecond && thirdHour != null && thirdMinute != null;

    final Set<int> selectedWeekdays = (medDays ?? const <String>[])
        .map(_weekdayFromShortName)
        .whereType<int>()
        .toSet();
    final bool isDaily = selectedWeekdays.isEmpty || selectedWeekdays.length == 7;

    await _scheduleSingleDoseSlot(
      baseId: baseId,
      medicationId: medicationId,
      doseNumber: 1,
      medName: medName,
      dosage: dosage,
      hour: hour,
      minute: minute,
      doseLabel: hasSecond ? 'Dose 1' : '',
      missedDoseEnabled: missedDoseEnabled,
      selectedWeekdays: isDaily ? null : selectedWeekdays,
    );

    if (hasSecond) {
      await _scheduleSingleDoseSlot(
        baseId: baseId,
        medicationId: medicationId,
        doseNumber: 2,
        medName: medName,
        dosage: dosage,
        hour: secondHour,
        minute: secondMinute,
        doseLabel: 'Dose 2',
        missedDoseEnabled: missedDoseEnabled,
        selectedWeekdays: isDaily ? null : selectedWeekdays,
      );
    }

    if (hasThird) {
      await _scheduleSingleDoseSlot(
        baseId: baseId,
        medicationId: medicationId,
        doseNumber: 3,
        medName: medName,
        dosage: dosage,
        hour: thirdHour,
        minute: thirdMinute,
        doseLabel: 'Dose 3',
        missedDoseEnabled: missedDoseEnabled,
        selectedWeekdays: isDaily ? null : selectedWeekdays,
      );
    }

    final user = FirebaseAuth.instance.currentUser;
    if (logAuditEntry && user != null) {
      final t1 =
          '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      final List<String> formattedTimes = [t1];
      if (hasSecond) {
        formattedTimes.add(
            '${secondHour.toString().padLeft(2, '0')}:${secondMinute.toString().padLeft(2, '0')}');
      }
      if (hasThird) {
        formattedTimes.add(
            '${thirdHour.toString().padLeft(2, '0')}:${thirdMinute.toString().padLeft(2, '0')}');
      }
      final scheduleText = formattedTimes.join(', ');

      final noti = NotificationModel(
        userId: user.uid,
        relatedMedicationId: medicationId,
        notiType: 'MedicationReminder',
        notiTitle: 'Medication Scheduled',
        notiMessage: 'Reminder set for $medName ($dosage) at $scheduleText',
        createdAt: DateTime.now(),
      );
      try {
        await _firestore
            .collection('users')
            .doc(user.uid)
            .collection('notifications')
            .add(noti.toMap())
            .timeout(const Duration(seconds: 2));
      } catch (e) {
        debugPrint("--> [DEBUG] Offline: medication notification not logged: $e");
      }
    }
  }

  Future<void> _scheduleSingleDoseSlot({
    required int baseId,
    required String medicationId,
    required int doseNumber,
    required String medName,
    required String dosage,
    required int hour,
    required int minute,
    required String doseLabel,
    required bool missedDoseEnabled,
    Set<int>? selectedWeekdays,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    final prefix = doseLabel.isNotEmpty ? '$doseLabel: ' : '';
    final payload = MedicationReminderTapPayload(
      medicationId: medicationId,
      medName: medName,
      dosage: dosage,
      doseNumber: doseNumber,
      scheduledTimeLabel: _formatHourMinute12h(hour, minute),
      tappedAt: DateTime.now(),
    ).toJsonString();

    Future<void> scheduleForDaySlot(int daySlot, tz.TZDateTime scheduledTime,
        DateTimeComponents matchComponents) async {
      await _safeZonedSchedule(
        id: _notificationIdForSlot(baseId, doseNumber, daySlot, 0),
        title: 'Medication Reminder',
        body: '${prefix}Time to take $medName — $dosage',
        scheduledDate: scheduledTime,
        matchComponents: matchComponents,
        payload: payload,
      );

      if (missedDoseEnabled) {
        final followUpTime = scheduledTime.add(const Duration(minutes: 30));
        await _safeZonedSchedule(
          id: _notificationIdForSlot(baseId, doseNumber, daySlot, 1),
          title: 'Missed Dose Reminder',
          body:
              '${prefix}You haven\'t confirmed $medName ($dosage) yet. Tap to mark Taken or Missed.',
          scheduledDate: followUpTime,
          matchComponents: matchComponents,
          payload: payload,
        );
      }

      final autoSkipTime = scheduledTime.add(const Duration(hours: 2));
      await _safeZonedSchedule(
        id: _notificationIdForSlot(baseId, doseNumber, daySlot, 2),
        title: 'Medication Auto-Skipped: $medName',
        body:
            '${prefix}Your $medName ($dosage) dose passed its 2-hour window and is marked as Skipped. Tap to confirm Taken or Missed.',
        scheduledDate: autoSkipTime,
        matchComponents: matchComponents,
        payload: payload,
      );
    }

    if (selectedWeekdays == null || selectedWeekdays.isEmpty) {
      var scheduledTime =
          tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      if (scheduledTime.isBefore(now)) {
        scheduledTime = scheduledTime.add(const Duration(days: 1));
      }
      await scheduleForDaySlot(0, scheduledTime, DateTimeComponents.time);
    } else {
      for (final weekday in selectedWeekdays) {
        var scheduledTime =
            tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
        while (scheduledTime.weekday != weekday || scheduledTime.isBefore(now)) {
          scheduledTime = scheduledTime.add(const Duration(days: 1));
        }
        await scheduleForDaySlot(
          weekday,
          scheduledTime,
          DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
  }

  Future<void> cancelMedicationReminders(String medicationId) async {
    final int baseId = _doseBaseNotificationId(medicationId);
    for (int offset = 0; offset < 72; offset++) {
      await _localNotifications.cancel(id: baseId + offset);
    }
  }

  Future<void> acknowledgeMedicationDose(
      String medicationId, {
        int? doseNumber,
      }) async {
    final int baseId = _doseBaseNotificationId(medicationId);
    final List<int> doses =
        (doseNumber != null && doseNumber >= 1 && doseNumber <= 3)
            ? [doseNumber]
            : [1, 2, 3];
    for (final d in doses) {
      for (int daySlot = 0; daySlot <= 7; daySlot++) {
        await _localNotifications.cancel(
          id: _notificationIdForSlot(baseId, d, daySlot, 1),
        );
        await _localNotifications.cancel(
          id: _notificationIdForSlot(baseId, d, daySlot, 2),
        );
      }
    }
  }

  // 5. Daily Health Logging Reminder
  Future<String> _dailyReminderBody(
    SharedPreferences prefs, {
    bool? isHypertensionActive,
    bool? isDiabetesActive,
  }) async {
    if (isHypertensionActive != null) {
      await prefs.setBool('noti_cond_htn', isHypertensionActive);
    }
    if (isDiabetesActive != null) {
      await prefs.setBool('noti_cond_dm', isDiabetesActive);
    }
    final htn = isHypertensionActive ?? prefs.getBool('noti_cond_htn') ?? true;
    final dm = isDiabetesActive ?? prefs.getBool('noti_cond_dm') ?? true;

    if (htn && !dm) {
      return 'You have not recorded your blood pressure reading today.';
    } else if (dm && !htn) {
      return 'You have not recorded your blood sugar reading today.';
    }
    return 'You have not recorded your health readings today. Please record your BP and blood sugar.';
  }

  Future<void> syncDailyLoggingReminderFromPrefs({
    bool? isHypertensionActive,
    bool? isDiabetesActive,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('noti_daily_logging') ?? true;
    final hour = prefs.getInt('noti_daily_hour') ?? 21;
    final minute = prefs.getInt('noti_daily_minute') ?? 0;

    if (!enabled) {
      await _localNotifications.cancel(id: _dailyLogNotificationId);
      return;
    }

    final body = await _dailyReminderBody(
      prefs,
      isHypertensionActive: isHypertensionActive,
      isDiabetesActive: isDiabetesActive,
    );

    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    await _safeZonedSchedule(
      id: _dailyLogNotificationId,
      title: 'Daily Health Check-in',
      body: body,
      scheduledDate: scheduledDate,
      repeatDaily: true,
    );
  }

  Future<void> postponeDailyReminderToTomorrow({
    bool? isHypertensionActive,
    bool? isDiabetesActive,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('noti_daily_logging') ?? true;
    if (!enabled) return;

    final hour = prefs.getInt('noti_daily_hour') ?? 21;
    final minute = prefs.getInt('noti_daily_minute') ?? 0;
    final body = await _dailyReminderBody(
      prefs,
      isHypertensionActive: isHypertensionActive,
      isDiabetesActive: isDiabetesActive,
    );

    await _localNotifications.cancel(id: _dailyLogNotificationId);

    final now = tz.TZDateTime.now(tz.local);
    final tomorrow = tz.TZDateTime(
        tz.local, now.year, now.month, now.day + 1, hour, minute);

    await _safeZonedSchedule(
      id: _dailyLogNotificationId,
      title: 'Daily Health Check-in',
      body: body,
      scheduledDate: tomorrow,
      repeatDaily: true,
    );
  }

  Future<void> _safeZonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    bool repeatDaily = false,
    DateTimeComponents? matchComponents,
    String? payload,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _remindersChannelId,
        'Medication & Logging Reminders',
        channelDescription: 'Scheduled daily reminders',
        importance: Importance.max,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    final matchComponent =
        matchComponents ?? (repeatDaily ? DateTimeComponents.time : null);

    try {
      await _localNotifications.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: matchComponent,
      );
    } catch (e) {
      await _localNotifications.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: matchComponent,
      );
    }
  }

  // 6. Stream User's Notification History
  Stream<List<NotificationModel>> streamNotifications() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const Stream.empty();

    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
        .map((doc) => NotificationModel.fromMap(doc.data(), doc.id))
        .toList());
  }
}