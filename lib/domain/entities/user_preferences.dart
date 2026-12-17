enum AppThemePreference { system, light, dark }

enum AppDateFormatPreference { medium, ddmmyyyy, iso }

class UserPreferences {
  final bool hasCompletedOnboarding;
  final AppThemePreference themePreference;
  final String currencyCode;
  final String currencySymbol;
  final String userName;
  final AppDateFormatPreference dateFormatPreference;
  final String localeCode;
  final bool localStoragePermissionAcknowledged;

  const UserPreferences({
    this.hasCompletedOnboarding = false,
    this.themePreference = AppThemePreference.system,
    this.currencyCode = 'USD',
    this.currencySymbol = '\$',
    this.userName = 'User',
    this.dateFormatPreference = AppDateFormatPreference.medium,
    this.localeCode = 'en',
    this.localStoragePermissionAcknowledged = false,
  });

  UserPreferences copyWith({
    bool? hasCompletedOnboarding,
    AppThemePreference? themePreference,
    String? currencyCode,
    String? currencySymbol,
    String? userName,
    AppDateFormatPreference? dateFormatPreference,
    String? localeCode,
    bool? localStoragePermissionAcknowledged,
  }) {
    return UserPreferences(
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      themePreference: themePreference ?? this.themePreference,
      currencyCode: currencyCode ?? this.currencyCode,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      userName: userName ?? this.userName,
      dateFormatPreference: dateFormatPreference ?? this.dateFormatPreference,
      localeCode: localeCode ?? this.localeCode,
      localStoragePermissionAcknowledged:
          localStoragePermissionAcknowledged ??
          this.localStoragePermissionAcknowledged,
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
          dateFormatPreference == other.dateFormatPreference &&
          localeCode == other.localeCode &&
          localStoragePermissionAcknowledged ==
              other.localStoragePermissionAcknowledged;

  @override
  int get hashCode =>
      hasCompletedOnboarding.hashCode ^
      themePreference.hashCode ^
      currencyCode.hashCode ^
      currencySymbol.hashCode ^
      userName.hashCode ^
      dateFormatPreference.hashCode ^
      localeCode.hashCode ^
      localStoragePermissionAcknowledged.hashCode;
}
