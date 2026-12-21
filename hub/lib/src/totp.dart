import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:qr/qr.dart';

/// Two-step sign-in codes (TOTP, RFC 6238: HMAC-SHA1, 30 s, 6 digits), the
/// kind Google Authenticator, Microsoft Authenticator, Aegis and 1Password
/// make.
class Totp {
  static const period = 30;
  static const digits = 6;

  static const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

  static String base32(List<int> bytes) {
    final out = StringBuffer();
    var buffer = 0;
    var bits = 0;
    for (final b in bytes) {
      buffer = (buffer << 8) | b;
      bits += 8;
      while (bits >= 5) {
        out.write(_alphabet[(buffer >> (bits - 5)) & 31]);
        bits -= 5;
      }
    }
    if (bits > 0) out.write(_alphabet[(buffer << (5 - bits)) & 31]);
    return out.toString();
  }

  static Uint8List fromBase32(String text) {
    final clean = text.toUpperCase().replaceAll(RegExp(r'[\s=-]'), '');
    final out = <int>[];
    var buffer = 0;
    var bits = 0;
    for (final ch in clean.split('')) {
      final v = _alphabet.indexOf(ch);
      if (v < 0) throw const FormatException('Not base32');
      buffer = (buffer << 5) | v;
      bits += 5;
      if (bits >= 8) {
        out.add((buffer >> (bits - 8)) & 255);
        bits -= 8;
      }
    }
    return Uint8List.fromList(out);
  }

  static int stepAt(DateTime t) => t.millisecondsSinceEpoch ~/ 1000 ~/ period;

  /// The code for time step [step].
  static Future<String> code(List<int> secret, int step) async {
    final counter = ByteData(8)..setInt64(0, step);
    final mac = await Hmac.sha1().calculateMac(
      counter.buffer.asUint8List(),
      secretKey: SecretKey(secret),
    );
    final h = mac.bytes;
    final offset = h.last & 0x0f;
    final binary =
        ((h[offset] & 0x7f) << 24) |
        (h[offset + 1] << 16) |
        (h[offset + 2] << 8) |
        h[offset + 3];
    return (binary % 1000000).toString().padLeft(digits, '0');
  }

  /// The step [code] belongs to (now, or one step either side for a clock
  /// that is a little off), if it is newer than [lastStep]; else `null`.
  /// A code once used is never accepted again.
  static Future<int?> verify(
    List<int> secret,
    String code,
    DateTime now, {
    int lastStep = 0,
  }) async {
    final clean = code.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(clean)) return null;
    final step = stepAt(now);
    for (final s in [step, step - 1, step + 1]) {
      if (s <= lastStep) continue;
      if (await Totp.code(secret, s) == clean) return s;
    }
    return null;
  }

  static String uri({
    required String secret,
    required String account,
    required String issuer,
  }) {
    final label = Uri.encodeComponent('$issuer:$account');
    final i = Uri.encodeQueryComponent(issuer);
    return 'otpauth://totp/$label?secret=$secret&issuer=$i'
        '&algorithm=SHA1&digits=$digits&period=$period';
  }

  /// [text] as a QR code, as SVG (black on white, with a quiet zone).
  static String qrSvg(String text) {
    final image = QrImage(
      QrCode(
        payload: QrPayload.fromString(text),
        errorCorrectLevel: QrErrorCorrectLevel.medium,
      ),
    );
    final n = image.moduleCount;
    final path = StringBuffer();
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (image.isDark(y, x)) path.write('M${x + 4} ${y + 4}h1v1h-1z');
      }
    }
    final size = n + 8;
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $size $size" '
        'shape-rendering="crispEdges"><rect width="$size" height="$size" '
        'fill="#fff"/><path fill="#000" d="$path"/></svg>';
  }
}
