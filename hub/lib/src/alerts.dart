import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mailer/mailer.dart' as mail;
import 'package:mailer/smtp_server.dart';

import 'desk.dart';
import 'health.dart';
import 'maintenance.dart';
import 'secrets.dart';
import 'store.dart';

/// A way to reach a person.
abstract class AlertChannel {
  String get name;
  bool reaches(Reachable user);
  Future<void> send(Reachable user, String subject, String text);

  /// Whether its server answers at all (nothing is sent).
  Future<bool> reachable();
}

Future<bool> _connects(String host, int port) async {
  try {
    final socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 8),
    );
    socket.destroy();
    return true;
  } on Object {
    return false;
  }
}

/// E-mail through the firm's own SMTP server. STARTTLS is required on
/// port 587 (or TLS from the start on 465); certificates are checked.
class EmailChannel implements AlertChannel {
  EmailChannel(this.settings, this.password);

  final AlertSettings settings;
  final String? password;

  @override
  String get name => 'email';

  @override
  bool reaches(Reachable user) => user.email.contains('@');

  @override
  Future<bool> reachable() => _connects(settings.smtpHost, settings.smtpPort);

  @override
  Future<void> send(Reachable user, String subject, String text) async {
    final server = SmtpServer(
      settings.smtpHost,
      port: settings.smtpPort,
      ssl: settings.smtpSsl,
      username: settings.smtpUser.isEmpty ? null : settings.smtpUser,
      password: settings.smtpUser.isEmpty ? null : password,
    );
    final message = mail.Message()
      ..from = mail.Address(settings.smtpFrom)
      ..recipients.add(user.email)
      ..subject = subject
      ..text = text;
    await mail.send(message, server, timeout: const Duration(seconds: 30));
  }
}

/// A Telegram bot. The message goes through Telegram's servers.
class TelegramChannel implements AlertChannel {
  TelegramChannel(this.token, {HttpClient? client})
    : _client = client ?? HttpClient();

  final String token;
  final HttpClient _client;

  @override
  String get name => 'telegram';

  @override
  bool reaches(Reachable user) => RegExp(r'^-?\d{3,}$').hasMatch(user.telegram);

  @override
  Future<bool> reachable() => _connects('api.telegram.org', 443);

  @override
  Future<void> send(Reachable user, String subject, String text) async {
    final req = await _client
        .postUrl(Uri.https('api.telegram.org', '/bot$token/sendMessage'))
        .timeout(const Duration(seconds: 20));
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'chat_id': user.telegram,
        'text': '$subject\n\n$text',
        'disable_web_page_preview': true,
      }),
    );
    final res = await req.close().timeout(const Duration(seconds: 20));
    await res.drain<void>();
    if (res.statusCode != 200) {
      throw HttpException('Telegram ${res.statusCode}');
    }
  }
}

/// The texts of the alerts, in the hub's language.
class AlertTexts {
  const AlertTexts(this.lang);

  final String lang;
  bool get _sr => lang != 'en';

  String _hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _duration(Duration d) {
    if (d.inMinutes < 90) return '${d.inMinutes} min';
    if (d.inHours < 48) return _sr ? '${d.inHours} h' : '${d.inHours} h';
    return _sr ? '${d.inDays} dana' : '${d.inDays} days';
  }

  String failure(FailureKind? k) => switch (k) {
    FailureKind.network =>
      _sr ? 'server se ne vidi' : 'the server cannot be reached',
    FailureKind.timeout =>
      _sr ? 'ne odgovara na vreme' : 'it does not answer in time',
    FailureKind.auth =>
      _sr ? 'token nije prihvaćen' : 'the token is not accepted',
    FailureKind.tls =>
      _sr ? 'sertifikat nije ispravan' : 'the certificate is not valid',
    FailureKind.server =>
      _sr ? 'Home Assistant vraća grešku' : 'Home Assistant returns an error',
    FailureKind.notFound =>
      _sr
          ? 'na adresi nije Home Assistant'
          : 'no Home Assistant at that address',
    null => '',
  };

