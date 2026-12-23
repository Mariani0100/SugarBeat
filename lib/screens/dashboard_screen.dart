import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/health_record_model.dart';
import '../models/medication_model.dart';
import '../models/notification_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/clinical_risk_engine.dart';
import '../services/education_service.dart';
import '../services/health_data_service.dart';
import '../services/medication_service.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';
import 'educational_hub_screen.dart';
import 'notifications_screen.dart';
import 'risk_analysis_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback onNavigateToMeds;
  const DashboardScreen({super.key, required this.onNavigateToMeds});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final HealthDataService _healthDataService = HealthDataService();
  final MedicationService _medService = MedicationService();
  final NotificationService _notiService = NotificationService();
  String _lastAutoSkipKey = '';

  @override
  void initState() {
    super.initState();
    _triggerAutoSync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userProv = context.watch<UserProvider>();
    final key =
        '${userProv.isHypertensionActive}_${userProv.isDiabetesActive}';
    if (key != _lastAutoSkipKey && userProv.user != null) {
      _lastAutoSkipKey = key;
      _medService.autoSkipOverdueDoses(
        isHypertensionActive: userProv.isHypertensionActive,
        isDiabetesActive: userProv.isDiabetesActive,
      );
    }
  }

  void _triggerAutoSync() async {
    final count = await _healthDataService.syncPendingOfflineRecords();
    if (count > 0 && mounted) {
      final isMalay = context.read<LanguageProvider>().isMalay;
      UIHelpers.showSuccess(
        context,
        isMalay
            ? '$count rekod luar talian telah diselaraskan ke pangkalan data.'
            : 'Synchronized $count offline record(s) to clinical database.',
      );
    }
  }

  Widget _buildAvatar(String? url, String initial) {
    Widget photo;
    if (url != null && url.isNotEmpty) {
      if (url.startsWith('data:image')) {
        try {
          final bytes = base64Decode(url.split(',').last);
          photo = ClipOval(
            child: Image.memory(
              bytes,
              width: 50,
              height: 50,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _initialCircle(initial),
            ),
          );
        } catch (_) {
          photo = _initialCircle(initial);
        }
      } else {
        photo = ClipOval(
          child: Image.network(
            url,
            width: 50,
            height: 50,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _initialCircle(initial),
          ),
        );
      }
    } else {
      photo = _initialCircle(initial);
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 54,
          height: 54,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.85),
              width: 2.2,
            ),
          ),
          child: photo,
        ),
        Positioned(
          top: -1,
          right: -1,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: UIHelpers.brandPurple,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: const Center(
              child: Icon(
                Icons.favorite_rounded,
                size: 9,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _initialCircle(String initial) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.20),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 21,
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
      BuildContext context,
      String title, {
        String? actionLabel,
        VoidCallback? onActionTap,
      }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 2, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: UIHelpers.primaryAdaptive(context),
              letterSpacing: -0.2,
            ),
          ),
          if (actionLabel != null && onActionTap != null)
            InkWell(
              onTap: onActionTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  actionLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: UIHelpers.secondaryAdaptive(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _conditionSummary(UserProvider userProv, bool isMalay) {
    if (userProv.isBothActive) {
      return isMalay ? 'Hipertensi & Diabetes' : 'Hypertension & Diabetes';
    }
    if (userProv.isHypertensionActive) {
      return isMalay ? 'Hipertensi' : 'Hypertension';
    }
    if (userProv.isDiabetesActive) {
      return 'Diabetes';
    }
    return isMalay ? 'Profil Kesihatan' : 'Health Profile';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final bool showBp = userProv.isHypertensionActive;
    final bool showGlucose = userProv.isDiabetesActive;
    final String? photoUrl = userProv.user?.profilePictureUrl;

    final activeConditions = userProv.activeConditions.isNotEmpty
        ? userProv.activeConditions
        : ['Hypertension', 'Diabetes'];
    final previewArticles =
    EducationService.getArticlesForUser(activeConditions);
    final topArticle =
    previewArticles.isNotEmpty ? previewArticles.first : null;

    final String subtitleText = userProv.hasLinkedDoctor
        ? '${userProv.linkedDoctorName ?? ''}${userProv.linkedClinicName != null && userProv.linkedClinicName!.isNotEmpty ? ' • ${userProv.linkedClinicName}' : ''}'
        : _conditionSummary(userProv, isMalay);

    final String todayDateLabel =
    DateFormat('EEEE, d MMMM yyyy').format(DateTime.now());

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: StreamBuilder<List<HealthRecordModel>>(
          stream: _healthDataService.streamHealthRecords(descending: true),
          builder: (context, snapshot) {
            final allRecords = snapshot.data ?? [];
            final activeRecords = HealthDataService.filterByActiveConditions(
              allRecords,
              isHypertensionActive: showBp,
              isDiabetesActive: showGlucose,
            );

            final HealthRecordModel? latestRecord =
            activeRecords.isNotEmpty ? activeRecords.first : null;

            HealthRecordModel? latestBpRecord;
            if (showBp) {
              for (final r in activeRecords) {
                if (r.systolic != null && r.diastolic != null) {
                  latestBpRecord = r;
                  break;
                }
              }
            }

            HealthRecordModel? latestGluRecord;
            if (showGlucose) {
              for (final r in activeRecords) {
                if (r.glucoseValue != null) {
                  latestGluRecord = r;
                  break;
                }
              }
            }

            final ClinicalAssessment? assessment = latestRecord != null
                ? HealthDataService.assessForActiveConditions(
              latestRecord,
              isHypertensionActive: showBp,
              isDiabetesActive: showGlucose,
            )
                : null;

            final RiskLevel combinedRisk =
                assessment?.combinedRisk ?? RiskLevel.unknown;

            final updateTime = latestRecord != null
                ? DateFormat('h:mm a').format(latestRecord.recordTime)
                : '--:--';

            final String riskTitle;
            final List<Color> orbGradient;

            switch (combinedRisk) {
              case RiskLevel.high:
                riskTitle = isMalay ? 'Risiko Tinggi' : 'High Risk';
                orbGradient = const [
                  UIHelpers.coralRed,
                  Color(0xFFC82E36),
                ];
                break;
              case RiskLevel.moderate:
                riskTitle = isMalay ? 'Sederhana' : 'Moderate';
                orbGradient = const [
                  Color(0xFFFBBF24),
                  UIHelpers.warningOrange,
                ];
                break;
              case RiskLevel.low:
                riskTitle = isMalay ? 'Stabil' : 'Stable';
                orbGradient = const [
                  Color(0xFF10B981),
                  UIHelpers.successGreen,
                ];
                break;
              case RiskLevel.unknown:
                riskTitle = isMalay ? 'Tiada Data' : 'No Data';
                orbGradient = const [
                  UIHelpers.rosePink,
                  Color(0xFFD12870),
                ];
                break;
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ===========================================================
                  // 1. DEEP NAVY ROUNDED HERO HEADER
                  // ===========================================================
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: UIHelpers.headerGradient(context),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(28),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: UIHelpers.deepNavy
                              .withValues(alpha: dark ? 0.40 : 0.20),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(28),
                      ),
                      child: CustomPaint(
                        painter: _HeaderHexWavePainter(),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            MediaQuery.of(context).padding.top + 14,
                            16,
                            18,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // TOP ROW: Avatar + Greeting + Subtitle + Notification Bell
                              Row(
                                children: [
                                  _buildAvatar(photoUrl, userProv.initial),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          isMalay
                                              ? 'Hai ${userProv.firstName}!'
                                              : 'Hello ${userProv.firstName}!',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          subtitleText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                            color:
                                            Colors.white.withValues(alpha: 0.88),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),

                                  StreamBuilder<List<NotificationModel>>(
                                    stream: _notiService.streamNotifications(),
                                    builder: (context, notiSnap) {
                                      final hasUnread = (notiSnap.data ?? [])
                                          .any((n) => !n.notiRead);
                                      return InkWell(
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                            const NotificationsScreen(),
                                          ),
                                        ),
                                        borderRadius: BorderRadius.circular(24),
                                        child: Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color:
                                            Colors.white.withValues(alpha: 0.14),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white
                                                  .withValues(alpha: 0.24),
                                              width: 1,
                                            ),
                                          ),
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              const Icon(
                                                Icons
                                                    .notifications_none_rounded,
                                                color: Colors.white,
                                                size: 23,
                                              ),
                                              if (hasUnread)
                                                Positioned(
                                                  top: 10,
                                                  right: 11,
                                                  child: Container(
                                                    width: 8,
                                                    height: 8,
                                                    decoration: BoxDecoration(
                                                      color: UIHelpers.coralRed,
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: Colors.white,
                                                        width: 1.2,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 22),

                              // INNER WHITE ROUNDED CARD + FLOATING ORB ICON
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  InkWell(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => RiskAnalysisScreen(
                                            record: latestRecord),
                                      ),
                                    ),
                                    borderRadius: BorderRadius.circular(22),
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.fromLTRB(
                                          18, 20, 18, 16),
                                      decoration: BoxDecoration(
                                        color: dark
                                            ? const Color(0xFF14103B)
                                            : UIHelpers.cleanWhite,
                                        borderRadius: BorderRadius.circular(22),
                                        boxShadow: [
                                          BoxShadow(
                                            color:
                                            Colors.black.withValues(alpha: 0.12),
                                            blurRadius: 16,
                                            offset: const Offset(0, 6),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            riskTitle,
                                            style: TextStyle(
                                              fontSize: 30,
                                              fontWeight: FontWeight.w900,
                                              color:
                                              UIHelpers.textMain(context),
                                              letterSpacing: -0.8,
                                              height: 1.05,
                                            ),
                                          ),
                                          const SizedBox(height: 12),

                                          _buildThreeSegmentBar(
                                              combinedRisk, dark),
                                          const SizedBox(height: 12),

                                          // Updated Time Tag in Rose Pink
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: dark
                                                  ? const Color(0xFF3B122F)
                                                  : UIHelpers.pastelPink,
                                              borderRadius:
                                              BorderRadius.circular(16),
                                            ),
                                            child: Text(
                                              '${lang.tr('updated')} $updateTime',
                                              style: TextStyle(
                                                color: UIHelpers
                                                    .secondaryAdaptive(context),
                                                fontWeight: FontWeight.w800,
                                                fontSize: 11,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures()
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 12),

                                          Divider(
                                            height: 1,
                                            color: UIHelpers.inputBorderColor(
                                                context),
                                          ),
                                          const SizedBox(height: 10),

                                          Row(
                                            mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.explore_rounded,
                                                    size: 14,
                                                    color: UIHelpers
                                                        .secondaryAdaptive(
                                                        context),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    isMalay
                                                        ? 'Lihat Analisis'
                                                        : 'View Risk Analysis',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                      FontWeight.w700,
                                                      color: UIHelpers
                                                          .secondaryAdaptive(
                                                          context),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  todayDateLabel,
                                                  maxLines: 1,
                                                  overflow:
                                                  TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w500,
                                                    color: UIHelpers.textMuted(
                                                        context),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // FLOATING ORB ICON
                                  Positioned(
                                    top: -22,
                                    right: 16,
                                    child: Container(
                                      width: 58,
                                      height: 58,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          colors: orbGradient,
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.9),
                                          width: 2.5,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: orbGradient.first
                                                .withValues(alpha: 0.45),
                                            blurRadius: 16,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: const Center(
                                        child: Icon(
                                          Icons.monitor_heart_rounded,
                                          color: Colors.white,
                                          size: 28,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // ===========================================================
                  // 2. REST OF DASHBOARD ON CLEAN WHITE CANVAS WITH SOFT GREY CARDS
                  // ===========================================================
                  if (snapshot.connectionState == ConnectionState.waiting)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          UIHelpers.buildSkeleton(
                              width: double.infinity, height: 140),
                          const SizedBox(height: 14),
                          UIHelpers.buildSkeleton(
                              width: double.infinity, height: 90),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // LATEST READINGS (Side-by-side BP & Glucose Cards)
                          _buildSectionHeader(
                            context,
                            isMalay ? 'Bacaan Terkini' : 'Latest Readings',
                          ),
                          if (showBp && showGlucose)
                            Row(
                              children: [
                                Expanded(
                                  child: _buildSideBpCard(
                                    context: context,
                                    record: latestBpRecord,
                                    isMalay: isMalay,
                                    dark: dark,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildSideGlucoseCard(
                                    context: context,
                                    record: latestGluRecord,
                                    isMalay: isMalay,
                                    dark: dark,
                                  ),
                                ),
                              ],
                            )
                          else if (showBp)
                            _buildSideBpCard(
                              context: context,
                              record: latestBpRecord,
                              isMalay: isMalay,
                              dark: dark,
                            )
                          else if (showGlucose)
                              _buildSideGlucoseCard(
                                context: context,
                                record: latestGluRecord,
                                isMalay: isMalay,
                                dark: dark,
                              ),
                          const SizedBox(height: 18),

                          // MEDICATIONS TODAY
                          _buildSectionHeader(
                            context,
                            isMalay ? 'Ubat Hari Ini' : 'Medications Today',
                            actionLabel: isMalay ? 'Lihat semua' : 'See all',
                            onActionTap: widget.onNavigateToMeds,
                          ),
                          _buildNextDoseCard(
                            context: context,
                            userProv: userProv,
                            lang: lang,
                            dark: dark,
                          ),
                          const SizedBox(height: 18),

                          // PERSONALISED INSIGHT
                          _buildSectionHeader(
                            context,
                            lang.tr('personalised_insight'),
                          ),
                          InkWell(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    RiskAnalysisScreen(record: latestRecord),
                              ),
                            ),
                            borderRadius: BorderRadius.circular(22),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: UIHelpers.clinicalCardDecoration(
                                context,
                                borderRadius: 22,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: dark
                                          ? const Color(0xFF281342)
                                          : UIHelpers.pastelLavender,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Icon(
                                        Icons.auto_awesome_rounded,
                                        color: UIHelpers.accentPurpleAdaptive(
                                            context),
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          lang.tr('personalised_insight'),
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w900,
                                            color: UIHelpers.textMain(context),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          assessment?.clinicalSummary ??
                                              lang.tr('insight_preview'),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: UIHelpers.textMuted(context),
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),

                          // EDUCATIONAL HUB
                          _buildSectionHeader(
                            context,
                            isMalay ? 'Hab Pendidikan' : 'Educational Hub',
                            actionLabel: isMalay ? 'Lihat semua' : 'See all',
                            onActionTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const EducationalHubScreen(),
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const EducationalHubScreen(),
                              ),
                            ),
                            borderRadius: BorderRadius.circular(22),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: UIHelpers.clinicalCardDecoration(
                                context,
                                borderRadius: 22,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: dark
                                          ? const Color(0xFF1F1854)
                                          : UIHelpers.pastelBlue,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      topArticle?.icon ??
                                          Icons.menu_book_rounded,
                                      color: UIHelpers.primaryAdaptive(context),
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          topArticle?.title ??
                                              lang.tr('education_hub'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w900,
                                            color: UIHelpers.textMain(context),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          topArticle?.subtitle ??
                                              lang.tr('edu_sub'),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: UIHelpers.textMuted(context),
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 13,
                                    color: UIHelpers.textMuted(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildThreeSegmentBar(RiskLevel level, bool dark) {
    final isLow = level == RiskLevel.low;
    final isMod = level == RiskLevel.moderate;
    final isHigh = level == RiskLevel.high;

    return Row(
      children: [
        Expanded(
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: isLow
                  ? UIHelpers.successGreen
                  : (dark
                  ? const Color(0xFF0F3E33)
                  : const Color(0xFFA7F3D0)),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: isMod
                  ? UIHelpers.warningOrange
                  : (dark
                  ? const Color(0xFF3F3014)
                  : const Color(0xFFFDE68A)),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: isHigh
                  ? UIHelpers.coralRed
                  : (dark
                  ? const Color(0xFF45161B)
                  : const Color(0xFFFECACA)),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSideBpCard({
    required BuildContext context,
    required HealthRecordModel? record,
    required bool isMalay,
    required bool dark,
  }) {
    final int? sys = record?.systolic;
    final int? dia = record?.diastolic;

    String? stagePill;
    Color pillBg = UIHelpers.pastelPink;
    Color pillFg = UIHelpers.rosePink;

    if (sys == null || dia == null) {
      stagePill = isMalay ? 'Tiada Data' : 'No Data';
    } else if (sys >= 180 || dia >= 110) {
      stagePill = isMalay ? 'Tahap 3' : 'Stage 3';
      pillBg = const Color(0xFFFDECEC);
      pillFg = UIHelpers.coralRed;
    } else if (sys >= 160 || dia >= 100) {
      stagePill = isMalay ? 'Tahap 2' : 'Stage 2';
      pillBg = const Color(0xFFFDECEC);
      pillFg = UIHelpers.coralRed;
    } else if (sys >= 140 || dia >= 90) {
      stagePill = isMalay ? 'Tahap 1' : 'Stage 1';
      pillBg = const Color(0xFFFDECEC);
      pillFg = UIHelpers.coralRed;
    } else if (sys >= 130 || dia >= 85) {
      stagePill = isMalay ? 'Pra-HTN' : 'Pre-HTN';
      pillBg = UIHelpers.pastelOrange;
      pillFg = UIHelpers.warningOrange;
    } else if (sys >= 120 || dia >= 80) {
      stagePill = null;
    } else {
      stagePill = isMalay ? 'Optimum' : 'Optimal';
      pillBg = UIHelpers.pastelGreen;
      pillFg = UIHelpers.successGreen;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: UIHelpers.clinicalCardDecoration(
        context,
        borderRadius: 22,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF38122A) : UIHelpers.pastelPink,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                Icons.favorite_rounded,
                color: UIHelpers.secondaryAdaptive(context),
                size: 18,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isMalay ? 'Tekanan darah' : 'Blood pressure',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: UIHelpers.textMuted(context),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              (sys != null && dia != null) ? '$sys/$dia' : '--/--',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: UIHelpers.textMain(context),
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: -0.6,
              ),
            ),
          ),
          Text(
            'mmHg',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: UIHelpers.textMuted(context),
            ),
          ),
          if (stagePill != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: dark ? pillBg.withValues(alpha: 0.18) : pillBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                stagePill,
                style: TextStyle(
                  color: pillFg,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSideGlucoseCard({
    required BuildContext context,
    required HealthRecordModel? record,
    required bool isMalay,
    required bool dark,
  }) {
    final double? glu = record?.glucoseValue;
    final String type = record?.glucoseType ?? 'Before meal';

    String? targetPill;
    Color pillBg = const Color(0xFFFDECEC);
    Color pillFg = UIHelpers.coralRed;

    if (glu == null) {
      targetPill = isMalay ? 'Tiada Data' : 'No Data';
      pillBg = UIHelpers.pastelBlue;
      pillFg = UIHelpers.primaryAdaptive(context);
    } else if (glu < 3.9) {
      targetPill = isMalay ? 'Rendah <3.9' : 'Low <3.9';
      pillBg = const Color(0xFFFDECEC);
      pillFg = UIHelpers.coralRed;
    } else if (type == 'Before meal' || type == 'Fasting') {
      if (glu > 7.0) {
        targetPill = isMalay ? 'Atas sasaran' : 'Above target';
        pillBg = const Color(0xFFFDECEC);
        pillFg = UIHelpers.coralRed;
      } else {
        targetPill = null;
      }
    } else {
      if (glu > 8.5) {
        targetPill = isMalay ? 'Atas sasaran' : 'Above target';
        pillBg = const Color(0xFFFDECEC);
        pillFg = UIHelpers.coralRed;
      } else {
        targetPill = null;
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: UIHelpers.clinicalCardDecoration(
        context,
        borderRadius: 22,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1F1854) : UIHelpers.pastelBlue,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                Icons.water_drop_rounded,
                color: UIHelpers.primaryAdaptive(context),
                size: 18,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isMalay ? 'Glukosa darah' : 'Blood glucose',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: UIHelpers.textMuted(context),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              glu != null ? glu.toStringAsFixed(1) : '--',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: UIHelpers.textMain(context),
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: -0.6,
              ),
            ),
          ),
          Text(
            'mmol/L',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: UIHelpers.textMuted(context),
            ),
          ),
          if (targetPill != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: dark ? pillBg.withValues(alpha: 0.18) : pillBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                targetPill,
                style: TextStyle(
                  color: pillFg,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNextDoseCard({
    required BuildContext context,
    required UserProvider userProv,
    required LanguageProvider lang,
    required bool dark,
  }) {
    final isMalay = lang.isMalay;

    return StreamBuilder<List<MedicationModel>>(
      stream: _medService.getMedications(
        isHypertensionActive: userProv.isHypertensionActive,
        isDiabetesActive: userProv.isDiabetesActive,
      ),
      builder: (context, medsSnap) {
        final meds = medsSnap.data ?? [];

        String medTitle;
        if (meds.isNotEmpty) {
          final firstMed = meds.first;
          final dosageStr =
          firstMed.medDosage == firstMed.medDosage.roundToDouble()
              ? firstMed.medDosage.toStringAsFixed(0)
              : firstMed.medDosage.toString();
          medTitle =
          '${firstMed.medName} $dosageStr ${firstMed.medDosageUnit} • ${firstMed.medReminderTime}';
        } else {
          medTitle = isMalay ? 'Tiada ubat berjadual' : 'No scheduled meds';
        }

        return InkWell(
          onTap: widget.onNavigateToMeds,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: UIHelpers.clinicalCardDecoration(
              context,
              borderRadius: 22,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF38122A)
                        : UIHelpers.pastelPink,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      Icons.medication_outlined,
                      color: UIHelpers.secondaryAdaptive(context),
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isMalay ? 'Dos seterusnya' : 'Next dose',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: UIHelpers.textMuted(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        medTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: UIHelpers.textMain(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StreamBuilder<double>(
                  stream: _medService.getAdherenceRate(),
                  builder: (context, snap) {
                    final rate = snap.data ?? 100.0;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${rate.toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: UIHelpers.secondaryAdaptive(context),
                          ),
                        ),
                        Text(
                          lang.tr('adherence'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: UIHelpers.textMuted(context),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// --- SUBTLE GEOMETRIC HEX & WAVE PATTERN IN HERO HEADER ---
class _HeaderHexWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final hexPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    const double radius = 26;
    final double hexH = radius * math.sqrt(3);
    for (double y = -hexH; y < size.height + hexH; y += hexH) {
      final int row = (y / hexH).round();
      final double offsetX = row.isOdd ? radius * 1.5 : 0;
      for (double x = -radius; x < size.width + radius; x += radius * 3) {
        _drawHex(canvas, hexPaint, Offset(x + offsetX, y), radius);
      }
    }

    final wavePaint = Paint()
      ..color = UIHelpers.rosePink.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final path = Path()
      ..moveTo(0, size.height * 0.72)
      ..quadraticBezierTo(size.width * 0.25, size.height * 0.64,
          size.width * 0.55, size.height * 0.76)
      ..quadraticBezierTo(size.width * 0.85, size.height * 0.88,
          size.width, size.height * 0.80);
    canvas.drawPath(path, wavePaint);
  }

  void _drawHex(Canvas canvas, Paint paint, Offset c, double radius) {
    final path = Path();
    for (int i = 0; i < 6; i++) {
      final angle = (60 * i) * math.pi / 180;
      final x = c.dx + radius * math.cos(angle);
      final y = c.dy + radius * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}