import 'package:flutter/foundation.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';

enum AppThemePreference { system, light, dark }

enum AppDateFormatPreference { medium, ddmmyyyy, iso }

class UserPreferences {
  final bool hasCompletedOnboarding;
  final AppThemePreference themePreference;
  final String currencyCode;
  final String currencySymbol;
  final String userName;
  final String? userEmail;
  final String? userPhone;
  final List<BankAccount> userBankAccounts;
  final AppDateFormatPreference dateFormatPreference;
  final String localeCode;
  final bool localStoragePermissionAcknowledged;
  final bool hideNetBalance;
  final bool hideCreditBalance;
  final bool hideDebtBalance;

  const UserPreferences({
    this.hasCompletedOnboarding = false,
    this.themePreference = AppThemePreference.system,
    this.currencyCode = 'USD',
    this.currencySymbol = '\$',
    this.userName = 'User',
    this.userEmail,
    this.userPhone,
    this.userBankAccounts = const [],
    this.dateFormatPreference = AppDateFormatPreference.medium,
    this.localeCode = 'en',
    this.localStoragePermissionAcknowledged = false,
    this.hideNetBalance = false,
    this.hideCreditBalance = false,
    this.hideDebtBalance = true,
  });

  UserPreferences copyWith({
    bool? hasCompletedOnboarding,
    AppThemePreference? themePreference,
    String? currencyCode,
    String? currencySymbol,
    String? userName,
    String? userEmail,
    bool clearUserEmail = false,
    String? userPhone,
    bool clearUserPhone = false,
    List<BankAccount>? userBankAccounts,
    AppDateFormatPreference? dateFormatPreference,
    String? localeCode,
    bool? localStoragePermissionAcknowledged,
    bool? hideNetBalance,
    bool? hideCreditBalance,
    bool? hideDebtBalance,
  }) {
    return UserPreferences(
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      themePreference: themePreference ?? this.themePreference,
      currencyCode: currencyCode ?? this.currencyCode,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      userName: userName ?? this.userName,
      userEmail: clearUserEmail ? null : (userEmail ?? this.userEmail),
      userPhone: clearUserPhone ? null : (userPhone ?? this.userPhone),
      userBankAccounts: userBankAccounts ?? this.userBankAccounts,
      dateFormatPreference: dateFormatPreference ?? this.dateFormatPreference,
      localeCode: localeCode ?? this.localeCode,
      localStoragePermissionAcknowledged:
          localStoragePermissionAcknowledged ??
          this.localStoragePermissionAcknowledged,
      hideNetBalance: hideNetBalance ?? this.hideNetBalance,
      hideCreditBalance: hideCreditBalance ?? this.hideCreditBalance,
      hideDebtBalance: hideDebtBalance ?? this.hideDebtBalance,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserPreferences &&
          runtimeType == other.runtimeType &&
          hasCompletedOnboarding == other.hasCompletedOnboarding &&
          themePreference == other.themePreference &&
          currencyCode == other.currencyCode &&
          currencySymbol == other.currencySymbol &&
          userName == other.userName &&
          userEmail == other.userEmail &&
          userPhone == other.userPhone &&
          listEquals(userBankAccounts, other.userBankAccounts) &&
          dateFormatPreference == other.dateFormatPreference &&
          localeCode == other.localeCode &&
          localStoragePermissionAcknowledged ==
              other.localStoragePermissionAcknowledged &&
          hideNetBalance == other.hideNetBalance &&
          hideCreditBalance == other.hideCreditBalance &&
          hideDebtBalance == other.hideDebtBalance;

  @override
  int get hashCode =>
      hasCompletedOnboarding.hashCode ^
      themePreference.hashCode ^
      currencyCode.hashCode ^
      currencySymbol.hashCode ^
      userName.hashCode ^
      userEmail.hashCode ^
      userPhone.hashCode ^
      Object.hashAll(userBankAccounts) ^
      dateFormatPreference.hashCode ^
      localeCode.hashCode ^
      localStoragePermissionAcknowledged.hashCode ^
      hideNetBalance.hashCode ^
      hideCreditBalance.hashCode ^
      hideDebtBalance.hashCode;
}
