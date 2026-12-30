part of 'server.dart';

/// Tickets, availability, clients' accounts and what the client pages may
/// see and do.
extension HubDesk on Hub {
  // -------------------------------------------------------------- outages

  /// Keeps the home's outages after a reading.
  void _track(Home home, HomeHealth next) {
    // While the hub itself is offline a silent home proves nothing.
    if (offlineSince != null) return;
    final now = next.checkedAt;
    home.watchedSince ??= now;
    final open = store.outages
        .where((o) => o.homeId == home.id && o.to == null)
        .firstOrNull;
    final failure = next.failure;
    if (open != null) {
      if (failure != null &&
          countsAsDown(failure) == countsAsDown(open.failure)) {
        return;
      }
      open.to = now;
    }
    if (failure != null) {
      store.outages.add(
        Outage(
          homeId: home.id,
          from: now,
          failure: failure,
          // Silent, then answering without a valid token: the same trouble.
          ticketId: open?.ticketId,
        ),
      );
    }
  }

  /// After a start: the time the hub was off does not count.
  void _closeBlind(DateTime now) {
    for (final b in store.blind.where((b) => b.to == null)) {
      b.to = now;
    }
    final last = store.lastRound;
    if (last != null &&
        now.difference(last) >
            config.pollEvery * 2 + const Duration(minutes: 1)) {
      store.blind.add(BlindSpot(last, now));
    }
  }

  Availability _available(
    Home home,
    DateTime from,
    DateTime to,
    DateTime now,
  ) => Availability.of(
    since: home.watchedSince,
    from: from,
    to: to,
    now: now,
    outages: store.outages.where((o) => o.homeId == home.id),
    blind: store.blind,
  );

  /// The last 30 days, day by day, and the last three calendar months.
  Map<String, Object?> _availabilityJson(Home home, DateTime now) {
    final outages =
        store.outages
            .where((o) => o.homeId == home.id && countsAsDown(o.failure))
            .toList()
          ..sort((a, b) => b.from.compareTo(a.from));
    return {
      'since': home.watchedSince?.toUtc().toIso8601String(),
      'last30': _available(
        home,
        DateTime(now.year, now.month, now.day - 29),
        now,
        now,
      ).toJson(),
      'days': [
        for (var i = 29; i >= 0; i--)
          {
            'day': dayText(DateTime(now.year, now.month, now.day - i)),
            ..._available(
              home,
              DateTime(now.year, now.month, now.day - i),
              DateTime(now.year, now.month, now.day - i + 1),
              now,
            ).toJson(),
          },
      ],
      'months': [
        for (var i = 0; i < 3; i++)
          {
            'month': dayText(
              DateTime(now.year, now.month - i),
            )!.substring(0, 7),
            ..._available(
              home,
              DateTime(now.year, now.month - i),
              DateTime(now.year, now.month - i + 1),
              now,
            ).toJson(),
          },
      ],
      'recent': [
        for (final o in outages.take(10))
          {
            'from': o.from.toUtc().toIso8601String(),
            'to': o.to?.toUtc().toIso8601String(),
            'failure': o.failure.name,
          },
      ],
    };
  }

  // -------------------------------------------------------------- tickets

  Ticket _openTicket(
    Home home, {
    required TicketSource source,
    required String by,
    required DateTime now,
    String title = '',
    String text = '',
    bool urgent = false,
    bool public = true,
  }) {
    final t = Ticket(
      id: randomToken(9),
      number: ++store.lastTicket,
      homeId: home.id,
      source: source,
      title: title,
      text: text,
      urgent: urgent,
      public: public,
      createdAt: now,
      createdBy: by,
      respondHours: home.contract.respondHours,
      resolveHours: home.contract.resolveHours,
      tell: source == TicketSource.client,
    );
    store.tickets.add(t);
    store.log(by, 'ticket.open', home.id, '#${t.number} ${home.name}');
    return t;
  }

