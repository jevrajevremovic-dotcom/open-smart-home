import 'dart:convert';
import 'dart:io';

import 'package:osh_hub/hub.dart';
import 'package:test/test.dart';

/// A browser: keeps its cookies, sends the hub's own header.
class Browser {
  Browser(this.base);

  final Uri base;
  final cookies = <String, String>{};

  /// The address the proxy reports.
  String from = '100.64.0.1';
  final _client = HttpClient();

  Future<(int, Map<String, Object?>)> call(
    String method,
    String path, [
    Object? body,
    bool header = true,
  ]) async {
    final req = await _client.openUrl(method, base.resolve(path));
    if (cookies.isNotEmpty) {
      req.headers.set(
        'cookie',
        cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
      );
    }
    // What the client claims itself comes first and is not believed.
    req.headers.set('x-forwarded-for', '1.2.3.4, $from');
    if (header) req.headers.set('x-osh-hub', '1');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    for (final c in res.headers['set-cookie'] ?? <String>[]) {
      final kv = c.split(';').first;
      final i = kv.indexOf('=');
      final value = kv.substring(i + 1);
      if (value.isEmpty) {
        cookies.remove(kv.substring(0, i));
      } else {
        cookies[kv.substring(0, i)] = value;
      }
    }
    final text = await utf8.decoder.bind(res).join();
    final json = text.startsWith('{')
        ? jsonDecode(text) as Map<String, Object?>
        : <String, Object?>{};
    return (res.statusCode, json);
  }

  Future<Map<String, Object?>> ok(
    String method,
    String path, [
    Object? body,
  ]) async {
    final (status, json) = await call(method, path, body);
    expect(status, 200, reason: '$method $path → $json');
    return json;
  }

  void close() => _client.close(force: true);
}

/// Records what would be sent: (person, subject, text).
class FakeChannel implements AlertChannel {
  FakeChannel(this.sent);

  final List<(String, String, String)> sent;

  /// Off: the firm has no internet.
  bool online = true;

  @override
  Future<bool> reachable() async => online;

  @override
  String get name => 'fake';

  @override
  bool reaches(Reachable user) => user.email.isNotEmpty;

  @override
  Future<void> send(Reachable user, String subject, String text) async {
    if (!online) throw const SocketException('offline');
    sent.add((user.name, subject, text));
  }
}

extension Let<T> on T {
  void let(void Function(T) f) => f(this);
}
