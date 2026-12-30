import 'dart:io';

import 'package:osh_hub/hub.dart';
import 'package:test/test.dart';

import '../tool/fake_home_assistant.dart';
import 'support.dart';

typedef Json = Map<String, Object?>;

void main() {
  group('availability', () {
    final day = DateTime(2026, 12, 1);
    DateTime at(int hour, [int minute = 0]) =>
        day.add(Duration(hours: hour, minutes: minute));
    Outage out(DateTime a, DateTime? b, [FailureKind? k]) =>
        Outage(homeId: 'h', from: a, to: b, failure: k ?? FailureKind.network);
    Availability of(
      List<Outage> outages, {
      List<BlindSpot> blind = const [],
      DateTime? since,
      DateTime? now,
    }) => Availability.of(
      since: since ?? day,
      from: day,
      to: at(24),
      now: now ?? at(48),
      outages: outages,
      blind: blind,
    );

    test('a day with an outage, clipped to the day', () {
      expect(of([]).percent, 100);
      final a = of([out(at(1), at(7)), out(at(23), at(30))]);
      expect(a.down, const Duration(hours: 7));
      expect(a.outages, 2);
      expect(a.percent, 70.83);
      expect(of([out(at(-5), null)]).percent, 0);
    });

    test('never rounded up to 100, never counts what was not watched', () {
      expect(
        of([out(at(1), at(1).add(const Duration(seconds: 2)))]).percent,
        99.99,
      );
      expect(of([], since: at(30)).percent, isNull);
      expect(of([], now: at(-1)).percent, isNull);
      final late = of([out(at(12), at(15))], since: at(12));
      expect(late.percent, 75);
    });

    test('the hub’s own blind spots count neither way', () {
      final a = of(
        [out(at(10), at(16))],
        blind: [BlindSpot(at(12), at(16)), BlindSpot(at(14), at(18))],
      );
      expect(a.watched, const Duration(hours: 18));
      expect(a.down, const Duration(hours: 2));
      final hidden = of([out(at(3), at(4))], blind: [BlindSpot(at(2), at(5))]);
      expect(hidden.outages, 0);
      expect(hidden.percent, 100);
    });

    test('a refused token is not an outage of the home', () {
      expect(of([out(at(1), at(20), FailureKind.auth)]).percent, 100);
    });
  });

  group('desk', () {
    late Directory dir;
    late Hub hub;
    late FakeHomeAssistant a;
    late FakeHomeAssistant b;
    var clock = DateTime.now();
    final sent = <(String, String, String)>[];
    final browsers = <Browser>[];

    HubStore store() => HubStore(File('${dir.path}/hub.json'));

    Future<Hub> start(HubStore store) async {
      final hub = Hub(
        HubConfig(
          dataDir: dir,
          webDir: Directory('web'),
          port: 0,
          clientPort: 0,
          clientUrl: 'https://klijent.example.com',
          passwordIterations: 1000,
        ),
        store: store,
        sealer: await TokenSealer.fromFile(File('${dir.path}/hub.key')),
        clock: () => clock,
        alertChannels: () => [FakeChannel(sent)],
      );
      await hub.start(poll: false);
      return hub;
    }

    Browser browser({bool client = false}) {
      final x = Browser(
        Uri.parse('http://127.0.0.1:${client ? hub.clientPort : hub.port}'),
      );
      browsers.add(x);
      return x;
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('osh_desk_');
      // Noon: outside the quiet hours.
      final n = DateTime.now();
      clock = DateTime(n.year, n.month, n.day, 12);
      sent.clear();
      a = FakeHomeAssistant(token: 'token-a', states: fineHome(clock));
      b = FakeHomeAssistant(token: 'token-b', states: troubledHome(clock));
      await a.start();
      await b.start();
      hub = await start(store()..settings.totpForAdmins = false);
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
      await x.ok('PATCH', '/api/me', {'email': 'nemanja@example.com'});
      return x;
    }

    Future<String> home(
      Browser x,
      FakeHomeAssistant ha,
      String name, [
      Json contract = const {},
    ]) async {
      final id =
          (await x.ok('POST', '/api/homes', {
                'name': name,
                'url': '${ha.url}',
                'token': ha.token,
                'region': name.split(' ').last,
              }))['id']!
              as String;
      await x.ok('PUT', '/api/homes/$id/contract', contract);
      return id;
    }

    Future<(Browser, String)> tech(Browser x, Json access) async {
      final u = await x.ok('POST', '/api/users', {
        'username': 'marko',
        'name': 'Marko',
        'password': 'markova-lozinka',
        'role': 'tech',
        ...access,
      });
      final t = browser();
      await t.ok('POST', '/api/login', {
        'username': 'marko',
        'password': 'markova-lozinka',
      });
      await t.ok('PATCH', '/api/me', {'email': 'marko@example.com'});
      return (t, (u['user']! as Map)['id']! as String);
    }

    Future<Browser> client(Browser x, List<String> homes) async {
      final r = await x.ok('POST', '/api/clients', {
        'name': 'Jovan',
        'email': 'Jovan@Example.com',
        'homeIds': homes,
      });
      expect(r['link'], 'https://klijent.example.com');
      final c = browser(client: true);
      await c.ok('POST', '/api/client/invite', {
        'invite': r['invite'],
        'password': 'jovanova-lozinka',
      });
      return c;
    }

    List<Json> list(Json j, String key) => (j[key]! as List).cast<Json>();

    test('a technician sees only the assigned homes, on every route', () async {
      final x = await admin();
      final mine = await home(x, a, 'Stan Vračar');
      final other = await home(x, b, 'Kuća Zemun');
      final (t, id) = await tech(x, {
        'allHomes': false,
        'homeIds': [mine],
      });
      final foreign =
          (await x.ok('POST', '/api/homes/$other/tickets', {
                'title': 'Tuđa',
              }))['id']!
              as String;

      final seen = await t.ok('GET', '/api/overview');
      expect(list(seen, 'homes').map((h) => h['id']), [mine]);
      await t.ok('GET', '/api/homes/$mine');
      for (final (method, path, body) in <(String, String, Object?)>[
        ('GET', '/api/homes/$other', null),
        ('POST', '/api/homes/$other/check', null),
        ('GET', '/api/homes/$other/actions', null),
        ('POST', '/api/homes/$other/actions/restart', null),
        ('PUT', '/api/homes/$other/known', {'fault': 'device:light.garaza'}),
        ('POST', '/api/homes/$other/entries', {'text': 'x'}),
        ('DELETE', '/api/homes/$other/entries/x', null),
        ('POST', '/api/homes/$other/tickets', {'title': 'x'}),
        ('GET', '/api/tickets/$foreign', null),
        ('PATCH', '/api/tickets/$foreign', {'assignee': id}),
        ('POST', '/api/tickets/$foreign/notes', {'text': 'x'}),
        ('POST', '/api/tickets/$foreign/done', {'text': 'x'}),
      ]) {
        final (status, _) = await t.call(method, path, body);
        expect(status, 404, reason: '$method $path');
      }
      expect(b.calls, isEmpty);
      expect((await t.ok('GET', '/api/tickets'))['open'], isEmpty);
      // Nor can a ticket be given to someone who may not see the home.
      final (bad, _) = await x.call('PATCH', '/api/tickets/$foreign', {
        'assignee': id,
      });
      expect(bad, 400);
      final (clients, _) = await t.call('GET', '/api/clients');
      expect(clients, 403);

      // By region.
      await x.ok('PATCH', '/api/users/$id', {
        'homeIds': <String>[],
        'regions': ['Zemun'],
      });
      expect(
        list(await t.ok('GET', '/api/overview'), 'homes').map((h) => h['id']),
        [other],
      );
      // Survives a restart; the administrator sees everything.
      final again = store();
      await again.load();
      expect(again.userById(id)!.sees(again.homeById(mine)!), isFalse);
      expect(again.users.first.sees(again.homeById(mine)!), isTrue);
    });

    test('an alert goes past a technician who may not see the home', () async {
      final x = await admin();
      final other = await home(x, b, 'Kuća Zemun');
      final (t, id) = await tech(x, {'allHomes': false});
      await x.ok('PUT', '/api/settings', {
        'enabled': true,
        'rotation': [id],
      });
      b.online = false;
      await hub.pollAll();
      clock = clock.add(const Duration(minutes: 11));
      await hub.pollAll();
      expect(sent.map((m) => m.$1), ['Nemanja']);
      expect((await t.ok('GET', '/api/alerts'))['alerts'], isEmpty);
      final alert = list(await x.ok('GET', '/api/alerts'), 'alerts').single;
      final (status, _) = await t.call(
        'POST',
        '/api/alerts/${alert['id']}/ack',
      );
      expect(status, 404);
      expect(hub.store.homeById(other), isNotNull);
    });

    test('a silent home opens one ticket; it closes itself if nobody '
        'touched it, else waits for the technician', () async {
      final x = await admin();
      final id = await home(x, b, 'Kuća Zemun', {
        'respondHours': 4,
        'resolveHours': 24,
      });
      await hub.pollAll();
      b.online = false;
      clock = clock.add(const Duration(minutes: 2));
      await hub.pollAll();
      expect((await x.ok('GET', '/api/tickets'))['open'], isEmpty);
      clock = clock.add(const Duration(minutes: 11));
      await hub.pollAll();
      await hub.pollAll();
      var t = list(await x.ok('GET', '/api/tickets'), 'open').single;
      expect(t['source'], 'auto');
      expect(t['number'], 1);
      expect(t['respondBy'], isNotNull);

      b.online = true;
      clock = clock.add(const Duration(minutes: 7));
      await hub.pollAll();
      expect((await x.ok('GET', '/api/tickets'))['open'], isEmpty);
      final av = (await x.ok('GET', '/api/homes/$id'))['availability']! as Json;
      expect((av['last30']! as Json)['downMinutes'], 18);
      expect((av['last30']! as Json)['outages'], 1);
      expect((av['days']! as List).length, 30);

      // Again, and this time someone takes it.
      b.online = false;
      clock = clock.add(const Duration(hours: 1));
      await hub.pollAll();
      clock = clock.add(const Duration(minutes: 11));
      await hub.pollAll();
      t = list(await x.ok('GET', '/api/tickets'), 'open').single;
      expect(t['number'], 2);
      clock = clock.add(const Duration(hours: 5));
      expect(
        ((await x.ok('GET', '/api/overview'))['homes']! as List).single,
        containsPair('tickets', {'open': 1, 'late': 1}),
        reason: 'nobody answered within 4 hours',
      );
      final me = ((await x.ok('GET', '/api/me'))['user']! as Json)['id'];
      final taken = await x.ok('PATCH', '/api/tickets/${t['id']}', {
        'assignee': me,
      });
      expect(taken['state'], 'working');
      expect(taken['respondLate'], isTrue);
      expect(taken['resolveLate'], isFalse);
      b.online = true;
      await hub.pollAll();
      t = await x.ok('GET', '/api/tickets/${t['id']}');
      expect(t['state'], 'working');
      expect(t['backAt'], isNotNull);
      await x.ok('POST', '/api/tickets/${t['id']}/done', {
        'text': 'Zamenjen ruter',
        'log': true,
        'kind': 'visit',
        'minutes': 30,
      });
      final h = await x.ok('GET', '/api/homes/$id');
      expect(list(h, 'entries').single['text'], 'Zamenjen ruter');
      expect((h['tickets']! as Json)['open'], 0);
      final (twice, _) = await x.call('POST', '/api/tickets/${t['id']}/done', {
        'text': 'x',
      });
      expect(twice, 409);
    });

    test('time the hub was off is not held against a home', () async {
      final x = await admin();
      final id = await home(x, b, 'Kuća Zemun');
      await hub.pollAll();
      await hub.stop();
      clock = clock.add(const Duration(hours: 10));
      final again = store();
      await again.load();
      hub = await start(again);
      expect(again.blind, hasLength(1));
      b.online = false;
      await hub.pollAll();
      clock = clock.add(const Duration(hours: 1));
      await hub.pollAll();
      final r = browser();
      await r.ok('POST', '/api/login', {
        'username': 'nemanja',
        'password': 'dugacka-lozinka',
      });
      final av = (await r.ok('GET', '/api/homes/$id'))['availability']! as Json;
      expect((av['last30']! as Json)['percent'], 0);
      expect((av['last30']! as Json)['downMinutes'], 60);
    });

    test('a client: invited once, sees only their home and nothing of the '
        'firm', () async {
      final x = await admin();
      final mine = await home(x, a, 'Stan Vračar', {
        'client': 'Jovan',
        'notes': 'interna beleška',
        'monthlyFee': 1500,
      });
      final other = await home(x, b, 'Kuća Zemun');
      final internal = await x.ok('POST', '/api/homes/$mine/tickets', {
        'title': 'samo za nas',
        'public': false,
      });
      final invite = await x.ok('POST', '/api/clients', {
        'name': 'Jovan',
        'email': 'jovan@example.com',
        'homeIds': [mine],
      });
      final c = browser(client: true);
      final body = {'invite': invite['invite'], 'password': 'kratka'};
      expect((await c.call('POST', '/api/client/invite', body)).$1, 400);
      body['password'] = 'jovanova-lozinka';
      await c.ok('POST', '/api/client/invite', body);
      expect((await c.call('POST', '/api/client/invite', body)).$1, 403);

      a.states = [
        ...a.states,
        state('light.garaza', 'unavailable', {'friendly_name': 'Garaža'}),
      ];
      await hub.pollAll();
      await x.ok('PUT', '/api/homes/$mine/known', {
        'fault': 'device:light.garaza',
        'note': 'klijent ga je sam isključio',
      });

      final view = await c.ok('GET', '/api/client/homes');
      expect(list(view, 'homes').single['id'], mine);
      final health = list(view, 'homes').single['health']! as Map;
      expect(health['knownLabels'], ['Garaža']);
      final text = view.toString();
      for (final secret in [
        'interna beleška',
        'samo za nas',
        'klijent ga je sam isključio',
        '${a.url}',
        'token',
        'Nemanja',
        'Kuća Zemun',
      ]) {
        expect(text, isNot(contains(secret)), reason: secret);
      }
      expect(
        (await c.call('POST', '/api/client/homes/$other/tickets', {
          'title': 'x',
        })).$1,
        404,
      );
      expect(
        (await c.call('POST', '/api/client/tickets/${internal['id']}/notes', {
          'text': 'x',
        })).$1,
        404,
      );

      // The client's port has no staff side at all, and the client's cookie
      // opens nothing on the staff side.
      for (final path in ['/api/me', '/api/overview', '/api/homes/$mine']) {
        expect((await c.call('GET', path)).$1, 404, reason: path);
      }
      expect((await c.call('GET', '/ekran')).$1, 404);
      expect((await c.call('GET', '/')).$1, 200);
      final staffSide = browser()..cookies.addAll(c.cookies);
      expect((await staffSide.call('GET', '/api/overview')).$1, 401);
      staffSide.cookies['osh_hub'] = c.cookies['osh_client']!;
      expect((await staffSide.call('GET', '/api/overview')).$1, 401);
      final screen = browser()
        ..cookies['osh_screen'] = c.cookies['osh_client']!;
      expect((await screen.call('GET', '/api/overview')).$1, 401);

      // Signs in with the password; turned off, it is over at once.
      final again = browser(client: true);
      expect(
        (await again.call('POST', '/api/client/login', {
          'email': 'jovan@example.com',
          'password': 'pogresna-lozinka',
        })).$1,
        401,
      );
      await again.ok('POST', '/api/client/login', {
        'email': 'Jovan@example.com',
        'password': 'jovanova-lozinka',
      });
      final account = (invite['client']! as Json)['id'];
      await x.ok('PATCH', '/api/clients/$account', {'disabled': true});
      expect((await again.call('GET', '/api/client/homes')).$1, 401);
      final audit = await x.ok('GET', '/api/audit');
      expect(audit.toString(), isNot(contains('jovanova')));
    });

    test(
      'a client reports a fault, staff answer, the client reopens',
      () async {
        final x = await admin();
        final id = await home(x, a, 'Stan Vračar');
        final c = await client(x, [id]);
        await x.ok('PUT', '/api/settings', {'enabled': true});
        var view = await c.ok('POST', '/api/client/homes/$id/tickets', {
          'title': 'Ne radi svetlo',
          'text': 'U kupatilu',
        });
        final t = list(list(view, 'homes').single, 'tickets').single;
        await hub.stop();
        expect(sent.single.$1, 'Nemanja');
        expect(sent.single.$2, contains('Ne radi svetlo'));
        sent.clear();
        final s = store();
        await s.load();
        hub = await start(s);
        final x2 = browser();
        await x2.ok('POST', '/api/login', {
          'username': 'nemanja',
          'password': 'dugacka-lozinka',
        });
        await x2.ok('POST', '/api/tickets/${t['id']}/notes', {
          'text': 'interno: osigurač?',
        });
        final answered = await x2.ok('POST', '/api/tickets/${t['id']}/notes', {
          'text': 'Dolazimo sutra',
          'public': true,
        });
        expect(answered['respondedAt'], isNotNull);
        await x2.ok('POST', '/api/tickets/${t['id']}/done', {
          'text': 'Zamenjena sijalica',
        });
        final c2 = browser(client: true)..cookies.addAll(c.cookies);
        view = await c2.ok('GET', '/api/client/homes');
        var mine = list(list(view, 'homes').single, 'tickets').single;
        expect(mine['state'], 'done');
        expect(list(mine, 'notes').map((n) => n['text']), [
          'Dolazimo sutra',
          'Zamenjena sijalica',
        ]);
        view = await c2.ok('POST', '/api/client/tickets/${t['id']}/notes', {
          'text': 'I dalje ne radi',
        });
        mine = list(list(view, 'homes').single, 'tickets').single;
        expect(mine['state'], 'open');
        await hub.stop();
        expect(sent.map((m) => m.$1), ['Jovan', 'Jovan', 'Nemanja']);
        expect(sent[0].$3, contains('https://klijent.example.com'));
        expect(sent.map((m) => m.$3).join(), isNot(contains('interno')));
      },
    );

    test('at night only an urgent report wakes anyone', () async {
      final x = await admin();
      final id = await home(x, a, 'Stan Vračar');
      final c = await client(x, [id]);
      await x.ok('PUT', '/api/settings', {'enabled': true});
      clock = DateTime(clock.year, clock.month, clock.day, 23);
      await c.ok('POST', '/api/client/homes/$id/tickets', {'title': 'Sitnica'});
      await c.ok('POST', '/api/client/homes/$id/tickets', {
        'title': 'Curi voda',
        'urgent': true,
      });
      await hub.settled();
      await hub.checkAlerts();
      await hub.settled();
      expect(sent.map((m) => m.$2).join(), contains('Curi voda'));
      expect(sent.map((m) => m.$2).join(), isNot(contains('Sitnica')));
      clock = clock.add(const Duration(hours: 9));
      await hub.checkAlerts();
      await hub.settled();
      expect(sent.last.$2, contains('Sitnica'));
    });

    test('remote actions wait for the client’s yes, one run each', () async {
      final x = await admin();
      final id = await home(x, b, 'Kuća Zemun', {'approvals': true});
      final path = '/api/homes/$id/actions';
      final (none, json) = await x.call('POST', '$path/updates');
      expect((none, json['error']), (409, 'approval_no_client'));
      final c = await client(x, [id]);

      final asked = await x.ok('POST', '$path/updates');
      expect(b.calls, isEmpty);
      expect(list(asked, 'approvals').single['state'], 'pending');
      expect((await x.call('POST', '$path/updates')).$1, 409);
      var a1 = list(
        list(await c.ok('GET', '/api/client/homes'), 'homes').single,
        'approvals',
      ).single;
      expect(a1['items'], ['Home Assistant Core']);
      await c.ok('POST', '/api/client/approvals/${a1['id']}', {
        'approve': true,
      });
      expect(
        (await c.call('POST', '/api/client/approvals/${a1['id']}', {
          'approve': false,
        })).$1,
        409,
      );
      expect(b.calls, isEmpty, reason: 'a technician starts it');

      // An update that came later was not on the client's list.
      b.states = [
        ...b.states,
        state('update.novo', 'on', {'friendly_name': 'Novo'}),
      ];
      await x.ok('POST', '/api/homes/$id/check');
      // A failed try does not use the yes up.
      b.online = false;
      expect((await x.call('POST', '$path/updates')).$1, 502);
      b.online = true;
      final ran = await x.ok('POST', '$path/updates');
      expect(b.calls, [
        'update.install {"entity_id":["update.home_assistant_core_update"]}',
      ]);
      expect(list(ran, 'approvals').single['state'], 'used');

      // Refused, and too old.
      await x.ok('POST', '$path/restart');
      a1 = list(
        list(await c.ok('GET', '/api/client/homes'), 'homes').single,
        'approvals',
      ).first;
      await c.ok('POST', '/api/client/approvals/${a1['id']}', {
        'approve': false,
      });
      await x.ok('POST', '$path/backup');
      clock = clock.add(const Duration(days: 8));
      final backup = hub.store.approvals.last;
      expect(backup.state(clock), ApprovalState.expired);
      expect(
        (await c.call('POST', '/api/client/approvals/${backup.id}', {
          'approve': true,
        })).$1,
        409,
      );
      expect(b.calls, hasLength(1));
    });

    group('maintenance', () {
      late Browser x;
      late String id;
      final update = {'friendly_name': 'HACS', 'supported_features': 1};
      final weekly = {'every': 'week', 'weekday': 2, 'hour': 3};

      Future<void> tick([Duration step = const Duration(minutes: 1)]) async {
        clock = clock.add(step);
        await hub.maintain();
        await hub.checkAlerts();
        await hub.settled();
      }

      Future<Json> plan(Json body) =>
          x.ok('PUT', '/api/homes/$id/maintenance', body);
      Json maintenance(Json home) => home['maintenance']! as Json;
      MaintenanceRun last() => hub.store.runs.last;
      Future<void> toDue() async {
        clock = hub.store.homeById(id)!.maintenance!.next!;
        await tick();
      }

      setUp(() async {
        a.clock = b.clock = () => clock;
        x = await admin();
        hub.store.settings.alerts.enabled = true;
        id = await home(x, b, 'Kuća Zemun');
      });

      test('the next time, by day, week and month', () {
        MaintenancePlan p(Every e, int day) => MaintenancePlan(
          every: e,
          weekday: day,
          hour: 3,
          updates: false,
          setBy: '',
          setAt: clock,
        );
        // A Wednesday.
        final now = DateTime(2026, 12, 30, 12);
        expect(p(Every.day, 1).nextAfter(now), DateTime(2026, 12, 31, 3));
        expect(p(Every.week, 3).nextAfter(now), DateTime(2027, 1, 6, 3));
        expect(p(Every.month, 5).nextAfter(now), DateTime(2027, 1, 1, 3));
        expect(p(Every.month, 4).nextAfter(now), DateTime(2027, 1, 7, 3));
        expect(
          p(Every.week, 3).nextAfter(DateTime(2027, 1, 6, 3)),
          DateTime(2027, 1, 13, 3),
        );
      });

      test('backup first, then updates one by one, its own last', () async {
        b.states = [
          ...b.states,
          state('update.hacs_update', 'on', update),
          state('update.brava', 'on', {...update, 'device_class': 'firmware'}),
          state('update.bez_instalacije', 'on', {'supported_features': 0}),
        ];
        await plan({...weekly, 'updates': true});
        await tick();
        expect(b.calls, isEmpty, reason: 'not due yet');
        await toDue();
        expect(b.calls, ['backup.create_automatic']);
        await tick();
        expect(b.calls.last, contains('update.hacs_update'));
        await tick();
        expect(b.calls.last, contains('home_assistant_core'));
        expect(b.calls, hasLength(3));
        await tick();
        expect(last().step, RunStep.settle);
        await tick(const Duration(minutes: 10));
        expect(last().step, RunStep.done);
        expect(last().installed, ['HACS', 'Home Assistant Core']);
        final h = await x.ok('GET', '/api/homes/$id');
        expect(
          list(h, 'entries').first['text'],
          'maintenance|HACS|Home Assistant Core',
        );
        expect(h['ticketList'], isEmpty);
        // Not again until next week.
        await tick();
        expect(b.calls, hasLength(3));
        expect(
          hub.store.homeById(id)!.maintenance!.next!.difference(last().at),
          greaterThan(const Duration(days: 6)),
        );
      });

      test('no update without a confirmed backup', () async {
        b.backupWorks = false;
        await plan({...weekly, 'updates': true});
        await toDue();
        await tick(const Duration(minutes: 59));
        expect(last().active, isTrue);
        await tick();
        expect(last().reason, 'backup_unconfirmed');
        expect(b.calls, ['backup.create_automatic']);
        expect(sent, isEmpty, reason: 'quiet hours');
        await tick(const Duration(hours: 5));
        expect(sent.single.$2, contains('Zakazano održavanje'));
        // The same trouble a week later: the same ticket.
        await toDue();
        await tick(const Duration(hours: 1));
        expect(hub.store.runs, hasLength(2));
        expect(hub.store.tickets.single.notes, hasLength(1));

        // A Home Assistant without that backup is told apart.
        b.services = {'update.install'};
        await toDue();
        expect(last().reason, 'backup_missing');
      });

      test('a restart is no alarm, a home that stays silent is', () async {
        await plan({...weekly, 'updates': true});
        await toDue();
        await tick();
        expect(last().step, RunStep.update);
        b.online = false;
        await tick();
        await tick(const Duration(minutes: 20));
        expect(hub.store.alerts, isEmpty);
        expect(hub.store.tickets, isEmpty);
        await tick(const Duration(minutes: 10));
        expect(last().reason, 'silent');
        expect(hub.store.alerts, hasLength(1));
        expect(hub.store.tickets, hasLength(1), reason: 'one, not two');
      });

      test('devices silent since the updates are named', () async {
        await plan({...weekly, 'updates': true});
        await toDue();
        await tick();
        b.states = [
          ...b.states,
          state('light.hodnik', 'unavailable', {'friendly_name': 'Hodnik'}),
        ];
        await tick();
        await tick(const Duration(minutes: 30));
        expect(last().reason, 'new_faults');
        expect(last().broken, ['Hodnik']);
        expect(hub.store.tickets.single.text, contains('Hodnik'));
      });

      test('a silent home is tried through the window, then missed', () async {
        await plan(weekly);
        b.online = false;
        await toDue();
        expect(hub.store.runs, isEmpty);
        await tick(const Duration(hours: 1));
        expect(hub.store.runs, isEmpty);
        await tick(const Duration(hours: 2));
        expect(last().step, RunStep.missed);
        expect(last().reason, 'silent');
        expect(b.calls, isEmpty);
      });

      test('nothing new after the window; survives a restart', () async {
        await plan({...weekly, 'updates': true});
        await toDue();
        await hub.stop();
        final again = store();
        await again.load();
        hub = await start(again);
        expect(hub.store.runs.single.active, isTrue);
        await tick(const Duration(hours: 4));
        expect(last().step, RunStep.done);
        expect(last().left, 1);
        expect(b.calls, ['backup.create_automatic'], reason: 'asked once');
      });

      test('the client says yes to the plan, and can take it back', () async {
        await x.ok('PUT', '/api/homes/$id/contract', {'approvals': true});
        final path = '/api/homes/$id/maintenance';
        final (none, json) = await x.call('PUT', path, weekly);
        expect((none, json['error']), (409, 'approval_no_client'));
        final c = await client(x, [id]);
        Json shown(Json j) => maintenance(list(j, 'homes').single);
        final mine = '/api/client/homes/$id/maintenance';

        var p = maintenance(await plan({...weekly, 'updates': true}));
        expect((p['plan']! as Json)['state'], 'pending');
        await hub.settled();
        expect(sent.last.$3, contains('utorak'));
        clock = clock.add(const Duration(days: 8));
        await tick();
        expect(b.calls, isEmpty);

        p = shown(await c.ok('GET', '/api/client/homes'));
        final seen = p['plan']! as Json;
        expect(seen.containsKey('setByName'), isFalse);
        // Changed while they were reading: that yes is not for this plan.
        await plan({...weekly, 'hour': 4, 'updates': true});
        expect(
          (await c.call('POST', mine, {
            'approve': true,
            'setAt': seen['setAt'],
          })).$1,
          409,
        );
        p = shown(await c.ok('GET', '/api/client/homes'));
        final setAt = (p['plan']! as Json)['setAt'];
        p = shown(await c.ok('POST', mine, {'approve': true, 'setAt': setAt}));
        expect((p['plan']! as Json)['state'], 'on');
        // Saving the same again keeps the yes.
        p = maintenance(await plan({...weekly, 'hour': 4, 'updates': true}));
        expect((p['plan']! as Json)['state'], 'on');

        await toDue();
        expect(b.calls, ['backup.create_automatic']);
        // Taken back during the run: nothing more is started.
        await c.ok('POST', mine, {'approve': false, 'setAt': setAt});
        await tick();
        expect(last().step, RunStep.done);
        expect(b.calls, hasLength(1));
        clock = clock.add(const Duration(days: 8));
        await tick();
        expect(b.calls, hasLength(1));

        // Not for somebody else's home.
        hub.store.clients.single.homeIds.clear();
        expect(
          (await c.call('POST', mine, {'approve': true, 'setAt': setAt})).$1,
          404,
        );
      });

      test('only who sees the home sets it; bad times are refused', () async {
        final (t, _) = await tech(x, {'allHomes': false});
        final path = '/api/homes/$id/maintenance';
        expect((await t.call('PUT', path, weekly)).$1, 404);
        expect((await t.call('DELETE', path)).$1, 404);
        expect((await x.call('PUT', path, {...weekly, 'hour': 24})).$1, 400);
        await plan(weekly);
        final off = await x.ok('DELETE', path);
        expect(off['maintenance'], isNull);
      });
    });

    test('a removed home leaves nothing behind', () async {
      final x = await admin();
      final id = await home(x, a, 'Stan Vračar');
      final c = await client(x, [id]);
      await c.ok('POST', '/api/client/homes/$id/tickets', {'title': 'x'});
      await x.ok('DELETE', '/api/homes/$id');
      expect(hub.store.tickets, isEmpty);
      expect((await c.ok('GET', '/api/client/homes'))['homes'], isEmpty);
    });
  });
}
