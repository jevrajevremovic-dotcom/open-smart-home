import 'dart:convert';
import 'dart:io';

import 'package:osh_hub/hub.dart';
import 'package:test/test.dart';

import '../tool/fake_home_assistant.dart';

/// A browser: keeps its cookies, sends the hub's own header.
class Browser {
  Browser(this.base);

  final Uri base;
  final cookies = <String, String>{};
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

void main() {
  group('rules', () {
    test('a home summary, the same as the app', () {
      final now = DateTime(2026, 12, 21, 12);
      final fine = summarizeStates(fineHome(now), now: now);
      expect(fine.level(now), HomeLevel.ok);
      final troubled = summarizeStates(troubledHome(now), now: now);
      expect(troubled.level(now), HomeLevel.attention);
      expect(troubled.unavailable, ['Svetlo garaža']);
      expect(troubled.lowBatteries, ['Senzor ulaznih vrata (8 %)']);
      expect(troubled.updateIds, ['update.home_assistant_core_update']);
      expect(troubled.backupOld(now), isTrue);
      final back = HomeHealth.fromJson(
        jsonDecode(jsonEncode(troubled.toJson())) as Map<String, Object?>,
      );
      expect(back.lowBatteries, troubled.lowBatteries);
    });

    test('paid months and overdue', () {
      final now = DateTime(2026, 12, 21);
      expect(extendPaid(null, 1, now), DateTime(2027, 1, 21));
      expect(extendPaid(DateTime(2027, 1, 31), 1, now), DateTime(2027, 2, 28));
      expect(extendPaid(DateTime(2026, 10, 1), 3, now), DateTime(2027, 3, 21));
      final c = Contract(monthlyFee: 1500, paidUntil: DateTime(2026, 12, 20));
      expect(c.overdue(DateTime(2026, 12, 20, 23)), isFalse);
      expect(c.overdue(DateTime(2026, 12, 21)), isTrue);
      expect(Contract().overdue(now), isFalse, reason: 'no subscription');
    });

    test('sealed tokens open only for their home; passwords verify', () async {
      final sealer = TokenSealer(randomBytes(32));
      final sealed = await sealer.seal('secret-token', 'home-1');
      expect(sealed, isNot(contains('secret-token')));
      expect(await sealer.open(sealed, 'home-1'), 'secret-token');
      await expectLater(sealer.open(sealed, 'home-2'), throwsA(anything));
      const hasher = PasswordHasher(iterations: 1000);
      final hash = await hasher.hash('correct horse');
      expect(await hasher.verify('correct horse', hash), isTrue);
      expect(await hasher.verify('wrong horse', hash), isFalse);
    });
  });

  group('hub', () {
    late Directory dir;
    late Hub hub;
    late FakeHomeAssistant a;
    late FakeHomeAssistant b;
    late Uri base;
    final browsers = <Browser>[];
    Browser browser() => Browser(base)..let(browsers.add);

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('osh_hub_');
      final now = DateTime.now();
      a = FakeHomeAssistant(token: 'token-a', states: fineHome(now));
      b = FakeHomeAssistant(token: 'token-b', states: troubledHome(now));
      await a.start();
      await b.start();
      final store = HubStore(File('${dir.path}/hub.json'));
      hub = Hub(
        HubConfig(
          dataDir: dir,
          webDir: Directory('web'),
          port: 0,
          passwordIterations: 1000,
        ),
        store: store,
        sealer: await TokenSealer.fromFile(File('${dir.path}/hub.key')),
      );
      await hub.start(poll: false);
      base = Uri.parse('http://127.0.0.1:${hub.port}');
    });

    tearDown(() async {
      for (final x in browsers) {
        x.close();
      }
      browsers.clear();
      await hub.stop();
      await a.stop();
      await b.stop();
      await dir.delete(recursive: true);
    });

    Future<Browser> admin() async {
      final x = browser();
      await x.ok('POST', '/api/setup', {
        'code': hub.setupCode,
        'username': 'nemanja',
        'name': 'Nemanja',
        'password': 'dugacka-lozinka',
      });
      return x;
    }

    test('first administrator needs the one-time code', () async {
      final x = browser();
      expect((await x.ok('GET', '/api/me'))['setupNeeded'], isTrue);
      final (status, _) = await x.call('POST', '/api/setup', {
        'code': 'WRONG-CODE',
        'username': 'x',
        'name': 'X',
        'password': 'dugacka-lozinka',
      });
      expect(status, 403);
      await admin();
      expect(hub.setupCode, isNull);
      expect((await browser().ok('GET', '/api/me'))['setupNeeded'], isFalse);
    });

    test('homes: added with a checked token, read, sorted, nothing in the '
        'clear on disk', () async {
      final x = await admin();
      final (bad, badJson) = await x.call('POST', '/api/homes', {
        'name': 'Kuća Petrović',
        'url': '${a.url}',
        'token': 'wrong',
      });
      expect(bad, 422);
      expect(badJson['failure'], 'auth');
      await x.ok('POST', '/api/homes', {
        'name': 'Kuća Petrović',
        'url': '${a.url}/',
        'token': 'token-a',
      });
      await x.ok('POST', '/api/homes', {
        'name': 'Stan Jovanović',
        'url': '${b.url}',
        'token': 'token-b',
      });
      await x.ok('POST', '/api/homes', {
        'name': 'Vikendica',
        'url': 'http://127.0.0.1:9',
        'token': 'token-c',
        'force': true,
      });
      await hub.pollAll();
      final overview = await x.ok('GET', '/api/overview');
      final homes = (overview['homes']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(homes.map((h) => h['name']), [
        'Vikendica',
        'Stan Jovanović',
        'Kuća Petrović',
      ]);
      expect((homes[0]['health']! as Map)['level'], 'down');
      expect((homes[1]['health']! as Map)['level'], 'attention');
      expect((homes[2]['health']! as Map)['level'], 'ok');
      final disk = await File('${dir.path}/hub.json').readAsString();
      expect(disk, isNot(contains('token-a')));
      expect(disk, isNot(contains('token-b')));
      final detail = await x.ok('GET', '/api/homes/${homes[2]['id']}');
      expect(detail.toString(), isNot(contains('token-a')));
      expect(detail['url'], '${a.url}');
    });

    test('team: a technician services, the administrator manages', () async {
      final x = await admin();
      await x.ok('POST', '/api/users', {
        'username': 'Marko',
        'name': 'Marko',
        'password': 'markova-lozinka',
        'role': 'tech',
      });
      final t = browser();
      await t.ok('POST', '/api/login', {
        'username': 'marko',
        'password': 'markova-lozinka',
      });
      final (forbidden, _) = await t.call('POST', '/api/homes', {
        'name': 'X',
        'url': '${b.url}',
        'token': 'token-b',
      });
      expect(forbidden, 403);
      final id =
          (await x.ok('POST', '/api/homes', {
                'name': 'Stan Jovanović',
                'url': '${b.url}',
                'token': 'token-b',
              }))['id']!
              as String;
      await hub.pollAll();

      final actions = await t.ok('GET', '/api/homes/$id/actions');
      expect(actions['actions'], ['backup', 'updates', 'restart']);
      await t.ok('POST', '/api/homes/$id/actions/backup');
      await t.ok('POST', '/api/homes/$id/actions/updates');
      expect(b.calls, [
        'backup.create_automatic',
        'update.install {"entity_id":["update.home_assistant_core_update"]}',
      ]);
      await t.ok('POST', '/api/homes/$id/entries', {
        'kind': 'visit',
        'text': 'Zamenjena baterija',
        'minutes': 20,
        'charge': 800,
      });
      final home = await t.ok('POST', '/api/homes/$id/check');
      expect((home['health']! as Map)['level'], 'attention');
      final entries = (home['entries']! as List).cast<Map<String, Object?>>();
      expect(entries.first['byName'], 'Marko');
      expect(entries.length, 3);

      // The administrator's entries are not the technician's to delete.
      final adminEntry =
          (await x.ok('POST', '/api/homes/$id/entries', {
                'kind': 'other',
                'text': 'Ugovor potpisan',
              }))['entries']!
              as List;
      final adminId = (adminEntry.first as Map)['id'];
      final (cannot, _) = await t.call(
        'DELETE',
        '/api/homes/$id/entries/$adminId',
      );
      expect(cannot, 403);

      final (noContract, _) = await t.call('PUT', '/api/homes/$id/contract', {
        'client': 'X',
      });
      expect(noContract, 403);
      await x.ok('PUT', '/api/homes/$id/contract', {
        'client': 'Jovan Jovanović',
        'monthlyFee': 1500,
      });
      var overview = await t.ok('GET', '/api/overview');
      expect(((overview['homes']! as List).first as Map)['overdue'], isTrue);
      await x.ok('POST', '/api/homes/$id/paid', {'months': 3});
      overview = await t.ok('GET', '/api/overview');
      expect(((overview['homes']! as List).first as Map)['overdue'], isFalse);

      final audit = await x.ok('GET', '/api/audit');
      expect(
        (audit['events']! as List).map((e) => (e as Map)['action']),
        containsAll(['remote.backup', 'remote.updates', 'contract.paid']),
      );
      final (tAudit, _) = await t.call('GET', '/api/audit');
      expect(tAudit, 403);

      // Turned off: signed out everywhere at once.
      final users = (await x.ok('GET', '/api/users'))['users']! as List;
      final marko = users.firstWhere((u) => (u as Map)['username'] == 'marko');
      await x.ok('PATCH', '/api/users/${(marko as Map)['id']}', {
        'disabled': true,
      });
      final (out, _) = await t.call('GET', '/api/overview');
      expect(out, 401);
    });

    test('changes need the hub header; logins slow down after 5 misses; the '
        'last administrator stays', () async {
      final x = await admin();
      final (csrf, json) = await x.call('POST', '/api/users', {
        'username': 'y',
        'name': 'Y',
        'password': 'dugacka-lozinka',
      }, false);
      expect(csrf, 403);
      expect(json['error'], 'csrf');
      final g = browser();
      for (var i = 0; i < 5; i++) {
        final (s, _) = await g.call('POST', '/api/login', {
          'username': 'nemanja',
          'password': 'pogresna-$i',
        });
        expect(s, 401);
      }
      final (locked, _) = await g.call('POST', '/api/login', {
        'username': 'nemanja',
        'password': 'dugacka-lozinka',
      });
      expect(locked, 429);
      final me = (await x.ok('GET', '/api/me'))['user']! as Map;
      final (last, _) = await x.call('PATCH', '/api/users/${me['id']}', {
        'role': 'tech',
      });
      expect(last, 409);
    });

    test('an office screen pairs with a code, sees no money, can be '
        'revoked', () async {
      final x = await admin();
      final id = (await x.ok('POST', '/api/homes', {
        'name': 'Kuća Petrović',
        'url': '${a.url}',
        'token': 'token-a',
      }))['id'];
      await x.ok('PUT', '/api/homes/$id/contract', {
        'client': 'Petar Petrović',
        'contact': '+381 60 000 0000',
        'monthlyFee': 1500,
      });
      final s = browser();
      final (denied, _) = await s.call('GET', '/api/overview');
      expect(denied, 401);
      final code = (await s.ok('POST', '/api/screen/pair'))['code']! as String;
      expect((await s.ok('POST', '/api/screen/pair'))['code'], code);
      expect((await s.ok('GET', '/api/screen/status'))['paired'], isFalse);
      final (wrong, _) = await x.call('POST', '/api/screens', {
        'code': 'AAAAAA',
        'name': 'Kancelarija',
      });
      expect(wrong, 404);
      final screen = await x.ok('POST', '/api/screens', {
        'code': code.toLowerCase(),
        'name': 'Kancelarija',
      });
      expect((await s.ok('GET', '/api/screen/status'))['paired'], isTrue);
      final view = await s.ok('GET', '/api/overview');
      final home = (view['homes']! as List).single as Map;
      expect(home['client'], 'Petar Petrović');
      expect(home.containsKey('paidUntil'), isFalse);
      expect(home.containsKey('contract'), isFalse);
      expect(view.toString(), isNot(contains('+381')));
      final (staffOnly, _) = await s.call('GET', '/api/homes/$id');
      expect(staffOnly, 401);
      await x.ok('DELETE', '/api/screens/${screen['id']}');
      final (revoked, _) = await s.call('GET', '/api/overview');
      expect(revoked, 401);
    });

    test('the web pages are served with a strict policy', () async {
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      for (final path in ['/', '/ekran', '/static/app.js']) {
        final res = await (await client.getUrl(base.resolve(path))).close();
        await res.drain<void>();
        expect(res.statusCode, 200, reason: path);
        expect(
          res.headers.value('content-security-policy'),
          contains("script-src 'self'"),
        );
      }
      final res = await (await client.getUrl(
        base.resolve('/static/../hub.json'),
      )).close();
      await res.drain<void>();
      expect(res.statusCode, 404);
    });
  });
}

extension<T> on T {
  void let(void Function(T) f) => f(this);
}
