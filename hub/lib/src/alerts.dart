import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mailer/mailer.dart' as mail;
import 'package:mailer/smtp_server.dart';

import 'health.dart';
import 'secrets.dart';
import 'store.dart';

/// A way to reach a person.
abstract class AlertChannel {
  String get name;
  bool reaches(User user);
  Future<void> send(User user, String subject, String text);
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
  bool reaches(User user) => user.email.contains('@');

  @override
  Future<void> send(User user, String subject, String text) async {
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
  bool reaches(User user) => RegExp(r'^-?\d{3,}$').hasMatch(user.telegram);

  @override
  Future<void> send(User user, String subject, String text) async {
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
      if (h.unavailable.isNotEmpty) {
        lines.add(
          '${_sr ? 'Nedostupno' : 'Unavailable'}: ${h.unavailable.take(5).join(', ')}',
        );
      }
      if (h.lowBatteries.isNotEmpty) {
        lines.add(
          '${_sr ? 'Prazne baterije' : 'Low batteries'}: ${h.lowBatteries.take(5).join(', ')}',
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
  });

  final HubStore store;
  final TokenSealer sealer;
  final String hubName;

  /// The hub's address for links in messages (`OSH_HUB_URL`), if known.
  final String? baseUrl;
  final String lang;

  /// Tests replace the real channels.
  final List<AlertChannel> Function()? channelsOverride;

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

  /// Who is on call at [now]: the rotation, skipping people turned off.
  User? onCall(DateTime now, {int offset = 0}) {
    final people = [
      for (final id in settings.rotation)
        if (store.userById(id) case final u? when !u.disabled) u,
    ];
    if (people.isEmpty) return null;
    final start = settings.rotationStart ?? DateTime(2026);
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(start.year, start.month, start.day)).inDays;
    final turn =
        (days < 0 ? 0 : days) ~/
        (settings.rotationDays < 1 ? 1 : settings.rotationDays);
    return people[(turn + offset) % people.length];
  }

  List<User> get _admins => [
    for (final u in store.users)
      if (u.role == Role.admin && !u.disabled) u,
  ];

  String? _link(Home home) => baseUrl == null
      ? null
      : '${baseUrl!.replaceAll(RegExp(r'/+$'), '')}/#/kuca/${home.id}';

  /// Sends to [users] on every channel that reaches them; who got it is
  /// written into the activity record (never the message's secrets).
  Future<List<String>> notify(
    Iterable<User> users,
    String subject,
    String text, {
    String target = '',
  }) async {
    final reached = <String>[];
    final list = await channels();
    for (final u in {for (final u in users) u.id: u}.values) {
      var any = false;
      for (final c in list.where((c) => c.reaches(u))) {
        try {
          await c.send(u, subject, text);
          any = true;
          store.log('system', 'alert.sent', target, '${u.name} · ${c.name}');
        } on Object catch (e) {
          store.log(
            'system',
            'alert.failed',
            target,
            '${u.name} · ${c.name} · ${e.runtimeType}',
          );
        }
      }
      if (any) reached.add(u.id);
      if (!list.any((c) => c.reaches(u))) {
        store.log('system', 'alert.unreachable', target, u.name);
      }
    }
    return reached;
  }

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
        // Not taken over: the next on call and the administrators.
        if (alert.ackBy == null &&
            !alert.escalated &&
            !waits &&
            now.difference(alert.notifiedAt!) >=
                Duration(minutes: s.escalateMinutes)) {
          alert.escalated = true;
          final next = onCall(now, offset: 1);
          final to = [
            ?next,
            ..._admins,
          ].where((u) => !alert.notified.contains(u.id));
          final reached = await notify(
            to,
            texts.subject(home, alert.kind, escalated: true),
            texts.body(home, alert, h, _link(home)),
            target: home.id,
          );
          alert.notified.addAll(reached);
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
    final who = onCall(now);
    final reached = await notify(
      who == null ? _admins : [who],
      texts.subject(home, alert.kind),
      texts.body(home, alert, h, _link(home)),
      target: home.id,
    );
    alert.notified.addAll(reached);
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
        [for (final id in alert.notified) ?store.userById(id)],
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
