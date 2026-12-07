import 'package:flutter/material.dart';

import '../data/repositories/settings_repository.dart';
import '../domain/enums.dart';
import '../services/auth/role_lock.dart';

/// Small mutable app session: role, language and theme. Persisted through the
/// settings repository so a restart keeps the device in the same mode.
class AppSession extends ChangeNotifier {
  AppSession({
    required this.settings,
    required this.roleLock,
    required AppRole? role,
    required String localeCode,
    required ThemeMode themeMode,
    String? ownerId,
    bool superAdminReady = false,
  }) : _role = role,
       _superAdminReady = superAdminReady,
       _ownerId = ownerId,
       _localeCode = localeCode,
       _themeMode = themeMode;

  final SettingsRepository settings;
  final RoleLockService roleLock;
  AppRole? _role;
  String? _ownerId;
  bool _superAdminReady;
  String _localeCode;
  ThemeMode _themeMode;

  AppRole? get role => _role;

  /// True once the fleet has its super admin account. The setup screen only
  /// exists while this is false.
  bool get superAdminReady => _superAdminReady;

  /// Which owner account this device is working for. Null for the super admin
  /// (sees every account) and for a driver (his own rows only).
  String? get ownerId => _ownerId;
  String get localeCode => _localeCode;
  ThemeMode get themeMode => _themeMode;
  Locale get locale => Locale(_localeCode);

  /// First run only: picks the role and locks the device to it.
  Future<void> setRole(AppRole role, {String? ownerId}) async {
    await roleLock.lockTo(role);
    _role = role;
    _ownerId = ownerId;
    if (ownerId != null) {
      await settings.set(SettingsKeys.ownerId, ownerId);
    }
    notifyListeners();
  }

  /// Switches the device role. Needs the fleet admin's PIN.
  Future<void> changeRole(
    AppRole role, {
    required String adminPin,
    String? ownerId,
  }) async {
    await roleLock.changeRole(to: role, adminPin: adminPin);
    _role = role;
    _ownerId = ownerId;
    if (ownerId != null) {
      await settings.set(SettingsKeys.ownerId, ownerId);
    } else {
      await settings.set(SettingsKeys.ownerId, '');
    }
    notifyListeners();
  }

  void markSuperAdminReady() {
    _superAdminReady = true;
    notifyListeners();
  }

  Future<void> setLocaleCode(String code) async {
    _localeCode = code;
    await settings.set(SettingsKeys.locale, code);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await settings.set(SettingsKeys.themeMode, mode.name);
    notifyListeners();
  }
}

class AppSessionScope extends InheritedNotifier<AppSession> {
  const AppSessionScope({
    super.key,
    required AppSession session,
    required super.child,
  }) : super(notifier: session);

  static AppSession of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppSessionScope>();
    assert(scope != null, 'AppSessionScope is missing');
    return scope!.notifier!;
  }
}
