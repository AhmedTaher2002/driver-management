import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

class BackupResult {
  const BackupResult({
    required this.file,
    required this.byteSize,
    required this.sha256,
    required this.fileCount,
  });

  final File file;
  final int byteSize;
  final String sha256;
  final int fileCount;
}

/// What a backup file says about itself once it has been opened and every
/// file inside it has passed its hash check.
class BackupManifest {
  const BackupManifest({
    required this.createdAt,
    required this.schemaVersion,
    required this.currentSchemaVersion,
    required this.databaseKey,
    required this.files,
    required this.totalBytes,
  });

  final DateTime? createdAt;
  final int schemaVersion;
  final int currentSchemaVersion;
  final String? databaseKey;
  final List<Map<String, Object?>> files;
  final int totalBytes;

  int get fileCount => files.length;

  /// True when this app version knows how to read the archive.
  bool get isCompatible => schemaVersion == currentSchemaVersion;

  List<String> get attachmentPaths => [
    for (final file in files)
      if ((file['path'] as String? ?? '').startsWith('attachments/'))
        (file['path']! as String).substring('attachments/'.length),
  ];
}

class BackupException implements Exception {
  BackupException(this.message);
  final String message;

  @override
  String toString() => 'BackupException: $message';
}

/// Encrypted local backups: a zip of the database, attachments and a manifest,
/// sealed with AES-256-GCM under a key derived from the backup passphrase.
class BackupService {
  BackupService({this.iterations = 60000});

  final int iterations;

  static const int _schemaVersion = 1;
  static final List<int> _magic = utf8.encode('FSBK');

  Future<BackupResult> createBackup({
    required File databaseFile,
    required Directory attachmentsDirectory,
    required Directory outputDirectory,
    required String passphrase,
    required String databaseKey,
  }) async {
    if (passphrase.trim().length < 8) {
      throw BackupException('backup passphrase must be at least 8 characters');
    }
    if (!await databaseFile.exists()) {
      throw BackupException('database file does not exist');
    }
    final archive = Archive();
    final manifestFiles = <Map<String, Object?>>[];

    Future<void> addFile(String name, List<int> bytes) async {
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
      manifestFiles.add({
        'path': name,
        'size': bytes.length,
        'sha256': crypto.sha256.convert(bytes).toString(),
      });
    }

    await addFile('database/app.db', await databaseFile.readAsBytes());
    if (await attachmentsDirectory.exists()) {
      await for (final entity in attachmentsDirectory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final relative = entity.path.substring(
          attachmentsDirectory.path.length + 1,
        );
        await addFile('attachments/$relative', await entity.readAsBytes());
      }
    }

    final manifest = <String, Object?>{
      'schemaVersion': _schemaVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'databaseKey': databaseKey,
      'files': manifestFiles,
    };
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );

