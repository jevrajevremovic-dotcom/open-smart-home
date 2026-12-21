import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'health.dart';
import 'home_assistant.dart';
import 'secrets.dart';
import 'store.dart';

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
  }) : ha = ha ?? HaRestClient(),
       _clock = clock ?? DateTime.now,
       hasher = PasswordHasher(iterations: config.passwordIterations);

  final HubConfig config;
  final HubStore store;
  final TokenSealer sealer;
  final HaRestClient ha;
  final PasswordHasher hasher;
  final DateTime Function() _clock;

  HttpServer? _server;
  Timer? _timer;
  final _later = <Timer>{};
  DateTime? lastPoll;
  bool _polling = false;

  /// Shown once in the log while there is no user; never stored.
  String? setupCode;

  final _pairings = <String, _Pairing>{};
  final _failedLogins = <String, (int, DateTime)>{};

  static const staffCookie = 'osh_hub';
  static const displayCookie = 'osh_screen';
  static const pairCookie = 'osh_pair';
  static const staffIdle = Duration(days: 30);

  int get port => _server?.port ?? config.port;

  Future<void> start({bool poll = true}) async {
    if (store.users.isEmpty) {
      setupCode = '${randomCode(4)}-${randomCode(4)}';
    }
    _server = await HttpServer.bind(config.host, config.port);
    _server!.autoCompress = true;
    _server!.listen((r) => unawaited(_handle(r)));
    if (poll) {
      unawaited(pollAll());
      _timer = Timer.periodic(config.pollEvery, (_) => unawaited(pollAll()));
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    for (final t in _later) {
      t.cancel();
    }
    await _server?.close(force: true);
    ha.close();
    await store.save();
  }

  // ---------------------------------------------------------------- polling

  Future<void> pollAll() async {
    if (_polling) return;
    _polling = true;
    try {
      final queue = [...store.homes];
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          await checkHome(queue.removeLast());
        }
      }

      await Future.wait([for (var i = 0; i < 6; i++) worker()]);
      lastPoll = _clock();
      await store.save();
    } finally {
      _polling = false;
    }
  }

  Future<HomeHealth> checkHome(Home home) async {
    final now = _clock();
    HomeHealth next;
    try {
      final token = await sealer.open(home.sealedToken, home.id);
      next = await ha.check(
        Uri.parse(home.url),
        home.remoteUrl == null ? null : Uri.parse(home.remoteUrl!),
        token,
        now: now,
      );
    } on Object catch (e) {
      next = HomeHealth(
        checkedAt: now,
        failure: e is HaException ? e.kind : FailureKind.auth,
      );
    }
    final prev = store.health[home.id];
    next.lastOk ??= prev?.lastOk;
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
    if (store.homeById(home.id) != null) store.health[home.id] = next;
    return next;
  }

  // ---------------------------------------------------------------- HTTP

  Future<void> _handle(HttpRequest r) async {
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
      if (path.startsWith('/api/')) {
        res.headers.set('cache-control', 'no-store');
        await _api(r);
      } else {
        await _static(r);
      }
    } on _HttpError catch (e) {
      await _json(res, {'error': e.code}, e.status);
    } on Object catch (e, s) {
      stderr.writeln('Hub error: ${e.runtimeType}\n$s');
      await _json(res, {'error': 'internal'}, 500);
    }
  }

  Future<void> _static(HttpRequest r) async {
    if (r.method != 'GET' && r.method != 'HEAD') {
      throw _HttpError(405, 'method');
    }
    final path = r.uri.path;
    final name = switch (path) {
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
      'txt' => 'text/plain; charset=utf-8',
      _ => 'application/octet-stream',
    };
    r.response.headers
      ..set('content-type', type)
      ..set(
        'cache-control',
        name.endsWith('.ttf') ? 'public, max-age=86400' : 'no-cache',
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
    final now = _clock();
    if (s.userId != null) {
      final user = store.userById(s.userId);
      if (user == null ||
          user.disabled ||
          now.difference(s.lastUsed) > staffIdle) {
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

  User _staff(HttpRequest r, {bool admin = false}) {
    final s = _session(r, staffCookie);
    final user = store.userById(s?.userId);
    if (user == null) throw _HttpError(401, 'signed_out');
    if (admin && user.role != Role.admin) throw _HttpError(403, 'admin_only');
    return user;
  }

  Future<String> _newSession(
    HttpRequest r, {
    String? userId,
    String? displayId,
  }) async {
    final token = randomToken();
    final now = _clock();
    store.sessions.add(
      Session(
        hash: tokenHash(token),
        userId: userId,
        displayId: displayId,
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

    switch ((method, seg)) {
      case ('GET', ['me']):
        final s = _session(r, staffCookie);
        final user = store.userById(s?.userId);
        return _json(res, {
          'hub': config.name,
          'setupNeeded': store.users.isEmpty,
          'user': user?.toPublic(),
        });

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
        final lock = _failedLogins[username];
        if (lock != null && lock.$1 >= 5 && now.isBefore(lock.$2)) {
          throw _HttpError(429, 'too_many_attempts');
        }
        final user = store.users
            .where((u) => u.username == username)
            .firstOrNull;
        // The same work whether the user exists or not.
        final ok = await hasher.verify(
          password,
          user?.passwordHash ??
              'pbkdf2-sha256\$${config.passwordIterations}\$AAAAAAAAAAAAAAAAAAAAAA==\$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
        );
        if (user == null || !ok || user.disabled) {
          final fails = (lock == null || now.isAfter(lock.$2))
              ? 1
              : lock.$1 + 1;
          _failedLogins[username] = (
            fails,
            now.add(const Duration(minutes: 15)),
          );
          throw _HttpError(401, 'bad_login');
        }
        _failedLogins.remove(username);
        store.log(user.id, 'login');
        final token = await _newSession(r, userId: user.id);
        _setCookie(r, staffCookie, token, staffIdle);
        return _json(res, {'user': user.toPublic()});

      case ('POST', ['logout']):
        final s = _session(r, staffCookie);
        if (s != null) store.sessions.remove(s);
        await store.save();
        _setCookie(r, staffCookie, '', Duration.zero);
        return _json(res, {'ok': true});

      case ('POST', ['me', 'password']):
        final user = _staff(r);
        final b = await _body(r);
        if (!await hasher.verify(
          b['old'] as String? ?? '',
          user.passwordHash,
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

      // ------------------------------------------------ overview & screen

      case ('GET', ['overview']):
        final staff = store.userById(_session(r, staffCookie)?.userId);
        final screen = staff == null ? _session(r, displayCookie) : null;
        if (staff == null && screen == null) {
          throw _HttpError(401, 'signed_out');
        }
        return _json(res, _overview(now, forScreen: staff == null));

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
        _staff(r);
        final home = _home(id);
        return _json(res, _homeJson(home, now, full: true));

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
        if (first != null) store.health[id] = first..levelSince = now;
        store.log(user.id, 'home.add', id, home.name);
        await store.save();
        if (first == null) unawaited(checkHome(home).then((_) => store.save()));
        return _json(res, {'id': id});

      case ('PATCH', ['homes', final id]):
        final user = _staff(r, admin: true);
        final home = _home(id);
        final b = await _body(r);
        if (b.containsKey('name')) {
          home.name = _text(b['name'], 80, required: true);
        }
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
        return _json(res, _homeJson(home, now, full: true));

      case ('DELETE', ['homes', final id]):
        final user = _staff(r, admin: true);
        final home = _home(id);
        store.homes.remove(home);
        store.health.remove(id);
        store.log(user.id, 'home.remove', id, home.name);
        await store.save();
        return _json(res, {'ok': true});

      case ('POST', ['homes', final id, 'check']):
        _staff(r);
        final home = _home(id);
        await checkHome(home);
        await store.save();
        return _json(res, _homeJson(home, _clock(), full: true));

      case ('PUT', ['homes', final id, 'contract']):
        final user = _staff(r, admin: true);
        final home = _home(id);
        final b = await _body(r);
        final fee = b['monthlyFee'];
        home.contract
          ..client = _text(b['client'], 120)
          ..contact = _text(b['contact'], 120)
          ..monthlyFee = fee is num && fee > 0 ? fee.toDouble() : null
          ..currency = _text(b['currency'], 8).isEmpty
              ? 'RSD'
              : _text(b['currency'], 8)
          ..since = parseDay(b['since'])
          ..notes = _text(b['notes'], 2000);
        store.log(user.id, 'contract.edit', id, home.name);
        await store.save();
        return _json(res, _homeJson(home, now, full: true));

      case ('POST', ['homes', final id, 'paid']):
        final user = _staff(r, admin: true);
        final home = _home(id);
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
        return _json(res, _homeJson(home, now, full: true));

      case ('POST', ['homes', final id, 'entries']):
        final user = _staff(r);
        final home = _home(id);
        final b = await _body(r);
        final charge = b['charge'];
        final minutes = b['minutes'];
        home.entries.add(
          ServiceEntry(
            id: randomToken(9),
            at: parseDay(b['at']) ?? now,
            kind:
                ServiceKind.values
                    .where((k) => k.name == b['kind'])
                    .firstOrNull ??
                ServiceKind.other,
            text: _text(b['text'], 1000, required: true),
            minutes: minutes is int && minutes > 0 ? minutes : 0,
            charge: charge is num && charge > 0 ? charge.toDouble() : null,
            by: user.id,
          ),
        );
        store.log(user.id, 'entry.add', id, home.name);
        await store.save();
        return _json(res, _homeJson(home, now, full: true));

      case ('DELETE', ['homes', final id, 'entries', final entryId]):
        final user = _staff(r);
        final home = _home(id);
        final entry = home.entries.where((e) => e.id == entryId).firstOrNull;
        if (entry == null) throw _HttpError(404, 'not_found');
        if (user.role != Role.admin && entry.by != user.id) {
          throw _HttpError(403, 'admin_only');
        }
        home.entries.remove(entry);
        store.log(user.id, 'entry.remove', id, '${home.name}: ${entry.text}');
        await store.save();
        return _json(res, _homeJson(home, now, full: true));

      case ('GET', ['homes', final id, 'actions']):
        _staff(r);
        final home = _home(id);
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
        final home = _home(id);
        final action = RemoteAction.values
            .where((a) => a.name == name)
            .firstOrNull;
        if (action == null) throw _HttpError(404, 'not_found');
        final updateIds = store.health[id]?.updateIds ?? const [];
        if (action == RemoteAction.updates && updateIds.isEmpty) {
          throw _HttpError(409, 'nothing_to_update');
        }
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
        return _json(res, _homeJson(home, now, full: true));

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
        if (b['disabled'] is bool) user.disabled = b['disabled']! as bool;
        if (b['password'] != null) {
          user.passwordHash = await _newPassword(b['password']);
        }
        if (user.disabled || b['password'] != null) {
          store.sessions.removeWhere((s) => s.userId == user.id);
        }
        store.log(admin.id, 'user.edit', user.id, user.username);
        await store.save();
        return _json(res, {'user': user.toPublic()});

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
          throw _HttpError(404, 'bad_code');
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
                    store.userById(e.target)?.name,
              },
          ],
        });
    }
    throw _HttpError(404, 'not_found');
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
    return store.userById(by)?.name ?? by;
  }

  Home _home(String id) =>
      store.homeById(id) ?? (throw _HttpError(404, 'not_found'));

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

  Map<String, Object?> _overview(DateTime now, {required bool forScreen}) {
    final homes = [...store.homes]
      ..sort((a, b) {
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
      'homes': [
        for (final h in homes)
          _homeJson(h, now, full: false, forScreen: forScreen),
      ],
    };
  }

  Map<String, Object?> _homeJson(
    Home home,
    DateTime now, {
    required bool full,
    bool forScreen = false,
  }) {
    final c = home.contract;
    return {
      'id': home.id,
      'name': home.name,
      'client': c.client,
      'health': store.health[home.id]?.toJson(now),
      'subscription': c.hasSubscription,
      'overdue': c.overdue(now),
      if (!forScreen) 'paidUntil': c.toJson()['paidUntil'],
      if (full) ...{
        'url': home.url,
        'remoteUrl': home.remoteUrl,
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
