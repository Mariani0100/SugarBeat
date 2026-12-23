import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/app_strings.dart';

class LanguageProvider extends ChangeNotifier {
  String _languageCode = 'en'; // 'en' or 'ms'

  String get languageCode => _languageCode;
  bool get isMalay => _languageCode == 'ms';

  LanguageProvider() {
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    _languageCode = prefs.getString('app_language') ?? 'en';
    notifyListeners();
  }

  Future<void> toggleLanguage(bool toMalay) async {
    _languageCode = toMalay ? 'ms' : 'en';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_language', _languageCode);
    notifyListeners();
  }

  String tr(String key) => AppStrings.get(key, _languageCode);
}