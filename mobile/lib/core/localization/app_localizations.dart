import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppLocalizations {
  final Locale locale;
  Map<String, String> _localizedStrings = {};
  static final Map<String, Map<String, String>> _cache = {};

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  Future<void> load() async {
    final cached = _cache[locale.languageCode];
    if (cached != null) {
      _localizedStrings = cached;
      return;
    }
    try {
      final jsonString = await rootBundle.loadString('assets/i18n/${locale.languageCode}.json');
      final jsonMap = json.decode(jsonString) as Map<String, dynamic>;
      _localizedStrings = jsonMap.map((key, value) => MapEntry(key, value.toString()));
      _cache[locale.languageCode] = _localizedStrings;
    } catch (_) {
      try {
        final jsonString = await rootBundle.loadString('assets/i18n/en.json');
        final jsonMap = json.decode(jsonString) as Map<String, dynamic>;
        _localizedStrings = jsonMap.map((key, value) => MapEntry(key, value.toString()));
        _cache[locale.languageCode] = _localizedStrings;
      } catch (_) {
        _localizedStrings = {};
      }
    }
  }

  String translate(String key) {
    return _localizedStrings[key] ?? key;
  }
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'ml', 'hi', 'ta'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) {
    final cached = AppLocalizations._cache[locale.languageCode];
    if (cached != null) {
      final loc = AppLocalizations(locale).._localizedStrings = cached;
      return SynchronousFuture<AppLocalizations>(loc);
    }
    final localizations = AppLocalizations(locale);
    return localizations.load().then((_) => localizations);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
