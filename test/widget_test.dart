import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chronic_care_app/widgets/sugarbeat_logo.dart';
import 'package:chronic_care_app/providers/language_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('SugarBeatLogo renders wordmark correctly', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SugarBeatLogo(size: 80, showWordmark: true),
        ),
      ),
    );
    expect(find.text('SugarBeat'), findsOneWidget);
    expect(find.text('Your Health. Your Rhythm.'), findsOneWidget);
  });

  testWidgets('SugarBeatLogo hides wordmark when requested', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SugarBeatLogo(size: 50, showWordmark: false),
        ),
      ),
    );
    expect(find.text('SugarBeat'), findsNothing);
  });

  testWidgets('LanguageProvider toggles strings correctly', (WidgetTester tester) async {
    final langProvider = LanguageProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<LanguageProvider>.value(
        value: langProvider,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              final lang = context.watch<LanguageProvider>();
              return Text(lang.tr('login'));
            },
          ),
        ),
      ),
    );
    expect(find.text('Login'), findsOneWidget);
    await langProvider.toggleLanguage(true);
    await tester.pump();
    expect(find.text('Log Masuk'), findsOneWidget);
  });
}