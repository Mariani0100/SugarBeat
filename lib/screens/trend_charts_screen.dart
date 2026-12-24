import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/adherence_log_model.dart';
import '../models/health_record_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/health_data_service.dart';
import '../services/medication_service.dart';
import '../utils/ui_helpers.dart';

class TrendChartsScreen extends StatefulWidget {
  const TrendChartsScreen({super.key});

  @override
  State<TrendChartsScreen> createState() => _TrendChartsScreenState();
}

class _TrendChartsScreenState extends State<TrendChartsScreen> {
  final HealthDataService _dataService = HealthDataService();
  final MedicationService _medService = MedicationService();

  String _selectedPeriod = 'Day'; // 'Day', 'Week', 'Month'
  String _selectedConditionTab = 'Both'; // 'Blood pressure', 'Glucose', 'Both'
  String _selectedGlucoseFilter = 'All'; // 'All', 'Before meal', 'Post-meal (2h)'

  DateTime _anchorDate = DateTime.now();
  int? _selectedBpPointIndex;
  int? _selectedGluPointIndex;

  DateTime get _todayDateOnly {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime get _anchorDateOnly =>
      DateTime(_anchorDate.year, _anchorDate.month, _anchorDate.day);

  // Sunday-start week (Sun..Sat matching mockup)
  DateTime _startOfWeek(DateTime d) {
    final dateOnly = DateTime(d.year, d.month, d.day);
    final diff = dateOnly.weekday % 7; // Sun=0, Mon=1..Sat=6
    return dateOnly.subtract(Duration(days: diff));
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  int _weeksInMonth(int year, int month) =>
      _daysInMonth(year, month) > 28 ? 5 : 4;

  int _weekOfMonth(int day) => (((day - 1) ~/ 7) + 1).clamp(1, 5);

  bool get _canGoNext {
    final today = _todayDateOnly;
    if (_selectedPeriod == 'Day') {
      return _anchorDateOnly.isBefore(today);
    } else if (_selectedPeriod == 'Week') {
      return _startOfWeek(_anchorDateOnly).isBefore(_startOfWeek(today));
    } else {
      return (_anchorDate.year < today.year) ||
          (_anchorDate.year == today.year && _anchorDate.month < today.month);
    }
  }

  void _stepPeriod(int delta) {
    setState(() {
      _selectedBpPointIndex = null;
      _selectedGluPointIndex = null;
      if (_selectedPeriod == 'Day') {
        _anchorDate = _anchorDateOnly.add(Duration(days: delta));
      } else if (_selectedPeriod == 'Week') {
        _anchorDate = _anchorDateOnly.add(Duration(days: delta * 7));
      } else {
        _anchorDate = DateTime(_anchorDate.year, _anchorDate.month + delta, 1);
      }
    });
  }

  String _periodHeaderLabel(bool isMalay) {
    final today = _todayDateOnly;
    if (_selectedPeriod == 'Day') {
      final d = _anchorDateOnly;
      if (d == today) {
        return '${isMalay ? 'Hari Ini' : 'Today'}, ${DateFormat('d MMM').format(d)}';
      }
      if (d == today.subtract(const Duration(days: 1))) {
        return '${isMalay ? 'Semalam' : 'Yesterday'}, ${DateFormat('d MMM').format(d)}';
      }
      return DateFormat('EEE, d MMM yyyy').format(d);
    } else if (_selectedPeriod == 'Week') {
      final start = _startOfWeek(_anchorDateOnly);
      final end = start.add(const Duration(days: 6));
      final toWord = isMalay ? 'hingga' : 'to';
      return '${DateFormat('d MMM').format(start)} $toWord ${DateFormat('d MMM').format(end)}';
    } else {
      return DateFormat('MMMM yyyy').format(_anchorDate);
    }
  }

  String _periodTabLabel(String period, bool isMalay) {
    if (!isMalay) return period;
    switch (period) {
      case 'Day':
        return 'Hari';
      case 'Week':
        return 'Minggu';
      case 'Month':
        return 'Bulan';
      default:
        return period;
    }
  }

  String _glucoseTypeLabel(String? type, LanguageProvider lang) {
    switch (type) {
      case 'Before meal':
      case 'Fasting':
        return lang.tr('before_meal');
      case 'Post-meal (2h)':
      case 'After meal':
      case 'Post-meal 2h':
      case 'Random':
        return lang.tr('post_meal');
      default:
        return type ?? lang.tr('before_meal');
    }
  }

  Color _glucoseDotColor(String? type, bool dark) {
    final t = (type ?? 'Before meal').trim();
    if (t == 'Before meal' || t == 'Fasting') {
      return dark ? const Color(0xFFB47AE6) : UIHelpers.brandPurple;
    }
    return UIHelpers.vitalBpRose;
  }

  bool _matchesGlucoseFilter(HealthRecordModel r, String filter) {
    if (filter == 'All') return true;
    final t = (r.glucoseType ?? 'Before meal').trim();
    if (filter == 'Before meal') {
      return t == 'Before meal' || t == 'Fasting';
    }
    if (filter == 'Post-meal (2h)') {
      return t == 'Post-meal (2h)' ||
          t == 'After meal' ||
          t == 'Post-meal 2h' ||
          t == 'Random';
    }
    return t == filter;
  }

  // --- BUILD BP CHART POINTS ---
  List<_BpPoint> _buildBpPoints(
      List<HealthRecordModel> allRecords, bool isMalay) {
    final bpOnly = allRecords
        .where((r) => r.systolic != null && r.diastolic != null)
        .toList();

    if (_selectedPeriod == 'Day') {
      final target = _anchorDateOnly;
      final filtered = bpOnly.where((r) {
        final d = DateTime(
            r.recordTime.year, r.recordTime.month, r.recordTime.day);
        return d == target;
      }).toList()
        ..sort((a, b) => a.recordTime.compareTo(b.recordTime));

      return filtered.map((r) {
        final xHour =
        (r.recordTime.hour + r.recordTime.minute / 60.0).clamp(0.0, 24.0);
        return _BpPoint(
          x: xHour,
          label: DateFormat('h:mm a').format(r.recordTime),
          summaryText:
          '${DateFormat('h:mm a').format(r.recordTime)}: ${r.systolic}/${r.diastolic} mmHg',
          systolic: r.systolic!.toDouble(),
          diastolic: r.diastolic!.toDouble(),
          count: 1,
        );
      }).toList();
    } else if (_selectedPeriod == 'Week') {
      final weekStart = _startOfWeek(_anchorDateOnly);
      final weekEnd = weekStart.add(const Duration(days: 7));
      final filtered = bpOnly
          .where((r) =>
      !r.recordTime.isBefore(weekStart) &&
          r.recordTime.isBefore(weekEnd))
          .toList();

      final List<_BpPoint> points = [];
      for (int dayIdx = 0; dayIdx < 7; dayIdx++) {
        final dayDate = weekStart.add(Duration(days: dayIdx));
        final bucket = filtered.where((r) {
          final rd = DateTime(
              r.recordTime.year, r.recordTime.month, r.recordTime.day);
          return rd == dayDate;
        }).toList();
        if (bucket.isEmpty) continue;

        final avgSys =
        (bucket.map((r) => r.systolic!).reduce((a, b) => a + b) /
            bucket.length)
            .round();
        final avgDia =
        (bucket.map((r) => r.diastolic!).reduce((a, b) => a + b) /
            bucket.length)
            .round();
        final dateLabel = DateFormat('EEE d MMM').format(dayDate);
        final readingWord = bucket.length == 1
            ? (isMalay ? 'bacaan' : 'reading')
            : (isMalay ? 'bacaan' : 'readings');
        final avgWord = isMalay ? 'purata' : 'average';
        points.add(_BpPoint(
          x: dayIdx.toDouble(),
          label: dateLabel,
          summaryText:
          '$dateLabel: ${bucket.length} $readingWord $avgWord $avgSys/$avgDia mmHg',
          systolic: avgSys.toDouble(),
          diastolic: avgDia.toDouble(),
          count: bucket.length,
        ));
      }
      return points;
    } else {
      // Month -> Week 1..Week 5 averages
      final year = _anchorDate.year;
      final month = _anchorDate.month;
      final maxWeeks = _weeksInMonth(year, month);
      final filtered = bpOnly
          .where(
              (r) => r.recordTime.year == year && r.recordTime.month == month)
          .toList();

      final List<_BpPoint> points = [];
      for (int w = 1; w <= maxWeeks; w++) {
        final bucket =
        filtered.where((r) => _weekOfMonth(r.recordTime.day) == w).toList();
        if (bucket.isEmpty) continue;

        final avgSys =
        (bucket.map((r) => r.systolic!).reduce((a, b) => a + b) /
            bucket.length)
            .round();
        final avgDia =
        (bucket.map((r) => r.diastolic!).reduce((a, b) => a + b) /
            bucket.length)
            .round();
        final startDay = (w - 1) * 7 + 1;
        final endDay = min(w * 7, _daysInMonth(year, month));
        final wPrefix = isMalay ? 'Minggu' : 'Week';
        final readingWord = bucket.length == 1
            ? (isMalay ? 'bacaan' : 'reading')
            : (isMalay ? 'bacaan' : 'readings');
        final avgWord = isMalay ? 'purata' : 'average';
        points.add(_BpPoint(
          x: (w - 1).toDouble(),
          label: '$wPrefix $w ($startDay–$endDay)',
          summaryText:
          '$wPrefix $w ($startDay–$endDay): ${bucket.length} $readingWord $avgWord $avgSys/$avgDia mmHg',
          systolic: avgSys.toDouble(),
          diastolic: avgDia.toDouble(),
          count: bucket.length,
        ));
      }
      return points;
    }
  }

  // --- BUILD GLUCOSE CHART POINTS ---
  List<_GluPoint> _buildGlucosePoints(
      List<HealthRecordModel> allRecords,
      LanguageProvider lang,
      bool dark,
      ) {
    final isMalay = lang.isMalay;
    final gluOnly = allRecords
        .where((r) =>
    r.glucoseValue != null &&
        _matchesGlucoseFilter(r, _selectedGlucoseFilter))
        .toList();

    if (_selectedPeriod == 'Day') {
      final target = _anchorDateOnly;
      final filtered = gluOnly.where((r) {
        final d = DateTime(
            r.recordTime.year, r.recordTime.month, r.recordTime.day);
        return d == target;
      }).toList()
        ..sort((a, b) => a.recordTime.compareTo(b.recordTime));

      return filtered.map((r) {
        final xHour =
        (r.recordTime.hour + r.recordTime.minute / 60.0).clamp(0.0, 24.0);
        final typeLbl = _glucoseTypeLabel(r.glucoseType, lang);
        return _GluPoint(
          x: xHour,
          label: DateFormat('h:mm a').format(r.recordTime),
          summaryText:
          '${DateFormat('h:mm a').format(r.recordTime)} ($typeLbl): ${r.glucoseValue!.toStringAsFixed(1)} mmol/L',
          glucose: r.glucoseValue!,
          count: 1,
          dotColor: _glucoseDotColor(r.glucoseType, dark),
        );
      }).toList();
    } else if (_selectedPeriod == 'Week') {
      final weekStart = _startOfWeek(_anchorDateOnly);
      final weekEnd = weekStart.add(const Duration(days: 7));
      final filtered = gluOnly
          .where((r) =>
      !r.recordTime.isBefore(weekStart) &&
          r.recordTime.isBefore(weekEnd))
          .toList();

      final List<_GluPoint> points = [];
      for (int dayIdx = 0; dayIdx < 7; dayIdx++) {
        final dayDate = weekStart.add(Duration(days: dayIdx));
        final bucket = filtered.where((r) {
          final rd = DateTime(
              r.recordTime.year, r.recordTime.month, r.recordTime.day);
          return rd == dayDate;
        }).toList();
        if (bucket.isEmpty) continue;

        final avgGlu =
            bucket.map((r) => r.glucoseValue!).reduce((a, b) => a + b) /
                bucket.length;
        final avgFixed = double.parse(avgGlu.toStringAsFixed(1));
        final dateLabel = DateFormat('EEE d MMM').format(dayDate);
        final readingWord = bucket.length == 1
            ? (isMalay ? 'bacaan' : 'reading')
            : (isMalay ? 'bacaan' : 'readings');
        final avgWord = isMalay ? 'purata' : 'average';
        points.add(_GluPoint(
          x: dayIdx.toDouble(),
          label: dateLabel,
          summaryText:
          '$dateLabel: ${bucket.length} $readingWord $avgWord $avgFixed mmol/L',
          glucose: avgFixed,
          count: bucket.length,
          dotColor: _selectedGlucoseFilter == 'All'
              ? (dark ? const Color(0xFFC4BFE6) : UIHelpers.deepNavy)
              : _glucoseDotColor(_selectedGlucoseFilter, dark),
        ));
      }
      return points;
    } else {
      // Month -> Week 1..Week 5 averages
      final year = _anchorDate.year;
      final month = _anchorDate.month;
      final maxWeeks = _weeksInMonth(year, month);
      final filtered = gluOnly
          .where(
              (r) => r.recordTime.year == year && r.recordTime.month == month)
          .toList();

      final List<_GluPoint> points = [];
      for (int w = 1; w <= maxWeeks; w++) {
        final bucket =
        filtered.where((r) => _weekOfMonth(r.recordTime.day) == w).toList();
        if (bucket.isEmpty) continue;

        final avgGlu =
            bucket.map((r) => r.glucoseValue!).reduce((a, b) => a + b) /
                bucket.length;
        final avgFixed = double.parse(avgGlu.toStringAsFixed(1));
        final startDay = (w - 1) * 7 + 1;
        final endDay = min(w * 7, _daysInMonth(year, month));
        final wPrefix = isMalay ? 'Minggu' : 'Week';
        final readingWord = bucket.length == 1
            ? (isMalay ? 'bacaan' : 'reading')
            : (isMalay ? 'bacaan' : 'readings');
        final avgWord = isMalay ? 'purata' : 'average';
        points.add(_GluPoint(
          x: (w - 1).toDouble(),
          label: '$wPrefix $w ($startDay–$endDay)',
          summaryText:
          '$wPrefix $w ($startDay–$endDay): ${bucket.length} $readingWord $avgWord $avgFixed mmol/L',
          glucose: avgFixed,
          count: bucket.length,
          dotColor: _selectedGlucoseFilter == 'All'
              ? (dark ? const Color(0xFFC4BFE6) : UIHelpers.deepNavy)
              : _glucoseDotColor(_selectedGlucoseFilter, dark),
        ));
      }
      return points;
    }
  }

  // --- X-AXIS CONFIG PER PERIOD (Day -> Time, Week -> Day, Month -> Date/Week) ---
  double get _xMin => _selectedPeriod == 'Day' ? 5.0 : 0.0;

  double get _xMax {
    if (_selectedPeriod == 'Day') return 22.0;
    if (_selectedPeriod == 'Week') return 6.0;
    return (_weeksInMonth(_anchorDate.year, _anchorDate.month) - 1).toDouble();
  }

  double get _xInterval => _selectedPeriod == 'Day' ? 3.0 : 1.0;

  String _xAxisName(bool isMalay) {
    if (_selectedPeriod == 'Day') return isMalay ? 'Masa' : 'Time';
    if (_selectedPeriod == 'Week') return isMalay ? 'Hari' : 'Day';
    return isMalay ? 'Tarikh (Minggu)' : 'Date';
  }

  Widget _xAxisTitleWidget(double value, TitleMeta meta, bool dark, bool isMalay) {
    String text = '';
    if (_selectedPeriod == 'Day') {
      final hr = value.round();
      if (hr == 6) text = '6am';
      else if (hr == 9) text = '9am';
      else if (hr == 12) text = '12pm';
      else if (hr == 15) text = '3pm';
      else if (hr == 18) text = '6pm';
      else if (hr == 21) text = '9pm';
      else return const SizedBox();
    } else if (_selectedPeriod == 'Week') {
      const enDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
      const msDays = ['Ahd', 'Isn', 'Sel', 'Rab', 'Kha', 'Jum', 'Sab'];
      final idx = value.round();
      if (idx < 0 || idx > 6) return const SizedBox();
      text = isMalay ? msDays[idx] : enDays[idx];
    } else {
      final w = value.round() + 1;
      final maxW = _weeksInMonth(_anchorDate.year, _anchorDate.month);
      if (w < 1 || w > maxW) return const SizedBox();
      final prefix = isMalay ? 'M' : 'W';
      text = '$prefix$w';
    }

    return SideTitleWidget(
      meta: meta,
      space: 4,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: dark ? const Color(0xFF94A3B8) : UIHelpers.textLight,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final bool showBpActive = userProv.isHypertensionActive;
    final bool showGluActive = userProv.isDiabetesActive;
    final bool hasBothConditions = showBpActive && showGluActive;

    // Keep condition tab aligned to active conditions
    if (!hasBothConditions) {
      if (showBpActive) {
        _selectedConditionTab = 'Blood pressure';
      } else if (showGluActive) {
        _selectedConditionTab = 'Glucose';
      }
    }

    final bool renderBp = showBpActive &&
        (_selectedConditionTab == 'Blood pressure' ||
            _selectedConditionTab == 'Both');
    final bool renderGlu = showGluActive &&
        (_selectedConditionTab == 'Glucose' || _selectedConditionTab == 'Both');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. HEADER + DAY / WEEK / MONTH TABS + < PERIOD > ARROWS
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
                top: MediaQuery.of(context).padding.top + 8,
                left: 16.0,
                right: 16.0,
                bottom: 12.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.tr('health_trends').toUpperCase(),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: UIHelpers.headerFg(context),
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lang.tr('trends_sub'),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: UIHelpers.headerSubFg(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Day / Week / Month Selector
                  Container(
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFF14103B) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: UIHelpers.headerBorderColor(context)),
                    ),
                    child: Row(
                      children: ['Day', 'Week', 'Month'].map((period) {
                        final isSelected = _selectedPeriod == period;
                        return Expanded(
                          child: InkWell(
                            onTap: () => setState(() {
                              _selectedPeriod = period;
                              _selectedBpPointIndex = null;
                              _selectedGluPointIndex = null;
                            }),
                            borderRadius: BorderRadius.circular(7),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? (dark
                                        ? UIHelpers.rosePink
                                        : UIHelpers.deepNavy)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                _periodTabLabel(period, isMalay),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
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

                  // < Previous / Current Range / Next > Arrow Bar
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                      color: dark
                          ? const Color(0xFF14103B)
                          : Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: UIHelpers.headerBorderColor(context)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.chevron_left_rounded,
                            color: UIHelpers.headerFg(context),
                          ),
                          onPressed: () => _stepPeriod(-1),
                        ),
                        Expanded(
                          child: Text(
                            _periodHeaderLabel(isMalay),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: UIHelpers.headerFg(context),
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.chevron_right_rounded,
                            color: _canGoNext
                                ? UIHelpers.headerFg(context)
                                : UIHelpers.textMuted(context).withValues(alpha: 0.35),
                          ),
                          onPressed: _canGoNext ? () => _stepPeriod(1) : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // =================================================================
            // 2. CONDITION TABS + CHARTS STREAM
            // =================================================================
            Expanded(
              child: StreamBuilder<List<HealthRecordModel>>(
                stream: _dataService.streamHealthRecords(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Padding(
                      padding: const EdgeInsets.all(14.0),
                      child: UIHelpers.buildSkeleton(
                          width: double.infinity, height: 320),
                    );
                  }

                  final allRecords = snapshot.data ?? [];
                  final bpPoints = renderBp
                      ? _buildBpPoints(allRecords, isMalay)
                      : <_BpPoint>[];
                  final gluPoints = renderGlu
                      ? _buildGlucosePoints(allRecords, lang, dark)
                      : <_GluPoint>[];

                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14.0, vertical: 12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Condition Filter Pills (only when user has Both; otherwise single badge)
                        if (hasBothConditions) ...[
                          Row(
                            children: [
                              _buildCondPill(
                                keyVal: 'Blood pressure',
                                label: lang.tr('blood_pressure'),
                                dark: dark,
                              ),
                              const SizedBox(width: 6),
                              _buildCondPill(
                                keyVal: 'Glucose',
                                label: lang.tr('blood_glucose'),
                                dark: dark,
                              ),
                              const SizedBox(width: 6),
                              _buildCondPill(
                                keyVal: 'Both',
                                label: lang.tr('both'),
                                dark: dark,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],

                        // 1. BLOOD PRESSURE CHART (Y-axis: 40-180, BP (mmHg))
                        if (renderBp) ...[
                          _buildBloodPressureCard(bpPoints, lang, dark),
                          const SizedBox(height: 12),
                        ],

                        // 2. BLOOD GLUCOSE CHART (Y-axis: 4-15, Glucose (mmol/L))
                        if (renderGlu) ...[
                          _buildGlucoseCard(gluPoints, lang, dark),
                          const SizedBox(height: 12),
                        ],

                        // 3. MEDICINE PROGRESS (30 Days Bar + Pie Charts)
                        _buildMedicationAdherenceSection(lang, dark),
                        const SizedBox(height: 24),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCondPill({
    required String keyVal,
    required String label,
    required bool dark,
  }) {
    final isSelected = _selectedConditionTab == keyVal;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedConditionTab = keyVal),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? (dark ? UIHelpers.rosePink : UIHelpers.deepNavy)
                : UIHelpers.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected
                  ? (dark ? UIHelpers.rosePink : UIHelpers.deepNavy)
                  : UIHelpers.inputBorderColor(context),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected ? Colors.white : UIHelpers.textMuted(context),
            ),
          ),
        ),
      ),
    );
  }

  // --- 1. BLOOD PRESSURE CARD (Y: 40-180, Label: BP (mmHg)) ---
  Widget _buildBloodPressureCard(
      List<_BpPoint> points, LanguageProvider lang, bool dark) {
    final isMalay = lang.isMalay;
    int avgSys = 0, avgDia = 0, totalReadings = 0;

    if (points.isNotEmpty) {
      totalReadings = points.fold(0, (sum, p) => sum + p.count);
      avgSys = (points.map((p) => p.systolic).reduce((a, b) => a + b) /
          points.length)
          .round();
      avgDia = (points.map((p) => p.diastolic).reduce((a, b) => a + b) /
          points.length)
          .round();
    }

    final isSafe = avgSys < 140 && avgDia < 90;

    String calloutText;
    if (points.isEmpty) {
      calloutText = isMalay
          ? 'Tiada bacaan tekanan darah dalam tempoh ini.'
          : 'No blood pressure readings in this period.';
    } else if (_selectedBpPointIndex != null &&
        _selectedBpPointIndex! < points.length) {
      calloutText = points[_selectedBpPointIndex!].summaryText;
    } else if (_selectedPeriod == 'Day') {
      final readingWord = totalReadings == 1
          ? (isMalay ? 'bacaan' : 'reading')
          : (isMalay ? 'bacaan' : 'readings');
      calloutText = isMalay
          ? '$totalReadings $readingWord • purata $avgSys/$avgDia mmHg'
          : '$totalReadings $readingWord • average $avgSys/$avgDia mmHg';
    } else {
      final readingWord = totalReadings == 1
          ? (isMalay ? 'bacaan' : 'reading')
          : (isMalay ? 'bacaan' : 'readings');
      calloutText = isMalay
          ? '$totalReadings $readingWord purata $avgSys/$avgDia mmHg'
          : '$totalReadings $readingWord average $avgSys/$avgDia mmHg';
    }

    // Clamp max Y gracefully if a severe reading exceeds 180
    double maxY = 180.0;
    for (final p in points) {
      if (p.systolic > maxY) maxY = ((p.systolic + 15) / 20).ceil() * 20.0;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: UIHelpers.clinicalCardDecoration(context, borderRadius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isMalay ? 'Tekanan Darah (mmHg)' : 'Blood Pressure (mmHg)',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: UIHelpers.vitalBpRose,
                  ),
                ),
              ),
              UIHelpers.buildClinicalBadge(
                text: points.isEmpty
                    ? (isMalay ? 'Tiada Data' : 'No Data')
                    : isSafe
                    ? (isMalay ? 'Selamat' : 'Normal / Safe')
                    : (isMalay ? 'Tinggi' : 'High'),
                color: points.isEmpty
                    ? UIHelpers.textLight
                    : (isSafe ? UIHelpers.successGreen : UIHelpers.dangerRed),
                fontSize: 9,
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Average Summary Callout (e.g. "3 readings average 130/83 mmHg")
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: UIHelpers.inputBorderColor(context)),
            ),
            child: Text(
              calloutText,
              style: UIHelpers.clinicalMonoStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: UIHelpers.textMain(context),
              ),
            ),
          ),
          const SizedBox(height: 14),

          SizedBox(
            height: 205,
            child: LineChart(
              LineChartData(
                minX: _xMin,
                maxX: _xMax,
                minY: 40,
                maxY: maxY,
                clipData: const FlClipData.all(),
                rangeAnnotations: RangeAnnotations(
                  horizontalRangeAnnotations: [
                    HorizontalRangeAnnotation(
                      y1: 40,
                      y2: 140,
                      color: UIHelpers.successGreen
                          .withValues(alpha: dark ? 0.08 : 0.05),
                    ),
                  ],
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchCallback: (event, response) {
                    if (event is FlTapUpEvent &&
                        response?.lineBarSpots != null &&
                        response!.lineBarSpots!.isNotEmpty) {
                      setState(() {
                        _selectedBpPointIndex =
                            response.lineBarSpots!.first.spotIndex;
                      });
                    }
                  },
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => UIHelpers.clinicalNavyDark,
                    tooltipBorderRadius: BorderRadius.circular(6),
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final idx = spot.spotIndex;
                        final labelTime = (idx >= 0 && idx < points.length)
                            ? points[idx].label
                            : '';
                        final metric = spot.barIndex == 0
                            ? (isMalay ? 'Sistolik' : 'Systolic')
                            : (isMalay ? 'Diastolik' : 'Diastolic');
                        return LineTooltipItem(
                          '$metric: ${spot.y.toInt()} mmHg\n$labelTime',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 10.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 20,
                  getDrawingHorizontalLine: (v) => FlLine(
                    color: dark
                        ? const Color(0xFF251E5E)
                        : const Color(0xFFE2E8F0),
                    strokeWidth: 0.8,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    axisNameWidget: Text(
                      'BP (mmHg)',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: UIHelpers.textMuted(context),
                      ),
                    ),
                    axisNameSize: 18,
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: 20,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        space: 4,
                        child: Text(
                          '${value.toInt()}',
                          style: UIHelpers.clinicalMonoStyle(
                            fontSize: 9.5,
                            color: dark
                                ? const Color(0xFF94A3B8)
                                : UIHelpers.textLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    axisNameWidget: Text(
                      _xAxisName(isMalay),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: UIHelpers.textMuted(context),
                      ),
                    ),
                    axisNameSize: 18,
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: _xInterval,
                      getTitlesWidget: (v, m) =>
                          _xAxisTitleWidget(v, m, dark, isMalay),
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: 140,
                      color: UIHelpers.dangerRed,
                      strokeWidth: 1.2,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topLeft,
                        padding: const EdgeInsets.only(left: 4, bottom: 2),
                        style: const TextStyle(
                          color: UIHelpers.dangerRed,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                        labelResolver: (line) =>
                        isMalay ? 'Had sistolik 140' : 'Systolic limit 140',
                      ),
                    ),
                    HorizontalLine(
                      y: 90,
                      color: UIHelpers.warningOrange,
                      strokeWidth: 1.1,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topLeft,
                        padding: const EdgeInsets.only(left: 4, bottom: 2),
                        style: const TextStyle(
                          color: UIHelpers.warningOrange,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                        labelResolver: (line) =>
                        isMalay ? 'Had diastolik 90' : 'Diastolic limit 90',
                      ),
                    ),
                  ],
                ),
                lineBarsData: points.isEmpty
                    ? []
                    : [
                  LineChartBarData(
                    spots: points
                        .map((p) => FlSpot(p.x, p.systolic))
                        .toList(),
                    isCurved: false,
                    color: UIHelpers.clinicalSky,
                    barWidth: 2.2,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                        radius: 4.0,
                        color: UIHelpers.clinicalSky,
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      ),
                    ),
                  ),
                  LineChartBarData(
                    spots: points
                        .map((p) => FlSpot(p.x, p.diastolic))
                        .toList(),
                    isCurved: false,
                    color: dark ? const Color(0xFFC4BFE6) : UIHelpers.deepNavy,
                    barWidth: 2.2,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                        radius: 4.0,
                        color: dark ? const Color(0xFFC4BFE6) : UIHelpers.deepNavy,
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 6,
              children: [
                _buildLegendItem(
                  UIHelpers.clinicalSky,
                  isMalay ? 'Sistolik' : 'Systolic',
                  dark,
                ),
                _buildLegendItem(
                  dark ? const Color(0xFFC4BFE6) : UIHelpers.deepNavy,
                  isMalay ? 'Diastolik' : 'Diastolic',
                  dark,
                ),
                _buildLegendItem(
                  UIHelpers.dangerRed,
                  isMalay ? 'Had 140/90' : '140/90 Limit',
                  dark,
                  isDashed: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- 2. BLOOD GLUCOSE CARD (Y: 4-15, Label: Glucose (mmol/L)) ---
  Widget _buildGlucoseCard(
      List<_GluPoint> points, LanguageProvider lang, bool dark) {
    final isMalay = lang.isMalay;
    double avgGlu = 0;
    int totalReadings = 0;

    if (points.isNotEmpty) {
      totalReadings = points.fold(0, (sum, p) => sum + p.count);
      avgGlu =
          points.map((p) => p.glucose).reduce((a, b) => a + b) / points.length;
    }

    final isSafe = avgGlu <= 7.0;

    String calloutText;
    if (points.isEmpty) {
      calloutText = isMalay
          ? 'Tiada bacaan glukosa darah dalam tempoh ini.'
          : 'No blood glucose readings in this period.';
    } else if (_selectedGluPointIndex != null &&
        _selectedGluPointIndex! < points.length) {
      calloutText = points[_selectedGluPointIndex!].summaryText;
    } else {
      final readingWord = totalReadings == 1
          ? (isMalay ? 'bacaan' : 'reading')
          : (isMalay ? 'bacaan' : 'readings');
      final avgStr = avgGlu.toStringAsFixed(1);
      calloutText = _selectedPeriod == 'Day'
          ? (isMalay
          ? '$totalReadings $readingWord • purata $avgStr mmol/L'
          : '$totalReadings $readingWord • average $avgStr mmol/L')
          : (isMalay
          ? '$totalReadings $readingWord purata $avgStr mmol/L'
          : '$totalReadings $readingWord average $avgStr mmol/L');
    }

    double minY = 4.0;
    double maxY = 15.0;
    for (final p in points) {
      if (p.glucose < minY) minY = max(2.0, p.glucose.floorToDouble());
      if (p.glucose > maxY) maxY = ((p.glucose + 2) / 2).ceil() * 2.0;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: UIHelpers.clinicalCardDecoration(context, borderRadius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isMalay
                      ? 'Glukosa Darah (mmol/L)'
                      : 'Blood Glucose (mmol/L)',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: UIHelpers.primaryAdaptive(context),
                  ),
                ),
              ),
              UIHelpers.buildClinicalBadge(
                text: points.isEmpty
                    ? (isMalay ? 'Tiada Data' : 'No Data')
                    : isSafe
                    ? (isMalay ? 'Selamat' : 'Safe')
                    : (isMalay ? 'Tinggi' : 'High'),
                color: points.isEmpty
                    ? UIHelpers.textLight
                    : (isSafe
                    ? UIHelpers.successGreen
                    : UIHelpers.warningOrange),
                fontSize: 9,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Only Before meal & Post-meal (2h) filters
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['All', 'Before meal', 'Post-meal (2h)'].map((key) {
                final isSelected = _selectedGlucoseFilter == key;
                final label = key == 'All'
                    ? lang.tr('all')
                    : _glucoseTypeLabel(key, lang);
                return InkWell(
                  onTap: () => setState(() {
                    _selectedGlucoseFilter = key;
                    _selectedGluPointIndex = null;
                  }),
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (dark ? UIHelpers.rosePink : UIHelpers.deepNavy)
                          : (dark
                          ? const Color(0xFF1B164A)
                          : UIHelpers.lightBlueCanvas),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: isSelected
                            ? (dark ? UIHelpers.rosePink : UIHelpers.deepNavy)
                            : UIHelpers.inputBorderColor(context),
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight:
                        isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : UIHelpers.textMuted(context),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: UIHelpers.inputBorderColor(context)),
            ),
            child: Text(
              calloutText,
              style: UIHelpers.clinicalMonoStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: UIHelpers.textMain(context),
              ),
            ),
          ),
          const SizedBox(height: 14),

          SizedBox(
            height: 205,
            child: LineChart(
              LineChartData(
                minX: _xMin,
                maxX: _xMax,
                minY: minY,
                maxY: maxY,
                clipData: const FlClipData.all(),
                rangeAnnotations: RangeAnnotations(
                  horizontalRangeAnnotations: [
                    HorizontalRangeAnnotation(
                      y1: minY,
                      y2: 7.0,
                      color: UIHelpers.successGreen
                          .withValues(alpha: dark ? 0.08 : 0.05),
                    ),
                  ],
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchCallback: (event, response) {
                    if (event is FlTapUpEvent &&
                        response?.lineBarSpots != null &&
                        response!.lineBarSpots!.isNotEmpty) {
                      setState(() {
                        _selectedGluPointIndex =
                            response.lineBarSpots!.first.spotIndex;
                      });
                    }
                  },
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => UIHelpers.clinicalNavyDark,
                    tooltipBorderRadius: BorderRadius.circular(6),
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final idx = spot.spotIndex;
                        final labelTime = (idx >= 0 && idx < points.length)
                            ? points[idx].label
                            : '';
                        return LineTooltipItem(
                          '${spot.y.toStringAsFixed(1)} mmol/L\n$labelTime',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 10.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 2,
                  getDrawingHorizontalLine: (v) => FlLine(
                    color: dark
                        ? const Color(0xFF251E5E)
                        : const Color(0xFFE2E8F0),
                    strokeWidth: 0.8,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    axisNameWidget: Text(
                      'Glucose (mmol/L)',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: UIHelpers.textMuted(context),
                      ),
                    ),
                    axisNameSize: 18,
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 2,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        space: 4,
                        child: Text(
                          '${value.toInt()}',
                          style: UIHelpers.clinicalMonoStyle(
                            fontSize: 9.5,
                            color: dark
                                ? const Color(0xFF94A3B8)
                                : UIHelpers.textLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    axisNameWidget: Text(
                      _xAxisName(isMalay),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: UIHelpers.textMuted(context),
                      ),
                    ),
                    axisNameSize: 18,
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: _xInterval,
                      getTitlesWidget: (v, m) =>
                          _xAxisTitleWidget(v, m, dark, isMalay),
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: 7.0,
                      color: UIHelpers.warningOrange,
                      strokeWidth: 1.2,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topLeft,
                        padding: const EdgeInsets.only(left: 4, bottom: 2),
                        style: const TextStyle(
                          color: UIHelpers.warningOrange,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                        labelResolver: (line) => isMalay
                            ? 'Had Sebelum Makan 7.0'
                            : 'Before-meal limit 7.0',
                      ),
                    ),
                    HorizontalLine(
                      y: 8.5,
                      color: UIHelpers.dangerRed,
                      strokeWidth: 1.1,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        padding: const EdgeInsets.only(right: 4, bottom: 2),
                        style: const TextStyle(
                          color: UIHelpers.dangerRed,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                        labelResolver: (line) => isMalay
                            ? 'Had Selepas Makan 8.5'
                            : 'Post-meal limit 8.5',
                      ),
                    ),
                  ],
                ),
                lineBarsData: points.isEmpty
                    ? []
                    : [
                  LineChartBarData(
                    spots: points
                        .map((p) => FlSpot(p.x, p.glucose))
                        .toList(),
                    isCurved: false,
                    color: UIHelpers.clinicalSky,
                    barWidth: 2.0,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        final c = (index >= 0 && index < points.length)
                            ? points[index].dotColor
                            : (dark ? const Color(0xFFB47AE6) : UIHelpers.brandPurple);
                        return FlDotCirclePainter(
                          radius: 4.2,
                          color: c,
                          strokeWidth: 1.5,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 6,
              children: [
                _buildLegendItem(
                    dark ? const Color(0xFFB47AE6) : UIHelpers.brandPurple,
                    lang.tr('before_meal'),
                    dark),
                _buildLegendItem(
                    UIHelpers.vitalBpRose, lang.tr('post_meal'), dark),
                _buildLegendItem(UIHelpers.warningOrange, '7.0 Limit', dark,
                    isDashed: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- 3. MEDICINE PROGRESS (30-DAY BAR + PIE CHARTS) ---
  Widget _buildMedicationAdherenceSection(LanguageProvider lang, bool dark) {
    final isMalay = lang.isMalay;
    return StreamBuilder<List<AdherenceLogModel>>(
      stream: _medService.streamAdherenceLogsLast30Days(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return UIHelpers.buildSkeleton(width: double.infinity, height: 180);
        }

        final logs = snapshot.data ?? [];
        if (logs.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration:
            UIHelpers.clinicalCardDecoration(context, borderRadius: 10),
            child: Center(
              child: Text(
                isMalay
                    ? 'Tiada rekod ubat dalam 30 hari lepas.'
                    : 'No medicine logs recorded in the last 30 days.',
                style: TextStyle(
                    fontSize: 11.5, color: UIHelpers.textMuted(context)),
              ),
            ),
          );
        }

        int taken = 0, missed = 0, skipped = 0;
        final List<int> weekTaken = [0, 0, 0, 0];
        final List<int> weekOther = [0, 0, 0, 0];
        final now = DateTime.now();

        for (final log in logs) {
          if (log.status == 'Taken') {
            taken++;
          } else if (log.status == 'Missed') {
            missed++;
          } else if (log.status == 'Skipped') {
            skipped++;
          }

          final daysAgo = now.difference(log.scheduledDate).inDays;
          final int weekIdx;
          if (daysAgo <= 7) {
            weekIdx = 3;
          } else if (daysAgo <= 14) {
            weekIdx = 2;
          } else if (daysAgo <= 21) {
            weekIdx = 1;
          } else {
            weekIdx = 0;
          }

          if (log.status == 'Taken') {
            weekTaken[weekIdx]++;
          } else {
            weekOther[weekIdx]++;
          }
        }

        final total = taken + missed + skipped;
        final adhPct = total > 0 ? ((taken / total) * 100).round() : 100;
        int maxBarVal = 4;
        for (int i = 0; i < 4; i++) {
          maxBarVal = max(maxBarVal, max(weekTaken[i], weekOther[i]) + 1);
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration:
          UIHelpers.clinicalCardDecoration(context, borderRadius: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isMalay
                          ? 'Kemajuan Ubat (30 Hari Lepas)'
                          : 'Medicine Progress (Last 30 Days)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: UIHelpers.primaryAdaptive(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  UIHelpers.buildClinicalBadge(
                    text: isMalay ? '$adhPct% PATUH' : '$adhPct% TAKEN',
                    color: UIHelpers.successGreen,
                    fontSize: 9,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 130,
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: maxBarVal.toDouble(),
                    barTouchData: BarTouchData(
                      enabled: true,
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => UIHelpers.clinicalNavyDark,
                        tooltipBorderRadius: BorderRadius.circular(4),
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final wNum = groupIndex + 1;
                          final statusLabel = rodIndex == 0
                              ? lang.tr('taken')
                              : (isMalay
                              ? 'Terlepas/Dilangkau'
                              : 'Missed/Skipped');
                          return BarTooltipItem(
                            '${isMalay ? 'Minggu' : 'Week'} $wNum • $statusLabel: ${rod.toY.toInt()}',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 10.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          );
                        },
                      ),
                    ),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval:
                      max(1, (maxBarVal / 3).ceilToDouble()),
                      getDrawingHorizontalLine: (v) => FlLine(
                          color: dark
                              ? const Color(0xFF251E5E)
                              : const Color(0xFFE2E8F0),
                          strokeWidth: 0.8),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 22,
                          interval: max(1, (maxBarVal / 3).ceilToDouble()),
                          getTitlesWidget: (value, meta) => SideTitleWidget(
                            meta: meta,
                            space: 4,
                            child: Text(
                              '${value.toInt()}',
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 9,
                                color: dark
                                    ? const Color(0xFF94A3B8)
                                    : UIHelpers.textLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 20,
                          getTitlesWidget: (value, meta) {
                            final idx = value.toInt();
                            if (idx < 0 || idx > 3) return const SizedBox();
                            final label = isMalay
                                ? 'Minggu ${idx + 1}'
                                : 'Week ${idx + 1}';
                            return SideTitleWidget(
                              meta: meta,
                              space: 4,
                              child: Text(
                                label,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: List.generate(4, (i) {
                      return BarChartGroupData(
                        x: i,
                        barsSpace: 4,
                        barRods: [
                          BarChartRodData(
                            toY: weekTaken[i].toDouble(),
                            color: UIHelpers.successGreen,
                            width: 10,
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(2)),
                          ),
                          BarChartRodData(
                            toY: weekOther[i].toDouble(),
                            color: UIHelpers.dangerRed,
                            width: 10,
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(2)),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _buildLegendItem(UIHelpers.successGreen,
                        '${lang.tr('taken')} ($taken)', dark),
                    _buildLegendItem(
                        UIHelpers.dangerRed,
                        '${isMalay ? 'Terlepas/Dilangkau' : 'Missed/Skipped'} (${missed + skipped})',
                        dark),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Divider(
                    height: 1, color: UIHelpers.inputBorderColor(context)),
              ),
              Row(
                children: [
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: PieChart(
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 20,
                        sections: [
                          PieChartSectionData(
                            value: taken.toDouble(),
                            color: UIHelpers.successGreen,
                            radius: 14,
                            showTitle: false,
                          ),
                          PieChartSectionData(
                            value: missed.toDouble(),
                            color: UIHelpers.dangerRed,
                            radius: 14,
                            showTitle: false,
                          ),
                          PieChartSectionData(
                            value: skipped.toDouble(),
                            color: UIHelpers.warningOrange,
                            radius: 14,
                            showTitle: false,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isMalay
                              ? 'Ringkasan Dos ($total dos)'
                              : 'Dose Summary ($total doses)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: UIHelpers.textMain(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        _buildDonutStatLine(
                          UIHelpers.successGreen,
                          lang.tr('taken'),
                          taken,
                          total,
                          dark,
                        ),
                        const SizedBox(height: 3),
                        _buildDonutStatLine(
                          UIHelpers.dangerRed,
                          lang.tr('missed'),
                          missed,
                          total,
                          dark,
                        ),
                        const SizedBox(height: 3),
                        _buildDonutStatLine(
                          UIHelpers.warningOrange,
                          isMalay ? 'Dilangkau Automatik' : 'Auto-Skipped',
                          skipped,
                          total,
                          dark,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDonutStatLine(
      Color color, String label, int count, int total, bool dark) {
    final pct = total > 0 ? ((count / total) * 100).round() : 0;
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: dark ? const Color(0xFFCBD5E1) : UIHelpers.textSecondary,
            ),
          ),
        ),
        Text(
          '$pct% ($count)',
          style: UIHelpers.clinicalMonoStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: dark ? Colors.white : UIHelpers.textDark,
          ),
        ),
      ],
    );
  }

  Widget _buildLegendItem(Color color, String label, bool dark,
      {bool isDashed = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: isDashed ? 2 : 8,
          decoration: BoxDecoration(
            color: color,
            shape: isDashed ? BoxShape.rectangle : BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: dark ? const Color(0xFFCBD5E1) : UIHelpers.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _BpPoint {
  final double x;
  final String label;
  final String summaryText;
  final double systolic;
  final double diastolic;
  final int count;

  _BpPoint({
    required this.x,
    required this.label,
    required this.summaryText,
    required this.systolic,
    required this.diastolic,
    required this.count,
  });
}

class _GluPoint {
  final double x;
  final String label;
  final String summaryText;
  final double glucose;
  final int count;
  final Color dotColor;

  _GluPoint({
    required this.x,
    required this.label,
    required this.summaryText,
    required this.glucose,
    required this.count,
    required this.dotColor,
  });
}