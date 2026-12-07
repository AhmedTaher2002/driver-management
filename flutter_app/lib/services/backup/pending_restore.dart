import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/time/clock.dart';
import '../../database/app_database.dart';
import 'backup_service.dart';

/// A restore that passed its checks and was written to a staging folder, but is
/// not in use yet. The running app has its database open, so the files can only
/// be swapped on the next start.
class PendingRestore {
  const PendingRestore({
    required this.createdAt,
    required this.sourceLabel,
    required this.fileCount,
    required this.totalBytes,
    required this.safetyCopyPath,
  });

  final DateTime createdAt;

  /// Name of the backup file the data came from, so the user recognises it.
  final String sourceLabel;
  final int fileCount;
  final int totalBytes;

  /// Copy of the database that was live when the restore was staged.
  final String? safetyCopyPath;

  Map<String, Object?> toJson() => {
    'createdAt': createdAt.toUtc().toIso8601String(),
    'sourceLabel': sourceLabel,
    'fileCount': fileCount,
    'totalBytes': totalBytes,
    'safetyCopyPath': safetyCopyPath,
  };

  static PendingRestore fromJson(Map<String, Object?> json) => PendingRestore(
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '')?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    sourceLabel: json['sourceLabel'] as String? ?? 'backup',
    fileCount: (json['fileCount'] as num?)?.toInt() ?? 0,
    totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
    safetyCopyPath: json['safetyCopyPath'] as String?,
  );
}

/// What actually happened when a staged restore was swapped in.
class AppliedRestore {
  const AppliedRestore({
    required this.appliedAt,
    required this.sourceLabel,
    required this.restoredFileCount,
    required this.safetyCopyPath,
    required this.replacedCopyPath,
  });

  final DateTime appliedAt;
  final String sourceLabel;
  final int restoredFileCount;

  /// The database as it was just before the staged restore was staged.
  final String? safetyCopyPath;

  /// The database that was replaced at startup, kept so the swap can be undone.
  final String replacedCopyPath;
}

/// Stages a verified restore, then swaps it in on the next start.
///
/// Nothing is overwritten while the app runs. [stage] takes a full copy of the
/// live database first and leaves the verified files in a pending folder;
/// [applyIfPending] is called before the database is opened, moves the old
/// database aside, puts the restored one in its place, and records where the
/// old copy went.
class PendingRestoreManager {
  PendingRestoreManager({
    required this.supportDirectory,
    required this.liveDatabase,
    required this.liveAttachmentsDirectory,
    Clock? clock,
  }) : clock = clock ?? SystemClock();

  final Directory supportDirectory;
  final File liveDatabase;
  final Directory liveAttachmentsDirectory;
  final Clock clock;

  Directory get _root => Directory(p.join(supportDirectory.path, 'restore'));
  Directory get _pendingDirectory => Directory(p.join(_root.path, 'pending'));
  Directory get _safetyRoot => Directory(p.join(_root.path, 'safety'));
  File get _requestFile => File(p.join(_pendingDirectory.path, 'request.json'));
  File get _stagedDatabase => File(p.join(_pendingDirectory.path, 'app.db'));
  Directory get _stagedAttachments =>
      Directory(p.join(_pendingDirectory.path, 'attachments'));
  File get lastAppliedFile => File(p.join(_root.path, 'last_applied.json'));