  String subject(Home home, AlertKind kind, {bool escalated = false}) {
    final what = switch (kind) {
      AlertKind.down =>
        _sr ? '„${home.name}” se ne javlja' : '“${home.name}” is not answering',
      AlertKind.attention =>
        _sr ? '„${home.name}” traži pažnju' : '“${home.name}” needs a look',
    };
    return escalated
        ? (_sr ? 'Niko nije preuzeo: $what' : 'Nobody took it: $what')
        : what;
  }

  String body(Home home, Alert alert, HomeHealth? h, String? link) {
    final lines = <String>[];
    if (alert.kind == AlertKind.down) {
      lines.add(
        _sr
            ? 'Ne javlja se od ${_hm(alert.openedAt.toLocal())}: ${failure(h?.failure)}.'
            : 'Not answering since ${_hm(alert.openedAt.toLocal())}: ${failure(h?.failure)}.',
      );
    } else if (h != null) {
      if (h.openUnavailable.isNotEmpty) {
        lines.add(
          '${_sr ? 'Nedostupno' : 'Unavailable'}: ${h.openUnavailable.take(5).join(', ')}',
        );
      }
      if (h.openLowBatteries.isNotEmpty) {
        lines.add(
          '${_sr ? 'Prazne baterije' : 'Low batteries'}: ${h.openLowBatteries.take(5).join(', ')}',
        );
      }
      if (h.backupOld(DateTime.now())) {
        lines.add(
          _sr ? 'Backup je star ili ga nema.' : 'The backup is old or missing.',
        );
      }
    }
    if (home.contract.client.isNotEmpty) {
      lines.add('${_sr ? 'Klijent' : 'Client'}: ${home.contract.client}');
    }
    lines.add(
      link == null
          ? (_sr
                ? 'Preuzmite u centru („Preuzimam”).'
                : 'Take it over in the hub (“I’ll take it”).')
          : (_sr
                ? 'Preuzmite u centru: $link'
                : 'Take it over in the hub: $link'),
    );
    return lines.join('\n');
  }

  String recoveredSubject(Home home, AlertKind kind) => switch (kind) {
    AlertKind.down =>
      _sr ? '„${home.name}” se ponovo javlja' : '“${home.name}” answers again',
    AlertKind.attention =>
      _sr ? '„${home.name}” je opet u redu' : '“${home.name}” is fine again',
  };

  String recoveredBody(Alert alert, DateTime now, String? ackName) => [
    _sr
        ? 'Trajalo je ${_duration(now.difference(alert.openedAt))}.'
        : 'It lasted ${_duration(now.difference(alert.openedAt))}.',
    if (ackName != null) _sr ? 'Preuzeo/la: $ackName.' : 'Taken by $ackName.',
  ].join('\n');

  // ---- tickets and clients

  String ticketTitle(Ticket t) => t.source == TicketSource.auto
      ? (_sr ? 'Kuća se ne javlja' : 'The home is not answering')
      : t.title;

  String fromClientSubject(Home home, Ticket t, {required bool first}) {
    final what = '„${home.name}”: ${ticketTitle(t)} (#${t.number})';
    if (!first) return _sr ? 'Klijent je pisao: $what' : 'Client wrote: $what';
    if (t.urgent) return _sr ? 'Hitna prijava: $what' : 'Urgent report: $what';
    return _sr ? 'Prijava klijenta: $what' : 'Client report: $what';
  }

  String assignedSubject(Home home, Ticket t) => _sr
      ? 'Vama je dodeljeno: „${home.name}”: ${ticketTitle(t)} (#${t.number})'
      : 'Assigned to you: “${home.name}”: ${ticketTitle(t)} (#${t.number})';

