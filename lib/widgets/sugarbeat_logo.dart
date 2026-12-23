import 'package:flutter/material.dart';

class SugarBeatLogo extends StatelessWidget {
  final double size;
  final bool showWordmark;
  final bool lightText;

  const SugarBeatLogo({
    super.key,
    this.size = 96,
    this.showWordmark = true,
    this.lightText = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool useLight = lightText || isDark;

    final String logoAsset = isDark
        ? 'assets/icon/app_icon_dark.png'
        : 'assets/icon/app_icon.png';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: Transform.scale(
            scale: isDark ? 1.25 : 1.0,
            child: Image.asset(
              logoAsset,
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF14103B)
                      : const Color(0xFFF3F4F8),
                  borderRadius: BorderRadius.circular(size * 0.2),
                  border: Border.all(
                    color: (isDark ? Colors.white : const Color(0xFF17105C))
                        .withOpacity(0.12),
                  ),
                ),
                child: Icon(
                  Icons.favorite_rounded,
                  size: size * 0.5,
                  color: const Color(0xFFE83B83),
                ),
              ),
            ),
          ),
        ),
        if (showWordmark) ...[
          SizedBox(height: size * 0.08),
          Text(
            'SugarBeat',
            style: TextStyle(
              fontSize: (size * 0.28).clamp(16.0, 32.0),
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: useLight ? Colors.white : const Color(0xFF17105C),
            ),
          ),
          SizedBox(height: size * 0.03),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: size * 0.14,
                height: 1.2,
                color: useLight ? Colors.white38 : const Color(0xFF94A3B8),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  'Your Health. Your Rhythm.',
                  style: TextStyle(
                    fontSize: (size * 0.105).clamp(10.0, 14.0),
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w600,
                    color: useLight
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
              Container(
                width: size * 0.14,
                height: 1.2,
                color: useLight ? Colors.white38 : const Color(0xFF94A3B8),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
