import 'dart:async';

import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/repositories/preferences_repository.dart';

class FakePreferencesRepository implements PreferencesRepository {
  UserPreferences _preferences;
  final _controller = StreamController<UserPreferences>.broadcast();

  FakePreferencesRepository([this._preferences = const UserPreferences()]);

  @override
  Future<UserPreferences> getPreferences() async => _preferences;

  @override
  Future<void> savePreferences(UserPreferences preferences) async {
    _preferences = preferences;
    _controller.add(_preferences);
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    _preferences = _preferences.copyWith(hasCompletedOnboarding: completed);
    _controller.add(_preferences);
  }

  @override
  Future<void> setThemePreference(AppThemePreference theme) async {
    _preferences = _preferences.copyWith(themePreference: theme);
    _controller.add(_preferences);
  }

  @override
  Future<void> setCurrency(String code, String symbol) async {
    _preferences = _preferences.copyWith(
      currencyCode: code,
      currencySymbol: symbol,
    );
    _controller.add(_preferences);
  }

  @override
  Future<void> setUserName(String name) async {
    _preferences = _preferences.copyWith(userName: name);
    _controller.add(_preferences);
  }

  @override
  Future<void> setUserProfile({
    required String userName,
    String? email,
    String? phone,
    List<BankAccount> bankAccounts = const [],
  }) async {
    final trimmedEmail = email?.trim();
    final trimmedPhone = phone?.trim();
    _preferences = _preferences.copyWith(
      userName: userName,
      userEmail: trimmedEmail == null || trimmedEmail.isEmpty
          ? null
          : trimmedEmail,
      clearUserEmail: trimmedEmail == null || trimmedEmail.isEmpty,
      userPhone: trimmedPhone == null || trimmedPhone.isEmpty
          ? null
          : trimmedPhone,
      clearUserPhone: trimmedPhone == null || trimmedPhone.isEmpty,
      userBankAccounts: List.unmodifiable(bankAccounts),
    );
    _controller.add(_preferences);
  }

  @override
  Future<void> setDateFormat(AppDateFormatPreference format) async {
    _preferences = _preferences.copyWith(dateFormatPreference: format);
    _controller.add(_preferences);
  }

  @override
  Future<void> setLocaleCode(String code) async {
    _preferences = _preferences.copyWith(localeCode: code);
    _controller.add(_preferences);
  }

  @override
  Future<void> setStoragePermissionAcknowledged(bool acknowledged) async {
    _preferences = _preferences.copyWith(
      localStoragePermissionAcknowledged: acknowledged,
    );
    _controller.add(_preferences);
  }

  @override
  Future<void> setBalanceVisibility({
    bool? hideNetBalance,
    bool? hideCreditBalance,
    bool? hideDebtBalance,
  }) async {
    _preferences = _preferences.copyWith(
      hideNetBalance: hideNetBalance ?? _preferences.hideNetBalance,
      hideCreditBalance: hideCreditBalance ?? _preferences.hideCreditBalance,
      hideDebtBalance: hideDebtBalance ?? _preferences.hideDebtBalance,
    );
    _controller.add(_preferences);
  }

  @override
  Future<void> clearAllData() async {
    _preferences = const UserPreferences();
    _controller.add(_preferences);
  }

  @override
  Stream<UserPreferences> watchPreferences() => _controller.stream;

  void dispose() {
    _controller.close();
  }
}
