import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// PBKDF2-HMAC-SHA256 for the local kiosk exit PIN.
///
/// The PIN only guards leaving kiosk mode on this device (it is not a
/// server credential), but it is still never stored in clear text.
abstract final class PinHasher {
  static const int iterations = 20000;

  /// Off in widget tests, whose clock does not wait for another isolate.
  @visibleForTesting
  static bool inBackground = true;

  static final RegExp validPin = RegExp(r'^[0-9]{4,8}$');

  static String newSalt([Random? random]) {
    final r = random ?? Random.secure();
    return base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  static String hash(String pin, String salt, {int rounds = iterations}) =>
      base64Encode(_pbkdf2(utf8.encode(pin), base64Decode(salt), rounds, 32));

  /// Constant-time comparison of [pin]'s hash with [expectedHash].
  static bool verify(
    String pin,
    String salt,
    String expectedHash, {
    int rounds = iterations,
  }) {
    final actual = base64Decode(hash(pin, salt, rounds: rounds));
    final expected = base64Decode(expectedHash);
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  /// [hash] off the UI thread: the screen does not freeze meanwhile.
  static Future<String> hashAsync(String pin, String salt) async =>
      inBackground ? compute(_hashJob, (pin, salt)) : hash(pin, salt);

  /// The first of [entries] (salt, hash) that [pin] opens, or -1. Every
  /// entry is computed in the background.
  static Future<int> match(String pin, List<(String, String)> entries) async =>
      entries.isEmpty
      ? -1
      : inBackground
      ? compute(_matchJob, (pin, entries))
      : _matchJob((pin, entries));

  static String _hashJob((String, String) job) => hash(job.$1, job.$2);

  static int _matchJob((String, List<(String, String)>) job) =>
      job.$2.indexWhere((e) => verify(job.$1, e.$1, e.$2));

  static Uint8List _pbkdf2(
    List<int> password,
    List<int> salt,
    int rounds,
    int length,
  ) {
    final hmac = Hmac(sha256, password);
    final out = BytesBuilder();
    for (var block = 1; out.length < length; block++) {
      final blockIndex = ByteData(4)..setUint32(0, block);
      var u = hmac.convert([...salt, ...blockIndex.buffer.asUint8List()]).bytes;
      final t = List<int>.of(u);
      for (var i = 1; i < rounds; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
    }
    return Uint8List.fromList(out.toBytes().sublist(0, length));
  }
}
