import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import 'secrets.dart';

class BackupException implements Exception {
  BackupException(this.code);

  final String code;

  @override
  String toString() => 'BackupException($code)';
}

/// One encrypted file with everything needed to bring the hub back:
/// `hub.json` and `hub.key`, sealed with AES-256-GCM under a key made from
/// the backup password (PBKDF2). Without the password the file is useless.
abstract final class HubBackup {
  static const _magic = 'osh-hub-backup';
  static final _aes = AesGcm.with256bits();
  static final namePattern = RegExp(r'^hub-\d{8}-\d{6}\.oshb$');

  /// Shorter passwords could be guessed from a stolen file.
  static const minPassword = 12;

  static Future<String> pack({
    required String json,
    required String key,
    required String password,
    int iterations = 210000,
  }) async {
    final salt = randomBytes(16);
    final secret = await deriveKey(password, salt, iterations);
    final box = await _aes.encrypt(
      gzip.encode(utf8.encode(jsonEncode({'json': json, 'key': key}))),
      secretKey: SecretKey(secret),
      aad: utf8.encode(_magic),
    );
    return jsonEncode({
      'format': _magic,
      'version': 1,
      'iterations': iterations,
      'salt': base64.encode(salt),
      'data': base64.encode(box.concatenation()),
    });
  }

  static Future<({String json, String key})> open(
    String text,
    String password,
  ) async {
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      throw BackupException('not_a_backup');
    }
    if (j case {
      'format': _magic,
      'version': 1,
      'iterations': final int iterations,
      'salt': final String salt,
      'data': final String data,
    } when iterations > 0 && iterations <= 10000000) {
      try {
        final plain = await _aes.decrypt(
          SecretBox.fromConcatenation(
            base64.decode(data),
            nonceLength: _aes.nonceLength,
            macLength: _aes.macAlgorithm.macLength,
          ),
          secretKey: SecretKey(
            await deriveKey(password, base64.decode(salt), iterations),
          ),
          aad: utf8.encode(_magic),
        );
        final inner =
            jsonDecode(utf8.decode(gzip.decode(plain))) as Map<String, Object?>;
        return (json: inner['json']! as String, key: inner['key']! as String);
      } on SecretBoxAuthenticationError {
        throw BackupException('wrong_password');
      }
    }
    throw BackupException('not_a_backup');
  }

  static String fileName(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'hub-${t.year}${two(t.month)}${two(t.day)}-'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}.oshb';
  }

  /// The backups in [dir], newest first.
  static Future<List<File>> list(Directory dir) async {
    if (!await dir.exists()) return [];
    return [
      await for (final f in dir.list())
        if (f is File && namePattern.hasMatch(f.uri.pathSegments.last)) f,
    ]..sort((a, b) => b.path.compareTo(a.path));
  }

  /// Puts a backup in place of the data in [dataDir]. What is there now is
  /// kept beside it (`.before-restore`), never deleted.
  static Future<void> restore(
    File backup,
    String password,
    Directory dataDir,
  ) async {
    final (:json, :key) = await open(await backup.readAsString(), password);
    if (jsonDecode(json) is! Map<String, Object?> ||
        base64.decode(key.trim()).length != 32) {
      throw BackupException('not_a_backup');
    }
    await dataDir.create(recursive: true);
    final stamp = fileName(DateTime.now()).substring(4, 19);
    for (final (name, content) in [('hub.json', json), ('hub.key', key)]) {
      final file = File('${dataDir.path}/$name');
      if (await file.exists()) {
        await file.rename('${file.path}.$stamp.before-restore');
      }
      await file.writeAsString(content, flush: true);
      await ownerOnly(file);
    }
  }
}
