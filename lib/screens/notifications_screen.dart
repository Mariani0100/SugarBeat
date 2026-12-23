import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import '../models/health_record_model.dart';
import '../models/notification_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/clinical_risk_engine.dart';
import '../services/doctor_link_service.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';
import 'log_health_data_screen.dart';
import 'notification_settings_screen.dart';
import 'health_alert_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final NotificationService _notiService = NotificationService();
  final DoctorLinkService _linkService = DoctorLinkService();

  String _selectedFilter = 'All'; // 'All', 'Alerts', 'Medicine', 'Reminders'

  Future<void> _makePhoneCall(String phoneNumber, bool isMalay) async {
    final cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final Uri launchUri = Uri(scheme: 'tel', path: cleanNumber);
    try {
      await launchUrl(launchUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Tidak dapat membuka pendail telefon untuk $phoneNumber'
              : 'Could not open phone dialer for $phoneNumber',
        );
      }
    }
  }

  Future<void> _markAllAsRead(List<NotificationModel> notis) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final unread =
    notis.where((n) => !n.notiRead && n.id != null && n.id!.isNotEmpty);
    if (unread.isEmpty) return;

    try {
      final batch = FirebaseFirestore.instance.batch();
      for (final n in unread) {
        final ref = FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('notifications')
            .doc(n.id);
        batch.set(ref, {'notiRead': true}, SetOptions(merge: true));
      }
      await batch.commit().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> _openAbnormalRecordDetails(
      NotificationModel alert,
      UserProvider userProv,
      ) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    HealthRecordModel? matchedRecord;

    if (uid != null &&
        alert.relatedRecordId != null &&
        alert.relatedRecordId!.isNotEmpty &&
        alert.relatedRecordId != 'new_entry') {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('health_records')
            .doc(alert.relatedRecordId)
            .get()
            .timeout(const Duration(seconds: 2));
        if (doc.exists && doc.data() != null) {
          matchedRecord = HealthRecordModel.fromMap(doc.data()!, docId: doc.id);
        }
      } catch (_) {}
    }

    if (!mounted) return;

    if (matchedRecord != null) {
      final assess = ClinicalRiskEngine.evaluate(
        systolic: userProv.isHypertensionActive ? matchedRecord.systolic : null,
        diastolic:
        userProv.isHypertensionActive ? matchedRecord.diastolic : null,
        glucose: userProv.isDiabetesActive ? matchedRecord.glucoseValue : null,
        glucoseType:
        userProv.isDiabetesActive ? matchedRecord.glucoseType : null,
        evaluateBp: userProv.isHypertensionActive,
        evaluateGlucose: userProv.isDiabetesActive,
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => HealthAlertScreen(
            assessment: assess,
            systolic:
            userProv.isHypertensionActive ? matchedRecord!.systolic : null,
            diastolic:
            userProv.isHypertensionActive ? matchedRecord!.diastolic : null,
            glucose: userProv.isDiabetesActive
                ? matchedRecord!.glucoseValue
                : null,
            glucoseType:
            userProv.isDiabetesActive ? matchedRecord!.glucoseType : null,
            recordId: matchedRecord!.id,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => HealthAlertScreen(
            assessment: ClinicalAssessment(
              bpRisk: RiskLevel.high,
              glucoseRisk: RiskLevel.unknown,
              combinedRisk: RiskLevel.high,
              bpDiagnosis: 'High Risk Alert',
              glucoseDiagnosis: '',
              clinicalSummary: alert.notiMessage,
            ),
            recordId: alert.relatedRecordId,
          ),
        ),
      );
    }
  }

  void _openDoctorAlertDetails(DoctorAlertModel alert) {
    final assess = ClinicalRiskEngine.evaluate(
      systolic: alert.systolic,
      diastolic: alert.diastolic,
      glucose: alert.glucoseValue,
      glucoseType: alert.glucoseType,
      evaluateBp: alert.systolic != null,
      evaluateGlucose: alert.glucoseValue != null,
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => HealthAlertScreen(
          assessment: assess,
          systolic: alert.systolic,
          diastolic: alert.diastolic,
          glucose: alert.glucoseValue,
          glucoseType: alert.glucoseType,
          recordId: alert.recordId,
          existingAlertId: alert.id,
        ),
      ),
    );
  }

  String _dateGroupHeader(DateTime dt, bool isMalay) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final target = DateTime(dt.year, dt.month, dt.day);
    if (target == today) return isMalay ? 'HARI INI' : 'TODAY';
    if (target == yesterday) return isMalay ? 'SEMALAM' : 'YESTERDAY';
    return DateFormat('dd MMM yyyy').format(dt).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final primaryContact = userProv.user?.primaryEmergencyContact;
    final activePhone = primaryContact?.phone ?? '';
    final callBtnLabel = (primaryContact != null &&
        primaryContact.name.isNotEmpty &&
        primaryContact.name != 'Emergency Contact')
        ? '${isMalay ? 'Hubungi' : 'Call'} ${primaryContact.name.split(' ').first}'
        : lang.tr('call_contact');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. HEADER
            // =================================================================
            Container(
              decoration: BoxDecoration(
                color: UIHelpers.headerBg(context),
                border: Border(
                  bottom: BorderSide(
                    color: UIHelpers.headerBorderColor(context),
                    width: 1.0,
                  ),
                ),
              ),
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 6,
                left: 8.0,
                right: 8.0,
                bottom: 12.0,
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_rounded,
                        color: UIHelpers.headerFg(context), size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          lang.tr('notifications').toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: UIHelpers.headerFg(context),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lang.tr('noti_sub'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: UIHelpers.headerSubFg(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.tune_rounded,
                        color: UIHelpers.headerFg(context), size: 20),
                    tooltip:
                    isMalay ? 'Tetapan Pemberitahuan' : 'Alert Settings',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                        const NotificationSettingsScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // =================================================================
            // 2. FILTER TABS (All | Alerts | Medicine | Reminders)
            // =================================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: UIHelpers.cardBg(context),
                border: Border(
                  bottom:
                  BorderSide(color: UIHelpers.inputBorderColor(context)),
                ),
              ),
              child: Row(
                children: [
                  _buildFilterTab('All', lang.tr('all'), dark),
                  const SizedBox(width: 6),
                  _buildFilterTab('Alerts', lang.tr('alerts'), dark),
                  const SizedBox(width: 6),
                  _buildFilterTab('Medicine', lang.tr('medicine'), dark),
                  const SizedBox(width: 6),
                  _buildFilterTab(
                    'Reminders',
                    isMalay ? 'Peringatan' : 'Reminders',
                    dark,
                  ),
                ],
              ),
            ),

            // =================================================================
            // 3. INBOX STREAM
            // =================================================================
            Expanded(
              child: StreamBuilder<List<DoctorAlertModel>>(
                stream: _linkService.streamPatientAlerts(),
                builder: (context, doctorAlertSnap) {
                  final doctorAlerts = (_selectedFilter == 'Medicine' ||
                      _selectedFilter == 'Reminders')
                      ? <DoctorAlertModel>[]
                      : (doctorAlertSnap.data ?? []);

                  return StreamBuilder<List<NotificationModel>>(
                    stream: _notiService.streamNotifications(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          doctorAlertSnap.connectionState ==
                              ConnectionState.waiting) {
                        return Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: List.generate(
                              3,
                                  (_) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: UIHelpers.buildSkeleton(
                                    width: double.infinity, height: 95),
                              ),
                            ),
                          ),
                        );
                      }

                      final allNotis = snapshot.data ?? [];
                      final filteredNotis = allNotis.where((a) {
                        if (_selectedFilter == 'Alerts') {
                          return a.notiType == 'AbnormalReading' ||
                              a.notiType == 'DoctorAlert';
                        } else if (_selectedFilter == 'Medicine') {
                          return a.notiType == 'MedicationReminder' ||
                              a.notiType == 'MissedDose';
                        } else if (_selectedFilter == 'Reminders') {
                          return a.notiType == 'DailyReminder' ||
                              a.notiType == 'MissedDose';
                        }
                        return true;
                      }).toList();

                      if (doctorAlerts.isEmpty && filteredNotis.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.notifications_off_outlined,
                                  size: 42,
                                  color: UIHelpers.textMuted(context)),
                              const SizedBox(height: 10),
                              Text(
                                isMalay
                                    ? 'Tiada pemberitahuan dalam kategori ini.'
                                    : 'No ${_selectedFilter.toLowerCase()} notifications found.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: UIHelpers.textMuted(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      // Group notification items by date header
                      final Map<String, List<NotificationModel>> grouped = {};
                      for (final item in filteredNotis) {
                        final key = _dateGroupHeader(item.createdAt, isMalay);
                        grouped.putIfAbsent(key, () => []).add(item);
                      }

                      final hasUnread = allNotis.any((n) => !n.notiRead);

                      return ListView(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        children: [
                          if (doctorAlerts.isNotEmpty) ...[
                            Text(
                              isMalay
                                  ? 'AMARAN DIHANTAR KE DOKTOR'
                                  : 'SUBMITTED DOCTOR ALERTS',
                              style: TextStyle(
                                color: UIHelpers.primaryAdaptive(context),
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...doctorAlerts.map(
                                    (da) => _buildDoctorAlertCard(da, lang, dark)),
                            const SizedBox(height: 10),
                          ],
                          ...grouped.entries.toList().asMap().entries.map((entry) {
                            final groupIdx = entry.key;
                            final groupKey = entry.value.key;
                            final groupNotis = entry.value.value;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding:
                                  const EdgeInsets.only(top: 6, bottom: 8),
                                  child: Row(
                                    mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        groupKey,
                                        style: TextStyle(
                                          color: UIHelpers.textMuted(context),
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.4,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                      if (groupIdx == 0 && hasUnread)
                                        InkWell(
                                          onTap: () =>
                                              _markAllAsRead(allNotis),
                                          child: Text(
                                            isMalay
                                                ? 'Tanda semua dibaca'
                                                : 'Mark all read',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  UIHelpers.secondaryAdaptive(
                                                      context),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                ...groupNotis.map((alert) {
                                  if (alert.notiType == 'AbnormalReading') {
                                    return _buildHighRiskCard(
                                      alert,
                                      lang,
                                      dark,
                                      userProv,
                                      activePhone,
                                      callBtnLabel,
                                    );
                                  } else {
                                    return _buildNormalCard(
                                        alert, lang, dark);
                                  }
                                }),
                              ],
                            );
                          }),
                          const SizedBox(height: 24),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTab(String filterKey, String displayLabel, bool dark) {
    final isSelected = _selectedFilter == filterKey;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedFilter = filterKey),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? (dark ? UIHelpers.rosePink : UIHelpers.deepNavy)
                : (dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected
                  ? (dark ? UIHelpers.rosePink : UIHelpers.deepNavy)
                  : UIHelpers.inputBorderColor(context),
            ),
          ),
          child: Text(
            displayLabel,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isSelected ? Colors.white : UIHelpers.textMuted(context),
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDoctorAlertCard(
      DoctorAlertModel alert, LanguageProvider lang, bool dark) {
    final isMalay = lang.isMalay;
    final String status = alert.status;

    final Color statusColor;
    final String statusLabel;
    if (status == 'Resolved') {
      statusColor = UIHelpers.successGreen;
      statusLabel = lang.tr('alert_status_resolved');
    } else if (status == 'Reviewed') {
      statusColor = UIHelpers.successGreen;
      statusLabel = lang.tr('alert_status_reviewed');
    } else if (status == 'Seen') {
      statusColor = UIHelpers.warningOrange;
      statusLabel = lang.tr('alert_status_seen');
    } else {
      statusColor = UIHelpers.primaryAdaptive(context);
      statusLabel = lang.tr('alert_status_sent');
    }

    final List<String> vitals = [];
    if (alert.systolic != null) {
      vitals.add('${alert.systolic}/${alert.diastolic} mmHg');
    }
    if (alert.glucoseValue != null) {
      vitals.add('${alert.glucoseValue} mmol/L');
    }

    return InkWell(
      onTap: () => _openDoctorAlertDetails(alert),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: UIHelpers.clinicalCardDecoration(
          context,
          borderRadius: 10,
          borderColor: statusColor.withValues(alpha: 0.45),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                UIHelpers.buildClinicalBadge(
                  text: statusLabel,
                  color: statusColor,
                  fontSize: 9,
                ),
                Text(
                  DateFormat('dd MMM, h:mm a').format(alert.createdAt),
                  style: UIHelpers.clinicalMonoStyle(
                    fontSize: 10,
                    color: UIHelpers.textMuted(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${alert.doctorName} • ${alert.clinicName}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                color: UIHelpers.textMain(context),
              ),
            ),
            if (vitals.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                vitals.join('  |  '),
                style: UIHelpers.clinicalMonoStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  color: UIHelpers.dangerRed,
                ),
              ),
            ],
            if (alert.doctorNotes != null &&
                alert.doctorNotes!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color:
                  dark ? const Color(0xFF14103B) : const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: dark
                        ? UIHelpers.successGreen.withValues(alpha: 0.5)
                        : const Color(0xFFBBF7D0),
                  ),
                ),
                child: Text(
                  '${isMalay ? 'Nota doktor' : 'Doctor note'}: ${alert.doctorNotes}',
                  style: TextStyle(
                    fontSize: 11,
                    color: UIHelpers.textMain(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHighRiskCard(
      NotificationModel alert,
      LanguageProvider lang,
      bool dark,
      UserProvider userProv,
      String activeContact,
      String callBtnLabel,
      ) {
    final isMalay = lang.isMalay;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: UIHelpers.clinicalCardDecoration(
        context,
        borderRadius: 10,
        borderColor: UIHelpers.dangerRed.withValues(alpha: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: UIHelpers.dangerRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.warning_amber_rounded,
                    color: UIHelpers.dangerRed, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        UIHelpers.buildClinicalBadge(
                          text: isMalay ? 'RISIKO TINGGI' : 'HIGH RISK',
                          color: UIHelpers.dangerRed,
                          fontSize: 8.5,
                        ),
                        Text(
                          DateFormat('h:mm a').format(alert.createdAt),
                          style: UIHelpers.clinicalMonoStyle(
                            fontSize: 10,
                            color: UIHelpers.textMuted(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      alert.notiTitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: UIHelpers.textMain(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            alert.notiMessage,
            style: TextStyle(
              fontSize: 12,
              color: UIHelpers.textMuted(context),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () =>
                      _openAbnormalRecordDetails(alert, userProv),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    backgroundColor: const Color(0xFF991B1B),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(
                    lang.tr('view_details'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    if (activeContact.isNotEmpty) {
                      _makePhoneCall(activeContact, isMalay);
                    } else {
                      UIHelpers.showError(
                        context,
                        isMalay
                            ? 'Tiada kenalan kecemasan ditetapkan di Profil.'
                            : 'No emergency contact registered in Profile.',
                      );
                    }
                  },
                  icon: const Icon(Icons.phone_rounded,
                      size: 14, color: UIHelpers.dangerRed),
                  label: Text(
                    callBtnLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: UIHelpers.dangerRed,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    side: BorderSide(color: UIHelpers.dangerRed.withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildNormalCard(
      NotificationModel alert, LanguageProvider lang, bool dark) {
    final isDoctorUpdate = alert.notiType == 'DoctorAlert';
    final isMed = alert.notiType == 'MedicationReminder' ||
        alert.notiType == 'MissedDose';
    final isDaily = alert.notiType == 'DailyReminder';

    final Color iconColor = isDoctorUpdate
        ? UIHelpers.successGreen
        : (isMed
        ? UIHelpers.primaryAdaptive(context)
        : (isDaily ? UIHelpers.warningOrange : UIHelpers.textLight));

    final IconData iconData = isDoctorUpdate
        ? Icons.medical_services_outlined
        : (isMed
        ? Icons.medication_outlined
        : (isDaily
        ? Icons.alarm_rounded
        : Icons.notifications_none_rounded));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: UIHelpers.clinicalCardDecoration(context, borderRadius: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(iconData, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        alert.notiTitle,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: UIHelpers.textMain(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      DateFormat('h:mm a').format(alert.createdAt),
                      style: UIHelpers.clinicalMonoStyle(
                        fontSize: 10,
                        color: UIHelpers.textMuted(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  alert.notiMessage,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: UIHelpers.textMuted(context),
                    height: 1.4,
                  ),
                ),
                if (isDaily) ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const LogHealthDataScreen()),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: Text(
                      lang.isMalay ? 'Rekod sekarang' : 'Log now',
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: UIHelpers.clinicalNavy,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}