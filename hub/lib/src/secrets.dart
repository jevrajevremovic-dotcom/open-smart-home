import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart' show DartSha256;

final _random = Random.secure();

/// [n] bytes from the operating system's secure random source.
Uint8List randomBytes(int n) =>
    Uint8List.fromList(List<int>.generate(n, (_) => _random.nextInt(256)));

/// A random token safe for cookies and URLs.
String randomToken([int bytes = 32]) =>
    base64Url.encode(randomBytes(bytes)).replaceAll('=', '');

/// A short code a person can type (no 0/O, 1/I/L).
String randomCode([int length = 6]) {
  const alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  return String.fromCharCodes([
    for (var i = 0; i < length; i++)
      alphabet.codeUnitAt(_random.nextInt(alphabet.length)),
  ]);
}

/// SHA-256 of a token, hex: sessions are stored only as this.
String tokenHash(String token) {
  final hash = const DartSha256().hashSync(utf8.encode(token));
  return hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Compares without leaking where two strings differ.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// Passwords: PBKDF2-HMAC-SHA256 with a per-password salt. The iteration
/// count is stored with the hash, so it can be raised later.
class PasswordHasher {
  const PasswordHasher({this.iterations = 210000});

  final int iterations;

  static const minLength = 10;

  Future<String> hash(String password) async {
    final salt = randomBytes(16);
    final bytes = await deriveKey(password, salt, iterations);
    return 'pbkdf2-sha256\$$iterations\$${base64.encode(salt)}\$${base64.encode(bytes)}';
  }

  Future<bool> verify(String password, String stored) async {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2-sha256') return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1) return false;
    final salt = base64.decode(parts[2]);
    final expected = base64.decode(parts[3]);
    final actual = await deriveKey(password, salt, iterations);
    return constantTimeEquals(actual, expected);
  }
}

/// Restricts [file] to this user (the data holds sealed tokens).
Future<void> ownerOnly(File file) async {
  if (!Platform.isWindows) await Process.run('chmod', ['600', file.path]);
}

/// At most two at a time, each in its own isolate: a sign-in takes most of
/// a second of work, and the hub keeps answering everyone else meanwhile.
final _deriving = <Future<void>>[];

Future<List<int>> deriveKey(
  String password,
  List<int> salt,
  int iterations,
) async {
  while (_deriving.length >= 2) {
    await Future.any(_deriving);
  }
  final work = Isolate.run(() async {
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final key = await kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return key.extractBytes();
  });
  late final Future<void> slot;
  slot = work.then((_) {}, onError: (_) {}).whenComplete(() {
    _deriving.remove(slot);
  });
  _deriving.add(slot);
  return work;
}

/// Seals the Home Assistant tokens with AES-256-GCM. The key lives in its
/// own file (mode 600), apart from the data, so a copied data file alone
/// gives no access to the clients' homes.
class TokenSealer {
  TokenSealer(List<int> key) : _key = SecretKey(key) {
    if (key.length != 32) {
      throw ArgumentError('The key must be 32 bytes.');
    }
  }

  final SecretKey _key;
  static final _aes = AesGcm.with256bits();

  /// Reads the key file, or makes one (readable only by this user).
  static Future<TokenSealer> fromFile(File file) async {
    if (await file.exists()) {
      final bytes = base64.decode((await file.readAsString()).trim());
      return TokenSealer(bytes);
    }
    await file.parent.create(recursive: true);
    final key = randomBytes(32);
    await file.writeAsString(base64.encode(key), flush: true);
    await ownerOnly(file);
    return TokenSealer(key);
  }

  /// [aad] ties the sealed token to its home: a token moved to another
  /// home's record does not open.
  Future<String> seal(String plain, String aad) async {
    final box = await _aes.encrypt(
      utf8.encode(plain),
      secretKey: _key,
      nonce: _aes.newNonce(),
      aad: utf8.encode(aad),
    );
    return base64.encode(box.concatenation());
  }

  Future<String> open(String sealed, String aad) async {
    final box = SecretBox.fromConcatenation(
      base64.decode(sealed),
      nonceLength: _aes.nonceLength,
      macLength: _aes.macAlgorithm.macLength,
    );
    final plain = await _aes.decrypt(
      box,
      secretKey: _key,
      aad: utf8.encode(aad),
    );
    return utf8.decode(plain);
  }
}