  /// Opens a ticket for a home silent as long as an alert would wait, and
  /// closes it when the home is back and nobody had touched it.
  bool _evaluateDesk(DateTime now) {
    var changed = false;
    Ticket? autoTicket(String homeId) => store.tickets
        .where(
          (t) =>
              t.homeId == homeId && t.source == TicketSource.auto && t.isOpen,
        )
        .firstOrNull;
    final wait = Duration(minutes: store.settings.alerts.downMinutes);
    if (store.settings.autoTickets) {
      for (final o in store.outages) {
        if (o.to != null ||
            o.ticketId != null ||
            now.difference(o.from) < wait) {
          continue;
        }
        final home = store.homeById(o.homeId);
        if (home == null || _expectedSilent(home)) continue;
        final t =
            autoTicket(home.id) ??
            _openTicket(
              home,
              source: TicketSource.auto,
              by: 'system',
              now: now,
              urgent: true,
            );
        t.backAt = null;
        o.ticketId = t.id;
        changed = true;
      }
    }
    for (final t in store.tickets) {
      if (!t.isOpen || t.source != TicketSource.auto || t.backAt != null) {
        continue;
      }
      final mine = store.outages.where((o) => o.homeId == t.homeId);
      if (mine.any((o) => o.to == null)) continue;
      t.backAt =
          mine
              .map((o) => o.to!)
              .fold<DateTime?>(
                null,
                (a, b) => a == null || b.isAfter(a) ? b : a,
              ) ??
          now;
      if (t.untouched) {
        t
          ..state = TicketState.done
          ..doneAt = t.backAt;
        store.log('system', 'ticket.done', t.homeId, '#${t.number}');
      }
      changed = true;
    }
    return changed;
  }

  // -------------------------------------------------------------- messages

  /// Runs beside the request: a slow mail server must not hold it up.
  void _aside(Future<void> Function() run) {
    late final Future<void> f;
    f = run()
        .catchError((Object e) {
          stderr.writeln('Hub message: ${e.runtimeType}');
        })
        .whenComplete(() => _asides.remove(f));
    _asides.add(f);
  }

  /// Tells staff what clients wrote or decided; at night only what the
  /// client marked urgent.
  Future<void> _tellStaff(DateTime now) async {
    if (_telling) return;
    _telling = true;
    try {
      final s = store.settings.alerts;
      bool due(DateTime? after, {bool urgent = false}) =>
          (urgent || !s.quiet(now)) && (after == null || !now.isBefore(after));
      List<User> to(Home home, String? who) => switch (store.userById(who)) {
        final u? when !u.disabled && u.sees(home) => [u],
        _ => alerts.firstTold(now, home),
      };
      var changed = false;
      for (final t in store.tickets.where((t) => t.tell).toList()) {
        final home = store.homeById(t.homeId);
        if (home == null || !s.enabled) {
          t.tell = false;
          changed = true;
          continue;
        }
        if (!due(t.tellAfter, urgent: t.urgent)) continue;
        final own = t.createdBy == 'system';
        final notes = t.notes.where(
          (n) => own ? n.by == 'system' : store.clientById(n.by) != null,
        );
        final reached = await alerts.notify(
          to(home, t.assignee),
          own
              ? alerts.texts.maintenanceSubject(home, t)
              : alerts.texts.fromClientSubject(home, t, first: notes.isEmpty),
          alerts.texts.withLink(
            notes.isEmpty ? t.text : notes.last.text,
            _staffLink('prijava/${t.id}'),
          ),
          target: home.id,
        );
        reached.isEmpty
            ? t.tellAfter = now.add(const Duration(minutes: 10))
            : t.tell = false;
        changed = true;
      }
      for (final a in store.approvals.where((a) => a.tell).toList()) {
        final home = store.homeById(a.homeId);
        if (home == null || !s.enabled) {
          a.tell = false;
          changed = true;
          continue;
        }
        if (!due(a.tellAfter)) continue;
        final reached = await alerts.notify(
          to(home, a.by),
          alerts.texts.decidedSubject(home, yes: a.approved == true),
          alerts.texts.withLink(
            alerts.texts.action(a.action),
            _staffLink('kuca/${home.id}'),
          ),
          target: home.id,
        );
        reached.isEmpty
            ? a.tellAfter = now.add(const Duration(minutes: 10))
            : a.tell = false;
        changed = true;
      }
      if (changed) await store.save();
    } finally {
      _telling = false;
    }
  }

  String? _staffLink(String page) => config.baseUrl == null
      ? null
      : '${config.baseUrl!.replaceAll(RegExp(r'/+$'), '')}/#/$page';

  /// The client pages' address: their own, or under the hub's.
  String? get _clientLink =>
      config.clientUrl ??
      (config.baseUrl == null
          ? null
          : '${config.baseUrl!.replaceAll(RegExp(r'/+$'), '')}/klijent');

