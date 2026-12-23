import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/health_record_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/clinical_risk_engine.dart';
import '../services/groq_service.dart';
import '../services/health_data_service.dart';
import '../utils/ui_helpers.dart';

class RiskAnalysisScreen extends StatefulWidget {
  final HealthRecordModel? record;

  const RiskAnalysisScreen({super.key, this.record});

  @override
  State<RiskAnalysisScreen> createState() => _RiskAnalysisScreenState();
}

class _RiskAnalysisScreenState extends State<RiskAnalysisScreen> {
  final GroqService _groqService = GroqService();
  bool _isLoadingAi = true;
  String _aiInsight = "";
  String _trendSummary = "";
  ClinicalAssessment? _assessment;
  HealthRecordModel? _latestRecord;

  @override
  void initState() {
    super.initState();
    _loadDataAndAnalyze();
  }

  String _buildPatientContext(UserProvider userProv, bool isMalay) {
    final u = userProv.user;
    if (u == null) return isMalay ? 'Pesakit Dewasa' : 'Adult Patient';

    final List<String> parts = [];
    final age = u.calculatedAge;
    final bmi = u.calculatedBmi;
    if (age != null) {
      parts.add(isMalay ? 'Umur $age tahun' : 'Age $age');
    }
    if (bmi != null) {
      parts.add('BMI ${bmi.toStringAsFixed(1)}');
    }
    if (u.isHypertensionActive) {
      parts.add(u.hypertensionStage != null
          ? 'Hypertension (${u.hypertensionStage})'
          : 'Hypertension');
    }
    if (u.isDiabetesActive) {
      parts.add(u.diabetesType != null
          ? 'Diabetes (${u.diabetesType})'
          : 'Diabetes');
    }
    return parts.isEmpty
        ? (isMalay ? 'Pesakit Dewasa' : 'Adult Patient')
        : parts.join(', ');
  }

  String? _computeDeltaSummary(
      HealthRecordModel target,
      List<HealthRecordModel> historyNewestFirst, {
        required bool showBp,
        required bool showGlucose,
        required bool isMalay,
      }) {
    final List<String> deltas = [];

    if (showBp && target.systolic != null && target.diastolic != null) {
      HealthRecordModel? prevBp;
      for (final r in historyNewestFirst) {
        if (r.id != target.id &&
            r.recordTime.isBefore(target.recordTime) &&
            r.systolic != null &&
            r.diastolic != null) {
          prevBp = r;
          break;
        }
      }
      if (prevBp != null) {
        final dSys = target.systolic! - prevBp.systolic!;
        final dDia = target.diastolic! - prevBp.diastolic!;
        final sysSign = dSys > 0 ? '+$dSys' : '$dSys';
        final diaSign = dDia > 0 ? '+$dDia' : '$dDia';
        if (dSys == 0 && dDia == 0) {
          deltas.add(isMalay
              ? 'TD sama seperti bacaan terdahulu (${prevBp.systolic}/${prevBp.diastolic})'
              : 'BP unchanged from previous (${prevBp.systolic}/${prevBp.diastolic} mmHg)');
        } else {
          deltas.add(isMalay
              ? 'TD berubah $sysSign/$diaSign mmHg berbanding bacaan sebelum ini (${prevBp.systolic}/${prevBp.diastolic})'
              : 'BP changed by $sysSign/$diaSign mmHg vs previous (${prevBp.systolic}/${prevBp.diastolic} mmHg)');
        }
      }
    }

    if (showGlucose && target.glucoseValue != null) {
      HealthRecordModel? prevGlu;
      for (final r in historyNewestFirst) {
        if (r.id != target.id &&
            r.recordTime.isBefore(target.recordTime) &&
            r.glucoseValue != null) {
          prevGlu = r;
          break;
        }
      }
      if (prevGlu != null) {
        final diff = target.glucoseValue! - prevGlu.glucoseValue!;
        final diffStr = diff > 0
            ? '+${diff.toStringAsFixed(1)}'
            : diff.toStringAsFixed(1);
        if (diff.abs() < 0.05) {
          deltas.add(isMalay
              ? 'Glukosa kekal sama (${prevGlu.glucoseValue!.toStringAsFixed(1)} mmol/L)'
              : 'Glucose unchanged vs previous (${prevGlu.glucoseValue!.toStringAsFixed(1)} mmol/L)');
        } else {
          deltas.add(isMalay
              ? 'Glukosa berubah $diffStr mmol/L berbanding bacaan sebelum ini (${prevGlu.glucoseValue!.toStringAsFixed(1)})'
              : 'Glucose changed by $diffStr mmol/L vs previous (${prevGlu.glucoseValue!.toStringAsFixed(1)} mmol/L)');
        }
      }
    }

    return deltas.isEmpty ? null : deltas.join('; ');
  }

