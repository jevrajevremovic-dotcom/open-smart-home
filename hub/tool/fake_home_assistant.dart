// A stand-in Home Assistant for tests and for trying the hub on a desk.
// Development only: it is not part of the hub's image.
//
//   dart run tool/fake_home_assistant.dart
//
// starts two homes on 127.0.0.1:18123 (fine) and :18124 (needs a look).
// Their tokens are `dev-token-a` and `dev-token-b`; :18125 is left off, so
// a home pointed there shows as not answering.
import 'dart:convert';
import 'dart:io';

class FakeHomeAssistant {
  FakeHomeAssistant({required this.token, required this.states});

  final String token;
  List<Map<String, Object?>> states;
  final calls = <String>[];
  DateTime Function() clock = DateTime.now;

  /// Off: the call is accepted and nothing comes of it.
  bool backupWorks = true;
  bool installWorks = true;

  /// Off: answers every request with 502, as a dead server behind a proxy.
  bool online = true;
  String version = '2026.12.1';
  Set<String> services = {
    'backup.create_automatic',
    'update.install',
    'homeassistant.restart',
    'light.turn_on',
  };

  HttpServer? _server;
  int get port => _server!.port;
  Uri get url => Uri.parse('http://127.0.0.1:$port');

  Future<void> start([int port = 0]) async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _server!.listen(_handle);
  }

  Future<void> stop() async => _server?.close(force: true);

  Future<void> _handle(HttpRequest r) async {
    final res = r.response..headers.contentType = ContentType.json;
    if (!online) {
      res.statusCode = 502;
      return res.close();
    }
    if (r.headers.value('authorization') != 'Bearer $token') {
      res.statusCode = 401;
      res.write('{"message":"Unauthorized"}');
      return res.close();
    }
    final path = r.uri.path;
    if (r.method == 'GET' && path == '/api/config') {
      res.write(jsonEncode({'version': version, 'location_name': 'Home'}));
    } else if (r.method == 'GET' && path == '/api/states') {
      res.write(jsonEncode(states));
    } else if (r.method == 'GET' && path == '/api/services') {
      final byDomain = <String, Map<String, Object?>>{};
      for (final s in services) {
        final [d, n] = s.split('.');
        (byDomain[d] ??= {})[n] = {'name': n, 'fields': {}};
      }
      res.write(
        jsonEncode([
          for (final e in byDomain.entries)
            {'domain': e.key, 'services': e.value},
        ]),
      );
    } else if (r.method == 'POST' && path.startsWith('/api/services/')) {
      final name = path.substring('/api/services/'.length).replaceAll('/', '.');
      final body = await utf8.decoder.bind(r).join();
      calls.add(body.isEmpty || body == '{}' ? name : '$name $body');
      if (name == 'backup.create_automatic' && backupWorks) {
        _set(
          'sensor.backup_last_successful_automatic_backup',
          clock().toUtc().toIso8601String(),
        );
      }
      if (name == 'update.install' && installWorks) {
        final ids = (jsonDecode(body) as Map)['entity_id'] as List;
        states = [
          for (final s in states)
            if (ids.contains(s['entity_id'])) {...s, 'state': 'off'} else s,
        ];
      }
      res.write('[]');
    } else {
      res.statusCode = 404;
      res.write('{"message":"Not found"}');
    }
    await res.close();
  }

  void _set(String id, String state) {
    states = [
      for (final s in states)
        if (s['entity_id'] == id) {...s, 'state': state} else s,
    ];
  }
}

Map<String, Object?> state(
  String id,
  String state, [
  Map<String, Object?> attributes = const {},
]) => {'entity_id': id, 'state': state, 'attributes': attributes};

/// A home where everything is fine.
List<Map<String, Object?>> fineHome(DateTime now) => [
  state('light.dnevna_soba', 'on', {'friendly_name': 'Dnevna soba'}),
  state('sensor.temperatura', '21.5', {'friendly_name': 'Temperatura'}),
  state(
    'sensor.backup_last_successful_automatic_backup',
    now.subtract(const Duration(hours: 9)).toUtc().toIso8601String(),
    {'device_class': 'timestamp'},
  ),
];

/// A home with an offline device, a low battery and an update waiting.
List<Map<String, Object?>> troubledHome(DateTime now) => [
  state('light.garaza', 'unavailable', {'friendly_name': 'Svetlo garaža'}),
  state('sensor.vrata_baterija', '8', {
    'friendly_name': 'Senzor ulaznih vrata',
    'device_class': 'battery',
  }),
  state('update.home_assistant_core_update', 'on', {
    'friendly_name': 'Home Assistant Core',
    'supported_features': 31,
  }),
  state(
    'sensor.backup_last_successful_automatic_backup',
    now.subtract(const Duration(days: 6)).toUtc().toIso8601String(),
    {'device_class': 'timestamp'},
  ),
];

Future<void> main() async {
  final now = DateTime.now();
  final a = FakeHomeAssistant(token: 'dev-token-a', states: fineHome(now));
  final b = FakeHomeAssistant(token: 'dev-token-b', states: troubledHome(now));
  await a.start(18123);
  await b.start(18124);
  stdout.writeln('Fake homes on :18123 (dev-token-a) and :18124 (dev-token-b)');
}
