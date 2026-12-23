import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';
import '../widgets/medication_reminder_dialog.dart';
import 'dashboard_screen.dart';
import 'trend_charts_screen.dart';
import 'medications_screen.dart';
import 'log_health_data_screen.dart';
import 'profile_screen.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  int _currentIndex = 0;
  StreamSubscription<MedicationReminderTapPayload>? _medTapSub;
  bool _isShowingReminderDialog = false;

  @override
  void initState() {
    super.initState();
    _medTapSub = NotificationService().medicationTapStream.listen((payload) {
      _openReminderPopup(payload);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = NotificationService().consumePendingMedicationTap();
      if (pending != null) {
        _openReminderPopup(pending);
      }
    });
  }

  @override
  void dispose() {
    _medTapSub?.cancel();
    super.dispose();
  }

  Future<void> _openReminderPopup(MedicationReminderTapPayload payload) async {
    if (!mounted || _isShowingReminderDialog) return;
    _isShowingReminderDialog = true;
    try {
      await MedicationReminderDialog.showFromPayload(context, payload);
    } finally {
      _isShowingReminderDialog = false;
    }
  }

  void _navigateToTab(int index) {
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final dark = UIHelpers.isDark(context);

    final barGradient = dark
        ? const LinearGradient(
      colors: [Color(0xFF14103B), Color(0xFF1E1757)],
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    )
        : UIHelpers.bottomNavGradient;

    return Scaffold(
      backgroundColor: UIHelpers.bg(context),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(
            onNavigateToMeds: () => _navigateToTab(2),
          ),
          const TrendChartsScreen(),
          const MedicationsScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        color: UIHelpers.bg(context),
        padding: const EdgeInsets.only(bottom: 12),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 80,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                // 1. FLOATING DEEP NAVY CAPSULE BAR
                Positioned(
                  bottom: 0,
                  left: 14,
                  right: 14,
                  child: Container(
                    height: 62,
                    decoration: BoxDecoration(
                      gradient: barGradient,
                      borderRadius: BorderRadius.circular(36),
                      border: dark
                          ? Border.all(
                        color: const Color(0xFF2D2570),
                        width: 1.0,
                      )
                          : null,
                      boxShadow: [
                        BoxShadow(
                          color: UIHelpers.deepNavy
                              .withValues(alpha: dark ? 0.45 : 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Expanded(
                          child: _buildNavItem(
                            icon: Icons.home_outlined,
                            activeIcon: Icons.home_rounded,
                            label: lang.tr('nav_home'),
                            index: 0,
                          ),
                        ),
                        Expanded(
                          child: _buildNavItem(
                            icon: Icons.bar_chart_rounded,
                            activeIcon: Icons.bar_chart_rounded,
                            label: lang.tr('nav_trends'),
                            index: 1,
                          ),
                        ),
                        const SizedBox(width: 60),
                        Expanded(
                          child: _buildMedsNavItem(
                            label: lang.tr('nav_meds'),
                            index: 2,
                          ),
                        ),
                        Expanded(
                          child: _buildNavItem(
                            icon: Icons.person_outline_rounded,
                            activeIcon: Icons.person_rounded,
                            label: lang.tr('nav_profile'),
                            index: 3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 2. PROTRUDING CIRCULAR ROSE PINK "+" BUTTON WITH WHITE HALO RING
                Positioned(
                  top: 0,
                  child: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const LogHealthDataScreen(),
                        ),
                      );
                    },
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: dark
                              ? const Color(0xFF0B0826)
                              : UIHelpers.cleanWhite,
                          width: 3.5,
                        ),
                        gradient: UIHelpers.sugarBeatLogoGradient,
                        boxShadow: [
                          BoxShadow(
                            color: UIHelpers.rosePink
                                .withValues(alpha: dark ? 0.45 : 0.35),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.add_rounded,
                          color: UIHelpers.cleanWhite,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
  }) {
    final isSelected = _currentIndex == index;
    final iconColor =
    isSelected ? UIHelpers.rosePink : Colors.white.withValues(alpha: 0.68);
    final labelColor =
    isSelected ? UIHelpers.cleanWhite : Colors.white.withValues(alpha: 0.68);

    return InkWell(
      onTap: () => _navigateToTab(index),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSelected ? activeIcon : icon,
            color: iconColor,
            size: isSelected ? 24 : 22,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: labelColor,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              fontSize: 10.5,
              letterSpacing: 0.1,
            ),
          ),
          if (isSelected) ...[
            const SizedBox(height: 2),
            Container(
              width: 14,
              height: 2.5,
              decoration: BoxDecoration(
                color: UIHelpers.rosePink,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMedsNavItem({
    required String label,
    required int index,
  }) {
    final isSelected = _currentIndex == index;
    final iconColor =
    isSelected ? UIHelpers.rosePink : Colors.white.withValues(alpha: 0.68);
    final labelColor =
    isSelected ? UIHelpers.cleanWhite : Colors.white.withValues(alpha: 0.68);

    return InkWell(
      onTap: () => _navigateToTab(index),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          _CapsulePillIcon(
            size: isSelected ? 22 : 20,
            color: iconColor,
            isActive: isSelected,
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: labelColor,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              fontSize: 10.5,
              letterSpacing: 0.1,
            ),
          ),
          if (isSelected) ...[
            const SizedBox(height: 2),
            Container(
              width: 14,
              height: 2.5,
              decoration: BoxDecoration(
                color: UIHelpers.rosePink,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Custom tilted pill/capsule outline icon for Medications tab
class _CapsulePillIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool isActive;

  const _CapsulePillIcon({
    required this.size,
    required this.color,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CapsulePillPainter(color: color, isActive: isActive),
      ),
    );
  }
}

class _CapsulePillPainter extends CustomPainter {
  final Color color;
  final bool isActive;

  _CapsulePillPainter({required this.color, required this.isActive});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-math.pi / 4);

    final length = size.width * 0.96;
    final thickness = size.width * 0.48;
    final radius = Radius.circular(thickness / 2);

    final capsuleRect = Rect.fromCenter(
      center: Offset.zero,
      width: length,
      height: thickness,
    );
    final capsuleRRect = RRect.fromRectAndRadius(capsuleRect, radius);

    if (isActive) {
      canvas.save();
      canvas.clipRRect(capsuleRRect);
      final fillPaint = Paint()
        ..color = color.withValues(alpha: 0.32)
        ..style = PaintingStyle.fill;
      canvas.drawRect(
        Rect.fromLTRB(-length / 2, -thickness / 2, 0, thickness / 2),
        fillPaint,
      );
      canvas.restore();
    }

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = isActive ? 2.1 : 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawRRect(capsuleRRect, strokePaint);

    canvas.drawLine(
      Offset(0, -thickness / 2),
      Offset(0, thickness / 2),
      strokePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CapsulePillPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isActive != isActive;
}