  Future<void> _loadDataAndAnalyze() async {
    setState(() => _isLoadingAi = true);

    final langProvider = context.read<LanguageProvider>();
    final userProv = context.read<UserProvider>();
    final langCode = langProvider.languageCode;
    final isMalay = langProvider.isMalay;
    final bool showBp = userProv.isHypertensionActive;
    final bool showGlucose = userProv.isDiabetesActive;

    final user = FirebaseAuth.instance.currentUser;
    HealthRecordModel? targetRecord = widget.record;

    if (targetRecord != null) {
      final validList = HealthDataService.filterByActiveConditions(
        [targetRecord],
        isHypertensionActive: showBp,
        isDiabetesActive: showGlucose,
      );
      if (validList.isEmpty) {
        targetRecord = null;
      }
    }

    String computedTrend = isMalay
        ? "Belum cukup bacaan terdahulu."
        : "Not enough past readings yet.";
    List<HealthRecordModel> recentRecords = [];

    if (user != null) {
      try {
        final sevenDaysAgo = DateTime.now()
            .subtract(const Duration(days: 7))
            .toIso8601String();
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('health_records')
            .where('recordTime', isGreaterThanOrEqualTo: sevenDaysAgo)
            .orderBy('recordTime', descending: true)
            .get();

        final rawRecent = snapshot.docs
            .map((doc) => HealthRecordModel.fromMap(doc.data(), docId: doc.id))
            .toList();

        recentRecords = HealthDataService.filterByActiveConditions(
          rawRecent,
          isHypertensionActive: showBp,
          isDiabetesActive: showGlucose,
        );

        if (targetRecord == null && recentRecords.isNotEmpty) {
          targetRecord = recentRecords.first;
        }

        if (recentRecords.isNotEmpty) {
          final List<String> parts = [];

          if (showBp) {
            final bpList = recentRecords
                .where((r) => r.systolic != null && r.diastolic != null)
                .toList();
            if (bpList.isNotEmpty) {
              final avgSys = (bpList
                  .map((r) => r.systolic!)
                  .reduce((a, b) => a + b) /
                  bpList.length)
                  .round();
              final avgDia = (bpList
                  .map((r) => r.diastolic!)
                  .reduce((a, b) => a + b) /
                  bpList.length)
                  .round();
              parts.add(isMalay
                  ? "Tekanan Darah $avgSys/$avgDia mmHg"
                  : "Blood Pressure $avgSys/$avgDia mmHg");
            } else {
              parts.add(isMalay ? "Tiada rekod TD" : "No BP readings");
            }
          }

          if (showGlucose) {
            final gluList =
            recentRecords.where((r) => r.glucoseValue != null).toList();
            if (gluList.isNotEmpty) {
              final avgGlu = gluList
                  .map((r) => r.glucoseValue!)
                  .reduce((a, b) => a + b) /
                  gluList.length;
              parts.add(isMalay
                  ? "Gula Darah ${avgGlu.toStringAsFixed(1)} mmol/L"
                  : "Blood Sugar ${avgGlu.toStringAsFixed(1)} mmol/L");
            } else {
              parts.add(
                  isMalay ? "Tiada rekod gula" : "No blood sugar readings");
            }
          }

          final joined = parts.join(' • ');
          computedTrend = isMalay
              ? "Purata 7 Hari (${recentRecords.length} rekod): $joined"
              : "7-Day Average (${recentRecords.length} readings): $joined";
        }
      } catch (e) {
        debugPrint("Error fetching 7-day trend: $e");
      }
    }

    if (targetRecord == null && user != null) {
      try {
        final latestSnap = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('health_records')
            .orderBy('recordTime', descending: true)
            .limit(20)
            .get();

        final candidates = latestSnap.docs
            .map((d) => HealthRecordModel.fromMap(d.data(), docId: d.id))
            .toList();
        final filtered = HealthDataService.filterByActiveConditions(
          candidates,
          isHypertensionActive: showBp,
          isDiabetesActive: showGlucose,
        );
        if (filtered.isNotEmpty) {
          targetRecord = filtered.first;
          if (recentRecords.isEmpty) {
            recentRecords = filtered;
          }
        }
      } catch (_) {}
    }

    if (targetRecord == null) {
      if (mounted) {
        setState(() {
          _latestRecord = null;
          _assessment = null;
          _isLoadingAi = false;
        });
      }
      return;
    }

    final assessment = ClinicalRiskEngine.evaluate(
      systolic: showBp ? targetRecord.systolic : null,
      diastolic: showBp ? targetRecord.diastolic : null,
      glucose: showGlucose ? targetRecord.glucoseValue : null,
      glucoseType: showGlucose ? targetRecord.glucoseType : null,
      evaluateBp: showBp,
      evaluateGlucose: showGlucose,
    );

    final patientContext = _buildPatientContext(userProv, isMalay);
    final deltaSummary = _computeDeltaSummary(
      targetRecord,
      recentRecords,
      showBp: showBp,
      showGlucose: showGlucose,
      isMalay: isMalay,
    );

    if (mounted) {
      setState(() {
        _latestRecord = targetRecord;
        _assessment = assessment;
        _trendSummary = computedTrend;
      });
    }

    try {
      final insight = await _groqService.generateHealthInsight(
        assessment: assessment,
        systolic: showBp ? targetRecord.systolic : null,
        diastolic: showBp ? targetRecord.diastolic : null,
        pulse: showBp ? targetRecord.pulse : null,
        glucose: showGlucose ? targetRecord.glucoseValue : null,
        glucoseType: showGlucose ? targetRecord.glucoseType : null,
        period: targetRecord.period,
        trendSummary: computedTrend,
        deltaSummary: deltaSummary,
        patientContext: patientContext,
        languageCode: langCode,
      );

      if (mounted) {
        setState(() {
          _aiInsight = insight;
          _isLoadingAi = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingAi = false);
    }
  }

  Color _getRiskColor(RiskLevel level) {
    switch (level) {
      case RiskLevel.low:
        return UIHelpers.successGreen;
      case RiskLevel.moderate:
        return UIHelpers.warningOrange;
      case RiskLevel.high:
        return UIHelpers.dangerRed;
      case RiskLevel.unknown:
        return UIHelpers.textLight;
    }
  }

  String _getRiskLabel(RiskLevel level, bool isMalay) {
    switch (level) {
      case RiskLevel.low:
        return isMalay ? 'TERKAWAL / SELAMAT' : 'SAFE / UNDER CONTROL';
      case RiskLevel.moderate:
        return isMalay ? 'RISIKO SEDERHANA' : 'MODERATE RISK';
      case RiskLevel.high:
        return isMalay ? 'RISIKO TINGGI' : 'HIGH RISK';
      case RiskLevel.unknown:
        return isMalay ? 'TIADA REKOD' : 'NO RECORD';
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final bool showBp = userProv.isHypertensionActive;
    final bool showGlucose = userProv.isDiabetesActive;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // 1. HEADER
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
                          isMalay
                              ? 'ANALISIS KESIHATAN & AI'
                              : 'HEALTH RISK & AI INSIGHT',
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
                          isMalay
                              ? 'Penilaian Garis Panduan KKM & Penjelasan Mudah AI'
                              : 'MOH Guideline Risk Check & Risk-Tailored AI Guide',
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
                  if (_latestRecord != null)
                    IconButton(
                      icon: Icon(Icons.refresh_rounded,
                          color: UIHelpers.headerFg(context), size: 20),
                      tooltip: isMalay ? 'Semak Semula' : 'Refresh insight',
                      onPressed: _isLoadingAi ? null : _loadDataAndAnalyze,
                    ),
                ],
              ),
            ),

            // 2. DECISION SUPPORT WORKSPACE
            Expanded(
              child: (_latestRecord == null || _assessment == null)
                  ? _buildEmptyState(lang)
                  : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // SECTION 1: MOH CPG RISK EVALUATION CARD
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                        borderColor:
                        _assessment!.combinedRisk == RiskLevel.high
                            ? UIHelpers.dangerRed.withValues(alpha: 0.45)
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: dark
                                            ? const Color(0xFF1B164A)
                                            : UIHelpers.lightBlueCanvas,
                                        borderRadius:
                                        BorderRadius.circular(12),
                                        border: Border.all(
                                            color:
                                            UIHelpers.inputBorderColor(
                                                context)),
                                      ),
                                      child: Row(
                                        children: [
                                          _buildLedLight(
                                              UIHelpers.successGreen,
                                              _assessment!.combinedRisk ==
                                                  RiskLevel.low),
                                          const SizedBox(width: 4),
                                          _buildLedLight(
                                              UIHelpers.warningOrange,
                                              _assessment!.combinedRisk ==
                                                  RiskLevel.moderate),
                                          const SizedBox(width: 4),
                                          _buildLedLight(
                                              UIHelpers.dangerRed,
                                              _assessment!.combinedRisk ==
                                                  RiskLevel.high),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        _getRiskLabel(
                                            _assessment!.combinedRisk,
                                            isMalay),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: _getRiskColor(
                                              _assessment!.combinedRisk),
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                DateFormat('dd MMM, h:mm a')
                                    .format(_latestRecord!.recordTime),
                                style: UIHelpers.clinicalMonoStyle(
                                  fontSize: 10.5,
                                  color: UIHelpers.textMuted(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _assessment!.clinicalSummary,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: UIHelpers.textMain(context),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: dark
                                  ? const Color(0xFF1B164A)
                                  : UIHelpers.lightBlueCanvas,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: UIHelpers.inputBorderColor(
                                      context)),
                            ),
                            child: Text(
                              isMalay
                                  ? 'Rujukan: CPG Pengurusan Hipertensi KKM (Ed. Ke-5 2018) & T2DM (Ed. Ke-6 2020).'
                                  : 'Guideline: Malaysian MOH CPG Hypertension (5th Ed. 2018) & T2DM (6th Ed. 2020).',
                              style: TextStyle(
                                fontSize: 10,
                                color: UIHelpers.textMuted(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SECTION 2: OBJECTIVE VITALS BREAKDOWN
                    if (showBp && showGlucose)
                      Row(
                        children: [
                          Expanded(
                            child: _buildVitalsBreakdownCard(
                              context,
                              title: isMalay
                                  ? 'TEKANAN DARAH'
                                  : 'BLOOD PRESSURE',
                              value:
                              '${_latestRecord!.systolic ?? '--'}/${_latestRecord!.diastolic ?? '--'} mmHg',
                              diagnosis: _assessment!.bpDiagnosis,
                              riskLevel: _assessment!.bpRisk,
                              tagColor: UIHelpers.vitalBpRose,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildVitalsBreakdownCard(
                              context,
                              title: isMalay
                                  ? 'GULA DARAH'
                                  : 'BLOOD SUGAR',
                              value:
                              '${_latestRecord!.glucoseValue ?? '--'} mmol/L',
                              diagnosis: _assessment!.glucoseDiagnosis,
                              riskLevel: _assessment!.glucoseRisk,
                              tagColor: UIHelpers.primaryAdaptive(context),
                            ),
                          ),
                        ],
                      )
                    else if (showBp)
                      _buildVitalsBreakdownCard(
                        context,
                        title: isMalay
                            ? 'TEKANAN DARAH'
                            : 'BLOOD PRESSURE',
                        value:
                        '${_latestRecord!.systolic ?? '--'}/${_latestRecord!.diastolic ?? '--'} mmHg',
                        diagnosis: _assessment!.bpDiagnosis,
                        riskLevel: _assessment!.bpRisk,
                        tagColor: UIHelpers.vitalBpRose,
                      )
                    else if (showGlucose)
                        _buildVitalsBreakdownCard(
                          context,
                          title: isMalay ? 'GULA DARAH' : 'BLOOD SUGAR',
                          value:
                          '${_latestRecord!.glucoseValue ?? '--'} mmol/L',
                          diagnosis: _assessment!.glucoseDiagnosis,
                          riskLevel: _assessment!.glucoseRisk,
                          tagColor: UIHelpers.primaryAdaptive(context),
                        ),
                    const SizedBox(height: 12),

                    // SECTION 3: 7-DAY AVERAGE CONTEXT STRIP
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 16,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.show_chart_rounded,
                              color: UIHelpers.primaryAdaptive(context),
                              size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _trendSummary,
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: UIHelpers.textMain(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SECTION 4: RISK-TAILORED AI HEALTH GUIDE
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: UIHelpers.accentPurpleAdaptive(context)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.auto_awesome_rounded,
                                  color:
                                      UIHelpers.accentPurpleAdaptive(context),
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  isMalay
                                      ? 'PANDUAN KESIHATAN TERPERINCI (AI)'
                                      : 'PERSONALISED HEALTH GUIDE (AI)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: UIHelpers.primaryAdaptive(context),
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _isLoadingAi
                              ? Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.start,
                            children: [
                              UIHelpers.buildSkeleton(
                                  width: double.infinity,
                                  height: 14),
                              const SizedBox(height: 8),
                              UIHelpers.buildSkeleton(
                                  width: double.infinity,
                                  height: 14),
                              const SizedBox(height: 8),
                              UIHelpers.buildSkeleton(
                                  width: double.infinity,
                                  height: 14),
                              const SizedBox(height: 8),
                              UIHelpers.buildSkeleton(
                                  width: MediaQuery.of(context)
                                      .size
                                      .width *
                                      0.65,
                                  height: 14),
                            ],
                          )
                              : Text(
                            _aiInsight,
                            style: TextStyle(
                              fontSize: 12.8,
                              height: 1.58,
                              color: UIHelpers.textMain(context),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Divider(
                              color: UIHelpers.inputBorderColor(context),
                              height: 1),
                          const SizedBox(height: 10),
                          Text(
                            isMalay
                                ? 'Nota: Tahap risiko ditentukan secara automatik mengikut panduan KKM. Penjelasan AI ialah maklumat umum dan bukan diagnosis perubatan.'
                                : 'Note: Risk levels are calculated by MOH guideline rules. AI explanations are general health information, not a medical diagnosis.',
                            style: TextStyle(
                              fontSize: 10,
                              color: UIHelpers.textMuted(context),
                              fontStyle: FontStyle.italic,
                              height: 1.35,
                            ),
                          ),
                        ],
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

  Widget _buildLedLight(Color color, bool isActive) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        color: isActive ? color : color.withValues(alpha: 0.25),
        shape: BoxShape.circle,
        boxShadow: isActive
            ? [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 4)]
            : null,
      ),
    );
  }

  Widget _buildVitalsBreakdownCard(
      BuildContext context, {
        required String title,
        required String value,
        required String diagnosis,
        required RiskLevel riskLevel,
        required Color tagColor,
      }) {
    final statusColor = _getRiskColor(riskLevel);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: UIHelpers.clinicalCardDecoration(
        context,
        borderRadius: 16,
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
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: UIHelpers.clinicalMonoStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                color: UIHelpers.textMain(context),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            diagnosis,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: statusColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(LanguageProvider lang) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.analytics_outlined,
                size: 48, color: UIHelpers.textMuted(context)),
            const SizedBox(height: 12),
            Text(
              lang.isMalay ? 'Tiada Rekod Dijumpai' : 'No Readings Found',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: UIHelpers.textMain(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              lang.isMalay
                  ? 'Sila rekod bacaan tekanan darah atau gula untuk melihat analisis risiko.'
                  : 'Log your blood pressure or blood sugar to view your risk analysis.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: UIHelpers.textMuted(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}