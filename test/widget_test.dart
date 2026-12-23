import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chronic_care_app/providers/language_provider.dart';
import 'package:chronic_care_app/widgets/sugarbeat_logo.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SugarBeatLogo Widget Tests', () {
    testWidgets('renders SugarBeat wordmark in Light theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: const Scaffold(
            body: Center(
              child: SugarBeatLogo(size: 96, showWordmark: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SugarBeat'), findsOneWidget);
      expect(find.text('Your Health. Your Rhythm.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders SugarBeat wordmark in Dark theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: Center(
              child: SugarBeatLogo(size: 96, showWordmark: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SugarBeat'), findsOneWidget);
      expect(find.text('Your Health. Your Rhythm.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides wordmark when showWordmark is false', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SugarBeatLogo(size: 64, showWordmark: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SugarBeat'), findsNothing);
      expect(find.text('Your Health. Your Rhythm.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('LanguageProvider & AppStrings Widget Tests', () {
    testWidgets('toggles between English and Bahasa Melayu labels', (tester) async {
      final langProvider = LanguageProvider();

      await tester.pumpWidget(
        ChangeNotifierProvider<LanguageProvider>.value(
          value: langProvider,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer<LanguageProvider>(
                builder: (context, lang, _) => Column(
                  children: [
                    Text(lang.tr('risk_high')),
                    ElevatedButton(
                      onPressed: () => lang.toggleLanguage(!lang.isMalay),
                      child: const Text('Toggle'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('High Risk'), findsOneWidget);
      expect(find.text('Risiko Tinggi'), findsNothing);

      await tester.tap(find.text('Toggle'));
      await tester.pumpAndSettle();

      expect(find.text('Risiko Tinggi'), findsOneWidget);
      expect(find.text('High Risk'), findsNothing);

      await tester.tap(find.text('Toggle'));
      await tester.pumpAndSettle();

      expect(find.text('High Risk'), findsOneWidget);
    });
  });
}
