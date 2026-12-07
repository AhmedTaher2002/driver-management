import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/auth/pin_service.dart';

/// Whether the app is locked, and how it gets locked again.
///
/// Locked means the PIN screen covers everything, including the router, so no
/// screen is reachable until the PIN is right.
class AuthController extends ChangeNotifier {
  AuthController({
    required this.pin,
    this.autoLockAfter = const Duration(minutes: 5),
  });

  final PinService pin;
  final Duration autoLockAfter;

  bool _locked = false;
  bool _configured = false;
  Timer? _idleTimer;

  bool get locked => _locked;
  bool get configured => _configured;

  Future<void> refresh() async {
    _configured = await pin.isConfigured;
    _locked = _configured;
    if (_locked) _startIdleTimer();
    notifyListeners();
  }

  /// Called on any user interaction while unlocked.
  void noteActivity() {
    if (!_locked) _startIdleTimer();
  }

  void lock() {
    if (!_configured) return;
    _idleTimer?.cancel();
    _locked = true;
    notifyListeners();
  }

  /// Returns true when the PIN was right. A lockout is thrown through.
  Future<bool> unlock(String value) async {
    final ok = await pin.verify(value);
    if (ok) {
      _locked = false;
      _startIdleTimer();
      notifyListeners();
    }
    return ok;
  }

  Future<void> setPin(String value) async {
    await pin.setPin(value);
    _configured = true;
    _locked = false;
    _startIdleTimer();
    notifyListeners();
  }

  Future<void> clearPin() async {
    await pin.clearPin();
    _configured = false;
    _locked = false;
    _idleTimer?.cancel();
    notifyListeners();
  }

  void _startIdleTimer() {
    _idleTimer?.cancel();
    if (autoLockAfter == Duration.zero) return;
    _idleTimer = Timer(autoLockAfter, lock);
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }
}