  Iterable<ClientAccount> _clientsOf(Home home) =>
      store.clients.where((c) => c.active && c.homeIds.contains(home.id));

  void _tellClients(Home home, String subject, String text) => _aside(() async {
    if ((await alerts.channels()).isEmpty) return;
    await alerts.notify(
      _clientsOf(home).toList(),
      subject,
      text,
      target: home.id,
    );
    await store.save();
  });

  // -------------------------------------------------------------- JSON

  Map<String, Object?> _ticketTimes(Ticket t, DateTime now) => {
    'respondBy': t.respondBy?.toUtc().toIso8601String(),
    'respondedAt': t.respondedAt?.toUtc().toIso8601String(),
    'respondLate': t.respondLate(now),
    'resolveBy': t.resolveBy?.toUtc().toIso8601String(),
    'resolveLate': t.resolveLate(now),
  };

  Map<String, Object?> _ticketJson(
    Ticket t,
    DateTime now, {
    bool full = false,
  }) => {
    'id': t.id,
    'number': t.number,
    'homeId': t.homeId,
    'homeName': store.homeById(t.homeId)?.name,
    'source': t.source.name,
    'title': t.title,
    'urgent': t.urgent,
    'public': t.public,
    'state': t.state.name,
    'createdAt': t.createdAt.toUtc().toIso8601String(),
    'createdByName': _who(t.createdBy),
    'assignee': t.assignee,
    'assigneeName': store.userById(t.assignee)?.name,
    'doneAt': t.doneAt?.toUtc().toIso8601String(),
    'backAt': t.backAt?.toUtc().toIso8601String(),
    ..._ticketTimes(t, now),
    if (full) ...{
      'text': t.text,
      'client': store.homeById(t.homeId)?.contract.client,
      'contact': store.homeById(t.homeId)?.contract.contact,
      'currency': store.homeById(t.homeId)?.contract.currency,
      'notes': [
        for (final n in t.notes)
          {
            'at': n.at.toUtc().toIso8601String(),
            'byName': _who(n.by),
            'fromClient': store.userById(n.by) == null,
            'text': n.text,
            'public': n.public,
          },
      ],
      'people': [
        if (store.homeById(t.homeId) case final home?)
          for (final u in store.users)
            if (!u.disabled && u.sees(home)) {'id': u.id, 'name': u.name},
      ],
    },
  };

  /// For the client: the firm answers as one, staff are not named.
  Map<String, Object?> _ticketForClient(Ticket t, DateTime now) => {
    'id': t.id,
    'number': t.number,
    'source': t.source.name,
    'title': t.title,
    'text': t.text,
    'urgent': t.urgent,
    'state': t.state.name,
    'createdAt': t.createdAt.toUtc().toIso8601String(),
    'doneAt': t.doneAt?.toUtc().toIso8601String(),
    'backAt': t.backAt?.toUtc().toIso8601String(),
    ..._ticketTimes(t, now),
    'notes': [
      for (final n in t.notes)
        if (n.public)
          {
            'at': n.at.toUtc().toIso8601String(),
            'fromClient': store.userById(n.by) == null,
            'text': n.text,
          },
    ],
  };

  Map<String, Object?> _approvalJson(
    Approval a,
    DateTime now, {
    bool forClient = false,
  }) => {
    'id': a.id,
    'action': a.action,
    'items': a.items,
    'at': a.at.toUtc().toIso8601String(),
    'state': a.state(now).name,
    'decidedAt': a.decidedAt?.toUtc().toIso8601String(),
    'usedAt': a.usedAt?.toUtc().toIso8601String(),
    if (!forClient) ...{
      'byName': _who(a.by),
      'decidedByName': a.decidedBy == null ? null : _who(a.decidedBy!),
    },
  };

  List<Approval> _approvalsOf(Home home) =>
      store.approvals.reversed.where((a) => a.homeId == home.id).toList();

