/// Lightweight EN / SW locale controller for Shule Altra mobile.
///
/// Mirrors the web dashboard's `DashboardLocaleProvider`: defaults to Swahili
/// (`sw`) — the language guardians and staff actually speak — and lets
/// administrators toggle cleanly between Swahili and English (`en`) so no
/// screen ever mixes two languages. The choice persists per device.
library;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLocale { en, sw }

class LocaleController extends ChangeNotifier {
  LocaleController({
    AppLocale initial = AppLocale.sw,
    this.persist = true,
  }) : _locale = initial;

  static const String _prefKey = 'shule_mobile_locale';

  final bool persist;
  AppLocale _locale;

  AppLocale get locale => _locale;
  bool get isSwahili => _locale == AppLocale.sw;
  String get code => _locale == AppLocale.sw ? 'SW' : 'EN';

  Future<void> load() async {
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == 'sw' && _locale != AppLocale.sw) {
        _locale = AppLocale.sw;
        notifyListeners();
      } else if (raw == 'en' && _locale != AppLocale.en) {
        _locale = AppLocale.en;
        notifyListeners();
      }
    } catch (_) {
      // Safe fallback when storage is unavailable (e.g. widget tests).
    }
  }

  void setLocale(AppLocale next) {
    if (_locale == next) return;
    _locale = next;
    notifyListeners();
    if (persist) {
      _save(next);
    }
  }

  void toggle() => setLocale(_locale == AppLocale.en ? AppLocale.sw : AppLocale.en);

  Future<void> _save(AppLocale value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, value == AppLocale.sw ? 'sw' : 'en');
    } catch (_) {
      // Ignore persistence errors.
    }
  }
}

class ShuleLocaleScope extends InheritedNotifier<LocaleController> {
  const ShuleLocaleScope({
    super.key,
    required LocaleController controller,
    required super.child,
  }) : super(notifier: controller);

  static LocaleController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ShuleLocaleScope>()?.notifier;
  }

  static bool isSwahiliOf(BuildContext context) {
    return maybeOf(context)?.isSwahili ?? false;
  }
}
