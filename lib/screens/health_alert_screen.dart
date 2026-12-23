import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/clinical_risk_engine.dart';
import '../services/doctor_link_service.dart';
import '../utils/ui_helpers.dart';
import 'doctor_link_screen.dart';

class HealthAlertScreen extends StatefulWidget {
  final ClinicalAssessment assessment;
  final int? systolic;
  final int? diastolic;
  final double? glucose;
  final String? glucoseType;
  final String? recordId;
  final String? existingAlertId;

  const HealthAlertScreen({
    super.key,
    required this.assessment,
    this.systolic,
    this.diastolic,
    this.glucose,
    this.glucoseType,
    this.recordId,
    this.existingAlertId,
  });

  @override
  State<HealthAlertScreen> createState() => _HealthAlertScreenState();
}

class _HealthAlertScreenState extends State<HealthAlertScreen> {
  final DoctorLinkService _linkService = DoctorLinkService();
  final TextEditingController _symptomController = TextEditingController();

  String _emergencyContact = '';
  String? _submittedAlertId;
  bool _isSubmittingToDoctor = false;

  @override
  void initState() {
    super.initState();
    _submittedAlertId = widget.existingAlertId;
    _loadEmergencyContact();
  }

  @override
  void dispose() {
    _symptomController.dispose();
    super.dispose();
  }