  /// The restore waiting to be swapped in, if there is one.
  Future<PendingRestore?> pending() async {
    if (!await _requestFile.exists()) return null;
    if (!await _stagedDatabase.exists()) return null;
    try {
      final json =
          jsonDecode(await _requestFile.readAsString()) as Map<String, Object?>;
      return PendingRestore.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  /// Writes a verified restore into the pending folder and copies the live
  /// database aside first. Returns once everything is on disk, so the user can
  /// close the app knowing the restore will be applied.
  Future<PendingRestore> stage({
    required File stagedDatabase,
    required Directory stagedAttachments,
    required String sourceLabel,
    required int fileCount,
    required int totalBytes,
  }) async {
    if (!await stagedDatabase.exists()) {
      throw BackupException('the staged database is missing');
    }
    if (await _pendingDirectory.exists()) {
      await _pendingDirectory.delete(recursive: true);
    }
    await _pendingDirectory.create(recursive: true);
    await stagedDatabase.copy(_stagedDatabase.path);
    if (await _stagedDatabase.length() != await stagedDatabase.length()) {
      await _pendingDirectory.delete(recursive: true);
      throw BackupException('the restored database could not be written');
    }
    if (await stagedAttachments.exists()) {
      await _copyDirectory(stagedAttachments, _stagedAttachments);
    }

    String? safetyCopyPath;
    if (await liveDatabase.exists()) {
      final stamp = _stamp();
      final safetyDirectory = Directory(
        p.join(_safetyRoot.path, 'pre-restore-$stamp'),
      );
      await safetyDirectory.create(recursive: true);
      final safetyCopy = File(p.join(safetyDirectory.path, 'fleet.db'));
      await liveDatabase.copy(safetyCopy.path);
      if (await safetyCopy.length() != await liveDatabase.length()) {
        await _pendingDirectory.delete(recursive: true);
        throw BackupException(
          'the safety copy of the current data is incomplete, so the restore '
          'was not staged',
        );
      }
      safetyCopyPath = safetyCopy.path;
    }

    final pending = PendingRestore(
      createdAt: clock.nowUtc(),
      sourceLabel: sourceLabel,
      fileCount: fileCount,
      totalBytes: totalBytes,
      safetyCopyPath: safetyCopyPath,
    );
    await _requestFile.writeAsString(jsonEncode(pending.toJson()), flush: true);
    return pending;
  }

  /// Swaps a staged restore in. Call before the database is opened, so nothing
  /// has the file locked. Returns null when there was nothing pending.
  Future<AppliedRestore?> applyIfPending() async {
    final request = await pending();
    if (request == null) return null;

    final stamp = _stamp();
    final replacedDirectory = Directory(
      p.join(_safetyRoot.path, 'replaced-$stamp'),
    );
    await replacedDirectory.create(recursive: true);
    final replacedCopy = File(p.join(replacedDirectory.path, 'fleet.db'));

    if (await liveDatabase.exists()) {
      await liveDatabase.rename(replacedCopy.path);
    }
    // A stale write-ahead log from the old database must not follow the swap.
    for (final suffix in const ['-wal', '-shm']) {
      final sidecar = File('${liveDatabase.path}$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
    await liveDatabase.parent.create(recursive: true);
    await _stagedDatabase.rename(liveDatabase.path);

    if (await liveAttachmentsDirectory.exists()) {
      await liveAttachmentsDirectory.rename(
        p.join(replacedDirectory.path, 'attachments'),
      );
    }
    if (await _stagedAttachments.exists()) {
      await liveAttachmentsDirectory.parent.create(recursive: true);
      await _stagedAttachments.rename(liveAttachmentsDirectory.path);
    }

    final applied = AppliedRestore(
      appliedAt: clock.nowUtc(),
      sourceLabel: request.sourceLabel,
      restoredFileCount: request.fileCount,
      safetyCopyPath: request.safetyCopyPath,
      replacedCopyPath: replacedCopy.path,
    );
    await lastAppliedFile.writeAsString(
      jsonEncode({
        'appliedAt': applied.appliedAt.toIso8601String(),
        'sourceLabel': applied.sourceLabel,
        'restoredFileCount': applied.restoredFileCount,
        'safetyCopyPath': applied.safetyCopyPath,
        'replacedCopyPath': applied.replacedCopyPath,
      }),
      flush: true,
    );
    if (await _pendingDirectory.exists()) {
      await _pendingDirectory.delete(recursive: true);
    }
    return applied;
  }

  /// Cancels a staged restore. The data in use was never touched.
  Future<void> discard() async {
    if (await _pendingDirectory.exists()) {
      await _pendingDirectory.delete(recursive: true);
    }
  }

  String _stamp() =>
      clock.nowUtc().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');

  Future<void> _copyDirectory(Directory from, Directory to) async {
    await to.create(recursive: true);
    await for (final entity in from.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relative = entity.path.substring(from.path.length + 1);
      final target = File(p.join(to.path, relative));
      await target.parent.create(recursive: true);
      await entity.copy(target.path);
    }
  }
}

/// Records an applied restore in the backup history of the restored database,
/// so the user can see in the app that the data came from a restore.
Future<void> recordAppliedRestore({
  required AppDatabase db,
  required AppliedRestore applied,
  required String databaseId,
}) async {
  await db
      .into(db.backupHistory)
      .insert(
        BackupHistoryCompanion.insert(
          id: databaseId,
          filePath: applied.sourceLabel,
          createdAt: applied.appliedAt.millisecondsSinceEpoch,
          sizeBytes: 0,
          sha256: '',
          schemaVersion: 1,
          status: 'restored',
          note: Value(
            'from ${applied.sourceLabel} · old copy ${applied.replacedCopyPath}',
          ),
        ),
      );
}