  String decidedSubject(Home home, {required bool yes}) => yes
      ? (_sr
            ? 'Klijent je odobrio radnju: „${home.name}”'
            : 'The client approved the action: “${home.name}”')
      : (_sr
            ? 'Klijent nije odobrio radnju: „${home.name}”'
            : 'The client refused the action: “${home.name}”');

  String action(String name) => switch (name) {
    'backup' => _sr ? 'rezervna kopija' : 'a backup',
    'updates' => _sr ? 'instaliranje ažuriranja' : 'installing updates',
    _ => _sr ? 'ponovno pokretanje sistema' : 'restarting the system',
  };

  String answeredSubject(Home home, Ticket t) => _sr
      ? 'Odgovor na prijavu #${t.number}: ${ticketTitle(t)}'
      : 'Answer to report #${t.number}: ${ticketTitle(t)}';

  String doneSubject(Home home, Ticket t) => _sr
      ? 'Rešeno: prijava #${t.number}: ${ticketTitle(t)}'
      : 'Solved: report #${t.number}: ${ticketTitle(t)}';

  String askSubject(Home home) => _sr
      ? 'Potrebno je vaše odobrenje: „${home.name}”'
      : 'Your approval is needed: “${home.name}”';

  String askBody(Approval a, String? link) => [
    _sr
        ? 'Serviser želi da uradi na daljinu: ${action(a.action)}.'
        : 'The technician would like to do this remotely: ${action(a.action)}.',
    ...a.items,
    if (link != null)
      _sr ? 'Odobrite ili odbijte: $link' : 'Approve or refuse: $link',
  ].join('\n');

  String maintenanceAsk(MaintenancePlan p, String? link) {
    final hour = '${'${p.hour}'.padLeft(2, '0')}:00';
    final day = (_sr ? _daysSr : _daysEn)[p.weekday - 1];
    final what = p.updates
        ? (_sr
              ? 'rezervna kopija, pa ažuriranja koja tada čekaju'
              : 'a backup, then the updates waiting at that time')
        : (_sr ? 'rezervna kopija' : 'a backup');
    final when = switch (p.every) {
      Every.day => _sr ? 'svakog dana' : 'every day',
      Every.week => _sr ? 'jednom nedeljno, $day' : 'every week, $day',
      Every.month =>
        _sr
            ? 'jednom mesečno, $day u prvih sedam dana'
            : 'every month, $day in the first seven days',
    };
    return [
      _sr
          ? 'Serviser predlaže redovno održavanje na daljinu: $what.'
          : 'The technician proposes regular remote maintenance: $what.',
      _sr ? 'Kada: $when od $hour.' : 'When: $when from $hour.',
      if (link != null)
        _sr ? 'Odobrite ili odbijte: $link' : 'Approve or refuse: $link',
    ].join('\n');
  }

  static const _daysSr = [
    'ponedeljak',
    'utorak',
    'sreda',
    'četvrtak',
    'petak',
    'subota',
    'nedelja',
  ];
  static const _daysEn = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  String get maintenanceTitle => _sr
      ? 'Zakazano održavanje nije prošlo kako treba'
      : 'Scheduled maintenance did not go as planned';

  String maintenanceSubject(Home home, Ticket t) =>
      '„${home.name}”: $maintenanceTitle (#${t.number})';

