import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'alerts.dart';
import 'backup.dart';
import 'desk.dart';
import 'health.dart';
import 'home_assistant.dart';
import 'limiter.dart';
import 'maintenance.dart';
import 'secrets.dart';
import 'store.dart';
import 'totp.dart';

part 'server_desk.dart';
part 'server_maintenance.dart';

/// Maintenance the hub can run in a client's Home Assistant: documented
/// services, offered only when that Home Assistant lists them.
enum RemoteAction {
  backup('backup', 'create_automatic'),
  updates('update', 'install'),
  restart('homeassistant', 'restart');

  const RemoteAction(this.domain, this.service);

  final String domain;
  final String service;
}

class HubConfig {
  const HubConfig({
    required this.dataDir,
    required this.webDir,
    this.host = '127.0.0.1',
    this.port = 8180,
    this.name = 'Open Smart Home',
    this.pollEvery = const Duration(minutes: 2),
    this.secureCookies,
    this.passwordIterations = 210000,
    this.baseUrl,
    this.lang = 'sr',
    this.trustProxy = false,
    this.backupDir,
    this.pingUrl,
    this.clientPort,
    this.clientUrl,
  });

  final Directory dataDir;
  final Directory webDir;
  final String host;
  final int port;

  /// Shown on the screens (an installer's own brand).
  final String name;
  final Duration pollEvery;

  /// `null`: secure when the proxy says the browser used https.
  final bool? secureCookies;
  final int passwordIterations;

  /// The hub's own address, for links in alerts (`OSH_HUB_URL`).
  final String? baseUrl;

  /// The language of alerts (`OSH_HUB_LANG`: `sr` or `en`).
  final String lang;

  /// Take the browser's address from `X-Forwarded-For`
  /// (`OSH_HUB_TRUST_PROXY`): only when nothing but the proxy can connect.
  final bool trustProxy;

  /// Where the encrypted backups go (`OSH_HUB_BACKUP_DIR`), best on
  /// another disk.
  final Directory? backupDir;

  /// Asked for (GET, no data) after every round of reading the homes
  /// (`OSH_HUB_PING_URL`): an outside watcher that tells when it stops.
  final Uri? pingUrl;

  /// A second port with nothing but the client pages
  /// (`OSH_HUB_CLIENT_PORT`): the only one that may face the internet.
  final int? clientPort;

  /// Where clients open their pages (`OSH_HUB_CLIENT_URL`), for
  /// invitations and messages.
  final String? clientUrl;
}

class _Challenge {
  _Challenge(this.userId, this.created);

  final String userId;
  final DateTime created;
  int attempts = 0;
}

class _Pairing {
  _Pairing(this.code, this.secretHash, this.created);

  final String code;
  final String secretHash;
  final DateTime created;
  String? displayToken;
}

class _HttpError implements Exception {
  _HttpError(this.status, this.code);

  final int status;
  final String code;
}

/// The hub: the API for staff browsers and office screens, the static web
/// app, and the poller that reads every home.
class Hub {
  Hub(
    this.config, {
    required this.store,
    required this.sealer,
    HaRestClient? ha,
    DateTime Function()? clock,
    List<AlertChannel> Function()? alertChannels,
  }) : ha = ha ?? HaRestClient(),
       _clock = clock ?? DateTime.now,
       hasher = PasswordHasher(iterations: config.passwordIterations) {
    alerts = AlertEngine(
      store: store,
      sealer: sealer,
      hubName: config.name,
      baseUrl: config.baseUrl,
      lang: config.lang,
      channelsOverride: alertChannels,
      silenceExpected: _expectedSilent,
    );
  }

  late final AlertEngine alerts;

  final HubConfig config;
  final HubStore store;
  final TokenSealer sealer;
  final HaRestClient ha;
  final PasswordHasher hasher;
  final DateTime Function() _clock;

  HttpServer? _server;
  HttpServer? _clientServer;
  Timer? _timer;
  Timer? _alertTimer;
  final _later = <Timer>{};
  DateTime? lastPoll;

  /// The last round that ended, with or without internet.
  DateTime? lastRound;
  late final DateTime _started = _clock();
  bool _polling = false;
  bool _maintaining = false;

  /// Messages on their way (see `_aside`).
  final _asides = <Future<void>>{};
  bool _telling = false;

  /// Since when the hub itself is without internet: no home and none of the
  /// alert servers answer. The homes' last known state stays and nobody is
  /// told that "all homes are down".
  DateTime? offlineSince;

  /// Shown once in the log while there is no user; never stored.
  String? setupCode;

  final _pairings = <String, _Pairing>{};
  final limiter = AttemptLimiter();

  /// Password right, code still to come (5 minutes, 5 tries).
  final _challenges = <String, _Challenge>{};

  /// Secrets shown for setting up two-step sign-in, not confirmed yet.
  final _pendingTotp = <String, (List<int>, DateTime)>{};

  static const staffCookie = 'osh_hub';
  static const displayCookie = 'osh_screen';
  static const pairCookie = 'osh_pair';
  static const clientCookie = 'osh_client';

  /// Open reports one client may have at once.
  static const clientTicketsMost = 20;
  static const staffIdle = Duration(days: 30);

  /// However often it is used: then the password (and code) again.
  static const staffMost = Duration(days: 90);

  int get port => _server?.port ?? config.port;
  int? get clientPort => _clientServer?.port ?? config.clientPort;

  Future<void> start({bool poll = true}) async {
    if (store.users.isEmpty) {
      setupCode = '${randomCode(4)}-${randomCode(4)}';
    }
    _server = await HttpServer.bind(config.host, config.port);
    _server!.autoCompress = true;
    _server!.listen((r) => unawaited(_handle(r)));
    if (config.clientPort case final port?) {
      _clientServer = await HttpServer.bind(config.host, port);
      _clientServer!.autoCompress = true;
      _clientServer!.listen((r) => unawaited(_handle(r, clientOnly: true)));
    }
    _closeBlind(_clock());
    if (poll) {
      unawaited(pollAll());
      _timer = Timer.periodic(config.pollEvery, (_) => unawaited(pollAll()));
      // Escalation and the end of quiet hours do not wait for a poll.
      _alertTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => unawaited(maintain().whenComplete(checkAlerts)),
      );
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    _alertTimer?.cancel();
    for (final t in _later) {
      t.cancel();
    }
    await _server?.close(force: true);
    await _clientServer?.close(force: true);
    await settled().timeout(const Duration(seconds: 5), onTimeout: () {});
    ha.close();
    await store.save();
  }

  // ---------------------------------------------------------------- polling

  /// Done when no message is on its way any more.
  Future<void> settled() async {
    while (_asides.isNotEmpty) {
      await Future.wait([..._asides]);
    }
  }

  Future<void> pollAll() async {
    if (_polling) return;
    _polling = true;
    try {
      final queue = [...store.homes];
      final read = <Home, HomeHealth>{};
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final home = queue.removeLast();
          read[home] = await _read(home);
        }
      }

