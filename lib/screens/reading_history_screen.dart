import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/health_record_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/clinical_risk_engine.dart';
import '../services/health_data_service.dart';
import '../services/pdf_report_service.dart';
import '../utils/ui_helpers.dart';
import 'log_health_data_screen.dart';
import 'risk_analysis_screen.dart';

class ReadingHistoryScreen extends StatefulWidget {
  const ReadingHistoryScreen({super.key});

  @override
  State<ReadingHistoryScreen> createState() => _ReadingHistoryScreenState();
}

class _ReadingHistoryScreenState extends State<ReadingHistoryScreen> {
  final HealthDataService _healthDataService = HealthDataService();
  final PdfReportService _pdfReportService = PdfReportService();

  String _dateRangeFilter = 'All'; // '7d', '30d', 'All'
  String _riskFilter = 'All'; // 'All', 'LOW', 'MODERATE', 'HIGH'
  String _typeFilter = 'All'; // 'All', 'BP', 'Glucose'
  bool _sortOldestFirst = false;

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

  String _glucoseTypeLabel(String? type, LanguageProvider lang) {
    switch (type) {
      case 'Fasting':
        return lang.tr('fasting');
      case 'Before meal':
        return lang.tr('before_meal');
      case 'After meal':
      case 'Post-meal 2h':
      case 'Post-meal (2h)':
        return lang.tr('post_meal');
      case 'Random':
        return lang.tr('random');
      default:
        return type ?? '';
    }
  }

  String _riskBadgeLabel(RiskLevel level, LanguageProvider lang) {
    final isMalay = lang.isMalay;
    switch (level) {
      case RiskLevel.low:
        return isMalay ? 'RENDAH' : 'LOW';
      case RiskLevel.moderate:
        return isMalay ? 'SEDERHANA' : 'MODERATE';
      case RiskLevel.high:
        return isMalay ? 'TINGGI' : 'HIGH';
      case RiskLevel.unknown:
        return '--';
    }
  }

  Color _riskColor(RiskLevel level) {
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

  String _formatDateHeader(DateTime dt, bool isMalay) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final target = DateTime(dt.year, dt.month, dt.day);
    final dateStr = DateFormat('dd MMM yyyy').format(dt).toUpperCase();

    if (target == today) {
      return isMalay ? 'HARI INI • $dateStr' : 'TODAY • $dateStr';
    } else if (target == yesterday) {
      return isMalay ? 'SEMALAM • $dateStr' : 'YESTERDAY • $dateStr';
    }
    return DateFormat('EEE, dd MMM yyyy').format(dt).toUpperCase();
  }

