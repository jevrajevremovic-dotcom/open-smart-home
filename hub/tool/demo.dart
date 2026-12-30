// A hub with made-up homes, to see what it looks like and to try changes.
// Development only: it is not part of the hub's image, listens on this
// computer only and forgets everything when stopped.
//
//   dart run tool/demo.dart      → http://localhost:8180
//
// Sign in as `demo` (administrator), `marko` or `jelena` (technicians with
// some of the homes), and on /klijent as `ana@example.com` (a client). The
// password of all of them is `demo-lozinka`. The wall screen: /ekran.
import 'dart:io';
import 'dart:math';

import 'package:osh_hub/hub.dart';

import 'fake_home_assistant.dart';

const _password = 'demo-lozinka';

Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('osh_hub_demo_');
  final sealer = await TokenSealer.fromFile(File('${dir.path}/hub.key'));
  final store = HubStore(File('${dir.path}/hub.json'));
  final now = DateTime.now();
  DateTime ago({int days = 0, int hours = 0, int minutes = 0}) =>
      now.subtract(Duration(days: days, hours: hours, minutes: minutes));

  const hasher = PasswordHasher();
  final hash = await hasher.hash(_password);
  User person(String id, String name, Role role) => User(
    id: id,
    username: id,
    name: name,
    role: role,
    passwordHash: hash,
    createdAt: ago(days: 200),
    email: '$id@example.com',
  );
  store.users.addAll([
    person('demo', 'Demo Administrator', Role.admin),
    person('marko', 'Marko Serviser', Role.tech),
    person('jelena', 'Jelena Serviser', Role.tech),
  ]);
  store.users[1]
    ..allHomes = false
    ..regions = ['Beograd'];
  store.users[2]
    ..allHomes = false
    ..homeIds = ['demo-home-3', 'demo-home-6'];
  // Two-step sign-in would only be in the way here.
  store.settings.totpForAdmins = false;

  final fine = FakeHomeAssistant(token: 'dev-token-a', states: fineHome(now));
  final troubled = FakeHomeAssistant(
    token: 'dev-token-b',
    states: troubledHome(now),
  );
  await fine.start();
  await troubled.start();
  // A port nobody listens on: a home that does not answer.
  final gone = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final silent = 'http://127.0.0.1:${gone.port}';
  await gone.close();

  final homes = [
    ('Vila Petrović', 'Ana Petrović', 'troubled', 4500.0, 40, 'Beograd'),
    ('Stan Jovanović', 'Milan Jovanović', 'ok', 2000.0, 12, 'Beograd'),
    ('Kuća Ilić, Zemun', 'Porodica Ilić', 'troubled', 2500.0, 20, 'Beograd'),
    ('Vikendica Zlatibor', 'Dragan Simić', 'down', 1800.0, -9, 'Zlatibor'),
    ('Ordinacija Dental Plus', 'dr Vesna Kostić', 'ok', 6000.0, 75, 'Beograd'),
    ('Penthaus Novi Beograd', 'Stefan Marić', 'ok', 5000.0, 3, 'Beograd'),
    ('Kuća Nikolić, Novi Sad', 'Ivana Nikolić', 'ok', 0.0, 0, 'Novi Sad'),
    ('Apartmani Lipa', 'Lipa d.o.o.', 'ok', 7500.0, 28, 'Zlatibor'),
  ];
  final random = Random(7);
  for (final (i, (name, client, kind, fee, paid, region)) in homes.indexed) {
    final id = 'demo-home-$i';
    final since = ago(days: 90 + random.nextInt(300));
    store.homes.add(
      Home(
        id: id,
        name: name,
        url: switch (kind) {
          'ok' => '${fine.url}',
          'troubled' => '${troubled.url}',
          _ => silent,
        },
        sealedToken: await sealer.seal(
          kind == 'troubled' ? 'dev-token-b' : 'dev-token-a',
          id,
        ),
        createdAt: since,
        region: region,
        watchedSince: ago(days: 24 + i),
        contract: Contract(
          client: client,
          contact: '060 000 00${10 + i}',
          monthlyFee: fee == 0 ? null : fee,
          since: since,
          paidUntil: fee == 0 ? null : now.add(Duration(days: paid)),
          respondHours: fee > 4000 ? 4 : null,
          resolveHours: fee > 4000 ? 24 : null,
          approvals: i == 0,
        ),
        entries: [
          ServiceEntry(
            id: 'e$i-1',
            at: since,
            kind: ServiceKind.install,
            text: 'Montaža i puštanje u rad',
            minutes: 300,
            by: 'demo',
          ),
          ServiceEntry(
            id: 'e$i-2',
            at: ago(days: 3 + i),
            kind: ServiceKind.visit,
            text: 'Redovan pregled, zamenjene baterije u senzorima',
            minutes: 45,
            charge: 2400,
            by: i.isEven ? 'marko' : 'jelena',
          ),
        ],
      ),
    );
  }

  for (final (home, days, minutes) in [
    (0, 11, 95),
    (0, 4, 6),
    (2, 8, 700),
    (3, 15, 240),
    (3, 6, 1900),
    (5, 2, 25),
    (7, 9, 45),
  ]) {
    store.outages.add(
      Outage(
        homeId: 'demo-home-$home',
        from: ago(days: days),
        to: ago(days: days).add(Duration(minutes: minutes)),
        failure: FailureKind.network,
        ticketId: 'old',
      ),
    );
  }
  store.outages.add(
    Outage(
      homeId: 'demo-home-3',
      from: ago(hours: 7),
      failure: FailureKind.network,
    ),
  );
  Ticket ticket(
    int home,
    String title,
    int hoursAgo, {
    String text = '',
    bool urgent = false,
    String? by,
  }) {
    final h = store.homes[home];
    final t = Ticket(
      id: 'ticket-${++store.lastTicket}',
      number: store.lastTicket,
      homeId: h.id,
      source: by == null ? TicketSource.client : TicketSource.staff,
      title: title,
      text: text,
      urgent: urgent,
      createdAt: ago(hours: hoursAgo),
      createdBy: by ?? 'ana',
      respondHours: h.contract.respondHours,
      resolveHours: h.contract.resolveHours,
    );
    store.tickets.add(t);
    return t;
  }

  ticket(0, 'Roletna u spavaćoj ne sluša', 120)
    ..assignee = 'marko'
    ..respondedAt = ago(hours: 118)
    ..state = TicketState.done
    ..doneAt = ago(hours: 100)
    ..notes.add(
      TicketNote(
        at: ago(hours: 100),
        by: 'marko',
        text: 'Podešene krajnje tačke motora, roletna radi.',
        public: true,
      ),
    );
  ticket(
      0,
      'Garažna vrata se ne otvaraju telefonom',
      3,
      text: 'Od jutros. Daljinski radi, telefon ne.',
    )
    ..assignee = 'marko'
    ..respondedAt = ago(hours: 2)
    ..state = TicketState.working
    ..notes.addAll([
      TicketNote(
        at: ago(hours: 2),
        by: 'marko',
        text: 'Vidimo da je modul u garaži bez veze. Dolazimo danas posle 17h.',
        public: true,
      ),
      TicketNote(
        at: ago(hours: 2),
        by: 'marko',
        text: 'Poneti rezervni modul.',
        public: false,
      ),
    ]);
  ticket(7, 'Klima u apartmanu 4 ne greje', 6, urgent: true, by: 'demo');
  ticket(1, 'Dodati senzor vlage u kupatilo', 30, by: 'marko');
  store.clients.add(
    ClientAccount(
      id: 'ana',
      name: 'Ana Petrović',
      email: 'ana@example.com',
      createdAt: ago(days: 60),
      passwordHash: hash,
      homeIds: ['demo-home-0'],
    ),
  );
  store.approvals.addAll([
    Approval(
      id: 'approval-1',
      homeId: 'demo-home-0',
      action: 'backup',
      by: 'marko',
      at: ago(days: 5),
      decidedBy: 'ana',
      decidedAt: ago(days: 5),
      approved: true,
      usedAt: ago(days: 4),
    ),
    Approval(
      id: 'approval-2',
      homeId: 'demo-home-0',
      action: 'updates',
      items: ['Home Assistant Core'],
      updateIds: ['update.home_assistant_core_update'],
      by: 'marko',
      at: ago(hours: 1),
    ),
  ]);

  MaintenancePlan plan({bool? approved}) => MaintenancePlan(
    every: Every.week,
    weekday: DateTime.tuesday,
    hour: 3,
    updates: true,
    setBy: 'marko',
    setAt: ago(days: 20),
    approved: approved,
  );
  // Waits for the client / went well / stopped at new faults.
  store.homes[0].maintenance = plan();
  store.homes[1].maintenance = plan();
  store.homes[2].maintenance = plan();
  MaintenanceRun run(int home, int days, RunStep how) => MaintenanceRun(
    id: 'run-$home-$days',
    homeId: 'demo-home-$home',
    at: ago(days: days),
    until: ago(days: days, hours: -3),
    stepAt: ago(days: days),
    step: how,
    backupAt: ago(days: days),
    endedAt: ago(days: days, minutes: -25),
    installed: ['HACS', 'Home Assistant Core'],
  );
  store.runs.addAll([
    run(1, 14, RunStep.done),
    run(1, 7, RunStep.done),
    run(2, 7, RunStep.failed)
      ..reason = 'new_faults'
      ..broken = ['Svetlo garaža'],
  ]);

  final hub = Hub(
    HubConfig(
      dataDir: dir,
      webDir: Directory('web'),
      name: 'Pametna kuća servis',
      pollEvery: const Duration(seconds: 30),
      secureCookies: false,
      clientPort: 8181,
    ),
    store: store,
    sealer: sealer,
  );
  await hub.start();
  stdout.writeln('Demo hub: http://localhost:${hub.port}');
  stdout.writeln('Client pages only: http://localhost:${hub.clientPort}');

  Future<void> stop() async {
    await hub.stop();
    await fine.stop();
    await troubled.stop();
    await dir.delete(recursive: true);
    exit(0);
  }

  ProcessSignal.sigint.watch().listen((_) => stop());
  ProcessSignal.sigterm.watch().listen((_) => stop());
}
