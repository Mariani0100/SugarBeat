import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/health_record_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/health_data_service.dart';
import '../services/clinical_risk_engine.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';
import 'health_alert_screen.dart';

class LogHealthDataScreen extends StatefulWidget {
  final HealthRecordModel? existingRecord;
  const LogHealthDataScreen({super.key, this.existingRecord});

  @override
  State<LogHealthDataScreen> createState() => _LogHealthDataScreenState();
}

class _LogHealthDataScreenState extends State<LogHealthDataScreen> {
  final _systolicController = TextEditingController();
  final _diastolicController = TextEditingController();
  final _glucoseController = TextEditingController();

  final HealthDataService _healthDataService = HealthDataService();
  final NotificationService _notificationService = NotificationService();

  String _selectedPeriod = 'Morning';
  String _selectedGlucoseType = 'Before meal';
  bool _isSaving = false;

  final List<String> _periods = ['Morning', 'Afternoon', 'Evening', 'Night'];
  final List<String> _glucoseTypes = ['Before meal', 'Post-meal (2h)'];

  bool get _isEditing => widget.existingRecord != null;

  @override
  void initState() {
    super.initState();
    final rec = widget.existingRecord;
    if (rec != null) {
      if (rec.systolic != null) {
        _systolicController.text = rec.systolic.toString();
      }
      if (rec.diastolic != null) {
        _diastolicController.text = rec.diastolic.toString();
      }
      if (rec.glucoseValue != null) {
        _glucoseController.text = rec.glucoseValue.toString();
      }
      if (_periods.contains(rec.period)) {
        _selectedPeriod = rec.period;
      }
      final gType = (rec.glucoseType ?? '').trim();
      if (gType == 'Before meal' || gType == 'Fasting') {
        _selectedGlucoseType = 'Before meal';
      } else if (gType == 'Post-meal (2h)' ||
          gType == 'After meal' ||
          gType == 'Post-meal 2h' ||
          gType == 'Random') {
        _selectedGlucoseType = 'Post-meal (2h)';
      }
    }
  }

  @override
  void dispose() {
    _systolicController.dispose();
    _diastolicController.dispose();
    _glucoseController.dispose();
    super.dispose();
  }

  String _periodLabel(String period, bool isMalay) {
    if (!isMalay) return period;
    switch (period) {
      case 'Morning':
        return 'Pagi';
      case 'Afternoon':
        return 'Tengah hari';
      case 'Evening':
        return 'Petang';
      case 'Night':
        return 'Malam';
      default:
        return period;
    }
  }

  String _glucoseTypeLabel(String type, LanguageProvider lang) {
    switch (type) {
      case 'Before meal':
        return lang.tr('before_meal');
      case 'Post-meal (2h)':
        return lang.tr('post_meal');
      default:
        return type;
    }
  }