  /// Everything a client may know about their own home. No address, token,
  /// internal notes or names of staff.
  Map<String, Object?> _homeForClient(Home home, DateTime now) {
    final c = home.contract;
    final h = store.health[home.id];
    final health = h?.toJson(now)
      ?..remove('updateIds')
      ..remove('viaRemote')
      ..remove('faults')
      // That it is known, but not who said so or what they wrote.
      ..remove('known')
      ..['openUnavailable'] = h?.openUnavailable
      ..['openLowBatteries'] = h?.openLowBatteries
      ..['knownLabels'] = [
        for (final f in h?.faults ?? const <Fault>[])
          if (h!.known.containsKey(f.key)) f.label,
      ];
    return {
      'id': home.id,
      'name': home.name,
      'health': health,
      'overdue': c.overdue(now),
      'contract': {
        'client': c.client,
        'monthlyFee': c.monthlyFee,
        'currency': c.currency,
        'since': dayText(c.since),
        'paidUntil': dayText(c.paidUntil),
        'respondHours': c.respondHours,
        'resolveHours': c.resolveHours,
        'approvals': c.approvals,
      },
      'entries': [
        for (final e in [...home.entries]..sort((a, b) => b.at.compareTo(a.at)))
          {
            'at': e.at.toUtc().toIso8601String(),
            'kind': e.kind.name,
            'text': e.text,
            'charge': e.charge,
          },
      ],
      'availability': _availabilityJson(home, now),
      'tickets': [
        for (final t in store.tickets.reversed)
          if (t.homeId == home.id && t.public) _ticketForClient(t, now),
      ],
      'approvals': [
        for (final a in _approvalsOf(home).take(20))
          _approvalJson(a, now, forClient: true),
      ],
      'maintenance': _maintenanceJson(home, now, forClient: true),
    };
  }

  // -------------------------------------------------------------- staff API

  Ticket _ticket(String id, User user) {
    final t = store.tickets.where((t) => t.id == id).firstOrNull;
    final home = store.homeById(t?.homeId);
    if (t == null || home == null || !user.sees(home)) {
      throw _HttpError(404, 'not_found');
    }
    return t;
  }

  int? _hours(Object? v) {
    if (v == null) return null;
    if (v is! num || v < 1 || v > 8760) throw _HttpError(400, 'bad_hours');
    return v.toInt();
  }

  List<String> _homeIds(Object? v) => [
    if (v is List)
      for (final id in v)
        if (id is String && store.homeById(id) != null) id,
  ];

  /// What a technician may see, from an administrator's form.
  void _setAccess(User user, Map<String, Object?> b) {
    if (b['allHomes'] is bool) user.allHomes = b['allHomes']! as bool;
    if (b.containsKey('homeIds')) user.homeIds = _homeIds(b['homeIds']);
    if (b['regions'] is List) {
      user.regions = [
        for (final r in b['regions']! as List)
          if (r is String && r.trim().isNotEmpty) r.trim(),
      ];
    }
  }

  String _newInvite(ClientAccount c, DateTime now) {
    final secret = randomToken();
    c
      ..inviteHash = tokenHash(secret)
      ..inviteUntil = now.add(const Duration(days: 7));
    return secret;
  }