  String maintenanceWhy(String code, MaintenanceRun run) {
    final update = run.queue.firstOrNull?.$2 ?? '';
    final silent = run.step == RunStep.missed;
    return [
      switch (code) {
        'hub_off' =>
          _sr
              ? 'Termin je propušten: centar tada nije radio ili nije imao internet.'
              : 'The time was missed: the hub was off or had no internet.',
        'silent' when silent =>
          _sr
              ? 'Termin je propušten: kuća se tada nije javljala.'
              : 'The time was missed: the home was not answering.',
        'silent' =>
          _sr
              ? 'Kuća se ne javlja posle ažuriranja.'
              : 'The home is not answering after the updates.',
        'backup_missing' =>
          _sr
              ? 'Ovaj Home Assistant nema automatsku rezervnu kopiju. Ništa nije menjano.'
              : 'This Home Assistant has no automatic backup. Nothing was changed.',
        'backup_refused' =>
          _sr
              ? 'Home Assistant je odbio da napravi rezervnu kopiju. Ništa nije menjano.'
              : 'Home Assistant refused to make a backup. Nothing was changed.',
        'backup_unconfirmed' =>
          _sr
              ? 'Rezervna kopija nije potvrđena za sat vremena. Ažuriranja nisu pokretana.'
              : 'The backup was not confirmed within an hour. No update was started.',
        'new_faults' =>
          _sr
              ? 'Posle ažuriranja se ne javljaju: ${run.broken.join(', ')}.'
              : 'Not answering after the updates: ${run.broken.join(', ')}.',
        'update_unconfirmed' =>
          _sr
              ? 'Ažuriranje „$update” nije potvrđeno na vreme.'
              : 'The update “$update” was not confirmed in time.',
        _ =>
          _sr
              ? 'Home Assistant je odbio ažuriranje „$update”.'
              : 'Home Assistant refused the update “$update”.',
      },
      if (run.installed.isNotEmpty)
        _sr
            ? 'Instalirano: ${run.installed.join(', ')}.'
            : 'Installed: ${run.installed.join(', ')}.',
      if (run.left > 0)
        _sr ? 'Nije instalirano: ${run.left}.' : 'Not installed: ${run.left}.',
    ].join('\n');
  }

  String withLink(String text, String? link) =>
      [if (text.isNotEmpty) text, ?link].join('\n\n');

  String get testSubject =>
      _sr ? 'Probna poruka iz centra' : 'Test message from the hub';
  String testBody(String hub) => _sr
      ? 'Ovako stižu upozorenja centra „$hub”.'
      : 'This is how alerts from “$hub” arrive.';
}

/// Decides who is told what, and tells them.
class AlertEngine {
  AlertEngine({
    required this.store,
    required this.sealer,
    required this.hubName,
    this.baseUrl,
    this.lang = 'sr',
    this.channelsOverride,
    this.silenceExpected,
  });

  final HubStore store;
  final TokenSealer sealer;
  final String hubName;

  /// The hub's address for links in messages (`OSH_HUB_URL`), if known.
  final String? baseUrl;
  final String lang;

  /// Tests replace the real channels.
  final List<AlertChannel> Function()? channelsOverride;

  /// A home restarting in its agreed maintenance raises no alert.
  final bool Function(Home home)? silenceExpected;

  AlertSettings get settings => store.settings.alerts;
  AlertTexts get texts => AlertTexts(lang);

  Future<List<AlertChannel>> channels() async {
    if (channelsOverride != null) return channelsOverride!();
    final s = settings;
    return [
      if (s.smtpReady)
        EmailChannel(
          s,
          s.smtpPasswordSealed == null
              ? null
              : await sealer.open(s.smtpPasswordSealed!, 'smtp'),
        ),
      if (s.telegramReady)
        TelegramChannel(await sealer.open(s.telegramSealed!, 'telegram')),
    ];
  }

  /// Who is on call at [now]: the rotation, skipping people turned off
  /// and, for a [home], those who may not see it.
  User? onCall(DateTime now, {int offset = 0, Home? home}) {
    final people = [
      for (final id in settings.rotation)
        if (store.userById(id) case final u? when !u.disabled) u,
    ];
    if (people.isEmpty) return null;
    final start = settings.rotationStart ?? DateTime(2026);
    // In UTC, where every day has 24 hours (summer time).
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    final turn =
        (days < 0 ? 0 : days) ~/
        (settings.rotationDays < 1 ? 1 : settings.rotationDays);
    for (var i = 0; i < people.length; i++) {
      final who = people[(turn + offset + i) % people.length];
      if (home == null || who.sees(home)) return who;
    }
    return null;
  }