      await Future.wait([for (var i = 0; i < 6; i++) worker()]);
      final now = _clock();
      if (await _hubOffline(read.values)) {
        if (offlineSince == null) {
          offlineSince = now;
          store.blind.add(BlindSpot(now));
          store.log('system', 'hub.offline');
        }
      } else {
        if (offlineSince != null) store.log('system', 'hub.online');
        offlineSince = null;
        for (final b in store.blind.where((b) => b.to == null)) {
          b.to = now;
        }
        read.forEach(_keepHealth);
        lastPoll = now;
      }
      store
        ..lastRound = now
        ..prune(now)
        // Over anyway; their addresses need not stay.
        ..sessions.removeWhere(
          (s) =>
              s.displayId == null &&
              (now.difference(s.lastUsed) > staffIdle ||
                  now.difference(s.created) > staffMost),
        );
      await store.save();
    } finally {
      _polling = false;
    }
    lastRound = _clock();
    // Slow mail servers must not hold up the next round.
    if (offlineSince == null) {
      await checkAlerts();
      unawaited(_ping());
    }
    await _dailyBackup();
  }

  /// Every home silent at once is more likely the firm's own internet: so
  /// it is, unless one of the alert servers answers. Without any to ask,
  /// two silent homes are enough.
  Future<bool> _hubOffline(Iterable<HomeHealth> read) async {
    if (read.isEmpty ||
        !read.every(
          (h) =>
              h.failure == FailureKind.network ||
              h.failure == FailureKind.timeout,
        )) {
      return false;
    }
    return switch (await alerts.anyReachable()) {
      final bool answers => !answers,
      null => read.length > 1,
    };
  }

  Future<void> _ping() async {
    final url = config.pingUrl;
    if (url == null) return;
    final client = HttpClient()..connectionTimeout = ha.timeout;
    try {
      final res = await (await client.getUrl(url)).close().timeout(ha.timeout);
      await res.drain<void>();
    } on Object catch (e) {
      stderr.writeln('Hub ping: ${e.runtimeType}');
    } finally {
      client.close(force: true);
    }
  }

  // ---------------------------------------------------------------- backup

  static const backupsKept = 14;

  Directory get backupDir =>
      config.backupDir ?? Directory('${config.dataDir.path}/backups');

  bool _backingUp = false;

  Future<void> _dailyBackup() async {
    if (store.settings.backupPasswordSealed == null || _backingUp) return;
    final today = HubBackup.fileName(_clock()).substring(0, 12);
    final latest = (await HubBackup.list(backupDir)).firstOrNull;
    if (latest != null && _name(latest).startsWith(today)) return;
    try {
      await backupNow();
    } on Object catch (e) {
      store.log('system', 'backup.failed', '', '${e.runtimeType}');
    }
  }

  static String _name(File f) => f.uri.pathSegments.last;

  /// Writes an encrypted backup and drops the oldest ones.
  Future<File> backupNow() async {
    _backingUp = true;
    try {
      final password = await sealer.open(
        store.settings.backupPasswordSealed!,
        'backup',
      );
      final text = await HubBackup.pack(
        json: store.encode(),
        key: await File('${config.dataDir.path}/hub.key').readAsString(),
        password: password,
        iterations: config.passwordIterations,
      );
      await backupDir.create(recursive: true);
      final file = File('${backupDir.path}/${HubBackup.fileName(_clock())}');
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await ownerOnly(tmp);
      await tmp.rename(file.path);
      for (final old in (await HubBackup.list(backupDir)).skip(backupsKept)) {
        await old.delete();
      }
      return file;
    } finally {
      _backingUp = false;
    }
  }

  Future<void> checkAlerts() async {
    if (offlineSince != null) return;
    final now = _clock();
    final desk = _evaluateDesk(now);
    if (await alerts.evaluate(now) || desk) await store.save();
    _aside(() => _tellStaff(now));
  }

  Future<HomeHealth> checkHome(Home home) async {
    final next = await _read(home);
    _keepHealth(home, next);
    return next;
  }

  Future<HomeHealth> _read(Home home) async {
    final now = _clock();
    try {
      final token = await sealer.open(home.sealedToken, home.id);
      return await ha.check(
        Uri.parse(home.url),
        home.remoteUrl == null ? null : Uri.parse(home.remoteUrl!),
        token,
        now: now,
      );
    } on Object catch (e) {
      return HomeHealth(
        checkedAt: now,
        failure: e is HaException ? e.kind : FailureKind.auth,
      );
    }
  }

  void _keepHealth(Home home, HomeHealth next) {
    final now = next.checkedAt;
    final prev = store.health[home.id];
    next
      ..lastOk ??= prev?.lastOk
      ..inherit(prev);
    final changed = prev == null || prev.level(now) != next.level(now);
    next.levelSince = changed ? now : (prev.levelSince ?? now);
    if (prev != null && changed) {
      store.log(
        'system',
        'home.level',
        home.id,
        '${prev.level(now).name}→${next.level(now).name}',
      );
    }
    if (store.homeById(home.id) != null) {
      store.health[home.id] = next;
      _track(home, next);
    }
  }

  // ---------------------------------------------------------------- HTTP

  Future<void> _handle(HttpRequest r, {bool clientOnly = false}) async {
    final res = r.response;
    res.headers
      ..set('x-content-type-options', 'nosniff')
      ..set('referrer-policy', 'no-referrer')
      ..set('x-frame-options', 'DENY')
      ..set(
        'content-security-policy',
        "default-src 'self'; img-src 'self' data:; style-src 'self'; "
            "script-src 'self'; connect-src 'self'; font-src 'self'; "
            "frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
      );
    try {
      final path = r.uri.path;
      if (path == '/healthz') {
        await _healthz(res);
      } else if (path.startsWith('/api/')) {
        res.headers.set('cache-control', 'no-store');
        if (clientOnly && !path.startsWith('/api/client/')) {
          throw _HttpError(404, 'not_found');
        }
        await _api(r);
      } else {
        await _static(r, clientOnly: clientOnly);
      }
    } on _HttpError catch (e) {
      await _json(res, {'error': e.code}, e.status);
    } on Object catch (e, s) {
      stderr.writeln('Hub error: ${e.runtimeType}\n$s');
      await _json(res, {'error': 'internal'}, 500);
    }
  }

  /// For a watcher from outside: 200 while the hub answers and reads the
  /// homes on time, 503 when it has stopped. Says nothing about the homes.
  Future<void> _healthz(HttpResponse res) {
    res.headers.set('cache-control', 'no-store');
    final late = config.pollEvery * 3 + const Duration(minutes: 5);
    final since = lastRound ?? _started;
    final ok = _clock().difference(since) < late;
    return _json(res, {
      'ok': ok,
      'offline': offlineSince != null,
    }, ok ? 200 : 503);
  }

  Future<void> _static(HttpRequest r, {bool clientOnly = false}) async {
    if (r.method != 'GET' && r.method != 'HEAD') {
      throw _HttpError(405, 'method');
    }
    final path = r.uri.path;
    final name = switch (path) {
      '/' when clientOnly => 'client.html',
      '/klijent' || '/client' => 'client.html',
      '/ekran' || '/screen' when clientOnly => null,
      '/' => 'index.html',
      '/ekran' || '/screen' => 'screen.html',
      _ when path.startsWith('/static/') => path.substring('/static/'.length),
      _ => null,
    };
    if (name == null ||
        name.contains('..') ||
        !RegExp(r'^[a-zA-Z0-9_\-/]+\.[a-z0-9]+$').hasMatch(name)) {
      throw _HttpError(404, 'not_found');
    }
    final file = File('${config.webDir.path}/$name');
    if (!await file.exists()) throw _HttpError(404, 'not_found');
    final type = switch (name.split('.').last) {
      'html' => 'text/html; charset=utf-8',
      'css' => 'text/css; charset=utf-8',
      'js' => 'text/javascript; charset=utf-8',
      'ttf' => 'font/ttf',
      'svg' => 'image/svg+xml',
      'webp' => 'image/webp',
      'txt' => 'text/plain; charset=utf-8',
      _ => 'application/octet-stream',
    };
    r.response.headers
      ..set('content-type', type)
      ..set(
        'cache-control',
        name.endsWith('.ttf') || name.endsWith('.webp')
            ? 'public, max-age=86400'
            : 'no-cache',
      );
    await r.response.addStream(file.openRead());
    await r.response.close();
  }

  Future<void> _json(HttpResponse res, Object? body, [int status = 200]) async {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  Future<Map<String, Object?>> _body(HttpRequest r) async {
    final chunks = <int>[];
    await for (final c in r) {
      chunks.addAll(c);
      if (chunks.length > 64 * 1024) throw _HttpError(413, 'too_large');
    }
    if (chunks.isEmpty) return {};
    try {
      final j = jsonDecode(utf8.decode(chunks));
      if (j is Map<String, Object?>) return j;
    } on FormatException {
      // falls through
    }
    throw _HttpError(400, 'bad_json');
  }

  String? _cookie(HttpRequest r, String name) {
    for (final header in r.headers[HttpHeaders.cookieHeader] ?? <String>[]) {
      for (final part in header.split(';')) {
        final i = part.indexOf('=');
        if (i > 0 && part.substring(0, i).trim() == name) {
          return part.substring(i + 1).trim();
        }
      }
    }
    return null;
  }

  bool _secure(HttpRequest r) =>
      config.secureCookies ?? (r.headers.value('x-forwarded-proto') == 'https');

  void _setCookie(HttpRequest r, String name, String value, Duration maxAge) {
    r.response.headers.add(
      'set-cookie',
      '$name=$value; Path=/; HttpOnly; SameSite=Strict; '
          'Max-Age=${maxAge.inSeconds}${_secure(r) ? '; Secure' : ''}',
    );
  }

  Session? _session(HttpRequest r, String cookie) {
    final token = _cookie(r, cookie);
    if (token == null || token.isEmpty) return null;
    final hash = tokenHash(token);
    final s = store.sessions.where((s) => s.hash == hash).firstOrNull;
    if (s == null) return null;
    // A client's cookie sent as a screen's (or staff's) opens nothing.
    final right = switch (cookie) {
      staffCookie => s.userId != null,
      clientCookie => s.clientId != null,
      _ => s.displayId != null,
    };
    if (!right) return null;
    final now = _clock();
    if (s.userId != null) {
      final user = store.userById(s.userId);
      if (user == null ||
          user.disabled ||
          now.difference(s.lastUsed) > staffIdle ||
          now.difference(s.created) > staffMost) {
        store.sessions.remove(s);
        return null;
      }
    } else if (s.clientId != null) {
      if (!(store.clientById(s.clientId)?.active ?? false) ||
          now.difference(s.lastUsed) > staffIdle ||
          now.difference(s.created) > staffMost) {
        store.sessions.remove(s);
        return null;
      }
    } else if (store.displays.every((d) => d.id != s.displayId)) {
      store.sessions.remove(s);
      return null;
    }
    if (now.difference(s.lastUsed) > const Duration(minutes: 5)) {
      s.lastUsed = now;
      if (s.displayId != null) {
        store.displays.where((d) => d.id == s.displayId).firstOrNull?.lastSeen =
            now;
      }
      unawaited(store.save());
    }
    return s;
  }

  /// The signed-in person. Someone who must use two-step sign-in and has
  /// not set it up yet can only do that ([setup]).
  User _staff(HttpRequest r, {bool admin = false, bool setup = false}) {
    final s = _session(r, staffCookie);
    final user = store.userById(s?.userId);
    if (user == null) throw _HttpError(401, 'signed_out');
    if (!setup && !user.hasTotp && store.settings.totpRequired(user)) {
      throw _HttpError(403, 'totp_required');
    }
    if (admin && user.role != Role.admin) throw _HttpError(403, 'admin_only');
    return user;
  }

  Map<String, Object?> _me(User u) => {
    ...u.toPublic(),
    'totpRequired': store.settings.totpRequired(u),
  };

  Future<void> _signIn(HttpRequest r, User user) async {
    store.log(user.id, 'login');
    final token = await _newSession(r, userId: user.id);
    _setCookie(r, staffCookie, token, staffIdle);
  }

  /// Compared against when there is no such account.
  String get _noPassword =>
      'pbkdf2-sha256\$${config.passwordIterations}\$AAAAAAAAAAAAAAAAAAAAAA==\$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';

  String _address(HttpRequest r) =>
      clientAddress(r, trustProxy: config.trustProxy);

  /// Runs a check of a password or code; wrong ones count (see
  /// [AttemptLimiter]).
  Future<bool> _attempt(
    HttpRequest r,
    String account,
    Future<bool> Function() check,
  ) async {
    final from = _address(r);
    if (!limiter.take(account, from, _clock())) {
      throw _HttpError(429, 'too_many_attempts');
    }
    final right = await check();
    if (right) limiter.right(account, from);
    return right;
  }

  /// A six-digit code from the app, or one of the recovery codes (used
  /// up). Advances the last used step so a code works only once.
  Future<bool> _checkCode(User user, String code, DateTime now) async {
    final secret = Totp.fromBase32(
      await sealer.open(user.totpSealed!, 'totp:${user.id}'),
    );
    final step = await Totp.verify(
      secret,
      code,
      now,
      lastStep: user.totpLastStep,
    );
    // Checked again: the same code may have come twice at once.
    if (step != null && step > user.totpLastStep) {
      user.totpLastStep = step;
      return true;
    }
    final clean = code.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    final hash = tokenHash(clean);
    if (clean.length >= 8 && user.recovery.remove(hash)) {
      store.log(user.id, 'totp.recovery_used', user.id);
      return true;
    }
    return false;
  }

  List<String> _newRecovery(User user) {
    final codes = [
      for (var i = 0; i < 10; i++) '${randomCode(5)}-${randomCode(5)}',
    ];
    user.recovery
      ..clear()
      ..addAll(codes.map((c) => tokenHash(c.replaceAll('-', ''))));
    return codes;
  }

  static String _short(String s, int most) =>
      s.length <= most ? s : s.substring(0, most);

  Future<String> _newSession(
    HttpRequest r, {
    String? userId,
    String? displayId,
    String? clientId,
  }) async {
    final token = randomToken();
    final now = _clock();
    store.sessions.add(
      Session(
        hash: tokenHash(token),
        userId: userId,
        displayId: displayId,
        clientId: clientId,
        agent: _short(r.headers.value('user-agent') ?? '', 200),
        address: _address(r),
        created: now,
        lastUsed: now,
      ),
    );
    await store.save();
    return token;
  }

  Future<void> _api(HttpRequest r) async {
    final method = r.method;
    // Requests that change something must come from our own pages: a
    // cross-site form cannot set this header (and we answer no CORS).
    if (method != 'GET' && r.headers.value('x-osh-hub') != '1') {
      throw _HttpError(403, 'csrf');
    }
    final seg = r.uri.pathSegments.skip(1).toList();
    final res = r.response;
    final now = _clock();

    if (seg.firstOrNull == 'client') {
      return _clientApi(r, seg.skip(1).toList(), now);
    }

    switch ((method, seg)) {
      case ('GET', ['me']):
        final s = _session(r, staffCookie);
        final user = store.userById(s?.userId);
        return _json(res, {
          'hub': config.name,
          'setupNeeded': store.users.isEmpty,
          'user': user == null ? null : _me(user),
        });

      case ('PATCH', ['me']):
        final user = _staff(r, setup: true);
        final b = await _body(r);
        if (b['email'] is String) {
          final email = _text(b['email'], 120);
          if (email.isNotEmpty &&
              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
            throw _HttpError(400, 'bad_email');
          }
          user.email = email;
        }
        if (b['telegram'] is String) {
          final chat = _text(b['telegram'], 32);
          if (chat.isNotEmpty && !RegExp(r'^-?\d{3,}$').hasMatch(chat)) {
            throw _HttpError(400, 'bad_telegram');
          }
          user.telegram = chat;
        }
        store.log(user.id, 'me.contact', user.id);
        await store.save();
        return _json(res, {'user': _me(user)});

      case ('POST', ['me', 'test']):
        final user = _staff(r);
        final reached = await alerts.notify(
          [user],
          alerts.texts.testSubject,
          alerts.texts.testBody(config.name),
        );
        await store.save();
        if (reached.isEmpty) throw _HttpError(409, 'not_delivered');
        return _json(res, {'ok': true});

      case ('POST', ['me', 'totp', 'start']):
        final user = _staff(r, setup: true);
        final secret = randomBytes(20);
        _pendingTotp[user.id] = (secret, now);
        final text = Totp.base32(secret);
        final uri = Totp.uri(
          secret: text,
          account: user.username,
          issuer: config.name,
        );
        return _json(res, {'secret': text, 'uri': uri, 'qr': Totp.qrSvg(uri)});

      case ('POST', ['me', 'totp', 'confirm']):
        final user = _staff(r, setup: true);
        final b = await _body(r);
        final pending = _pendingTotp[user.id];
        if (pending == null ||
            now.difference(pending.$2) > const Duration(minutes: 15)) {
          throw _HttpError(409, 'totp_expired');
        }
        final step = await Totp.verify(
          pending.$1,
          b['code'] as String? ?? '',
          now,
        );
        if (step == null) throw _HttpError(403, 'bad_code');
        _pendingTotp.remove(user.id);
        user
          ..totpSealed = await sealer.seal(
            Totp.base32(pending.$1),
            'totp:${user.id}',
          )
          ..totpLastStep = step;
        final codes = _newRecovery(user);
        // Other browsers sign in again, now with the code.
        final mine = tokenHash(_cookie(r, staffCookie) ?? '');
        store.sessions.removeWhere(
          (s) => s.userId == user.id && s.hash != mine,
        );
        store.log(user.id, 'totp.on', user.id);
        await store.save();
        return _json(res, {'user': _me(user), 'recovery': codes});

      case ('POST', ['me', 'totp', 'recovery']):
        final user = _staff(r);
        final b = await _body(r);
        if (!user.hasTotp ||
            !await _attempt(
              r,
              user.username,
              () => _checkCode(user, b['code'] as String? ?? '', now),
            )) {
          throw _HttpError(403, 'bad_code');
        }
        final codes = _newRecovery(user);
        store.log(user.id, 'totp.recovery_new', user.id);
        await store.save();
        return _json(res, {'user': _me(user), 'recovery': codes});

      case ('POST', ['me', 'totp', 'off']):
        final user = _staff(r);
        final b = await _body(r);
        if (store.settings.totpRequired(user)) {
          throw _HttpError(409, 'totp_required');
        }
        if (!user.hasTotp ||
            !await _attempt(
              r,
              user.username,
              () async =>
                  await hasher.verify(
                    b['password'] as String? ?? '',
                    user.passwordHash,
                  ) &&
                  await _checkCode(user, b['code'] as String? ?? '', now),
            )) {
          throw _HttpError(403, 'bad_code');
        }
        user
          ..totpSealed = null
          ..recovery.clear();
        store.log(user.id, 'totp.off', user.id);
        await store.save();
        return _json(res, {'user': _me(user)});

      case ('POST', ['setup']):
        final b = await _body(r);
        if (store.users.isNotEmpty || setupCode == null) {
          throw _HttpError(409, 'already_set_up');
        }
        final code = (b['code'] as String? ?? '').trim().toUpperCase();
        if (!constantTimeEquals(utf8.encode(code), utf8.encode(setupCode!))) {
          throw _HttpError(403, 'bad_setup_code');
        }
        final user = await _createUser(b, Role.admin);
        setupCode = null;
        store.log(user.id, 'setup', user.id);
        final token = await _newSession(r, userId: user.id);
        _setCookie(r, staffCookie, token, staffIdle);
        return _json(res, {'user': user.toPublic()});

      case ('POST', ['login']):
        final b = await _body(r);
        final username = (b['username'] as String? ?? '').trim().toLowerCase();
        final password = b['password'] as String? ?? '';
        final user = store.users
            .where((u) => u.username == username)
            .firstOrNull;
        // The same work whether the user exists or not.
        final ok = await _attempt(r, username, () async {
          final right = await hasher.verify(
            password,
            user?.passwordHash ?? _noPassword,
          );
          return right && user != null && !user.disabled;
        });
        if (user == null || !ok) {
          throw _HttpError(401, 'bad_login');
        }
        if (user.hasTotp) {
          _challenges.removeWhere(
            (_, c) => now.difference(c.created) > const Duration(minutes: 5),
          );
          final challenge = randomToken();
          _challenges[tokenHash(challenge)] = _Challenge(user.id, now);
          return _json(res, {'needsCode': true, 'challenge': challenge});
        }
        await _signIn(r, user);
        return _json(res, {'user': _me(user)});

      case ('POST', ['login', 'code']):
        final b = await _body(r);
        final key = tokenHash(b['challenge'] as String? ?? '');
        final c = _challenges[key];
        final user = store.userById(c?.userId);
        if (c == null ||
            user == null ||
            user.disabled ||
            now.difference(c.created) > const Duration(minutes: 5)) {
          _challenges.remove(key);
          throw _HttpError(401, 'code_expired');
        }
        // Counted before the check: many at once do not slip through.
        if (++c.attempts >= 5) _challenges.remove(key);
        if (!await _attempt(
          r,
          user.username,
          () => _checkCode(user, b['code'] as String? ?? '', now),
        )) {
          throw _HttpError(403, 'bad_code');
        }
        _challenges.remove(key);
        await _signIn(r, user);
        return _json(res, {'user': _me(user)});

      case ('POST', ['logout']):
        final s = _session(r, staffCookie);
        if (s != null) store.sessions.remove(s);
        await store.save();
        _setCookie(r, staffCookie, '', Duration.zero);
        return _json(res, {'ok': true});

      case ('POST', ['me', 'password']):
        final user = _staff(r, setup: true);
        final b = await _body(r);
        if (!await _attempt(
          r,
          user.username,
          () => hasher.verify(b['old'] as String? ?? '', user.passwordHash),
        )) {
          throw _HttpError(403, 'bad_password');
        }
        user.passwordHash = await _newPassword(b['new']);
        // Other browsers of this user sign in again.
        final mine = tokenHash(_cookie(r, staffCookie) ?? '');
        store.sessions.removeWhere(
          (s) => s.userId == user.id && s.hash != mine,
        );
        store.log(user.id, 'password.change', user.id);
        await store.save();
        return _json(res, {'ok': true});

      case ('GET', ['me', 'sessions']):
        final user = _staff(r);
        final mine = tokenHash(_cookie(r, staffCookie) ?? '');
        return _json(res, {
          'sessions': [
            for (final s in [
              ...store.sessions.where((s) => s.userId == user.id),
            ]..sort((a, b) => b.lastUsed.compareTo(a.lastUsed)))
              {
                'id': s.id,
                'agent': s.agent,
                'address': s.address,
                'created': s.created.toUtc().toIso8601String(),
                'lastUsed': s.lastUsed.toUtc().toIso8601String(),
                'current': s.hash == mine,
              },
          ],
        });

      // Every other browser of this person, or one of them.
      case ('DELETE', ['me', 'sessions', ...final rest]) when rest.length < 2:
        final user = _staff(r);
        final mine = tokenHash(_cookie(r, staffCookie) ?? '');
        store.sessions.removeWhere(
          (s) =>
              s.userId == user.id &&
              s.hash != mine &&
              (rest.isEmpty || s.id == rest.single),
        );
        store.log(user.id, 'sessions.end', user.id);
        await store.save();
        return _json(res, {'ok': true});

      // ------------------------------------------------ overview & screen

      case ('GET', ['overview']):
        final staff = store.userById(_session(r, staffCookie)?.userId);
        if (staff != null) _staff(r);
        final screen = staff == null ? _session(r, displayCookie) : null;
        if (staff == null && screen == null) {
          throw _HttpError(401, 'signed_out');
        }
        return _json(res, _overview(now, staff: staff));

      case ('POST', ['screen', 'pair']):
        final existing = _cookie(r, pairCookie);
        if (existing != null) {
          final p = _pairingBySecret(existing);
          if (p != null) return _json(res, {'code': p.code});
        }
        _pairings.removeWhere(
          (_, p) => now.difference(p.created) > const Duration(minutes: 15),
        );
        if (_pairings.length > 50) throw _HttpError(429, 'too_many_attempts');
        final secret = randomToken();
        final code = randomCode(6);
        _pairings[code] = _Pairing(code, tokenHash(secret), now);
        _setCookie(r, pairCookie, secret, const Duration(minutes: 15));
        return _json(res, {'code': code});

      case ('GET', ['screen', 'status']):
        if (_session(r, displayCookie) != null) {
          return _json(res, {'paired': true, 'hub': config.name});
        }
        final p = _pairingBySecret(_cookie(r, pairCookie) ?? '');
        if (p?.displayToken != null) {
          _pairings.remove(p!.code);
          _setCookie(
            r,
            displayCookie,
            p.displayToken!,
            const Duration(days: 3650),
          );
          _setCookie(r, pairCookie, '', Duration.zero);
          return _json(res, {'paired': true, 'hub': config.name});
        }
        return _json(res, {
          'paired': false,
          'code': p?.code,
          'hub': config.name,
        });

      // ------------------------------------------------ homes

      case ('GET', ['homes', final id]):
        final user = _staff(r);
        final home = _home(id, user);
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('POST', ['homes']):
        final user = _staff(r, admin: true);
        final b = await _body(r);
        final id = randomToken(9);
        final (url, remote) = _urls(b);
        final token = (b['token'] as String? ?? '').trim();
        if (token.isEmpty) throw _HttpError(400, 'token_required');
        final home = Home(
          id: id,
          name: _text(b['name'], 80, required: true),
          region: _text(b['region'], 60),
          url: url,
          remoteUrl: remote,
          sealedToken: await sealer.seal(token, id),
          createdAt: now,
          contract: Contract(since: DateTime(now.year, now.month, now.day)),
        );
        HomeHealth? first;
        if (b['force'] != true) {
          first = await ha.check(
            Uri.parse(url),
            remote == null ? null : Uri.parse(remote),
            token,
            now: now,
          );
          if (first.failure != null) {
            return _json(res, {
              'error': 'check_failed',
              'failure': first.failure!.name,
            }, 422);
          }
        }
        store.homes.add(home);
        if (first != null) {
          store.health[id] = first..levelSince = now;
          _track(home, first);
        }
        store.log(user.id, 'home.add', id, home.name);
        await store.save();
        if (first == null) unawaited(checkHome(home).then((_) => store.save()));
        return _json(res, {'id': id});

      case ('PATCH', ['homes', final id]):
        final user = _staff(r, admin: true);
        final home = _home(id, user);
        final b = await _body(r);
        if (b.containsKey('name')) {
          home.name = _text(b['name'], 80, required: true);
        }
        if (b.containsKey('region')) home.region = _text(b['region'], 60);
        if (b.containsKey('url')) {
          final (url, remote) = _urls(b);
          home
            ..url = url
            ..remoteUrl = remote;
        }
        final token = (b['token'] as String? ?? '').trim();
        if (token.isNotEmpty) {
          home.sealedToken = await sealer.seal(token, home.id);
          store.log(user.id, 'home.token', id, home.name);
        }
        store.log(user.id, 'home.edit', id, home.name);
        await store.save();
        await checkHome(home);
        await store.save();
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('DELETE', ['homes', final id]):
        final user = _staff(r, admin: true);
        final home = _home(id, user);
        store.removeHome(home);
        store.log(user.id, 'home.remove', id, home.name);
        await store.save();
        return _json(res, {'ok': true});

      case ('POST', ['homes', final id, 'check']):
        final user = _staff(r);
        final home = _home(id, user);
        await checkHome(home);
        await store.save();
        return _json(res, _homeJson(home, _clock(), full: true, staff: user));

      case ('PUT', ['homes', final id, 'contract']):
        final user = _staff(r, admin: true);
        final home = _home(id, user);
        final b = await _body(r);
        final fee = b['monthlyFee'];
        final respond = _hours(b['respondHours']);
        final resolve = _hours(b['resolveHours']);
        final asked = home.contract.approvals;
        home.contract
          ..respondHours = respond
          ..resolveHours = resolve
          ..approvals = b['approvals'] == true
          ..client = _text(b['client'], 120)
          ..contact = _text(b['contact'], 120)
          ..monthlyFee = fee is num && fee > 0 ? fee.toDouble() : null
          ..currency = _text(b['currency'], 8).isEmpty
              ? 'RSD'
              : _text(b['currency'], 8)
          ..since = parseDay(b['since'])
          ..notes = _text(b['notes'], 2000);
        store.log(user.id, 'contract.edit', id, home.name);
        if (!asked && home.contract.approvals) _askAboutPlan(home);
        await store.save();
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('POST', ['homes', final id, 'paid']):
        final user = _staff(r, admin: true);
        final home = _home(id, user);
        final b = await _body(r);
        final months = b['months'];
        if (months is! int || months < 1 || months > 24) {
          throw _HttpError(400, 'bad_months');
        }
        home.contract.paidUntil = extendPaid(
          home.contract.paidUntil,
          months,
          now,
        );
        store.log(user.id, 'contract.paid', id, '${home.name}: $months');
        await store.save();
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('POST', ['homes', final id, 'entries']):
        final user = _staff(r);
        final home = _home(id, user);
        final b = await _body(r);
        home.entries.add(
          _entry(
            b,
            text: _text(b['text'], 1000, required: true),
            by: user.id,
            now: now,
          ),
        );
        store.log(user.id, 'entry.add', id, home.name);
        await store.save();
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('DELETE', ['homes', final id, 'entries', final entryId]):
        final user = _staff(r);
        final home = _home(id, user);
        final entry = home.entries.where((e) => e.id == entryId).firstOrNull;
        if (entry == null) throw _HttpError(404, 'not_found');
        if (user.role != Role.admin && entry.by != user.id) {
          throw _HttpError(403, 'admin_only');
        }
        home.entries.remove(entry);
        store.log(user.id, 'entry.remove', id, '${home.name}: ${entry.text}');
        await store.save();
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('PUT', ['homes', final id, 'known']):
        final user = _staff(r);
        final home = _home(id, user);
        final b = await _body(r);
        await _setKnown(
          home,
          user,
          _text(b['fault'], 300, required: true),
          b['known'] == false
              ? null
              : KnownFault(by: user.id, at: now, note: _text(b['note'], 200)),
        );
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('PUT', ['homes', final id, 'maintenance']):
        final user = _staff(r);
        final home = _home(id, user);
        _setPlan(home, user, await _body(r), now);
        await store.save();
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('DELETE', ['homes', final id, 'maintenance']):
        final user = _staff(r);
        final home = _home(id, user);
        home.maintenance = null;
        store.log(user.id, 'maintenance.off', id, home.name);
        await store.save();
        return _json(res, _homeJson(home, now, full: true, staff: user));

      case ('GET', ['homes', final id, 'actions']):
        final user = _staff(r);
        final home = _home(id, user);
        final services = await _withToken(
          home,
          (base, token) => ha.services(base, token),
        );
        final health = store.health[id];
        return _json(res, {
          'actions': [
            for (final a in RemoteAction.values)
              if (services[a.domain]?.contains(a.service) ?? false)
                if (a != RemoteAction.updates ||
                    (health?.updateIds.isNotEmpty ?? false))
                  a.name,
          ],
        });

      case ('POST', ['homes', final id, 'actions', final name]):
        final user = _staff(r);
        final home = _home(id, user);
        final action = RemoteAction.values
            .where((a) => a.name == name)
            .firstOrNull;
        if (action == null) throw _HttpError(404, 'not_found');
        var updateIds = store.health[id]?.updateIds ?? const <String>[];
        if (action == RemoteAction.updates && updateIds.isEmpty) {
          throw _HttpError(409, 'nothing_to_update');
        }
        Approval? approval;
        if (home.contract.approvals) {
          Approval? find(ApprovalState s) => _approvalsOf(
            home,
          ).where((a) => a.action == name && a.state(now) == s).firstOrNull;
          approval = find(ApprovalState.approved);
          if (approval != null && action == RemoteAction.updates) {
            // Only what the client saw on the list.
            updateIds = [
              for (final u in updateIds)
                if (approval.updateIds.contains(u)) u,
            ];
            if (updateIds.isEmpty) approval = null;
          }
          if (approval == null) {
            if (find(ApprovalState.pending) != null) {
              throw _HttpError(409, 'approval_pending');
            }
            if (_clientsOf(home).isEmpty) {
              throw _HttpError(409, 'approval_no_client');
            }
            final updates = action == RemoteAction.updates;
            final asked = Approval(
              id: randomToken(9),
              homeId: home.id,
              action: name,
              items: updates ? store.health[id]!.updates : const [],
              updateIds: updates ? store.health[id]!.updateIds : const [],
              by: user.id,
              at: now,
            );
            store.approvals.add(asked);
            store.log(user.id, 'approval.ask', id, '${home.name}: $name');
            await store.save();
            _tellClients(
              home,
              alerts.texts.askSubject(home),
              alerts.texts.askBody(asked, _clientLink),
            );
            return _json(res, _homeJson(home, now, full: true, staff: user));
          }
          // Used up before the call: two clicks are still one run.
          approval.usedAt = now;
        }
        try {
          await _withToken(
            home,
            (base, token) => ha.callService(
              base,
              token,
              action.domain,
              action.service,
              action == RemoteAction.updates
                  ? {'entity_id': updateIds}
                  : const {},
            ),
          );
        } on _HttpError {
          // It did not run: the client's yes still stands.
          approval?.usedAt = null;
          rethrow;
        }
        home.entries.add(
          ServiceEntry(
            id: randomToken(9),
            at: now,
            kind: ServiceKind.remote,
            text: '${action.domain}.${action.service}',
            by: user.id,
          ),
        );
        store.log(user.id, 'remote.${action.name}', id, home.name);
        await store.save();
        // A backup or an update takes a while: look again in a minute.
        late final Timer later;
        later = Timer(const Duration(minutes: 1), () {
          _later.remove(later);
          if (store.homeById(id) != null) {
            unawaited(checkHome(home).then((_) => store.save()));
          }
        });
        _later.add(later);
        return _json(res, _homeJson(home, now, full: true, staff: user));

      // ------------------------------------------------ team & screens

      case ('GET', ['users']):
        _staff(r, admin: true);
        return _json(res, {
          'users': [for (final u in store.users) u.toPublic()],
        });

      case ('POST', ['users']):
        final admin = _staff(r, admin: true);
        final b = await _body(r);
        final role = Role.values.where((x) => x.name == b['role']).firstOrNull;
        final user = await _createUser(b, role ?? Role.tech);
        _setAccess(user, b);
        store.log(admin.id, 'user.add', user.id, user.username);
        await store.save();
        return _json(res, {'user': user.toPublic()});

      case ('PATCH', ['users', final id]):
        final admin = _staff(r, admin: true);
        final user = store.userById(id) ?? (throw _HttpError(404, 'not_found'));
        final b = await _body(r);
        final role = Role.values.where((x) => x.name == b['role']).firstOrNull;
        final demotes =
            (role != null && role != Role.admin) || b['disabled'] == true;
        if (demotes &&
            user.role == Role.admin &&
            store.users
                    .where((u) => u.role == Role.admin && !u.disabled)
                    .length <=
                1) {
          throw _HttpError(409, 'last_admin');
        }
        if (b.containsKey('name')) {
          user.name = _text(b['name'], 80, required: true);
        }
        if (role != null) user.role = role;
        _setAccess(user, b);
        if (b['disabled'] is bool) user.disabled = b['disabled']! as bool;
        if (b['resetTotp'] == true && user.hasTotp) {
          user
            ..totpSealed = null
            ..recovery.clear();
          store.sessions.removeWhere((s) => s.userId == user.id);
          store.log(admin.id, 'totp.reset', user.id, user.username);
        }
        if (b['password'] != null) {
          user.passwordHash = await _newPassword(b['password']);
        }
        if (user.disabled || b['password'] != null || b['signOut'] == true) {
          store.sessions.removeWhere((s) => s.userId == user.id);
        }
        store.log(admin.id, 'user.edit', user.id, user.username);
        await store.save();
        return _json(res, {'user': user.toPublic()});

      case ('GET', ['settings']):
        _staff(r, admin: true);
        return _json(res, store.settings.toJson(secrets: false));

      case ('PUT', ['settings']):
        final admin = _staff(r, admin: true);
        final b = await _body(r);
        final st = store.settings;
        final a = st.alerts;
        int n(String k, int min, int max, int d) {
          final v = b[k];
          if (v == null) return d;
          if (v is! num || v < min || v > max) throw _HttpError(400, 'bad_$k');
          return v.toInt();
        }

        if (b['totpForAdmins'] is bool) {
          st.totpForAdmins = b['totpForAdmins']! as bool;
        }
        if (b['totpForAll'] is bool) st.totpForAll = b['totpForAll']! as bool;
        if (b['autoTickets'] is bool) {
          st.autoTickets = b['autoTickets']! as bool;
        }
        if (b['enabled'] is bool) a.enabled = b['enabled']! as bool;
        if (b['attention'] is bool) a.attention = b['attention']! as bool;
        if (b['smtpSsl'] is bool) a.smtpSsl = b['smtpSsl']! as bool;
        a
          ..downMinutes = n('downMinutes', 2, 1440, a.downMinutes)
          ..attentionHours = n('attentionHours', 1, 720, a.attentionHours)
          ..quietFrom = n('quietFrom', 0, 23, a.quietFrom)
          ..quietTo = n('quietTo', 0, 23, a.quietTo)
          ..escalateMinutes = n('escalateMinutes', 5, 1440, a.escalateMinutes)
          ..rotationDays = n('rotationDays', 1, 31, a.rotationDays)
          ..smtpPort = n('smtpPort', 1, 65535, a.smtpPort);
        if (b['rotation'] is List) {
          a.rotation = [
            for (final id in b['rotation']! as List)
              if (id is String && store.userById(id) != null) id,
          ];
        }
        if (b.containsKey('rotationStart')) {
          a.rotationStart = parseDay(b['rotationStart']);
        }
        if (b['smtpHost'] is String) a.smtpHost = _text(b['smtpHost'], 200);
        if (b['smtpUser'] is String) a.smtpUser = _text(b['smtpUser'], 200);
        if (b['smtpFrom'] is String) a.smtpFrom = _text(b['smtpFrom'], 200);
        // Secrets: a new value replaces, `clear` removes, absent keeps.
        if (b['smtpPassword'] case final String p when p.isNotEmpty) {
          a.smtpPasswordSealed = await sealer.seal(p, 'smtp');
        }
        if (b['smtpPasswordClear'] == true) a.smtpPasswordSealed = null;
        if (b['telegramToken'] case final String t when t.trim().isNotEmpty) {
          if (!RegExp(r'^\d+:[\w-]{30,}$').hasMatch(t.trim())) {
            throw _HttpError(400, 'bad_telegram_token');
          }
          a.telegramSealed = await sealer.seal(t.trim(), 'telegram');
        }
        if (b['telegramClear'] == true) a.telegramSealed = null;
        store.log(admin.id, 'settings.edit');
        await store.save();
        unawaited(checkAlerts());
        return _json(res, st.toJson(secrets: false));

      case ('GET', ['backups']):
        _staff(r, admin: true);
        final files = await HubBackup.list(backupDir);
        return _json(res, {
          'on': store.settings.backupPasswordSealed != null,
          'kept': backupsKept,
          'files': [
            for (final f in files) {'name': _name(f), 'size': await f.length()},
          ],
        });

      // The backups open every home: a signed-in browser left alone must
      // not be able to set a password of its own.
      case ('PUT', ['backups', 'password']):
        final admin = _staff(r, admin: true);
        final b = await _body(r);
        if (!await _attempt(
          r,
          admin.username,
          () =>
              hasher.verify(b['account'] as String? ?? '', admin.passwordHash),
        )) {
          throw _HttpError(403, 'bad_password');
        }
        final password = b['password'] as String? ?? '';
        if (password.isEmpty) {
          store.settings.backupPasswordSealed = null;
          store.log(admin.id, 'backup.off');
        } else {
          if (password.length < HubBackup.minPassword) {
            throw _HttpError(400, 'weak_backup_password');
          }
          store.settings.backupPasswordSealed = await sealer.seal(
            password,
            'backup',
          );
          store.log(admin.id, 'backup.on');
        }
        await store.save();
        return _json(res, {'on': password.isNotEmpty});

      case ('POST', ['backups']):
        final admin = _staff(r, admin: true);
        if (store.settings.backupPasswordSealed == null) {
          throw _HttpError(409, 'backup_off');
        }
        if (_backingUp) throw _HttpError(409, 'backup_running');
        final file = await backupNow();
        store.log(admin.id, 'backup.make', '', _name(file));
        await store.save();
        return _json(res, {'name': _name(file)});

      case ('GET', ['backups', final name]):
        final admin = _staff(r, admin: true);
        final file = (await HubBackup.list(
          backupDir,
        )).where((f) => _name(f) == name).firstOrNull;
        if (file == null) throw _HttpError(404, 'not_found');
        store.log(admin.id, 'backup.download', '', name);
        res.headers
          ..set('content-type', 'application/octet-stream')
          ..set('content-disposition', 'attachment; filename="$name"');
        await res.addStream(file.openRead());
        return res.close();

      case ('GET', ['alerts']):
        final user = _staff(r);
        final onCall = alerts.onCall(now);
        return _json(res, {
          'onCall': onCall == null
              ? null
              : {'id': onCall.id, 'name': onCall.name},
          'enabled': store.settings.alerts.enabled,
          'alerts': [
            for (final a
                in store.alerts.reversed
                    .where((a) {
                      final home = store.homeById(a.homeId);
                      return home != null && user.sees(home);
                    })
                    .take(200))
              _alertJson(a),
          ],
        });

      case ('POST', ['alerts', final id, 'ack']):
        final user = _staff(r);
        final a = store.alerts.where((a) => a.id == id).firstOrNull;
        final home = store.homeById(a?.homeId);
        if (a == null || home == null || !user.sees(home)) {
          throw _HttpError(404, 'not_found');
        }
        if (a.ackBy == null) {
          // "I'll take it" takes the ticket too.
          final t = store.tickets
              .where(
                (t) =>
                    t.homeId == home.id &&
                    t.source == TicketSource.auto &&
                    t.isOpen &&
                    t.assignee == null,
              )
              .firstOrNull;
          if (t != null && a.kind == AlertKind.down) {
            t
              ..assignee = user.id
              ..state = TicketState.working
              ..answered(now);
          }
          a
            ..ackBy = user.id
            ..ackAt = now;
          store.log(user.id, 'alert.ack', a.homeId, home.name);
          await store.save();
        }
        return _json(res, _alertJson(a));

      case ('GET', ['screens']):
        _staff(r, admin: true);
        return _json(res, {
          'screens': [for (final d in store.displays) d.toJson()],
        });

      case ('POST', ['screens']):
        final admin = _staff(r, admin: true);
        final b = await _body(r);
        final code = (b['code'] as String? ?? '')
            .replaceAll(RegExp(r'[\s-]'), '')
            .toUpperCase();
        final p = _pairings[code];
        if (p == null ||
            p.displayToken != null ||
            now.difference(p.created) > const Duration(minutes: 15)) {
          throw _HttpError(404, 'bad_screen_code');
        }
        final display = Display(
          id: randomToken(9),
          name: _text(b['name'], 60, required: true),
          created: now,
          approvedBy: admin.id,
          lastSeen: now,
        );
        store.displays.add(display);
        p.displayToken = await _newSession(r, displayId: display.id);
        store.log(admin.id, 'screen.add', display.id, display.name);
        await store.save();
        return _json(res, display.toJson());

      case ('DELETE', ['screens', final id]):
        final admin = _staff(r, admin: true);
        final d = store.displays.where((d) => d.id == id).firstOrNull;
        if (d == null) throw _HttpError(404, 'not_found');
        store.displays.remove(d);
        store.sessions.removeWhere((s) => s.displayId == id);
        store.log(admin.id, 'screen.remove', id, d.name);
        await store.save();
        return _json(res, {'ok': true});

      case ('GET', ['audit']):
        _staff(r, admin: true);
        return _json(res, {
          'events': [
            for (final e in store.audit.reversed.take(500))
              {
                ...e.toJson(),
                'byName': _who(e.by),
                'targetName':
                    store.homeById(e.target)?.name ??
                    store.userById(e.target)?.name ??
                    store.clientById(e.target)?.name,
              },
          ],
        });
    }
    return _deskApi(r, seg, now);
  }

  _Pairing? _pairingBySecret(String secret) {
    if (secret.isEmpty) return null;
    final hash = tokenHash(secret);
    final now = _clock();
    return _pairings.values
        .where(
          (p) =>
              p.secretHash == hash &&
              now.difference(p.created) <= const Duration(minutes: 15),
        )
        .firstOrNull;
  }

  String _who(String by) {
    if (by == 'system') return 'system';
    return store.userById(by)?.name ?? store.clientById(by)?.name ?? by;
  }

  /// The home, if [user] may see it: any other does not exist for them.
  Home _home(String id, User user) {
    final home = store.homeById(id);
    if (home == null || !user.sees(home)) throw _HttpError(404, 'not_found');
    return home;
  }

  ServiceEntry _entry(
    Map<String, Object?> b, {
    required String text,
    required String by,
    required DateTime now,
  }) {
    final charge = b['charge'];
    final minutes = b['minutes'];
    return ServiceEntry(
      id: randomToken(9),
      at: parseDay(b['at']) ?? now,
      kind:
          ServiceKind.values.where((k) => k.name == b['kind']).firstOrNull ??
          ServiceKind.other,
      text: text,
      minutes: minutes is int && minutes > 0 ? minutes : 0,
      charge: charge is num && charge > 0 ? charge.toDouble() : null,
      by: by,
    );
  }

  Future<T> _withToken<T>(
    Home home,
    Future<T> Function(Uri base, String token) run,
  ) async {
    final token = await sealer.open(home.sealedToken, home.id);
    try {
      return await ha.withAnswering(
        Uri.parse(home.url),
        home.remoteUrl == null ? null : Uri.parse(home.remoteUrl!),
        (base) => run(base, token),
      );
    } on HaException catch (e) {
      throw _HttpError(502, 'ha_${e.kind.name}');
    }
  }

  (String, String?) _urls(Map<String, Object?> b) {
    final url = HaRestClient.parseBase(b['url'] as String? ?? '');
    if (url == null) throw _HttpError(400, 'bad_url');
    final remoteText = (b['remoteUrl'] as String? ?? '').trim();
    final remote = remoteText.isEmpty
        ? null
        : HaRestClient.parseBase(remoteText);
    if (remoteText.isNotEmpty && remote == null) {
      throw _HttpError(400, 'bad_remote_url');
    }
    return (url.toString(), remote?.toString());
  }

  String _text(Object? v, int max, {bool required = false}) {
    final s = (v is String ? v : '').trim();
    if (required && s.isEmpty) throw _HttpError(400, 'required');
    if (s.length > max) throw _HttpError(400, 'too_long');
    return s;
  }

  Future<String> _newPassword(Object? v) async {
    final p = v is String ? v : '';
    if (p.length < PasswordHasher.minLength) {
      throw _HttpError(400, 'weak_password');
    }
    return hasher.hash(p);
  }

  Future<User> _createUser(Map<String, Object?> b, Role role) async {
    final username = _text(b['username'], 40, required: true).toLowerCase();
    if (!RegExp(r'^[a-z0-9._-]{2,40}$').hasMatch(username)) {
      throw _HttpError(400, 'bad_username');
    }
    if (store.users.any((u) => u.username == username)) {
      throw _HttpError(409, 'username_taken');
    }
    final user = User(
      id: randomToken(9),
      username: username,
      name: _text(b['name'], 80, required: true),
      role: role,
      passwordHash: await _newPassword(b['password']),
      createdAt: _clock(),
    );
    store.users.add(user);
    await store.save();
    return user;
  }

  int _rank(HomeLevel l) => switch (l) {
    HomeLevel.down => 0,
    HomeLevel.attention => 1,
    HomeLevel.ok => 2,
  };

  /// Without [staff]: the wall screen, which shows every home but no money.
  Map<String, Object?> _overview(DateTime now, {required User? staff}) {
    final homes =
        [
          for (final h in store.homes)
            if (staff?.sees(h) ?? true) h,
        ]..sort((a, b) {
          final la = store.health[a.id]?.level(now) ?? HomeLevel.attention;
          final lb = store.health[b.id]?.level(now) ?? HomeLevel.attention;
          final c = _rank(la).compareTo(_rank(lb));
          return c != 0
              ? c
              : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
    return {
      'hub': config.name,
      'now': now.toUtc().toIso8601String(),
      'lastPoll': lastPoll?.toUtc().toIso8601String(),
      'pollSeconds': config.pollEvery.inSeconds,
      'offlineSince': offlineSince?.toUtc().toIso8601String(),
      'homes': [
        for (final h in homes)
          _homeJson(h, now, full: false, forScreen: staff == null),
      ],
    };
  }

  Map<String, Object?> _alertJson(Alert a) => {
    ...a.toJson(),
    'homeName': store.homeById(a.homeId)?.name,
    'ackByName': store.userById(a.ackBy)?.name,
    'notifiedNames': [for (final id in a.notified) ?store.userById(id)?.name],
  };

  /// The state for the staff: with who knows about what. The wall screen
  /// gets no notes, they are for the people who service the home.
  Map<String, Object?>? _healthJson(
    Home home,
    DateTime now, {
    bool forScreen = false,
  }) {
    final h = store.health[home.id];
    if (h == null) return null;
    return {
      ...h.toJson(now),
      'openUnavailable': h.openUnavailable,
      'openLowBatteries': h.openLowBatteries,
      'known': {
        for (final f in h.faults)
          if (h.known[f.key] case final k?)
            f.key: {
              ...k.toJson(),
              'byName': _who(k.by),
              if (forScreen) 'note': '',
            },
      },
    };
  }

  /// Marks a fault as known, or not known any more.
  Future<void> _setKnown(
    Home home,
    User user,
    String key,
    KnownFault? k,
  ) async {
    final now = _clock();
    final h = store.health[home.id];
    final fault = h?.faults.where((f) => f.key == key).firstOrNull;
    if (h == null || fault == null) throw _HttpError(404, 'not_found');
    final before = h.level(now);
    if (k == null) {
      h.known.remove(key);
    } else {
      h.known[key] = k;
    }
    if (h.level(now) != before) h.levelSince = now;
    store.log(
      user.id,
      k == null ? 'fault.unknown' : 'fault.known',
      home.id,
      '${home.name}: ${fault.label}',
    );
    await store.save();
  }

  Map<String, Object?> _homeJson(
    Home home,
    DateTime now, {
    required bool full,
    bool forScreen = false,
    User? staff,
  }) {
    final c = home.contract;
    final tickets = store.tickets.where((t) => t.homeId == home.id);
    final open = tickets.where((t) => t.isOpen);
    return {
      'id': home.id,
      'name': home.name,
      'client': c.client,
      'region': home.region,
      'tickets': {
        'open': open.length,
        'late': open.where((t) => t.late(now)).length,
      },
      'health': _healthJson(home, now, forScreen: forScreen),
      'subscription': c.hasSubscription,
      'overdue': c.overdue(now),
      'alert': switch (store.alerts
          .where((a) => a.homeId == home.id && a.open && a.notifiedAt != null)
          .firstOrNull) {
        final a? => {
          'id': a.id,
          'kind': a.kind.name,
          'notifiedAt': a.notifiedAt!.toUtc().toIso8601String(),
          'ackByName': store.userById(a.ackBy)?.name,
          'ackAt': a.ackAt?.toUtc().toIso8601String(),
        },
        null => null,
      },
      if (!forScreen) 'paidUntil': c.toJson()['paidUntil'],
      if (full) ...{
        'url': home.url,
        'remoteUrl': home.remoteUrl,
        'availability': _availabilityJson(home, now),
        'ticketList': [
          for (final t in [
            ...open.toList().reversed,
            ...tickets.where((t) => !t.isOpen).toList().reversed.take(5),
          ])
            _ticketJson(t, now),
        ],
        'approvals': [
          for (final a in _approvalsOf(home).take(10)) _approvalJson(a, now),
        ],
        'hasClient': _clientsOf(home).isNotEmpty,
        'maintenance': _maintenanceJson(home, now),
        if (staff?.role == Role.admin)
          'clients': [
            for (final x in store.clients)
              if (x.homeIds.contains(home.id)) x.toPublic(now),
          ],
        'contract': c.toJson(),
        'entries': [
          for (final e in [
            ...home.entries,
          ]..sort((a, b) => b.at.compareTo(a.at)))
            {...e.toJson(), 'byName': _who(e.by)},
        ],
      },
    };
  }
}
