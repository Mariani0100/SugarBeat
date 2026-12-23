import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'screens/splash_screen.dart';
import 'services/notification_service.dart';
import 'providers/language_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/user_provider.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (message.notification == null && message.data.isNotEmpty) {
    await NotificationService().initialize(isBackground: true);
    await NotificationService().showInstantNotification(
      title: message.data['title'] ?? 'SugarBeat Alert',
      body: message.data['body'] ?? 'You have a new health notification.',
      isHighPriority: true,
    );
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("--> [DEBUG] Warning: Could not load .env file: $e");
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    NotificationService().initialize();
  } catch (e) {
    debugPrint("--> [DEBUG] Firebase error: $e");
  }

  runApp(const SugarBeatApp());
}

class SugarBeatApp extends StatelessWidget {
  const SugarBeatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => UserProvider()),
      ],
      builder: (context, child) {
        final themeProvider = context.watch<ThemeProvider>();

        return MaterialApp(
          title: 'SugarBeat',
          debugShowCheckedModeBanner: false,
          themeMode: themeProvider.themeMode,

          // LIGHT THEME: Clean White (#FFFFFF) + Deep Navy (#17105C) + Rose Pink (#E83B83) + Soft Grey (#F3F4F8)
          theme: ThemeData(
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFFFFFFF),
            cardColor: const Color(0xFFF3F4F8),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF17105C),
              primary: const Color(0xFF17105C),
              onPrimary: const Color(0xFFFFFFFF),
              secondary: const Color(0xFFE83B83),
              onSecondary: const Color(0xFFFFFFFF),
              tertiary: const Color(0xFF7620B5),
              error: const Color(0xFFE7474F),
              surface: const Color(0xFFF3F4F8),
              onSurface: const Color(0xFF17105C),
              brightness: Brightness.light,
            ),
            useMaterial3: true,
          ),

          // DARK THEME: Deep Midnight Navy Palette
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF0B0826),
            cardColor: const Color(0xFF14103B),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF17105C),
              primary: const Color(0xFFE83B83),
              onPrimary: const Color(0xFFFFFFFF),
              secondary: const Color(0xFFE83B83),
              onSecondary: const Color(0xFFFFFFFF),
              tertiary: const Color(0xFF7620B5),
              error: const Color(0xFFE7474F),
              surface: const Color(0xFF14103B),
              onSurface: const Color(0xFFFFFFFF),
              brightness: Brightness.dark,
            ),
            useMaterial3: true,
          ),

          home: const SplashScreen(),
        );
      },
    );
  }
}