import 'dart:async';

import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/repositories/preferences_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalPreferencesRepository implements PreferencesRepository {
  static const _keyOnboarding = 'pref_onboarding_completed';
  static const _keyTheme = 'pref_theme_mode';
  static const _keyCurrencyCode = 'pref_currency_code';
  static const _keyCurrencySymbol = 'pref_currency_symbol';
  static const _keyUserName = 'pref_user_name';
  static const _keyDateFormat = 'pref_date_format';
  static const _keyLocaleCode = 'pref_locale_code';
  static const _keyStorageAck = 'pref_storage_ack';
  static const keySchemaVersion = 'bookkeeping_schema_version';
  static const int currentSchemaVersion = 1;

  final SharedPreferences _prefs;
  final _controller = StreamController<UserPreferences>.broadcast();

  LocalPreferencesRepository(this._prefs);

  int get schemaVersion =>
      _prefs.getInt(keySchemaVersion) ?? currentSchemaVersion;

  Future<void> _ensureSchemaVersion() async {
    if (!_prefs.containsKey(keySchemaVersion)) {
      await _prefs.setInt(keySchemaVersion, currentSchemaVersion);
    }
  }

  UserPreferences _current() {
    final onboarding = _prefs.getBool(_keyOnboarding) ?? false;
    final themeIndex = _prefs.getInt(_keyTheme) ?? 0;
    final theme = AppThemePreference
        .values[themeIndex.clamp(0, AppThemePreference.values.length - 1)];
    final code = _prefs.getString(_keyCurrencyCode) ?? 'USD';
    final symbol = _prefs.getString(_keyCurrencySymbol) ?? '\$';
    final name = _prefs.getString(_keyUserName) ?? 'User';
    final dateFormatIndex = _prefs.getInt(_keyDateFormat) ?? 0;
    final dateFormat =
        AppDateFormatPreference.values[dateFormatIndex.clamp(
          0,
          AppDateFormatPreference.values.length - 1,
        )];
    final localeCode = _prefs.getString(_keyLocaleCode) ?? 'en';
    final storageAck = _prefs.getBool(_keyStorageAck) ?? false;

    return UserPreferences(
      hasCompletedOnboarding: onboarding,
      themePreference: theme,
      currencyCode: code,
      currencySymbol: symbol,
      userName: name,
      dateFormatPreference: dateFormat,
      localeCode: localeCode,
      localStoragePermissionAcknowledged: storageAck,
    );
  }

  void _notify() {
    _controller.add(_current());
  }

  @override
  Future<UserPreferences> getPreferences() async {
    await _ensureSchemaVersion();
    return _current();
  }

  @override
  Future<void> savePreferences(UserPreferences preferences) async {
    await _ensureSchemaVersion();
    await _prefs.setBool(_keyOnboarding, preferences.hasCompletedOnboarding);
    await _prefs.setInt(_keyTheme, preferences.themePreference.index);
    await _prefs.setString(_keyCurrencyCode, preferences.currencyCode);
    await _prefs.setString(_keyCurrencySymbol, preferences.currencySymbol);
    await _prefs.setString(_keyUserName, preferences.userName);
    await _prefs.setInt(_keyDateFormat, preferences.dateFormatPreference.index);
    await _prefs.setString(_keyLocaleCode, preferences.localeCode);
    await _prefs.setBool(
      _keyStorageAck,
      preferences.localStoragePermissionAcknowledged,
    );
    _notify();
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    await _ensureSchemaVersion();
    await _prefs.setBool(_keyOnboarding, completed);
    _notify();
  }

  @override
  Future<void> setThemePreference(AppThemePreference theme) async {
    await _ensureSchemaVersion();
    await _prefs.setInt(_keyTheme, theme.index);
    _notify();
  }

  @override
  Future<void> setCurrency(String code, String symbol) async {
    await _ensureSchemaVersion();
    await _prefs.setString(_keyCurrencyCode, code);
    await _prefs.setString(_keyCurrencySymbol, symbol);
    _notify();
  }

  @override
  Future<void> setUserName(String name) async {
    await _ensureSchemaVersion();
    await _prefs.setString(_keyUserName, name);
    _notify();
  }

  @override
  Future<void> setDateFormat(AppDateFormatPreference format) async {
    await _ensureSchemaVersion();
    await _prefs.setInt(_keyDateFormat, format.index);
    _notify();
  }

  @override
  Future<void> setLocaleCode(String code) async {
    await _ensureSchemaVersion();
    await _prefs.setString(_keyLocaleCode, code);
    _notify();
  }

  @override
  Future<void> setStoragePermissionAcknowledged(bool acknowledged) async {
    await _ensureSchemaVersion();
    await _prefs.setBool(_keyStorageAck, acknowledged);
    _notify();
  }

  @override
  Future<void> clearAllData() async {
    await _prefs.clear();
    await _prefs.setInt(keySchemaVersion, currentSchemaVersion);
    _notify();
  }

  @override
  Stream<UserPreferences> watchPreferences() {
    return _controller.stream;
  }
}
