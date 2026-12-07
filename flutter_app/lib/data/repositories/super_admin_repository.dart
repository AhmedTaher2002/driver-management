import 'package:drift/drift.dart' show Value;

import '../../services/auth/pin_service.dart';
import 'settings_repository.dart';

class SuperAdminAlreadyExistsException implements Exception {
  const SuperAdminAlreadyExistsException();

  @override
  String toString() =>
      'SuperAdminAlreadyExistsException: this fleet already has a super admin';
}

/// The one super admin account of this fleet.
///
/// It is created on the first run and never again: once the identifier exists,
/// the setup screen is gone and only the normal sign-in is available. The
/// password is stored as a salted hash, never in clear text.
class SuperAdminRepository {
  SuperAdminRepository({required this.settings});

  static const String nameKey = 'superAdmin.name';
  static const String identifierKey = 'superAdmin.identifier';
  static const String passwordKey = 'superAdmin.passwordHash';

  final SettingsRepository settings;

  Future<bool> exists() async {
    final identifier = await settings.get(identifierKey);
    return identifier != null && identifier.trim().isNotEmpty;
  }

  Future<String?> get displayName => settings.get(nameKey);

  Future<String?> get identifier => settings.get(identifierKey);

  Future<void> create({
    required String name,
    required String identifier,
    required String password,
  }) async {
    if (await exists()) throw const SuperAdminAlreadyExistsException();
    await settings.set(nameKey, name.trim());
    await settings.set(identifierKey, identifier.trim().toLowerCase());
    await settings.set(passwordKey, await PinHash.create(password));
  }

  Future<bool> verify({
    required String identifier,
    required String password,
  }) async {
    final storedIdentifier = await settings.get(identifierKey);
    final storedHash = await settings.get(passwordKey);
    if (storedIdentifier == null || storedHash == null) return false;
    if (storedIdentifier.trim() != identifier.trim().toLowerCase()) {
      return false;
    }
    return PinHash.verify(password, storedHash);
  }
}
