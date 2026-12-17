import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

abstract class PreferencesRepository {
  Future<UserPreferences> getPreferences();
  Future<void> savePreferences(UserPreferences preferences);
  Future<void> setOnboardingCompleted(bool completed);
  Future<void> setThemePreference(AppThemePreference theme);
  Future<void> setCurrency(String code, String symbol);
  Future<void> setUserName(String name);
  Future<void> setUserProfile({
    required String userName,
    String? email,
    String? phone,
    List<BankAccount> bankAccounts = const [],
  });
  Future<void> setDateFormat(AppDateFormatPreference format);
  Future<void> setLocaleCode(String code);
  Future<void> setStoragePermissionAcknowledged(bool acknowledged);
  Future<void> setBalanceVisibility({
    bool? hideNetBalance,
    bool? hideCreditBalance,
    bool? hideDebtBalance,
  });
  Future<void> clearAllData();
  Stream<UserPreferences> watchPreferences();
}