  List<User> get _admins => [
    for (final u in store.users)
      if (u.role == Role.admin && !u.disabled) u,
  ];

  String? _link(Home home) => baseUrl == null
      ? null
      : '${baseUrl!.replaceAll(RegExp(r'/+$'), '')}/#/kuca/${home.id}';

  /// Whether any channel's server answers; `null` without channels.
  Future<bool?> anyReachable() async {
    final list = await channels();
    if (list.isEmpty) return null;
    final answers = await Future.wait(list.map((c) => c.reachable()));
    return answers.contains(true);
  }

  /// Sends to [users] on every channel that reaches them, all at once; who
  /// got it is written into the activity record (never the message's
  /// secrets).
  Future<List<String>> notify(
    Iterable<Reachable> users,
    String subject,
    String text, {
    String target = '',
  }) async {
    final reached = <String>[];
    final list = await channels();
    Future<void> tell(Reachable u) async {
      final ways = list.where((c) => c.reaches(u)).toList();
      if (ways.isEmpty) {
        store.log('system', 'alert.unreachable', target, u.name);
        return;
      }
      final sent = await Future.wait(
        ways.map((c) async {
          try {
            await c.send(u, subject, text);
            store.log('system', 'alert.sent', target, '${u.name} · ${c.name}');
            return true;
          } on Object catch (e) {
            store.log(
              'system',
              'alert.failed',
              target,
              '${u.name} · ${c.name} · ${e.runtimeType}',
            );
            return false;
          }
        }),
      );
      if (sent.contains(true)) reached.add(u.id);
    }

    await Future.wait({for (final u in users) u.id: u}.values.map(tell));
    return reached;
  }

  /// Minutes until an alert that reached nobody is sent again.
  static const _retryMinutes = [1, 2, 5, 10, 15, 30, 60];

  Future<void> _tell(
    Alert alert,
    Iterable<User> users,
    Home home,
    HomeHealth? h,
    DateTime now,
  ) async {
    Future<List<String>> send(Iterable<User> to) => notify(
      to,
      texts.subject(home, alert.kind, escalated: alert.escalated),
      texts.body(home, alert, h, _link(home)),
      target: home.id,
    );
    final to = {for (final u in users) u.id: u}.values.toList();
    if (to.isEmpty) {
      alert.retryAt = null;
      return;
    }
    var reached = await send(to);
    if (reached.isEmpty) {
      // Better an administrator than nobody.
      reached = await send(_admins.where((a) => !to.contains(a)));
    }
    if (reached.isNotEmpty) {
      alert
        ..notified.addAll(reached.where((id) => !alert.notified.contains(id)))
        ..retryAt = null;
      return;
    }
    final wait =
        _retryMinutes[alert.tries < _retryMinutes.length
            ? alert.tries
            : _retryMinutes.length - 1];
    alert
      ..tries += 1
      ..retryAt = now.add(Duration(minutes: wait));
  }

  /// The first to hear about [home]: whoever is on call for it.
  List<User> firstTold(DateTime now, Home home) =>
      switch (onCall(now, home: home)) {
        final who? => [who],
        null => _admins,
      };

  List<User> _escalatedTold(Alert alert, Home home, DateTime now) => [
    for (final u in [?onCall(now, offset: 1, home: home), ..._admins])
      if (!alert.notified.contains(u.id)) u,
  ];

  bool _running = false;