  String _clientEmail(Object? v, {ClientAccount? own}) {
    final email = _text(v, 120, required: true).toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      throw _HttpError(400, 'bad_email');
    }
    if (store.clients.any((c) => c != own && c.email == email)) {
      throw _HttpError(409, 'email_taken');
    }
    return email;
  }

  Future<void> _deskApi(HttpRequest r, List<String> seg, DateTime now) async {
    final res = r.response;
    switch ((r.method, seg)) {
      case ('GET', ['tickets']):
        final user = _staff(r);
        final mine = [
          for (final t in store.tickets.reversed)
            if (store.homeById(t.homeId) case final home? when user.sees(home))
              t,
        ];
        return _json(res, {
          'open': [
            for (final t in mine)
              if (t.isOpen) _ticketJson(t, now),
          ],
          'done': [
            for (final t in mine.where((t) => !t.isOpen).take(100))
              _ticketJson(t, now),
          ],
        });

      case ('GET', ['tickets', final id]):
        final user = _staff(r);
        return _json(res, _ticketJson(_ticket(id, user), now, full: true));

      case ('POST', ['homes', final id, 'tickets']):
        final user = _staff(r);
        final home = _home(id, user);
        final b = await _body(r);
        final t = _openTicket(
          home,
          source: TicketSource.staff,
          by: user.id,
          now: now,
          title: _text(b['title'], 120, required: true),
          text: _text(b['text'], 2000),
          urgent: b['urgent'] == true,
          public: b['public'] == true,
        );
        await store.save();
        return _json(res, _ticketJson(t, now, full: true));

      case ('PATCH', ['tickets', final id]):
        final user = _staff(r);
        final t = _ticket(id, user);
        final home = store.homeById(t.homeId)!;
        final b = await _body(r);
        if (b['urgent'] is bool) t.urgent = b['urgent']! as bool;
        if (b.containsKey('assignee')) {
          final who = store.userById(b['assignee'] as String?);
          if (b['assignee'] != null &&
              (who == null || who.disabled || !who.sees(home))) {
            throw _HttpError(400, 'bad_assignee');
          }
          final before = t.assignee;
          t.assignee = who?.id;
          if (who == user) {
            // Taking it is the answer the agreement counts.
            t
              ..answered(now)
              ..tell = false;
            if (t.state == TicketState.open) t.state = TicketState.working;
          } else if (who != null && who.id != before) {
            _aside(() async {
              if ((await alerts.channels()).isEmpty) return;
              await alerts.notify(
                [who],
                alerts.texts.assignedSubject(home, t),
                alerts.texts.withLink(t.text, _staffLink('prijava/${t.id}')),
                target: home.id,
              );
              await store.save();
            });
          }
        }
        final state = TicketState.values
            .where((s) => s.name == b['state'])
            .firstOrNull;
        // Closing has its own route: it says what was done.
        if (state != null && state != TicketState.done) {
          t
            ..state = state
            ..doneAt = null;
          if (state == TicketState.working) t.answered(now);
        }
        store.log(user.id, 'ticket.edit', home.id, '#${t.number} ${home.name}');
        await store.save();
        return _json(res, _ticketJson(t, now, full: true));

      case ('POST', ['tickets', final id, 'notes']):
        final user = _staff(r);
        final t = _ticket(id, user);
        final home = store.homeById(t.homeId)!;
        final b = await _body(r);
        final note = TicketNote(
          at: now,
          by: user.id,
          text: _text(b['text'], 2000, required: true),
          public: t.public && b['public'] == true,
        );
        t.notes.add(note);
        t.tell = false;
        if (note.public) {
          t.answered(now);
          _tellClients(
            home,
            alerts.texts.answeredSubject(home, t),
            alerts.texts.withLink(note.text, _clientLink),
          );
        }
        store.log(user.id, 'ticket.note', home.id, '#${t.number} ${home.name}');
        await store.save();
        return _json(res, _ticketJson(t, now, full: true));

      case ('POST', ['tickets', final id, 'done']):
        final user = _staff(r);
        final t = _ticket(id, user);
        final home = store.homeById(t.homeId)!;
        if (!t.isOpen) throw _HttpError(409, 'ticket_done');
        final b = await _body(r);
        final text = _text(b['text'], 1000, required: true);
        t
          ..notes.add(
            TicketNote(at: now, by: user.id, text: text, public: t.public),
          )
          ..answered(now)
          ..assignee ??= user.id
          ..state = TicketState.done
          ..doneAt = now
          ..tell = false;
        if (b['log'] == true) {
          home.entries.add(_entry(b, text: text, by: user.id, now: now));
        }
        if (t.public) {
          _tellClients(
            home,
            alerts.texts.doneSubject(home, t),
            alerts.texts.withLink(text, _clientLink),
          );
        }
        store.log(user.id, 'ticket.done', home.id, '#${t.number} ${home.name}');
        await store.save();
        return _json(res, _ticketJson(t, now, full: true));

      // ---------------------------------------------- clients' accounts

      case ('GET', ['clients']):
        _staff(r, admin: true);
        return _json(res, {
          'clients': [for (final c in store.clients) c.toPublic(now)],
        });

      case ('POST', ['clients']):
        final admin = _staff(r, admin: true);
        final b = await _body(r);
        final c = ClientAccount(
          id: randomToken(9),
          name: _text(b['name'], 80, required: true),
          email: _clientEmail(b['email']),
          createdAt: now,
          homeIds: _homeIds(b['homeIds']),
        );
        if (c.homeIds.isEmpty) throw _HttpError(400, 'home_required');
        final invite = _newInvite(c, now);
        store.clients.add(c);
        store.log(admin.id, 'client.add', c.id, c.name);
        await store.save();
        return _json(res, {
          'client': c.toPublic(now),
          'invite': invite,
          'link': _clientLink,
        });

      case ('PATCH', ['clients', final id]):
        final admin = _staff(r, admin: true);
        final c = store.clientById(id) ?? (throw _HttpError(404, 'not_found'));
        final b = await _body(r);
        if (b.containsKey('name')) {
          c.name = _text(b['name'], 80, required: true);
        }
        if (b.containsKey('email')) c.email = _clientEmail(b['email'], own: c);
        if (b.containsKey('homeIds')) c.homeIds = _homeIds(b['homeIds']);
        if (b['disabled'] is bool) c.disabled = b['disabled']! as bool;
        if (c.disabled) {
          c.inviteHash = null;
          store.sessions.removeWhere((s) => s.clientId == c.id);
        }
        store.log(admin.id, 'client.edit', c.id, c.name);
        await store.save();
        return _json(res, {'client': c.toPublic(now)});

      // A new link also replaces a forgotten password.
      case ('POST', ['clients', final id, 'invite']):
        final admin = _staff(r, admin: true);
        final c = store.clientById(id) ?? (throw _HttpError(404, 'not_found'));
        if (c.disabled) throw _HttpError(409, 'client_disabled');
        final invite = _newInvite(c, now);
        store.log(admin.id, 'client.invite', c.id, c.name);
        await store.save();
        return _json(res, {
          'client': c.toPublic(now),
          'invite': invite,
          'link': _clientLink,
        });

      case ('DELETE', ['clients', final id]):
        final admin = _staff(r, admin: true);
        final c = store.clientById(id) ?? (throw _HttpError(404, 'not_found'));
        store.clients.remove(c);
        store.sessions.removeWhere((s) => s.clientId == c.id);
        store.log(admin.id, 'client.remove', c.id, c.name);
        await store.save();
        return _json(res, {'ok': true});
    }
    throw _HttpError(404, 'not_found');
  }

  // -------------------------------------------------------------- client API

  ClientAccount _client(HttpRequest r) =>
      store.clientById(_session(r, Hub.clientCookie)?.clientId) ??
      (throw _HttpError(401, 'signed_out'));

  /// A home of this client; any other does not exist for them.
  Home _clientHome(String? id, ClientAccount c) {
    final home = store.homeById(id);
    if (home == null || !c.homeIds.contains(home.id)) {
      throw _HttpError(404, 'not_found');
    }
    return home;
  }

  Map<String, Object?> _clientView(ClientAccount c, DateTime now) => {
    'homes': [
      for (final id in c.homeIds)
        if (store.homeById(id) case final home?) _homeForClient(home, now),
    ],
    'offlineSince': offlineSince?.toUtc().toIso8601String(),
  };

  Future<void> _clientSignIn(HttpRequest r, ClientAccount c, DateTime now) {
    c.lastLogin = now;
    store.log(c.id, 'client.login', c.id);
    return _newSession(
      r,
      clientId: c.id,
    ).then((token) => _setCookie(r, Hub.clientCookie, token, Hub.staffIdle));
  }

  Future<void> _clientApi(HttpRequest r, List<String> seg, DateTime now) async {
    final res = r.response;
    switch ((r.method, seg)) {
      case ('GET', ['me']):
        final c = store.clientById(_session(r, Hub.clientCookie)?.clientId);
        return _json(res, {
          'hub': config.name,
          'client': c == null ? null : {'name': c.name, 'email': c.email},
        });

      case ('POST', ['invite']):
        final b = await _body(r);
        final secret = b['invite'] as String? ?? '';
        final hash = tokenHash(secret);
        final c = store.clients
            .where((c) => c.inviteHash != null && c.inviteHash == hash)
            .firstOrNull;
        if (secret.isEmpty ||
            c == null ||
            c.disabled ||
            !now.isBefore(c.inviteUntil!)) {
          throw _HttpError(403, 'bad_invite');
        }
        final password = b['password'];
        if (password is! String || password.length < PasswordHasher.minLength) {
          throw _HttpError(400, 'weak_password');
        }
        // Used up before the slow part: the link works once.
        c
          ..inviteHash = null
          ..inviteUntil = null;
        c.passwordHash = await hasher.hash(password);
        store.sessions.removeWhere((s) => s.clientId == c.id);
        store.log(c.id, 'client.accept', c.id);
        await _clientSignIn(r, c, now);
        return _json(res, {'ok': true});

      case ('POST', ['login']):
        final b = await _body(r);
        final email = (b['email'] as String? ?? '').trim().toLowerCase();
        final password = b['password'] as String? ?? '';
        final c = store.clients
            .where((c) => c.active && c.email == email)
            .firstOrNull;
        // The same work whether the account exists or not.
        final ok = await _attempt(r, 'client:$email', () async {
          final right = await hasher.verify(
            password,
            c?.passwordHash ?? _noPassword,
          );
          return right && c != null;
        });
        if (c == null || !ok) throw _HttpError(401, 'bad_client_login');
        await _clientSignIn(r, c, now);
        return _json(res, {'ok': true});

      case ('POST', ['logout']):
        final s = _session(r, Hub.clientCookie);
        if (s != null) store.sessions.remove(s);
        await store.save();
        _setCookie(r, Hub.clientCookie, '', Duration.zero);
        return _json(res, {'ok': true});

      case ('POST', ['password']):
        final c = _client(r);
        final b = await _body(r);
        if (!await _attempt(
          r,
          'client:${c.email}',
          () => hasher.verify(b['old'] as String? ?? '', c.passwordHash!),
        )) {
          throw _HttpError(403, 'bad_password');
        }
        c.passwordHash = await _newPassword(b['new']);
        final mine = tokenHash(_cookie(r, Hub.clientCookie) ?? '');
        store.sessions.removeWhere((s) => s.clientId == c.id && s.hash != mine);
        store.log(c.id, 'password.change', c.id);
        await store.save();
        return _json(res, {'ok': true});

      case ('GET', ['homes']):
        return _json(res, _clientView(_client(r), now));

      case ('POST', ['homes', final id, 'tickets']):
        final c = _client(r);
        final home = _clientHome(id, c);
        if (store.tickets
                .where((t) => t.isOpen && t.createdBy == c.id)
                .length >=
            Hub.clientTicketsMost) {
          throw _HttpError(429, 'too_many_tickets');
        }
        final b = await _body(r);
        _openTicket(
          home,
          source: TicketSource.client,
          by: c.id,
          now: now,
          title: _text(b['title'], 120, required: true),
          text: _text(b['text'], 2000),
          urgent: b['urgent'] == true,
        );
        await store.save();
        _aside(() => _tellStaff(now));
        return _json(res, _clientView(c, now));

      case ('POST', ['homes', final id, 'maintenance']):
        final c = _client(r);
        final home = _clientHome(id, c);
        _decidePlan(home, c, await _body(r));
        await store.save();
        return _json(res, _clientView(c, now));

      case ('POST', ['tickets', final id, 'notes']):
        final c = _client(r);
        final t = store.tickets
            .where((t) => t.id == id && t.public)
            .firstOrNull;
        final home = _clientHome(t?.homeId, c);
        if (t!.notes.length >= 200) throw _HttpError(409, 'ticket_full');
        final b = await _body(r);
        t.notes.add(
          TicketNote(
            at: now,
            by: c.id,
            text: _text(b['text'], 2000, required: true),
            public: true,
          ),
        );
        // "It is not solved": the ticket is open again.
        if (!t.isOpen) {
          t
            ..state = TicketState.open
            ..doneAt = null;
        }
        t
          ..tell = true
          ..tellAfter = null;
        store.log(c.id, 'ticket.note', home.id, '#${t.number} ${home.name}');
        await store.save();
        _aside(() => _tellStaff(now));
        return _json(res, _clientView(c, now));

      case ('POST', ['approvals', final id]):
        final c = _client(r);
        final a = store.approvals.where((a) => a.id == id).firstOrNull;
        final home = _clientHome(a?.homeId, c);
        final b = await _body(r);
        final yes = b['approve'];
        if (yes is! bool) throw _HttpError(400, 'required');
        if (a!.state(now) != ApprovalState.pending) {
          throw _HttpError(409, 'approval_closed');
        }
        a
          ..approved = yes
          ..decidedBy = c.id
          ..decidedAt = now
          ..tell = true;
        store.log(
          c.id,
          yes ? 'approval.yes' : 'approval.no',
          home.id,
          '${home.name}: ${a.action}',
        );
        await store.save();
        _aside(() => _tellStaff(now));
        return _json(res, _clientView(c, now));
    }
    throw _HttpError(404, 'not_found');
  }
}
