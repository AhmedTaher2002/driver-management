import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'server_sync_service.dart';

/// Runs the replica job in the background.
///
/// It never blocks a screen: it starts a run, waits, and schedules the next one.
/// A failed run keeps the outbox and backs off (2, 4, 8 … minutes, capped), so a
/// phone with no signal is not retrying every few seconds and draining the
/// battery.
class ServerSyncController extends ChangeNotifier {
  ServerSyncController({
    required this.service,
    this.baseInterval = const Duration(minutes: 2),
    this.maxInterval = const Duration(minutes: 15),
  });

  final ServerSyncService service;
  final Duration baseInterval;
  final Duration maxInterval;

  SyncRunSummary? lastRun;
  bool syncing = false;
  int pending = 0;
  String? error;
  int _failures = 0;
  Timer? _timer;
  bool _disposed = false;

  /// When the last successful run finished, for the status line.
  DateTime? lastSyncAt;

  /// Starts the loop. Safe to call twice.
  void start() {
    if (_timer != null || syncing) return;
    unawaited(runNow());
  }

  Future<SyncRunSummary?> runNow() async {
    if (syncing || _disposed) return lastRun;
    syncing = true;
    notifyListeners();
    try {
      final summary = await service.syncNow();
      lastRun = summary;
      pending = summary.pending;
      error = summary.error;
      if (summary.ok) lastSyncAt = DateTime.now();
      _failures = summary.ok ? 0 : _failures + 1;
      return summary;
    } catch (failure) {
      // The service already records errors; this is the belt-and-braces case.
      error = '$failure';
      _failures += 1;
      return lastRun;
    } finally {
      syncing = false;
      _schedule();
      if (!_disposed) notifyListeners();
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (_disposed) return;
    final delay = _failures == 0
        ? baseInterval
        : Duration(
            seconds: math.min(
              maxInterval.inSeconds,
              baseInterval.inSeconds * (1 << math.min(_failures, 4)),
            ),
          );
    _timer = Timer(delay, () => unawaited(runNow()));
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
