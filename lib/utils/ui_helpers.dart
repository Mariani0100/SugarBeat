import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shimmer/shimmer.dart';

class UIHelpers {
  // =========================================================================
  // 1. NEW SUGARBEAT 6-COLOR PALETTE SYSTEM
  //    Clean White (#FFFFFF, 55%) · Deep Navy (#17105C, 20%)
  //    Rose Pink (#E83B83, 12%)   · Soft Grey (#F3F4F8, 6%)
  //    Coral Red (#E7474F, 5%)    · Purple (#7620B5, 2%)
  // =========================================================================
  static const Color cleanWhite = Color(0xFFFFFFFF);
  static const Color deepNavy = Color(0xFF17105C);
  static const Color rosePink = Color(0xFFE83B83);
  static const Color coralRed = Color(0xFFE7474F);
  static const Color softGrey = Color(0xFFF3F4F8);
  static const Color brandPurple = Color(0xFF7620B5);

  // Primary & Secondary Semantic Tokens
  static const Color brandBlue = deepNavy;
  static const Color brandBlueDark = Color(0xFF100A42);
  static const Color brandTeal = rosePink;
  static const Color brandTealLight = Color(0xFFF266A0);

  // Secondary Highlights & Decorative Purple (2%)
  static const Color accentPurple = brandPurple;
  static const Color accentPink = rosePink;
  static const Color accentLavenderBg = Color(0xFFF3ECFA);
  static const Color accentLavenderFg = brandPurple;

  // Compatibility Aliases
  static const Color sugarBeatPurpleDark = Color(0xFF0E0938);
  static const Color sugarBeatPurpleDeep = deepNavy;
  static const Color sugarBeatPrimary = deepNavy;
  static const Color sugarBeatPrimaryLight = Color(0xFF2B2182);
  static const Color sugarBeatMagenta = rosePink;
  static const Color sugarBeatPink = Color(0xFFF266A0);
  static const Color sugarBeatBloodRed = coralRed;
  static const Color sugarBeatBloodDark = Color(0xFFC82E36);

  static const Color clinicalNavyDark = Color(0xFF100A42);
  static const Color clinicalNavy = deepNavy;
  static const Color clinicalNavyLight = Color(0xFF2B2182);
  static const Color clinicalTeal = brandPurple;
  static const Color clinicalSky = rosePink;
  static const Color primaryIndigo = deepNavy;

  // Clean White Background & Soft Grey Surface Tokens
  static const Color sugarBeatCanvas = cleanWhite;
  static const Color sugarBeatSurface = softGrey;
  static const Color sugarBeatBorder = Color(0xFFE2E4EC);
  static const Color sugarBeatTextDark = deepNavy;
  static const Color sugarBeatTextSub = Color(0xFF5A567E);
  static const Color sugarBeatTextMuted = Color(0xFF6B688A);

  static const Color lightBlueCanvas = cleanWhite;
  static const Color lightBlueSurface = softGrey;
  static const Color lightBlueBorder = Color(0xFFE2E4EC);
  static const Color lightBlueTextDark = deepNavy;
  static const Color lightBlueTextSub = Color(0xFF5A567E);
  static const Color navBackground = cleanWhite;
  static const Color backgroundGray = cleanWhite;

  // Vitals Metric Tones
  static const Color vitalBpRose = rosePink;
  static const Color vitalGlucoseSky = deepNavy;

  // Medical Alert Tiers (Coral Red for high alerts & glucose warnings)
  static const Color successGreen = Color(0xFF0F9D7A);
  static const Color warningOrange = Color(0xFFF59E0B);
  static const Color dangerRed = coralRed;

  // Neutral Typography
  static const Color textDark = deepNavy;
  static const Color textSecondary = Color(0xFF4B476B);
  static const Color textLight = Color(0xFF6E6B8A);

  // Pastel Pill / Icon Surfaces
  static const Color pastelPink = Color(0xFFFDEBF3);
  static const Color pastelBlue = Color(0xFFECEAF7);
  static const Color pastelGreen = Color(0xFFE6F7F2);
  static const Color pastelOrange = Color(0xFFFFF4E5);
  static const Color pastelLavender = Color(0xFFF3EBFA);

