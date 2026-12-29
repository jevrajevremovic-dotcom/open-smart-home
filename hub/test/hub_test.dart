import 'dart:convert';
import 'dart:io';

import 'package:osh_hub/hub.dart';
import 'package:test/test.dart';

import '../tool/fake_home_assistant.dart';
import 'support.dart';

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
    var clock = DateTime.now();
    DateTime now() => clock;
    final sent = <(String, String, String)>[];
    late FakeChannel channel;
    final browsers = <Browser>[];
    Browser browser() => Browser(base)..let(browsers.add);

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('osh_hub_');
      clock = DateTime.now();
      sent.clear();
      channel = FakeChannel(sent);
      a = FakeHomeAssistant(token: 'token-a', states: fineHome(clock));
      b = FakeHomeAssistant(token: 'token-b', states: troubledHome(clock));
      await a.start();
      await b.start();
      final store = HubStore(File('${dir.path}/hub.json'));
      hub = Hub(
        HubConfig(
          dataDir: dir,
          webDir: Directory('web'),
          port: 0,
          passwordIterations: 1000,
          trustProxy: true,
        ),
        store: store,
        sealer: await TokenSealer.fromFile(File('${dir.path}/hub.key')),
        clock: now,
        alertChannels: () => [channel],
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

    Future<String> code(String secret, [DateTime? at]) =>
        Totp.code(Totp.fromBase32(secret), Totp.stepAt(at ?? now()));

    /// The first administrator, with two-step sign-in set up.
    Future<(Browser, String)> adminWithSecret() async {
      final x = browser();
      await x.ok('POST', '/api/setup', {
        'code': hub.setupCode,
        'username': 'nemanja',
        'name': 'Nemanja',
        'password': 'dugacka-lozinka',
      });
      final (blocked, json) = await x.call('GET', '/api/overview');
      expect(blocked, 403);
      expect(json['error'], 'totp_required');
      final start = await x.ok('POST', '/api/me/totp/start');
      expect(start['uri'], startsWith('otpauth://totp/'));
      expect(start['qr'], startsWith('<svg'));
      final secret = start['secret']! as String;
      final done = await x.ok('POST', '/api/me/totp/confirm', {
        'code': await code(secret),
      });
      expect((done['recovery']! as List).length, 10);
      return (x, secret);
    }

    Future<Browser> admin() async => (await adminWithSecret()).$1;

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
      final adminId =
          (adminEntry.firstWhere((e) => (e as Map)['text'] == 'Ugovor potpisan')
              as Map)['id'];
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
      // Someone guessing elsewhere does not lock the owner out.
      final h = browser()..from = '100.64.0.2';
      final home = await h.ok('POST', '/api/login', {
        'username': 'nemanja',
        'password': 'dugacka-lozinka',
      });
      expect(home['needsCode'], isTrue);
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

    test('two-step sign-in: a code after the password, never twice, '
        'recovery codes once, an administrator can reset it', () async {
      final (x, secret) = await adminWithSecret();
      final me = (await x.ok('GET', '/api/me'))['user']! as Map;
      expect(me['totp'], isTrue);
      expect(me['totpRequired'], isTrue);
      final (off, _) = await x.call('POST', '/api/me/totp/off', {
        'password': 'dugacka-lozinka',
        'code': '000000',
      });
      expect(off, 409, reason: 'required for administrators');

      final g = browser();
      final first = await g.ok('POST', '/api/login', {
        'username': 'nemanja',
        'password': 'dugacka-lozinka',
      });
      expect(first['needsCode'], isTrue);
      expect(g.cookies.containsKey('osh_hub'), isFalse);
      final (wrong, _) = await g.call('POST', '/api/login/code', {
        'challenge': first['challenge'],
        'code': '123456',
      });
      expect(wrong, 403);
      // The setup used this step's code: a little later, the next one.
      clock = clock.add(const Duration(seconds: 31));
      final c = await code(secret);
      await g.ok('POST', '/api/login/code', {
        'challenge': first['challenge'],
        'code': c,
      });
      expect(g.cookies.containsKey('osh_hub'), isTrue);

      final h = browser();
      final again = await h.ok('POST', '/api/login', {
        'username': 'nemanja',
        'password': 'dugacka-lozinka',
      });
      final (reused, _) = await h.call('POST', '/api/login/code', {
        'challenge': again['challenge'],
        'code': c,
      });
      expect(reused, 403, reason: 'a code works once');

      final codes =
          (await x.ok('POST', '/api/me/totp/recovery', {
                'code': await code(
                  secret,
                  clock.add(const Duration(seconds: 30)),
                ),
              }))['recovery']!
              as List;
      await h.ok('POST', '/api/login/code', {
        'challenge': again['challenge'],
        'code': codes.first,
      });
      final k = browser();
      final third = await k.ok('POST', '/api/login', {
        'username': 'nemanja',
        'password': 'dugacka-lozinka',
      });
      final (spent, _) = await k.call('POST', '/api/login/code', {
        'challenge': third['challenge'],
        'code': codes.first,
      });
      expect(spent, 403, reason: 'a recovery code works once');

      // A technician turns it on and loses the phone.
      await x.ok('POST', '/api/users', {
        'username': 'marko',
        'name': 'Marko',
        'password': 'markova-lozinka',
        'role': 'tech',
      });
      final t = browser();
      await t.ok('POST', '/api/login', {
        'username': 'marko',
        'password': 'markova-lozinka',
      });
      await t.ok('GET', '/api/overview');
      final ts =
          (await t.ok('POST', '/api/me/totp/start'))['secret']! as String;
      await t.ok('POST', '/api/me/totp/confirm', {'code': await code(ts)});
      final users = (await x.ok('GET', '/api/users'))['users']! as List;
      final marko =
          users.firstWhere((u) => (u as Map)['username'] == 'marko') as Map;
      expect(marko['totp'], isTrue);
      await x.ok('PATCH', '/api/users/${marko['id']}', {'resetTotp': true});
      final (out, _) = await t.call('GET', '/api/overview');
      expect(out, 401, reason: 'signed out when reset');
      final back = await t.ok('POST', '/api/login', {
        'username': 'marko',
        'password': 'markova-lozinka',
      });
      expect(back['needsCode'], isNull);
    });

    test('on call: told after 10 silent minutes, escalated after 15 '
        'more, taken over, told when the home is back', () async {
      final x = await admin();
      final me = (await x.ok('GET', '/api/me'))['user']! as Map;
      await x.ok('PATCH', '/api/me', {'email': 'nemanja@example.com'});
      await x.ok('POST', '/api/users', {
        'username': 'marko',
        'name': 'Marko',
        'password': 'markova-lozinka',
        'role': 'tech',
      });
      final users = (await x.ok('GET', '/api/users'))['users']! as List;
      final marko =
          users.firstWhere((u) => (u as Map)['username'] == 'marko') as Map;
      final t = browser();
      await t.ok('POST', '/api/login', {
        'username': 'marko',
        'password': 'markova-lozinka',
      });
      final (badMail, _) = await t.call('PATCH', '/api/me', {
        'email': 'nije-mejl',
      });
      expect(badMail, 400);
      await t.ok('PATCH', '/api/me', {'email': 'marko@example.com'});
      await t.ok('POST', '/api/me/test');
      expect(sent.single.$1, 'Marko');
      sent.clear();

      await x.ok('PUT', '/api/settings', {
        'enabled': true,
        'downMinutes': 10,
        'escalateMinutes': 15,
        'rotation': [marko['id'], me['id']],
        'rotationStart': clock.toIso8601String().substring(0, 10),
        'rotationDays': 7,
      });
      final id = (await x.ok('POST', '/api/homes', {
        'name': 'Stan Jovanović',
        'url': '${b.url}',
        'token': 'token-b',
      }))['id'];
      await x.ok('PUT', '/api/homes/$id/contract', {
        'client': 'Jovan Jovanović',
      });
      expect((await t.ok('GET', '/api/alerts'))['onCall'], {
        'id': marko['id'],
        'name': 'Marko',
      });

      b.online = false;
      await hub.pollAll();
      expect(sent, isEmpty, reason: 'not yet 10 minutes');
      clock = clock.add(const Duration(minutes: 11));
      await hub.pollAll();
      expect(sent.map((m) => m.$1), ['Marko']);
      expect(sent.single.$2, contains('Stan Jovanović'));
      expect(sent.single.$3, contains('Jovan Jovanović'));
      sent.clear();
      clock = clock.add(const Duration(minutes: 5));
      await hub.checkAlerts();
      expect(sent, isEmpty, reason: 'once, not every poll');

      var overview = await x.ok('GET', '/api/overview');
      final alert =
          ((overview['homes']! as List).single as Map)['alert'] as Map;
      expect(alert['kind'], 'down');
      expect(alert['ackByName'], isNull);
      clock = clock.add(const Duration(minutes: 11));
      await hub.checkAlerts();
      expect(sent.map((m) => m.$1), ['Nemanja'], reason: 'escalated');
      expect(sent.single.$2, startsWith('Niko nije preuzeo'));
      sent.clear();

      await t.ok('POST', '/api/alerts/${alert['id']}/ack');
      overview = await x.ok('GET', '/api/overview');
      expect(
        (((overview['homes']! as List).single as Map)['alert']
            as Map)['ackByName'],
        'Marko',
      );

      b.online = true;
      clock = clock.add(const Duration(minutes: 2));
      await hub.pollAll();
      expect(sent.map((m) => m.$1).toSet(), {'Marko', 'Nemanja'});
      expect(sent.first.$2, contains('ponovo javlja'));
      expect(sent.first.$3, contains('Marko'));
      overview = await x.ok('GET', '/api/overview');
      expect(((overview['homes']! as List).single as Map)['alert'], isNull);
      final settings = await x.ok('GET', '/api/settings');
      expect(settings.toString(), isNot(contains('Sealed')));
    });

    Future<String> watched(Browser x, FakeHomeAssistant home) async {
      await x.ok('PATCH', '/api/me', {'email': 'nemanja@example.com'});
      await x.ok('PUT', '/api/settings', {
        'enabled': true,
        'downMinutes': 10,
        'escalateMinutes': 60,
      });
      return (await x.ok('POST', '/api/homes', {
            'name': 'Stan Jovanović',
            'url': '${home.url}',
            'token': home.token,
          }))['id']!
          as String;
    }

    test('an alert that reached nobody is sent again', () async {
      final x = await admin();
      await watched(x, b);
      b.online = false;
      await hub.pollAll();
      clock = clock.add(const Duration(minutes: 11));
      channel.online = false;
      await hub.pollAll();
      expect(sent, isEmpty);
      await hub.checkAlerts();
      channel.online = true;
      await hub.checkAlerts();
      expect(sent, isEmpty, reason: 'waits a minute first');
      clock = clock.add(const Duration(minutes: 1));
      await hub.checkAlerts();
      expect(sent.single.$2, contains('ne javlja'));
      clock = clock.add(const Duration(minutes: 5));
      await hub.checkAlerts();
      expect(sent, hasLength(1), reason: 'once it arrived, no more');
    });

    test('the hub without internet does not blame the homes', () async {
      final x = await admin();
      final id = await watched(x, b);
      await hub.pollAll();
      final before = hub.lastPoll;
      await b.stop();
      channel.online = false;
      for (var i = 0; i < 3; i++) {
        clock = clock.add(const Duration(minutes: 11));
        await hub.pollAll();
      }
      expect(hub.offlineSince, isNotNull);
      expect(hub.lastPoll, before, reason: 'the screen says it is not fresh');
      expect(hub.store.health[id]!.failure, isNull);
      expect(hub.store.alerts, isEmpty);
      expect((await x.ok('GET', '/api/overview'))['offlineSince'], isNotNull);

      // The internet is back, the home is not: now it is the home.
      channel.online = true;
      await hub.pollAll();
      expect(hub.offlineSince, isNull);
      expect(sent, isEmpty, reason: 'silent since now, not since then');
      clock = clock.add(const Duration(minutes: 11));
      await hub.pollAll();
      expect(sent.single.$2, contains('ne javlja'));
    });

    test('signed-in browsers: listed, ended, and never for ever', () async {
      final (x, secret) = await adminWithSecret();
      final g = browser()..from = '100.64.0.9';
      clock = clock.add(const Duration(seconds: 31));
      final login = await g.ok('POST', '/api/login', {
        'username': 'nemanja',
        'password': 'dugacka-lozinka',
      });
      await g.ok('POST', '/api/login/code', {
        'challenge': login['challenge'],
        'code': await code(secret),
      });
      var list = (await x.ok('GET', '/api/me/sessions'))['sessions']! as List;
      expect(list, hasLength(2));
      expect(list.where((s) => (s as Map)['current'] == true), hasLength(1));
      expect(list.toString(), contains('100.64.0.9'));
      await x.ok('DELETE', '/api/me/sessions');
      expect((await g.call('GET', '/api/overview')).$1, 401);
      list = (await x.ok('GET', '/api/me/sessions'))['sessions']! as List;
      expect(list, hasLength(1));

      // Used every week, it still ends after 90 days.
      for (var week = 0; week < 12; week++) {
        clock = clock.add(const Duration(days: 7));
        await x.ok('GET', '/api/overview');
      }
      clock = clock.add(const Duration(days: 7));
      expect((await x.call('GET', '/api/overview')).$1, 401);
    });

    test('codes for new recovery codes are limited too', () async {
      final x = await admin();
      for (var i = 0; i < 5; i++) {
        final (s, _) = await x.call('POST', '/api/me/totp/recovery', {
          'code': '00000$i',
        });
        expect(s, 403);
      }
      final (s, _) = await x.call('POST', '/api/me/totp/recovery', {
        'code': '000009',
      });
      expect(s, 429);
    });

    test('backups: encrypted, need the account password, come back', () async {
      final x = await admin();
      await watched(x, b);
      expect((await x.call('POST', '/api/backups')).$1, 409);
      final (denied, _) = await x.call('PUT', '/api/backups/password', {
        'account': 'pogresna',
        'password': 'rezervna-lozinka',
      });
      expect(denied, 403);
      await x.ok('PUT', '/api/backups/password', {
        'account': 'dugacka-lozinka',
        'password': 'rezervna-lozinka',
      });
      await hub.pollAll();
      await hub.pollAll();
      final files = await HubBackup.list(hub.backupDir);
      expect(files, hasLength(1), reason: 'one a day by itself');
      final text = await files.single.readAsString();
      expect(text, isNot(contains('Jovanović')));
      await expectLater(
        HubBackup.open(text, 'pogresna-lozinka'),
        throwsA(isA<BackupException>()),
      );

      final target = await Directory.systemTemp.createTemp('osh_restore_');
      addTearDown(() => target.delete(recursive: true));
      await File('${target.path}/hub.json').writeAsString('{"old":true}');
      await HubBackup.restore(files.single, 'rezervna-lozinka', target);
      final store = HubStore(File('${target.path}/hub.json'));
      await store.load();
      final sealer = await TokenSealer.fromFile(File('${target.path}/hub.key'));
      final home = store.homes.single;
      expect(await sealer.open(home.sealedToken, home.id), 'token-b');
      expect(
        target.listSync().where((f) => f.path.endsWith('.before-restore')),
        hasLength(1),
        reason: 'the old data is kept',
      );
    });

    test('a watcher from outside sees when reading the homes stops', () async {
      final x = browser();
      await hub.pollAll();
      expect((await x.call('GET', '/healthz')).$1, 200);
      clock = clock.add(const Duration(hours: 1));
      expect((await x.call('GET', '/healthz')).$1, 503);
    });

    test('a long "needs a look" waits for the morning', () async {
      final x = await admin();
      await x.ok('PATCH', '/api/me', {'email': 'nemanja@example.com'});
      await x.ok('PUT', '/api/settings', {
        'enabled': true,
        'attention': true,
        'attentionHours': 2,
        'quietFrom': 22,
        'quietTo': 7,
      });
      clock = DateTime(2026, 12, 21, 20);
      await x.ok('POST', '/api/homes', {
        'name': 'Stan Jovanović',
        'url': '${b.url}',
        'token': 'token-b',
      });
      clock = DateTime(2026, 12, 21, 23);
      await hub.pollAll();
      expect(sent, isEmpty, reason: 'quiet hours');
      clock = DateTime(2026, 12, 22, 7, 1);
      await hub.checkAlerts();
      expect(sent.single.$2, contains('traži pažnju'));
    });

    test(
      'a known fault keeps no home yellow, until the device works',
      () async {
        final x = await admin();
        // Only the fresh backup and the lamp in the garage.
        void lamp(String value) => b.states = [
          ...fineHome(clock),
          state('light.garaza', value, {'friendly_name': 'Svetlo garaža'}),
          state('sensor.vrata_baterija', '8', {
            'friendly_name': 'Senzor vrata',
            'device_class': 'battery',
          }),
        ];
        lamp('unavailable');
        final home = await x.ok('POST', '/api/homes', {
          'name': 'Stan Jovanović',
          'url': '${b.url}',
          'token': 'token-b',
        });
        final path = '/api/homes/${home['id']}';
        Future<Map<String, Object?>> health() async {
          await hub.pollAll();
          return (await x.ok('GET', path))['health']! as Map<String, Object?>;
        }

        var h = await health();
        expect(h['level'], 'attention');
        // What the page sends back is what it was given.
        final lampKey = (h['faults']! as List)
            .cast<Map<String, Object?>>()
            .singleWhere((f) => f['label'] == 'Svetlo garaža')['key'];
        expect(lampKey, isNotNull);
        final (missing, _) = await x.call('PUT', '$path/known', {
          'fault': 'device:light.nema',
        });
        expect(missing, 404);

        await x.ok('PUT', '$path/known', {
          'fault': lampKey,
          'note': 'čeka se deo',
        });
        h = await health();
        expect(h['level'], 'attention', reason: 'the battery is still new');
        expect(h['openUnavailable'], isEmpty);
        expect(h['unavailable'], ['Svetlo garaža']);
        await x.ok('PUT', '$path/known', {
          'fault': 'battery:sensor.vrata_baterija',
        });
        h = await health();
        expect(h['level'], 'ok');
        expect((h['known']! as Map)['device:light.garaza'], {
          'by': isNotEmpty,
          'at': isNotEmpty,
          'note': 'čeka se deo',
          'byName': 'Nemanja',
        });
        // Kept on disk.
        final again = HubStore(hub.store.file);
        await again.load();
        expect(again.health[home['id']]!.level(clock), HomeLevel.ok);

        // Home Assistant restarts: the lamp is not back only because it is
        // not known yet, or missing.
        lamp('unknown');
        await health();
        lamp('unavailable');
        expect((await health())['level'], 'ok');
        b.states = fineHome(clock);
        await health();
        lamp('unavailable');
        expect((await health())['level'], 'ok');

        // It works, then breaks again: that is news.
        lamp('off');
        expect((await health())['level'], 'ok');
        lamp('unavailable');
        h = await health();
        expect(h['level'], 'attention');
        expect(h['openUnavailable'], ['Svetlo garaža']);

        // Taken back by hand.
        await x.ok('PUT', '$path/known', {'fault': 'device:light.garaza'});
        expect((await health())['level'], 'ok');
        await x.ok('PUT', '$path/known', {
          'fault': 'device:light.garaza',
          'known': false,
        });
        expect((await health())['level'], 'attention');
      },
    );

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