  void _loadEmergencyContact() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists && doc.data() != null && mounted) {
        setState(() {
          _emergencyContact =
              doc.data()!['emergencyContact']?.toString() ?? '';
        });
      }
    } catch (e) {
      debugPrint("Error loading contact: $e");
    }
  }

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

  Future<void> _submitToDoctor(
      LanguageProvider lang, UserProvider userProv) async {
    final isMalay = lang.isMalay;
    final patient = userProv.user;
    if (patient == null || !patient.hasLinkedDoctor) {
      UIHelpers.showError(context, lang.tr('link_doctor_first'));
      return;
    }

    setState(() => _isSubmittingToDoctor = true);
    try {
      final alert = await _linkService.submitHighRiskAlert(
        patient: patient,
        recordId: widget.recordId,
        systolic: widget.systolic,
        diastolic: widget.diastolic,
        glucose: widget.glucose,
        glucoseType: widget.glucoseType,
        riskLevel: widget.assessment.combinedRisk.name.toUpperCase(),
        clinicalSummary: widget.assessment.clinicalSummary,
        symptomNote: _symptomController.text.trim(),
      );

      if (!mounted) return;
      setState(() {
        _submittedAlertId = alert.id;
      });
      UIHelpers.showSuccess(context, lang.tr('alert_sent_success'));
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Gagal menghantar amaran kepada doktor: $e'
              : 'Failed to submit alert to doctor: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmittingToDoctor = false);
    }
  }

  String _alertMessage(bool isMalay) {
    final bpHigh = widget.assessment.bpRisk == RiskLevel.high;
    final gluHigh = widget.assessment.glucoseRisk == RiskLevel.high;

    if (bpHigh && gluHigh) {
      return isMalay
          ? 'Kedua-dua tekanan darah dan gula darah anda melebihi paras selamat.'
          : 'Both your blood pressure and blood sugar are above the safe range.';
    } else if (bpHigh) {
      return isMalay
          ? 'Paras tekanan darah anda melebihi julat selamat.'
          : 'Your blood pressure reading is above the safe range.';
    } else if (widget.glucose != null && widget.glucose! < 3.9) {
      return isMalay
          ? 'Amaran Gula Rendah: Paras gula darah anda terlalu rendah (< 3.9 mmol/L).'
          : 'Low Blood Sugar Alert: Your blood sugar is dangerously low (< 3.9 mmol/L).';
    }
    return isMalay
        ? 'Paras gula darah anda melebihi julat selamat.'
        : 'Your blood sugar reading is above the safe range.';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final String activeContact = _emergencyContact.isNotEmpty
        ? _emergencyContact
        : (userProv.user?.emergencyContact ?? '');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. LIGHT BLUE INSTITUTIONAL HEALTH ALERT HEADER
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
                right: 14.0,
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
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                isMalay ? 'AMARAN KESIHATAN' : 'HEALTH ALERT',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: UIHelpers.headerFg(context),
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            UIHelpers.buildClinicalBadge(
                              text: isMalay ? 'RISIKO TINGGI' : 'HIGH RISK',
                              color: UIHelpers.dangerRed,
                              fontSize: 8.5,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isMalay
                              ? 'Panduan Keselamatan Segera & Hantar ke Doktor'
                              : 'Immediate Safety Steps & Doctor Alert Dispatch',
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
                ],
              ),
            ),

            // =================================================================
            // 2. TRIAGE WORKSPACE
            // =================================================================
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // CARD 1: CRITICAL ELEVATION ALERT
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderColor: UIHelpers.dangerRed.withValues(alpha: 0.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: UIHelpers.dangerRed,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  isMalay
                                      ? 'BACAAN TINGGI DIKESAN'
                                      : 'HIGH RISK DETECTED',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                isMalay
                                    ? 'Garis Panduan KKM'
                                    : 'MOH CPG Staged',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: UIHelpers.textMuted(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _alertMessage(isMalay),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: UIHelpers.textMain(context),
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.assessment.clinicalSummary,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // CARD 2: VITALS BREAKDOWN
                    if (widget.systolic != null || widget.glucose != null) ...[
                      Row(
                        children: [
                          if (widget.systolic != null)
                            Expanded(
                              child: _buildTelemetryAlertBox(
                                context,
                                dark: dark,
                                title: isMalay
                                    ? 'TEKANAN DARAH'
                                    : 'BLOOD PRESSURE',
                                value: '${widget.systolic}/${widget.diastolic}',
                                unit: 'mmHg',
                                tag: widget.assessment.bpDiagnosis,
                                tagColor: UIHelpers.vitalBpRose,
                              ),
                            ),
                          if (widget.systolic != null && widget.glucose != null)
                            const SizedBox(width: 8),
                          if (widget.glucose != null)
                            Expanded(
                              child: _buildTelemetryAlertBox(
                                context,
                                dark: dark,
                                title: isMalay ? 'GULA DARAH' : 'BLOOD SUGAR',
                                value: '${widget.glucose}',
                                unit: 'mmol/L',
                                tag: widget.assessment.glucoseDiagnosis,
                                tagColor: UIHelpers.primaryAdaptive(context),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // CARD 3: DOCTOR ALERT SUBMISSION OR LIVE STATUS TRACKER
                    if (_submittedAlertId != null)
                      _buildAlertStatusTracker(_submittedAlertId!, lang, dark)
                    else
                      _buildSubmitToDoctorCard(lang, userProv, dark),
                    const SizedBox(height: 12),

                    // CARD 4: EMERGENCY RED FLAGS
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xFF3D1419)
                            : const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: dark
                              ? UIHelpers.dangerRed.withValues(alpha: 0.5)
                              : const Color(0xFFFECACA),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.report_problem_outlined,
                                  color: UIHelpers.dangerRed, size: 18),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  isMalay
                                      ? 'TANDA BAHAYA KECEMASAN'
                                      : 'WHEN TO CALL 999 IMMEDIATELY',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: UIHelpers.dangerRed,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isMalay
                                ? 'Hubungi 999 segera jika mengalami: Sakit dada, sesak nafas, sakit kepala teruk secara tiba-tiba, penglihatan kabur, atau lemah sebelah badan.'
                                : 'Call 999 immediately if you have: Chest pain, trouble breathing, a sudden severe headache, blurred vision, or weakness on one side.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: dark
                                  ? const Color(0xFFFECDD3)
                                  : const Color(0xFF991B1B),
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // CARD 5: WHAT TO DO NOW
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMalay ? 'APA PERLU BUAT SEKARANG' : 'WHAT TO DO NOW',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.primaryAdaptive(context),
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _buildProtocolStep(
                            number: '1',
                            text: isMalay
                                ? 'Duduk dan berehat dengan tenang selama 5 minit.'
                                : 'Sit down and rest quietly for 5 minutes.',
                            context: context,
                          ),
                          _buildProtocolStep(
                            number: '2',
                            text: isMalay
                                ? 'Periksa semula tekanan darah atau gula darah anda selepas berehat.'
                                : 'Check your blood pressure or blood sugar again after resting.',
                            context: context,
                          ),
                          _buildProtocolStep(
                            number: '3',
                            text: isMalay
                                ? 'Ambil ubat mengikut jadual yang ditetapkan. Jangan ambil dos tambahan tanpa arahan doktor.'
                                : 'Take your prescribed medicine as directed. Do not take extra doses without medical advice.',
                            context: context,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // CARD 6: EMERGENCY DIALING ACTIONS
                    ElevatedButton.icon(
                      onPressed: () {
                        if (activeContact.isNotEmpty) {
                          _makePhoneCall(activeContact, isMalay);
                        } else {
                          UIHelpers.showError(
                            context,
                            isMalay
                                ? 'Tiada nombor kenalan kecemasan ditetapkan di Profil.'
                                : 'No emergency contact registered in Profile.',
                          );
                        }
                      },
                      icon: const Icon(Icons.phone_in_talk_rounded, size: 17),
                      label: Text(
                        activeContact.isNotEmpty
                            ? '${isMalay ? "HUBUNGI KENALAN KECEMASAN" : "CALL EMERGENCY CONTACT"} ($activeContact)'
                            : (isMalay
                            ? 'HUBUNGI KENALAN KECEMASAN'
                            : 'CALL EMERGENCY CONTACT'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.3,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: const Color(0xFF991B1B),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _makePhoneCall('999', isMalay),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: const BorderSide(
                                  color: UIHelpers.dangerRed, width: 1.2),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              isMalay ? 'HUBUNGI 999' : 'CALL 999',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: UIHelpers.dangerRed,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(
                                  color: UIHelpers.inputBorderColor(context)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              isMalay ? 'TUTUP AMARAN' : 'I AM OKAY / CLOSE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: UIHelpers.textMain(context),
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTelemetryAlertBox(
      BuildContext context, {
        required bool dark,
        required String title,
        required String value,
        required String unit,
        required String tag,
        required Color tagColor,
      }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: UIHelpers.clinicalCardDecoration(
        context,
        borderColor: UIHelpers.dangerRed.withValues(alpha: 0.35),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              color: tagColor,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: UIHelpers.vitalsNumberStyle(
                      context: context, fontSize: 22),
                ),
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: UIHelpers.textMuted(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tag,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: UIHelpers.dangerRed,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitToDoctorCard(
      LanguageProvider lang, UserProvider userProv, bool dark) {
    final isMalay = lang.isMalay;
    final hasDoctor = userProv.hasLinkedDoctor;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: UIHelpers.clinicalCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isMalay
                      ? 'HANTAR AMARAN KEPADA DOKTOR'
                      : 'SUBMIT ALERT TO DOCTOR',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: UIHelpers.primaryAdaptive(context),
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              if (hasDoctor) ...[
                const SizedBox(width: 8),
                UIHelpers.buildClinicalBadge(
                  text: 'LINKED',
                  color: UIHelpers.successGreen,
                  fontSize: 8.5,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hasDoctor
                ? '${userProv.linkedDoctorName ?? ''} • ${userProv.linkedClinicName ?? ''}'
                : lang.tr('link_doctor_first'),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: UIHelpers.textMain(context),
            ),
          ),
          const SizedBox(height: 10),
          if (hasDoctor) ...[
            TextField(
              controller: _symptomController,
              maxLines: 2,
              style: TextStyle(
                fontSize: 12.5,
                color: UIHelpers.textMain(context),
              ),
              decoration: InputDecoration(
                hintText: lang.tr('symptom_note_optional'),
                hintStyle: TextStyle(
                  fontSize: 11.5,
                  color: UIHelpers.textMuted(context),
                ),
                filled: true,
                fillColor: UIHelpers.inputBg(context),
                contentPadding: const EdgeInsets.all(10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide:
                  BorderSide(color: UIHelpers.inputBorderColor(context)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide:
                  BorderSide(color: UIHelpers.inputBorderColor(context)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _isSubmittingToDoctor
                  ? null
                  : () => _submitToDoctor(lang, userProv),
              icon: _isSubmittingToDoctor
                  ? const SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.0,
                ),
              )
                  : const Icon(Icons.send_rounded, size: 15),
              label: Text(
                isMalay
                    ? 'HANTAR AMARAN KE DOKTOR'
                    : 'SUBMIT ALERT TO DOCTOR',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(42),
                backgroundColor: UIHelpers.clinicalNavy,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ] else ...[
            OutlinedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DoctorLinkScreen()),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 10),
                side: BorderSide(color: UIHelpers.primaryAdaptive(context)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4)),
              ),
              child: Text(
                isMalay
                    ? 'Pautkan Kod Doktor di Profil'
                    : 'Link Doctor in Profile',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: UIHelpers.primaryAdaptive(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlertStatusTracker(
      String alertId, LanguageProvider lang, bool dark) {
    final isMalay = lang.isMalay;

    return StreamBuilder<DoctorAlertModel?>(
      stream: _linkService.streamAlertById(alertId),
      builder: (context, snapshot) {
        final alert = snapshot.data;
        final status = alert?.status ?? 'Sent';

        final int stepIdx;
        if (status == 'Reviewed' || status == 'Resolved') {
          stepIdx = 3;
        } else if (status == 'Seen') {
          stepIdx = 2;
        } else {
          stepIdx = 1;
        }

        final Color badgeColor = stepIdx == 3
            ? UIHelpers.successGreen
            : (stepIdx == 2
                ? UIHelpers.warningOrange
                : UIHelpers.primaryAdaptive(context));

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: UIHelpers.clinicalCardDecoration(
            context,
            borderColor: badgeColor.withValues(alpha: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isMalay
                        ? 'STATUS AMARAN DOKTOR'
                        : 'DOCTOR ALERT STATUS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: UIHelpers.primaryAdaptive(context),
                      letterSpacing: 0.4,
                    ),
                  ),
                  UIHelpers.buildClinicalBadge(
                    text: status.toUpperCase(),
                    color: badgeColor,
                    fontSize: 9,
                  ),
                ],
              ),
              if (alert != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${alert.doctorName} • ${DateFormat('dd MMM, HH:mm').format(alert.updatedAt)}',
                  style: UIHelpers.clinicalMonoStyle(
                    fontSize: 11,
                    color: UIHelpers.textMuted(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),

              Row(
                children: [
                  _buildTriageStep(
                      lang.tr('alert_status_sent').toUpperCase(),
                      stepIdx >= 1,
                      UIHelpers.primaryAdaptive(context)),
                  _buildTriageConnector(stepIdx >= 2),
                  _buildTriageStep(
                      lang.tr('alert_status_seen').toUpperCase(),
                      stepIdx >= 2,
                      UIHelpers.warningOrange),
                  _buildTriageConnector(stepIdx >= 3),
                  _buildTriageStep(
                      (status == 'Resolved'
                          ? lang.tr('alert_status_resolved')
                          : lang.tr('alert_status_reviewed'))
                          .toUpperCase(),
                      stepIdx >= 3,
                      UIHelpers.successGreen),
                ],
              ),

              if (alert?.doctorNotes != null &&
                  alert!.doctorNotes!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF14103B)
                        : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: dark
                          ? UIHelpers.successGreen.withValues(alpha: 0.5)
                          : const Color(0xFFBBF7D0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isMalay
                            ? 'NOTA KLINIKAL DOKTOR:'
                            : 'DOCTOR CLINICAL NOTE:',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: UIHelpers.successGreen,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        alert.doctorNotes!,
                        style: TextStyle(
                          fontSize: 12,
                          color: UIHelpers.textMain(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildTriageStep(String label, bool active, Color color) {
    return Column(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: active ? color : Colors.transparent,
            shape: BoxShape.circle,
            border: Border.all(
                color: active ? color : const Color(0xFF94A3B8), width: 1.5),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: active ? FontWeight.w900 : FontWeight.w600,
            color: active ? color : const Color(0xFF94A3B8),
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }

  Widget _buildTriageConnector(bool active) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
        color: active ? UIHelpers.successGreen : const Color(0xFFCBD5E1),
      ),
    );
  }

  Widget _buildProtocolStep({
    required String number,
    required String text,
    required BuildContext context,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: UIHelpers.primaryAdaptive(context).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  color: UIHelpers.primaryAdaptive(context),
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                color: UIHelpers.textMain(context),
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}