  // Deep Navy Header & Navigation Gradients
  static const LinearGradient heroBannerGradient = LinearGradient(
    colors: [
      Color(0xFF17105C),
      Color(0xFF211878),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient bottomNavGradient = LinearGradient(
    colors: [
      Color(0xFF17105C),
      Color(0xFF211878),
    ],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  // Rose Pink Floating Action Accent
  static const LinearGradient sugarBeatLogoGradient = LinearGradient(
    colors: [
      rosePink,
      Color(0xFFD12870),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient vitaHeaderGradient = heroBannerGradient;

  // =========================================================================
  // 2. ADAPTIVE LIGHT / DARK THEME TOKENS
  // =========================================================================
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static SystemUiOverlayStyle statusBarStyle(BuildContext context) =>
      isDark(context) ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

  // Main Page Backgrounds (Clean White in Light, Midnight Navy in Dark)
  static Color bg(BuildContext context) =>
      isDark(context) ? const Color(0xFF0B0826) : cleanWhite;

  // Card & Section Surfaces (Soft Grey #F3F4F8 in Light, Deep Navy Card in Dark)
  static Color cardBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF14103B) : softGrey;

  // Header & Bar Colors
  static Color headerBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF100C33) : softGrey;

  static Color headerFg(BuildContext context) =>
      isDark(context) ? cleanWhite : deepNavy;

  static Color headerSubFg(BuildContext context) =>
      isDark(context) ? const Color(0xFFC4BFE6) : const Color(0xFF5A567E);

  static Color headerBorderColor(BuildContext context) =>
      isDark(context) ? const Color(0xFF251E5E) : const Color(0xFFE2E4EC);

  static Color navBarBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF100C33) : cleanWhite;

  // Text Colors
  static Color textMain(BuildContext context) =>
      isDark(context) ? cleanWhite : deepNavy;

  static Color textMuted(BuildContext context) =>
      isDark(context) ? const Color(0xFFA9A4CC) : textLight;

  static Color primaryAdaptive(BuildContext context) =>
      isDark(context) ? cleanWhite : deepNavy;

  static Color secondaryAdaptive(BuildContext context) =>
      isDark(context) ? const Color(0xFFF46AA3) : rosePink;

  static Color accentPurpleAdaptive(BuildContext context) =>
      isDark(context) ? const Color(0xFFB47AE6) : brandPurple;

  // Inputs & Borders (Clean White inside Soft Grey cards for crisp contrast)
  static Color inputBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF1B164A) : cleanWhite;

  static Color inputBorderColor(BuildContext context) =>
      isDark(context) ? const Color(0xFF2D2570) : const Color(0xFFDCDFE9);

  static LinearGradient headerGradient(BuildContext context) => isDark(context)
      ? const LinearGradient(
    colors: [Color(0xFF100C33), Color(0xFF1B1554)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  )
      : heroBannerGradient;

  // =========================================================================
  // 3. CLINICAL TYPOGRAPHY & TABULAR NUMERAL HELPERS
  // =========================================================================
  static TextStyle clinicalMonoStyle({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
      letterSpacing: -0.2,
    );
  }

  static TextStyle vitalsNumberStyle({
    required BuildContext context,
    double fontSize = 28,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      color: textMain(context),
      fontFeatures: const [FontFeature.tabularFigures()],
      letterSpacing: -0.8,
    );
  }

  // =========================================================================
  // 4. SOFT GREY CARD & PILL DECORATORS
  // =========================================================================
  static BoxDecoration clinicalCardDecoration(
      BuildContext context, {
        Color? borderColor,
        Color? backgroundColor,
        double borderRadius = 20.0,
      }) {
    final dark = isDark(context);
    return BoxDecoration(
      color: backgroundColor ?? cardBg(context),
      borderRadius: BorderRadius.circular(borderRadius),
      border: borderColor != null
          ? Border.all(color: borderColor, width: 1.2)
          : Border.all(
        color: dark
            ? const Color(0xFF251E5E)
            : const Color(0xFFE6E8F0),
        width: 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: dark
              ? Colors.black.withOpacity(0.28)
              : deepNavy.withOpacity(0.04),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  static Widget buildClinicalBadge({
    required String text,
    required Color color,
    Color? backgroundColor,
    double fontSize = 10.5,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.15,
        ),
      ),
    );
  }

  // =========================================================================
  // 5. SNACKBARS & CONFIRMATION DIALOGS
  // =========================================================================
  static void showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: cleanWhite, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: cleanWhite,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: coralRed,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(14),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  static void showSuccess(BuildContext context, String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_outline_rounded,
                color: cleanWhite, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: cleanWhite,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: successGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(14),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  static Future<bool?> showConfirmationDialog(
      BuildContext context, {
        required String title,
        required String content,
      }) {
    final dark = isDark(context);
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: dark ? const Color(0xFF14103B) : cleanWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: inputBorderColor(context)),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        title: Row(
          children: [
            Icon(
              Icons.help_outline_rounded,
              color: dark ? rosePink : deepNavy,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: dark ? cleanWhite : deepNavy,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          content,
          style: TextStyle(
            fontSize: 13.5,
            color: dark ? const Color(0xFFC4BFE6) : textSecondary,
            height: 1.45,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        actions: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: dark ? Colors.white70 : textSecondary,
              side: BorderSide(color: inputBorderColor(context)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: deepNavy,
              foregroundColor: cleanWhite,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirm',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // 6. MODERN SKELETON LOADER
  // =========================================================================
  static Widget buildSkeleton({
    required double width,
    required double height,
    double borderRadius = 16,
  }) {
    return Builder(
      builder: (context) {
        final dark = isDark(context);
        return Shimmer.fromColors(
          baseColor: dark ? const Color(0xFF19144A) : const Color(0xFFE7E9F2),
          highlightColor:
          dark ? const Color(0xFF261F69) : const Color(0xFFF7F8FC),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF14103B) : softGrey,
              borderRadius: BorderRadius.circular(borderRadius),
            ),
          ),
        );
      },
    );
  }
}

class HeaderClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, size.height);
    path.lineTo(size.width, size.height);
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}