  /// Looks at every home and opens, sends, escalates and closes alerts.
  /// Returns whether anything changed.
  Future<bool> evaluate(DateTime now) async {
    if (!settings.enabled || _running) return false;
    _running = true;
    var changed = false;
    try {
      final s = settings;
      for (final home in [...store.homes]) {
        final h = store.health[home.id];
        if (h == null) continue;
        final level = h.level(now);
        final since = h.levelSince ?? h.checkedAt;
        Alert? open(AlertKind k) => store.alerts
            .where((a) => a.homeId == home.id && a.kind == k && a.open)
            .firstOrNull;

        // Not answering.
        final down = open(AlertKind.down);
        if (level == HomeLevel.down) {
          if (down == null &&
              !(silenceExpected?.call(home) ?? false) &&
              now.difference(since) >= Duration(minutes: s.downMinutes)) {
            open(AlertKind.attention)?.closedAt = now;
            final alert = Alert(
              id: randomToken(9),
              homeId: home.id,
              kind: AlertKind.down,
              openedAt: since,
            );
            store.alerts.add(alert);
            await _first(alert, home, h, now);
            changed = true;
          }
        } else if (down != null) {
          await _close(down, home, now);
          changed = true;
        }

        // Needs a look, for a long time.
        final att = open(AlertKind.attention);
        if (level == HomeLevel.attention && s.attention) {
          if (att == null &&
              now.difference(since) >= Duration(hours: s.attentionHours)) {
            store.alerts.add(
              Alert(
                id: randomToken(9),
                homeId: home.id,
                kind: AlertKind.attention,
                openedAt: since,
              ),
            );
            changed = true;
          }
        } else if (att != null && level != HomeLevel.down) {
          await _close(att, home, now);
          changed = true;
        }
      }

      for (final alert in store.alerts.where((a) => a.open).toList()) {
        final home = store.homeById(alert.homeId);
        if (home == null) {
          alert.closedAt = now;
          changed = true;
          continue;
        }
        final h = store.health[home.id];
        final waits = alert.kind == AlertKind.attention && s.quiet(now);
        // Not told yet (an attention alert waits for the morning).
        if (alert.notifiedAt == null) {
          if (!waits) {
            await _first(alert, home, h, now);
            changed = true;
          }
          continue;
        }
        // Nobody got it (no internet, the mail server down): once more.
        if (alert.ackBy == null &&
            alert.retryAt != null &&
            !waits &&
            !now.isBefore(alert.retryAt!)) {
          await _tell(
            alert,
            alert.escalated
                ? _escalatedTold(alert, home, now)
                : firstTold(now, home),
            home,
            h,
            now,
          );
          changed = true;
        }
        // Not taken over: the next on call and the administrators.
        if (alert.ackBy == null &&
            !alert.escalated &&
            !waits &&
            now.difference(alert.notifiedAt!) >=
                Duration(minutes: s.escalateMinutes)) {
          alert
            ..escalated = true
            ..tries = 0;
          await _tell(alert, _escalatedTold(alert, home, now), home, h, now);
          store.log('system', 'alert.escalated', home.id, home.name);
          changed = true;
        }
      }
      final keep = now.subtract(HubStore.alertsKeep);
      final before = store.alerts.length;
      store.alerts.removeWhere(
        (a) => a.closedAt != null && a.closedAt!.isBefore(keep),
      );
      changed |= before != store.alerts.length;
    } finally {
      _running = false;
    }
    return changed;
  }

  Future<void> _first(
    Alert alert,
    Home home,
    HomeHealth? h,
    DateTime now,
  ) async {
    alert.notifiedAt = now;
    await _tell(alert, firstTold(now, home), home, h, now);
    store.log(
      'system',
      'alert.open',
      home.id,
      '${home.name} · ${alert.kind.name}',
    );
  }

  Future<void> _close(Alert alert, Home home, DateTime now) async {
    alert.closedAt = now;
    if (alert.notified.isNotEmpty) {
      await notify(
        [
          for (final id in alert.notified)
            if (store.userById(id) case final u? when u.sees(home)) u,
        ],
        texts.recoveredSubject(home, alert.kind),
        texts.recoveredBody(alert, now, store.userById(alert.ackBy)?.name),
        target: home.id,
      );
    }
    store.log(
      'system',
      'alert.close',
      home.id,
      '${home.name} · ${alert.kind.name}',
    );
  }
}