    final zipBytes = ZipEncoder().encode(archive);
    final sealed = await _seal(Uint8List.fromList(zipBytes), passphrase);
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[:.]'),
      '-',
    );
    final output = File('${outputDirectory.path}/fleet-backup-$stamp.fsbk');
    await output.parent.create(recursive: true);
    await output.writeAsBytes(sealed, flush: true);
    return BackupResult(
      file: output,
      byteSize: sealed.length,
      sha256: crypto.sha256.convert(sealed).toString(),
      fileCount: manifestFiles.length,
    );
  }

  /// Opens a backup and checks every file hash without writing anything, so
  /// the user can see what they are about to restore before committing to it.
  Future<BackupManifest> inspectBackup({
    required File backupFile,
    required String passphrase,
  }) async {
    final loaded = await _load(backupFile: backupFile, passphrase: passphrase);
    return loaded.manifest;
  }

  /// Restores a backup into [targetDirectory], verifying every file hash before
  /// writing. Returns the manifest so the caller can check schema compatibility.
  ///
  /// Nothing outside [targetDirectory] is touched: restoring over a live
  /// database that is already open is not safe, so the caller stages the
  /// restore and swaps it in on the next start.
  Future<BackupManifest> restoreBackup({
    required File backupFile,
    required String passphrase,
    required Directory targetDirectory,
  }) async {
    final loaded = await _load(backupFile: backupFile, passphrase: passphrase);
    for (final entry in loaded.manifest.files) {
      final name = entry['path']! as String;
      final content = loaded.files[name]!;
      final target = File(
        '${targetDirectory.path}/${name.replaceFirst('database/app.db', 'restored-app.db')}',
      );
      await target.parent.create(recursive: true);
      await target.writeAsBytes(content, flush: true);
    }
    return loaded.manifest;
  }

  Future<_LoadedBackup> _load({
    required File backupFile,
    required String passphrase,
  }) async {
    if (!await backupFile.exists()) {
      throw BackupException('backup file does not exist');
    }
    final bytes = await backupFile.readAsBytes();
    final zipBytes = await _open(bytes, passphrase);
    final archive = ZipDecoder().decodeBytes(zipBytes);
    final manifestFile = archive.findFile('manifest.json');
    if (manifestFile == null) throw BackupException('backup has no manifest');
    final manifestJson = jsonDecode(
      utf8.decode(manifestFile.content as List<int>),
    ) as Map<String, Object?>;
    final entries = (manifestJson['files'] as List? ?? const [])
        .cast<Map<String, Object?>>();
    final files = <String, List<int>>{};
    var totalBytes = 0;
    for (final entry in entries) {
      final name = entry['path']! as String;
      final archiveFile = archive.findFile(name);
      if (archiveFile == null) throw BackupException('backup is missing $name');
      final content = archiveFile.content as List<int>;
      if (crypto.sha256.convert(content).toString() != entry['sha256']) {
        throw BackupException('integrity check failed for $name');
      }
      files[name] = content;
      totalBytes += content.length;
    }
    final manifest = BackupManifest(
      createdAt: DateTime.tryParse(manifestJson['createdAt'] as String? ?? ''),
      schemaVersion: (manifestJson['schemaVersion'] as num?)?.toInt() ?? 0,
      currentSchemaVersion: _schemaVersion,
      databaseKey: manifestJson['databaseKey'] as String?,
      files: entries,
      totalBytes: totalBytes,
    );
    return _LoadedBackup(manifest: manifest, files: files);
  }

  Future<Uint8List> _seal(Uint8List plaintext, String passphrase) async {
    final salt = _randomBytes(16);
    final key = await _deriveKey(passphrase, salt);
    final nonce = _randomBytes(12);
    final box = await AesGcm.with256bits().encrypt(
      plaintext,
      secretKey: key,
      nonce: nonce,
    );
    final builder = BytesBuilder(copy: false)
      ..add(_magic)
      ..add([_schemaVersion])
      ..add(salt)
      ..add(box.nonce)
      ..add(box.mac.bytes)
      ..add(box.cipherText);
    return builder.toBytes();
  }

  Future<Uint8List> _open(Uint8List bytes, String passphrase) async {
    if (bytes.length < 4 + 1 + 16 + 12 + 16)
      throw BackupException('backup file is truncated');
    if (!_listEquals(bytes.sublist(0, 4), _magic))
      throw BackupException('not a fleet backup file');
    final version = bytes[4];
    if (version != _schemaVersion)
      throw BackupException('unsupported backup version $version');
    final salt = bytes.sublist(5, 21);
    final nonce = bytes.sublist(21, 33);
    final mac = bytes.sublist(33, 49);
    final cipherText = bytes.sublist(49);
    final key = await _deriveKey(passphrase, salt);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw BackupException('wrong passphrase or corrupted backup');
    }
  }

  Future<SecretKey> _deriveKey(String passphrase, List<int> salt) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  static bool _listEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _LoadedBackup {
  const _LoadedBackup({required this.manifest, required this.files});

  final BackupManifest manifest;
  final Map<String, List<int>> files;
}