  Future<void> _editRecord(HealthRecordModel rec) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LogHealthDataScreen(existingRecord: rec),
      ),
    );
  }

  Future<void> _deleteRecord(
      HealthRecordModel rec, LanguageProvider lang) async {
    if (rec.id == null || rec.id!.isEmpty) return;
    final isMalay = lang.isMalay;

    final confirm = await UIHelpers.showConfirmationDialog(
      context,
      title: isMalay ? 'Padam Bacaan?' : 'Delete Reading?',
      content: isMalay
          ? 'Adakah anda pasti mahu memadam rekod bacaan pada ${DateFormat('dd MMM yyyy, h:mm a').format(rec.recordTime)}? Tindakan ini tidak boleh dibuat asal.'
          : 'Are you sure you want to delete the reading recorded on ${DateFormat('dd MMM yyyy, h:mm a').format(rec.recordTime)}? This action cannot be undone.',
    );
    if (confirm != true) return;

    try {
      await _healthDataService.deleteHealthRecord(rec.id!);
      if (mounted) {
        UIHelpers.showSuccess(
          context,
          isMalay ? 'Bacaan telah dipadam.' : 'Reading deleted successfully.',
        );
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Failed to delete reading: $e');
      }
    }
  }

  List<_EnrichedRecord> _applyFiltersAndSort(
      List<HealthRecordModel> rawRecords, {
        required bool showBp,
        required bool showGlucose,
      }) {
    final conditionFiltered = HealthDataService.filterByActiveConditions(
      rawRecords,
      isHypertensionActive: showBp,
      isDiabetesActive: showGlucose,
    );

    final now = DateTime.now();
    DateTime? cutoff;
    if (_dateRangeFilter == '7d') {
      cutoff = now.subtract(const Duration(days: 7));
    } else if (_dateRangeFilter == '30d') {
      cutoff = now.subtract(const Duration(days: 30));
    }

    final effectiveTypeFilter = (showBp && showGlucose) ? _typeFilter : 'All';

    final List<_EnrichedRecord> results = [];
    for (final rec in conditionFiltered) {
      if (cutoff != null && rec.recordTime.isBefore(cutoff)) continue;

      if (effectiveTypeFilter == 'BP' &&
          (rec.systolic == null || rec.diastolic == null)) {
        continue;
      }
      if (effectiveTypeFilter == 'Glucose' && rec.glucoseValue == null) {
        continue;
      }

      final assessment = HealthDataService.assessForActiveConditions(
        rec,
        isHypertensionActive: showBp,
        isDiabetesActive: showGlucose,
      );

      final riskStr = assessment.combinedRisk.name.toUpperCase();
      if (_riskFilter != 'All' && riskStr != _riskFilter) {
        continue;
      }

      results.add(_EnrichedRecord(record: rec, assessment: assessment));
    }

    results.sort((a, b) => _sortOldestFirst
        ? a.record.recordTime.compareTo(b.record.recordTime)
        : b.record.recordTime.compareTo(a.record.recordTime));

    return results;
  }

  void _showExportPdfSheet(LanguageProvider lang, UserProvider userProv) {
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    String selectedPreset = 'all';
    DateTimeRange? customRange;
    bool isExporting = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: UIHelpers.cardBg(context),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Future<void> runExport({required bool shareMode}) async {
              if (selectedPreset == 'custom' && customRange == null) {
                UIHelpers.showError(
                  context,
                  isMalay
                      ? 'Sila pilih julat tarikh tersuai.'
                      : 'Please choose a custom date range.',
                );
                return;
              }

              setSheetState(() => isExporting = true);

              DateTime? startDate;
              DateTime? endDate;
              final now = DateTime.now();

              if (selectedPreset == '7d') {
                startDate = now.subtract(const Duration(days: 7));
                endDate = now;
              } else if (selectedPreset == '30d') {
                startDate = now.subtract(const Duration(days: 30));
                endDate = now;
              } else if (selectedPreset == 'custom' && customRange != null) {
                startDate = customRange!.start;
                endDate = customRange!.end;
              }

              try {
                final userModel =
                    userProv.user ?? PdfReportService.fallbackUserFromAuth();
                final bytes = await _pdfReportService.generatePatientReport(
                  user: userModel,
                  startDate: startDate,
                  endDate: endDate,
                  languageCode: lang.languageCode,
                );
                final filename =
                    'SugarBeat_Report_${DateFormat('yyyyMMdd').format(now)}.pdf';

                if (sheetCtx.mounted) Navigator.pop(sheetCtx);

                if (shareMode) {
                  await _pdfReportService.sharePdf(bytes, filename);
                } else {
                  await _pdfReportService.previewOrSavePdf(bytes, filename);
                }
              } catch (e) {
                if (mounted) {
                  UIHelpers.showError(context, 'PDF export failed: $e');
                }
              } finally {
                if (ctx.mounted) {
                  setSheetState(() => isExporting = false);
                }
              }
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: dark ? Colors.white24 : Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(Icons.picture_as_pdf_outlined,
                          color: UIHelpers.primaryAdaptive(context), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isMalay
                              ? 'JANA LAPORAN KESIHATAN PDF'
                              : 'EXPORT HEALTH REPORT (PDF)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: UIHelpers.textMain(context),
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isMalay
                        ? 'Laporan mengikut penyakit aktif anda (${userProv.activeConditionLabel}).'
                        : 'Report follows your active condition (${userProv.activeConditionLabel}).',
                    style: TextStyle(
                      fontSize: 11,
                      color: UIHelpers.textMuted(context),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildPdfRangeOption(
                    title: isMalay
                        ? 'Semua bacaan sejak mula (Lalai)'
                        : 'All readings since first use (Default)',
                    selected: selectedPreset == 'all',
                    onTap: () => setSheetState(() => selectedPreset = 'all'),
                    dark: dark,
                  ),
                  const SizedBox(height: 6),
                  _buildPdfRangeOption(
                    title: isMalay ? '7 Hari Terkini' : 'Last 7 Days',
                    selected: selectedPreset == '7d',
                    onTap: () => setSheetState(() => selectedPreset = '7d'),
                    dark: dark,
                  ),
                  const SizedBox(height: 6),
                  _buildPdfRangeOption(
                    title: isMalay ? '30 Hari Terkini' : 'Last 30 Days',
                    selected: selectedPreset == '30d',
                    onTap: () => setSheetState(() => selectedPreset = '30d'),
                    dark: dark,
                  ),
                  const SizedBox(height: 6),
                  _buildPdfRangeOption(
                    title: customRange != null
                        ? '${DateFormat('dd/MM/yyyy').format(customRange!.start)} - ${DateFormat('dd/MM/yyyy').format(customRange!.end)}'
                        : (isMalay
                        ? 'Pilih Julat Tarikh Tersuai'
                        : 'Select Custom Date Range'),
                    selected: selectedPreset == 'custom',
                    onTap: () async {
                      final picked = await showDateRangePicker(
                        context: ctx,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                        initialDateRange: customRange ??
                            DateTimeRange(
                              start: DateTime.now()
                                  .subtract(const Duration(days: 30)),
                              end: DateTime.now(),
                            ),
                      );
                      if (picked != null) {
                        setSheetState(() {
                          customRange = picked;
                          selectedPreset = 'custom';
                        });
                      }
                    },
                    dark: dark,
                    trailingIcon: Icons.calendar_today_outlined,
                  ),
                  const SizedBox(height: 18),
                  if (isExporting)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          color: UIHelpers.primaryAdaptive(context),
                          strokeWidth: 2.2,
                        ),
                      ),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => runExport(shareMode: false),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(
                                  color: UIHelpers.inputBorderColor(context)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              isMalay ? 'SIMPAN / CETAK' : 'SAVE / PREVIEW',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: UIHelpers.textMain(context),
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => runExport(shareMode: true),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              backgroundColor: UIHelpers.clinicalNavy,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              isMalay ? 'KONGSI PDF' : 'SHARE PDF',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPdfRangeOption({
    required String title,
    required bool selected,
    required VoidCallback onTap,
    required bool dark,
    IconData? trailingIcon,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? (dark ? const Color(0xFF1B164A) : UIHelpers.pastelBlue)
              : (dark ? const Color(0xFF14103B) : UIHelpers.lightBlueCanvas),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected
                ? UIHelpers.secondaryAdaptive(context)
                : UIHelpers.inputBorderColor(context),
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 16,
              color: selected
                  ? UIHelpers.secondaryAdaptive(context)
                  : UIHelpers.textMuted(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: UIHelpers.textMain(context),
                ),
              ),
            ),
            if (trailingIcon != null)
              Icon(trailingIcon, size: 14, color: UIHelpers.textMuted(context)),
          ],
        ),
      ),
    );
  }

  void _showReadingDetailSheet(
      _EnrichedRecord item,
      LanguageProvider lang,
      bool showBp,
      bool showGlucose,
      ) {
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;
    final rec = item.record;
    final assess = item.assessment;
    final riskColor = _riskColor(assess.combinedRisk);

    showModalBottomSheet(
      context: context,
      backgroundColor: UIHelpers.cardBg(context),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 3,
                  decoration: BoxDecoration(
                    color: dark ? Colors.white24 : Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isMalay ? 'BUTIRAN BACAAN' : 'READING DETAILS',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: UIHelpers.textMain(context),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  UIHelpers.buildClinicalBadge(
                    text: _riskBadgeLabel(assess.combinedRisk, lang),
                    color: riskColor,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormat('dd MMM yyyy, HH:mm').format(rec.recordTime)} • ${_periodLabel(rec.period, isMalay).toUpperCase()}',
                style: UIHelpers.clinicalMonoStyle(
                  fontSize: 11,
                  color: UIHelpers.textMuted(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              if (showBp && rec.systolic != null) ...[
                _buildDetailVitalRow(
                  title: isMalay ? 'TEKANAN DARAH' : 'BLOOD PRESSURE',
                  value: '${rec.systolic}/${rec.diastolic} mmHg',
                  diagnosis: assess.bpDiagnosis,
                  tagColor: UIHelpers.vitalBpRose,
                ),
                const SizedBox(height: 8),
              ],
              if (showGlucose && rec.glucoseValue != null) ...[
                _buildDetailVitalRow(
                  title: isMalay ? 'GULA DARAH' : 'BLOOD SUGAR',
                  value:
                  '${rec.glucoseValue} mmol/L [${_glucoseTypeLabel(rec.glucoseType, lang)}]',
                  diagnosis: assess.glucoseDiagnosis,
                  tagColor: UIHelpers.primaryAdaptive(context),
                ),
                const SizedBox(height: 8),
              ],
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF1B164A)
                      : UIHelpers.lightBlueCanvas,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: UIHelpers.inputBorderColor(context)),
                ),
                child: Text(
                  assess.clinicalSummary,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: UIHelpers.textMain(context),
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // CRUD ACTION BUTTONS: EDIT & DELETE
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _editRecord(rec);
                      },
                      icon: Icon(Icons.edit_outlined,
                          size: 16, color: UIHelpers.primaryAdaptive(context)),
                      label: Text(
                        isMalay ? 'SUNTING' : 'EDIT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: UIHelpers.primaryAdaptive(context),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        side: BorderSide(
                            color: UIHelpers.primaryAdaptive(context)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _deleteRecord(rec, lang);
                      },
                      icon: const Icon(Icons.delete_outline_rounded,
                          size: 16, color: UIHelpers.dangerRed),
                      label: Text(
                        isMalay ? 'PADAM' : 'DELETE',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: UIHelpers.dangerRed,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        side: const BorderSide(color: UIHelpers.dangerRed),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RiskAnalysisScreen(record: rec),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: UIHelpers.clinicalNavy,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                child: Text(
                  isMalay
                      ? 'LIHAT ANALISIS RISIKO & PANDUAN AI'
                      : 'VIEW RISK ANALYSIS & AI GUIDE',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailVitalRow({
    required String title,
    required String value,
    required String diagnosis,
    required Color tagColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: UIHelpers.clinicalCardDecoration(context),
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
          const SizedBox(height: 2),
          Text(
            value,
            style: UIHelpers.clinicalMonoStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: UIHelpers.textMain(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            diagnosis,
            style: TextStyle(
              fontSize: 10.5,
              color: UIHelpers.textMuted(context),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. HEADER BAR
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
                right: 12.0,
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
                          isMalay ? 'SEJARAH BACAAN' : 'READING HISTORY',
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
                              ? 'Semak, sunting, padam & eksport PDF'
                              : 'Review, edit, delete & export PDF logs',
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
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _showExportPdfSheet(lang, userProv),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: UIHelpers.deepNavy,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.picture_as_pdf_outlined,
                              color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            lang.tr('export_pdf').toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // =================================================================
            // 2. FILTER & SORT CONTROLS
            // =================================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: UIHelpers.cardBg(context),
                border: Border(
                  bottom:
                  BorderSide(color: UIHelpers.inputBorderColor(context)),
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterTab(
                      label: lang.tr('days_7').toUpperCase(),
                      selected: _dateRangeFilter == '7d',
                      onTap: () => setState(() => _dateRangeFilter = '7d'),
                      dark: dark,
                    ),
                    const SizedBox(width: 4),
                    _buildFilterTab(
                      label: lang.tr('days_30').toUpperCase(),
                      selected: _dateRangeFilter == '30d',
                      onTap: () => setState(() => _dateRangeFilter = '30d'),
                      dark: dark,
                    ),
                    const SizedBox(width: 4),
                    _buildFilterTab(
                      label: lang.tr('all_time').toUpperCase(),
                      selected: _dateRangeFilter == 'All',
                      onTap: () => setState(() => _dateRangeFilter = 'All'),
                      dark: dark,
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 1,
                      height: 18,
                      color: UIHelpers.inputBorderColor(context),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () =>
                          setState(() => _sortOldestFirst = !_sortOldestFirst),
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: dark
                              ? const Color(0xFF1B164A)
                              : UIHelpers.lightBlueCanvas,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                              color: UIHelpers.inputBorderColor(context)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _sortOldestFirst
                                  ? Icons.arrow_upward_rounded
                                  : Icons.arrow_downward_rounded,
                              size: 13,
                              color: UIHelpers.primaryAdaptive(context),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _sortOldestFirst
                                  ? lang.tr('oldest_first').toUpperCase()
                                  : lang.tr('newest_first').toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: UIHelpers.textMain(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildFilterTab(
                      label: isMalay ? 'SEMUA RISIKO' : 'ALL RISKS',
                      selected: _riskFilter == 'All',
                      onTap: () => setState(() => _riskFilter = 'All'),
                      dark: dark,
                    ),
                    const SizedBox(width: 4),
                    _buildFilterTab(
                      label: 'HIGH',
                      selected: _riskFilter == 'HIGH',
                      activeColor: UIHelpers.dangerRed,
                      onTap: () => setState(() => _riskFilter = 'HIGH'),
                      dark: dark,
                    ),
                    const SizedBox(width: 4),
                    _buildFilterTab(
                      label: 'MOD',
                      selected: _riskFilter == 'MODERATE',
                      activeColor: UIHelpers.warningOrange,
                      onTap: () => setState(() => _riskFilter = 'MODERATE'),
                      dark: dark,
                    ),
                    const SizedBox(width: 4),
                    _buildFilterTab(
                      label: 'LOW',
                      selected: _riskFilter == 'LOW',
                      activeColor: UIHelpers.successGreen,
                      onTap: () => setState(() => _riskFilter = 'LOW'),
                      dark: dark,
                    ),
                    if (showBp && showGlucose) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 1,
                        height: 18,
                        color: UIHelpers.inputBorderColor(context),
                      ),
                      const SizedBox(width: 8),
                      _buildFilterTab(
                        label: isMalay ? 'TEKANAN DARAH' : 'BP ONLY',
                        selected: _typeFilter == 'BP',
                        activeColor: UIHelpers.vitalBpRose,
                        onTap: () => setState(() =>
                        _typeFilter = _typeFilter == 'BP' ? 'All' : 'BP'),
                        dark: dark,
                      ),
                      const SizedBox(width: 4),
                      _buildFilterTab(
                        label: isMalay ? 'GULA DARAH' : 'SUGAR ONLY',
                        selected: _typeFilter == 'Glucose',
                        activeColor: UIHelpers.accentPurpleAdaptive(context),
                        onTap: () => setState(() => _typeFilter =
                        _typeFilter == 'Glucose' ? 'All' : 'Glucose'),
                        dark: dark,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // =================================================================
            // 3. LONGITUDINAL LOG LIST WITH CRUD MENU
            // =================================================================
            Expanded(
              child: StreamBuilder<List<HealthRecordModel>>(
                stream:
                _healthDataService.streamHealthRecords(descending: true),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: List.generate(
                          4,
                              (_) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: UIHelpers.buildSkeleton(
                                width: double.infinity, height: 64),
                          ),
                        ),
                      ),
                    );
                  }

                  final items = _applyFiltersAndSort(
                    snapshot.data ?? [],
                    showBp: showBp,
                    showGlucose: showGlucose,
                  );

                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history_toggle_off_rounded,
                                size: 42, color: UIHelpers.textMuted(context)),
                            const SizedBox(height: 10),
                            Text(
                              lang.tr('no_history_found'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: UIHelpers.textMuted(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final Map<String, List<_EnrichedRecord>> grouped = {};
                  for (final item in items) {
                    final key = DateFormat('yyyy-MM-dd')
                        .format(item.record.recordTime);
                    grouped.putIfAbsent(key, () => []).add(item);
                  }
                  final dateKeys = grouped.keys.toList();

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: dateKeys.length,
                    itemBuilder: (context, groupIndex) {
                      final key = dateKeys[groupIndex];
                      final groupItems = grouped[key]!;
                      final headerText = _formatDateHeader(
                          groupItems.first.record.recordTime, isMalay);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 6),
                            child: Text(
                              headerText,
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: UIHelpers.textMuted(context),
                              ),
                            ),
                          ),
                          ...groupItems.map((item) => _buildRecordCard(
                            item,
                            lang: lang,
                            dark: dark,
                            showBp: showBp,
                            showGlucose: showGlucose,
                          )),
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

  Widget _buildFilterTab({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool dark,
    Color? activeColor,
  }) {
    final resolvedActive = activeColor ??
        (dark ? UIHelpers.rosePink : UIHelpers.deepNavy);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? resolvedActive
              : (dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected
                ? resolvedActive
                : UIHelpers.inputBorderColor(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : UIHelpers.textMuted(context),
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  Widget _buildRecordCard(
      _EnrichedRecord item, {
        required LanguageProvider lang,
        required bool dark,
        required bool showBp,
        required bool showGlucose,
      }) {
    final rec = item.record;
    final assess = item.assessment;
    final riskColor = _riskColor(assess.combinedRisk);
    final isMalay = lang.isMalay;

    return InkWell(
      onTap: () => _showReadingDetailSheet(item, lang, showBp, showGlucose),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: UIHelpers.clinicalCardDecoration(context),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Text(
                              DateFormat('HH:mm').format(rec.recordTime),
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: UIHelpers.textMain(context),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _periodLabel(rec.period, isMalay).toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: UIHelpers.textMuted(context),
                                ),
                              ),
                            ),
                            if (!rec.isSynced) ...[
                              const SizedBox(width: 6),
                              const Icon(Icons.cloud_off_outlined,
                                  size: 12, color: UIHelpers.warningOrange),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      UIHelpers.buildClinicalBadge(
                        text: _riskBadgeLabel(assess.combinedRisk, lang),
                        color: riskColor,
                        fontSize: 8.5,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (showBp && rec.systolic != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: UIHelpers.vitalBpRose,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${rec.systolic}/${rec.diastolic} mmHg',
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                color: UIHelpers.textMain(context),
                              ),
                            ),
                          ],
                        ),
                      if (showGlucose && rec.glucoseValue != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: UIHelpers.primaryAdaptive(context),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${rec.glucoseValue} mmol/L',
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                color: UIHelpers.textMain(context),
                              ),
                            ),
                            if (rec.glucoseType != null)
                              Text(
                                ' [${_glucoseTypeLabel(rec.glucoseType, lang)}]',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: UIHelpers.textMuted(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded,
                  size: 18, color: UIHelpers.textMuted(context)),
              color: UIHelpers.cardBg(context),
              onSelected: (val) {
                if (val == 'edit') {
                  _editRecord(rec);
                } else if (val == 'delete') {
                  _deleteRecord(rec, lang);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined,
                          size: 16, color: UIHelpers.primaryAdaptive(context)),
                      const SizedBox(width: 8),
                      Text(isMalay ? 'Sunting Bacaan' : 'Edit Reading'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      const Icon(Icons.delete_outline_rounded,
                          size: 16, color: UIHelpers.dangerRed),
                      const SizedBox(width: 8),
                      Text(
                        isMalay ? 'Padam Bacaan' : 'Delete Reading',
                        style: const TextStyle(color: UIHelpers.dangerRed),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EnrichedRecord {
  final HealthRecordModel record;
  final ClinicalAssessment assessment;

  _EnrichedRecord({required this.record, required this.assessment});
}