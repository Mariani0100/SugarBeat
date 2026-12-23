import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider extends ChangeNotifier {
  bool _isDarkMode = false;

  bool get isDarkMode => _isDarkMode;
  ThemeMode get themeMode => _isDarkMode ? ThemeMode.dark : ThemeMode.light;

  ThemeProvider() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool('app_dark_mode') ?? false;
    notifyListeners();
  }

  Future<void> toggleTheme(bool toDark) async {
    _isDarkMode = toDark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('app_dark_mode', _isDarkMode);
    notifyListeners();
  }
}