  void _submitData(
      LanguageProvider lang, {
        required bool showBp,
        required bool showGlucose,
      }) async {
    final isMalay = lang.isMalay;

    final int? systolic =
    showBp ? int.tryParse(_systolicController.text.trim()) : null;
    final int? diastolic =
    showBp ? int.tryParse(_diastolicController.text.trim()) : null;
    final double? glucose =
    showGlucose ? double.tryParse(_glucoseController.text.trim()) : null;

    if (!showBp && !showGlucose) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila tetapkan diagnosis penyakit anda di Profil dahulu.'
            : 'Please configure your diagnosed condition in Profile first.',
      );
      return;
    }

    if (showBp &&
        showGlucose &&
        systolic == null &&
        diastolic == null &&
        glucose == null) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan bacaan Tekanan Darah atau Glukosa Darah.'
            : 'Please enter Blood Pressure or Blood Glucose readings.',
      );
      return;
    } else if (showBp &&
        !showGlucose &&
        systolic == null &&
        diastolic == null) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan bacaan Tekanan Darah anda.'
            : 'Please enter your Blood Pressure reading.',
      );
      return;
    } else if (!showBp && showGlucose && glucose == null) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan bacaan Glukosa Darah anda.'
            : 'Please enter your Blood Glucose reading.',
      );
      return;
    }

    if (showBp && (systolic != null || diastolic != null)) {
      if (systolic == null || systolic < 60 || systolic > 250) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Sistolik mestilah antara 60–250 mmHg.'
              : 'Systolic BP must be between 60–250 mmHg.',
        );
        return;
      }
      if (diastolic == null || diastolic < 40 || diastolic > 150) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Diastolik mestilah antara 40–150 mmHg.'
              : 'Diastolic BP must be between 40–150 mmHg.',
        );
        return;
      }
      if (systolic <= diastolic) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Bacaan sistolik mestilah lebih tinggi daripada diastolik.'
              : 'Systolic BP must be higher than diastolic BP.',
        );
        return;
      }
    }

    if (showGlucose && glucose != null) {
      if (glucose < 2.0 || glucose > 30.0) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Glukosa darah mestilah antara 2.0–30.0 mmol/L.'
              : 'Blood glucose must be between 2.0–30.0 mmol/L.',
        );
        return;
      }
    }

    final bool? confirm = await UIHelpers.showConfirmationDialog(
      context,
      title: _isEditing
          ? (isMalay ? 'Simpan Perubahan Rekod?' : 'Save Reading Changes?')
          : (isMalay ? 'Pengesahan Rekod Vitals' : 'Confirm Vitals Submission'),
      content: isMalay
          ? 'Bacaan ini akan direkodkan dan dinilai mengikut garis panduan CPG KKM Malaysia.'
          : 'These parameters will be evaluated according to Malaysian MOH CPG guidelines.',
    );
    if (confirm != true) return;

    setState(() => _isSaving = true);

    try {
      if (_isEditing) {
        final updatedRecord = await _healthDataService.updateHealthRecord(
          widget.existingRecord!,
          systolic: systolic,
          diastolic: diastolic,
          pulse: widget.existingRecord?.pulse,
          glucoseValue: glucose,
          glucoseType: glucose != null ? _selectedGlucoseType : null,
          period: _selectedPeriod,
          evaluateBp: showBp,
          evaluateGlucose: showGlucose,
        );

        final editedAssessment = ClinicalRiskEngine.evaluate(
          systolic: systolic,
          diastolic: diastolic,
          glucose: glucose,
          glucoseType: _selectedGlucoseType,
          evaluateBp: showBp,
          evaluateGlucose: showGlucose,
        );

        if (!mounted) return;

        if (editedAssessment.combinedRisk == RiskLevel.high) {
          final String issueDesc = (editedAssessment.bpRisk == RiskLevel.high &&
                  editedAssessment.glucoseRisk == RiskLevel.high)
              ? (isMalay
                  ? 'Tekanan Darah & Glukosa Darah'
                  : 'Blood Pressure & Blood Glucose')
              : (editedAssessment.bpRisk == RiskLevel.high
                  ? (isMalay ? 'Tekanan Darah' : 'Blood Pressure')
                  : (isMalay ? 'Glukosa Darah' : 'Blood Glucose'));

          await _notificationService.sendAbnormalReadingAlert(
            recordId: updatedRecord.id ?? widget.existingRecord!.id ?? 'edited_entry',
            issueDescription: issueDesc,
          );

          if (!mounted) return;

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => HealthAlertScreen(
                assessment: editedAssessment,
                systolic: systolic,
                diastolic: diastolic,
                glucose: glucose,
                glucoseType: glucose != null ? _selectedGlucoseType : null,
                recordId: updatedRecord.id ?? widget.existingRecord!.id,
              ),
            ),
          );
          return;
        }

        UIHelpers.showSuccess(
          context,
          isMalay
              ? 'Bacaan berjaya dikemas kini.'
              : 'Reading updated successfully.',
        );
        Navigator.pop(context, true);
        return;
      }

      final savedRecord = await _healthDataService.saveHealthRecord(
        systolic: systolic,
        diastolic: diastolic,
        glucoseValue: glucose,
        glucoseType: glucose != null ? _selectedGlucoseType : null,
        period: _selectedPeriod,
        evaluateBp: showBp,
        evaluateGlucose: showGlucose,
      );

      await _notificationService.postponeDailyReminderToTomorrow(
        isHypertensionActive: showBp,
        isDiabetesActive: showGlucose,
      );

      final assessment = ClinicalRiskEngine.evaluate(
        systolic: systolic,
        diastolic: diastolic,
        glucose: glucose,
        glucoseType: _selectedGlucoseType,
        evaluateBp: showBp,
        evaluateGlucose: showGlucose,
      );

      if (!mounted) return;

      if (assessment.combinedRisk == RiskLevel.high) {
        String issueDesc;
        if (assessment.bpRisk == RiskLevel.high &&
            assessment.glucoseRisk == RiskLevel.high) {
          issueDesc = isMalay
              ? 'Tekanan Darah & Glukosa Darah'
              : 'Blood Pressure & Blood Glucose';
        } else if (assessment.bpRisk == RiskLevel.high) {
          issueDesc = isMalay ? 'Tekanan Darah' : 'Blood Pressure';
        } else {
          issueDesc = isMalay ? 'Glukosa Darah' : 'Blood Glucose';
        }

        await _notificationService.sendAbnormalReadingAlert(
          recordId: savedRecord.id ?? 'new_entry',
          issueDescription: issueDesc,
        );

        if (!mounted) return;

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => HealthAlertScreen(
              assessment: assessment,
              systolic: systolic,
              diastolic: diastolic,
              glucose: glucose,
              glucoseType: glucose != null ? _selectedGlucoseType : null,
              recordId: savedRecord.id,
            ),
          ),
        );
      } else {
        UIHelpers.showSuccess(
          context,
          isMalay
              ? 'Bacaan berjaya direkodkan.'
              : 'Vitals successfully logged to clinical chart.',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Failed to save record: $e');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _clinicalInputDecoration(
      BuildContext context, {
        required String label,
        required String unit,
        bool compact = false,
      }) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        fontSize: compact ? 11.5 : 12,
        fontWeight: FontWeight.w600,
        color: UIHelpers.textMuted(context),
      ),
      suffixText: unit,
      suffixStyle: TextStyle(
        fontSize: compact ? 10.5 : 12,
        fontWeight: FontWeight.w700,
        color: UIHelpers.textMuted(context),
      ),
      filled: true,
      fillColor: UIHelpers.inputBg(context),
      contentPadding: EdgeInsets.symmetric(
        vertical: 14,
        horizontal: compact ? 12 : 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(6)),
        borderSide: BorderSide(color: UIHelpers.clinicalSky, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final bool showBp = userProv.isHypertensionActive;
    final bool showGlucose = userProv.isDiabetesActive;

    final displayTime = _isEditing
        ? DateFormat('dd MMM, h:mm a')
        .format(widget.existingRecord!.recordTime)
        : TimeOfDay.now().format(context);

    return AnnotatedRegion(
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
                right: 16.0,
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
                                _isEditing
                                    ? (isMalay
                                    ? 'SUNTING BACAAN'
                                    : 'EDIT READING')
                                    : (isMalay
                                    ? 'REKOD VITALS'
                                    : 'LOG READING'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: UIHelpers.headerFg(context),
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            UIHelpers.buildClinicalBadge(
                              text: userProv.isBothActive
                                  ? 'COMORBID'
                                  : userProv.isHypertensionActive
                                  ? 'HYPERTENSION'
                                  : 'DIABETES',
                              color: dark
                                  ? const Color(0xFFF46AA3)
                                  : UIHelpers.deepNavy,
                              fontSize: 8.5,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isMalay
                              ? 'Protokol Penilaian Garis Panduan KKM Malaysia'
                              : 'MOH Malaysia CPG Clinical Decision Staging',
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
            // 2. CLINICAL INTAKE FORM
            // =================================================================
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isMalay ? 'WAKTU RAKAMAN' : 'INTAKE TIME',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: UIHelpers.textMuted(context),
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(Icons.schedule_rounded,
                                        size: 15,
                                        color: UIHelpers.textMuted(context)),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        displayTime,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: UIHelpers.clinicalMonoStyle(
                                          fontSize: 12.5,
                                          color: UIHelpers.textMain(context),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 32,
                            color: UIHelpers.inputBorderColor(context),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isMalay ? 'TEMPOH HARIAN' : 'PERIOD OF DAY',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: UIHelpers.textMuted(context),
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                DropdownButtonFormField<String>(
                                  value: _selectedPeriod,
                                  isExpanded: true,
                                  dropdownColor: UIHelpers.cardBg(context),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    contentPadding:
                                    EdgeInsets.symmetric(vertical: 4),
                                    border: InputBorder.none,
                                  ),
                                  icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 18),
                                  items: _periods
                                      .map((p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(
                                      _periodLabel(p, isMalay),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color:
                                        UIHelpers.textMain(context),
                                      ),
                                    ),
                                  ))
                                      .toList(),
                                  onChanged: (val) =>
                                      setState(() => _selectedPeriod = val!),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 1. BLOOD PRESSURE INTAKE PANEL (Systolic & Diastolic ONLY - Pulse removed)
                    if (showBp) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: UIHelpers.clinicalCardDecoration(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 4,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: UIHelpers.vitalBpRose,
                                          borderRadius:
                                          BorderRadius.circular(2),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          isMalay
                                              ? 'TEKANAN DARAH'
                                              : 'BLOOD PRESSURE',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            color: UIHelpers.vitalBpRose,
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Target: <140/90',
                                  style: UIHelpers.clinicalMonoStyle(
                                    fontSize: 10,
                                    color: UIHelpers.textMuted(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _systolicController,
                                    keyboardType: TextInputType.number,
                                    style: UIHelpers.clinicalMonoStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      color: UIHelpers.textMain(context),
                                    ),
                                    decoration: _clinicalInputDecoration(
                                      context,
                                      label: isMalay ? 'Sistolik' : 'Systolic',
                                      unit: 'mmHg',
                                      compact: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _diastolicController,
                                    keyboardType: TextInputType.number,
                                    style: UIHelpers.clinicalMonoStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      color: UIHelpers.textMain(context),
                                    ),
                                    decoration: _clinicalInputDecoration(
                                      context,
                                      label:
                                      isMalay ? 'Diastolik' : 'Diastolic',
                                      unit: 'mmHg',
                                      compact: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isMalay
                                  ? 'Julat sah: Sistolik 60–250, Diastolik 40–150 mmHg. Rehat 5 minit sebelum rekod.'
                                  : 'Valid range: Systolic 60–250, Diastolic 40–150 mmHg. Rest 5 min before test.',
                              style: TextStyle(
                                fontSize: 10,
                                color: UIHelpers.textMuted(context),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 2. BLOOD GLUCOSE INTAKE PANEL (ONLY Before meal & Post-meal (2h))
                    if (showGlucose) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: UIHelpers.clinicalCardDecoration(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 4,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: UIHelpers.primaryAdaptive(context),
                                          borderRadius:
                                          BorderRadius.circular(2),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          isMalay
                                              ? 'GLUKOSA DARAH'
                                              : 'BLOOD GLUCOSE',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            color: UIHelpers.primaryAdaptive(context),
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _selectedGlucoseType == 'Before meal'
                                      ? 'Before-meal Ref: 4.4–7.0'
                                      : 'Post-meal Ref: <8.5',
                                  style: UIHelpers.clinicalMonoStyle(
                                    fontSize: 10,
                                    color: UIHelpers.textMuted(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _glucoseController,
                              keyboardType:
                              const TextInputType.numberWithOptions(
                                  decimal: true),
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: _clinicalInputDecoration(
                                context,
                                label: isMalay
                                    ? 'Paras Glukosa (mmol/L)'
                                    : 'Glucose Level (mmol/L)',
                                unit: 'mmol/L',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              isMalay ? 'KEADAAN UJIAN' : 'TEST STATE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: UIHelpers.textMuted(context),
                                letterSpacing: 0.3,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              decoration: BoxDecoration(
                                color: dark
                                    ? const Color(0xFF1B164A)
                                    : UIHelpers.lightBlueCanvas,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: UIHelpers.inputBorderColor(context)),
                              ),
                              child: Row(
                                children: _glucoseTypes.map((type) {
                                  final isSelected =
                                      _selectedGlucoseType == type;
                                  return Expanded(
                                    child: InkWell(
                                      onTap: () => setState(
                                              () => _selectedGlucoseType = type),
                                      borderRadius: BorderRadius.circular(5),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 10),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? (dark
                                                  ? UIHelpers.rosePink
                                                  : UIHelpers.deepNavy)
                                              : Colors.transparent,
                                          borderRadius:
                                          BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          _glucoseTypeLabel(type, lang),
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? Colors.white
                                                : UIHelpers.textMuted(context),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isMalay
                                  ? 'Julat sah: 2.0–30.0 mmol/L. Nilai < 3.9 mmol/L mencetuskan amaran hipoglisemia.'
                                  : 'Valid range: 2.0–30.0 mmol/L. Values < 3.9 mmol/L trigger hypoglycemia alerts.',
                              style: TextStyle(
                                fontSize: 10,
                                color: UIHelpers.textMuted(context),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    ElevatedButton(
                      onPressed: _isSaving
                          ? null
                          : () => _submitData(
                        lang,
                        showBp: showBp,
                        showGlucose: showGlucose,
                      ),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: UIHelpers.clinicalNavy,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                          : Text(
                        _isEditing
                            ? (isMalay
                            ? 'SIMPAN PERUBAHAN'
                            : 'SAVE CHANGES')
                            : (isMalay
                            ? 'SIMPAN BACAAN'
                            : 'SAVE READING'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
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
}