part of 'server.dart';

/// Runs the agreed maintenance: a backup first; updates only once Home
/// Assistant itself shows that backup, one at a time, its own last; then a
/// look at what works. Stops at the first thing that does not go as it
/// should and opens a ticket.
extension HubMaintenance on Hub {
  static const _backupMost = Duration(hours: 1);

  /// One update, the restart after it included.
  static const _updateMost = Duration(minutes: 30);

  /// Home Assistant still says it is installing: not cut short this soon.
  static const _installingMost = Duration(minutes: 90);
  static const _settle = Duration(minutes: 10);
  static const _settleMost = Duration(minutes: 30);

  MaintenanceRun? _activeRun(Home home) =>
      store.runs.where((r) => r.homeId == home.id && r.active).firstOrNull;

  /// Its silence is part of an update and wakes nobody. Every step has an
  /// end, after which the usual alerts are back.
  bool _expectedSilent(Home home) => _activeRun(home)?.mayBeSilent ?? false;

  bool _planOn(Home home) =>
      home.maintenance?.state(needsYes: home.contract.approvals) ==
      PlanState.on;

  DateTime? _nextRun(Home home, DateTime now) {
    final plan = home.maintenance;
    if (plan == null) return null;
    if (!_planOn(home)) return plan.next = null;
    return plan.next ??= plan.nextAfter(now);
  }

  /// Every minute: starts what is due and moves on what is under way.
  Future<void> maintain() async {
    if (_maintaining) return;
    _maintaining = true;
    try {
      final queue = [
        for (final h in store.homes)
          if (h.maintenance != null || _activeRun(h) != null) h,
      ];
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final home = queue.removeLast();
          try {
            await _maintainHome(home);
          } on Object catch (e) {
            // One home must not hold up the others.
            stderr.writeln('Hub maintenance: ${e.runtimeType}');
          }
        }
      }

      if (queue.isEmpty) return;
      await Future.wait([for (var i = 0; i < 6; i++) worker()]);
      await store.save();
    } finally {
      _maintaining = false;
    }
  }

  Future<void> _maintainHome(Home home) async {
    final run = _activeRun(home);
    if (run != null) return _continueRun(home, run);
    final now = _clock();
    final plan = home.maintenance!;
    final due = _nextRun(home, now);
    if (due == null || now.isBefore(due)) return;
    final until = due.add(MaintenancePlan.window);
    MaintenanceRun begin([DateTime? backupBefore]) {
      final r = MaintenanceRun(
        id: randomToken(9),
        homeId: home.id,
        at: now,
        until: until,
        stepAt: now,
        backupBefore: backupBefore,
      );
      store.runs.add(r);
      plan
        ..next = plan.nextAfter(now)
        ..trouble = null;
      return r;
    }

    if (!now.isBefore(until)) {
      final why = plan.trouble ?? 'hub_off';
      return _endRun(home, begin(), RunStep.missed, why);
    }
    if (offlineSince != null) {
      plan.trouble = 'hub_off';
      return;
    }
    final h = await checkHome(home);
    // Meanwhile taken away, changed or refused.
    if (store.homeById(home.id) == null ||
        home.maintenance != plan ||
        !_planOn(home)) {
      return;
    }
    if (h.failure != null) {
      plan.trouble = 'silent';
      return;
    }
    final r = begin(h.lastBackup)
      ..faultsBefore = [
        for (final f in h.faults)
          if (f.kind == FaultKind.device) f.key,
      ];
    store.log('system', 'maintenance.start', home.id, home.name);
    // On disk before the call: a restart of the hub does not repeat it.
    await store.save();
    final why = await _runService(home, h, RemoteAction.backup);
    if (why != null) return _endRun(home, r, RunStep.failed, 'backup_$why');
  }

  Future<void> _continueRun(Home home, MaintenanceRun run) async {
    final h = await checkHome(home);
    if (store.homeById(home.id) == null) return;
    final now = _clock();
    final took = now.difference(run.stepAt);
    switch (run.step) {
      case RunStep.backup:
        final made = h.lastBackup;
        if (h.failure == null &&
            made != null &&
            (run.backupBefore == null || made.isAfter(run.backupBefore!))) {
          run.backupAt = made;
          if (home.maintenance?.updates ?? false) {
            // Home Assistant's own updates restart it: they come last.
            bool own(String id) => id.startsWith('update.home_assistant_');
            run.queue = [
              for (final last in [false, true])
                for (final MapEntry(:key, :value) in h.unattended.entries)
                  if (own(key) == last) (key, value),
            ];
          }
          return _nextUpdate(home, run, h);
        }
        if (took >= _backupMost) {
          return _endRun(home, run, RunStep.failed, 'backup_unconfirmed');
        }
      case RunStep.update:
        final (id, name) = run.queue.first;
        if (h.failure == null &&
            h.fine.contains('${FaultKind.device.name}:$id') &&
            !h.updateIds.contains(id)) {
          run
            ..installed.add(name)
            ..queue.removeAt(0);
          return _nextUpdate(home, run, h);
        }
        final most = h.installing.contains(id) ? _installingMost : _updateMost;
        if (took >= most) {
          return _endRun(
            home,
            run,
            RunStep.failed,
            h.failure != null ? 'silent' : 'update_unconfirmed',
          );
        }
      case RunStep.settle:
        if (took < _settle) return;
        final broken = [
          for (final f in h.faults)
            if (f.kind == FaultKind.device && !run.faultsBefore.contains(f.key))
              f.label,
        ];
        if (h.failure == null && broken.isEmpty) {
          return _endRun(home, run, RunStep.done);
        }
        // Slow devices get some more time.
        if (took < _settleMost) return;
        run.broken = broken;
        return _endRun(
          home,
          run,
          RunStep.failed,
          h.failure != null ? 'silent' : 'new_faults',
        );
      case RunStep.done || RunStep.failed || RunStep.missed:
        break;
    }
  }

  /// Starts the next update still waiting, while the window lasts and the
  /// plan still says so; otherwise goes on to the final look.
  Future<void> _nextUpdate(Home home, MaintenanceRun run, HomeHealth h) async {
    final now = _clock();
    run
      ..queue.removeWhere((u) => !h.updateIds.contains(u.$1))
      ..stepAt = now;
    final allowed = _planOn(home) && home.maintenance!.updates;
    if (run.queue.isEmpty || !allowed || !now.isBefore(run.until)) {
      run
        ..left = run.queue.length
        ..queue = [];
      if (run.installed.isEmpty) return _endRun(home, run, RunStep.done);
      run.step = RunStep.settle;
      return;
    }
    run.step = RunStep.update;
    await store.save();
    final why = await _runService(home, h, RemoteAction.updates, {
      'entity_id': [run.queue.first.$1],
    });
    if (why != null) {
      return _endRun(home, run, RunStep.failed, 'update_$why');
    }
  }

  /// Asks the address that has just answered, once. `null`: sent, or cut
  /// off on the way (a long backup, a restart); the readings that follow
  /// tell whether it worked.
  Future<String?> _runService(
    Home home,
    HomeHealth h,
    RemoteAction action, [
    Map<String, Object?> data = const {},
  ]) async {
    final base = Uri.parse(h.viaRemote ? home.remoteUrl! : home.url);
    final token = await sealer.open(home.sealedToken, home.id);
    try {
      final services = await ha.services(base, token);
      if (!(services[action.domain]?.contains(action.service) ?? false)) {
        return 'missing';
      }
    } on HaException {
      return 'refused';
    }
    try {
      await ha.callService(base, token, action.domain, action.service, data);
    } on HaException catch (e) {
      final cut = switch (e.kind) {
        FailureKind.network || FailureKind.timeout => true,
        // A proxy in front of a Home Assistant that is restarting.
        FailureKind.server => e.status == null || e.status! > 500,
        _ => false,
      };
      if (!cut) return 'refused';
    }
    return null;
  }

  void _endRun(Home home, MaintenanceRun run, RunStep how, [String? why]) {
    final now = _clock();
    run
      ..step = how
      ..reason = why
      ..endedAt = now
      ..left = run.left + run.queue.length;
    final text = why == null ? '' : alerts.texts.maintenanceWhy(why, run);
    run
      ..queue = []
      ..faultsBefore = [];
    store.log('system', 'maintenance.${how.name}', home.id, home.name);
    if (run.backupAt != null) {
      home.entries.add(
        ServiceEntry(
          id: randomToken(9),
          at: now,
          kind: ServiceKind.remote,
          text: ['maintenance', ...run.installed].join('|'),
          by: 'system',
        ),
      );
    }
    final mine = store.runs.where((r) => r.homeId == home.id).toList();
    if (why != null) {
      // The same trouble week after week stays one ticket.
      final open = store.tickets
          .where((t) => t.isOpen && mine.any((r) => r.ticketId == t.id))
          .firstOrNull;
      if (open != null) {
        open.notes.add(
          TicketNote(at: now, by: 'system', text: text, public: false),
        );
      }
      final t =
          open ??
          _openTicket(
            home,
            source: TicketSource.staff,
            by: 'system',
            now: now,
            title: alerts.texts.maintenanceTitle,
            text: text,
            public: false,
          );
      // Told outside the quiet hours; a home left silent has its own alert.
      t
        ..tell = true
        ..tellAfter = null;
      run.ticketId = t.id;
      if (why == 'silent' && how == RunStep.failed) {
        for (final o in store.outages) {
          if (o.homeId == home.id && o.to == null) o.ticketId ??= t.id;
        }
      }
    }
    for (final old in mine.take(
      mine.length > MaintenanceRun.kept ? mine.length - MaintenanceRun.kept : 0,
    )) {
      store.runs.remove(old);
    }
  }

  // ----------------------------------------------------------------- API

  Map<String, Object?>? _maintenanceJson(
    Home home,
    DateTime now, {
    bool forClient = false,
  }) {
    final plan = home.maintenance;
    final runs = store.runs.reversed.where((r) => r.homeId == home.id);
    if (plan == null && runs.isEmpty) return null;
    return {
      'plan': plan == null
          ? null
          : {
              'every': plan.every.name,
              'weekday': plan.weekday,
              'hour': plan.hour,
              'updates': plan.updates,
              'setAt': plan.setAt.toUtc().toIso8601String(),
              'state': plan.state(needsYes: home.contract.approvals).name,
              'next': _nextRun(home, now)?.toUtc().toIso8601String(),
              'decidedAt': plan.decidedAt?.toUtc().toIso8601String(),
              if (!forClient) ...{
                'setByName': _who(plan.setBy),
                'decidedByName': plan.decidedBy == null
                    ? null
                    : _who(plan.decidedBy!),
              },
            },
      'runs': [
        for (final r in runs.take(5))
          if (forClient)
            // How it went, not the technicians' reasons.
            r.toPublic()..removeWhere(
              (k, _) => const {'reason', 'broken', 'left'}.contains(k),
            )
          else
            {...r.toPublic(), 'ticketId': r.ticketId},
      ],
    };
  }

  void _setPlan(Home home, User user, Map<String, Object?> b, DateTime now) {
    final every = Every.values.where((e) => e.name == b['every']).firstOrNull;
    final weekday = b['weekday'];
    final hour = b['hour'];
    if (every == null ||
        weekday is! int ||
        weekday < 1 ||
        weekday > 7 ||
        hour is! int ||
        hour < 0 ||
        hour > 23) {
      throw _HttpError(400, 'bad_plan');
    }
    final plan = MaintenancePlan(
      every: every,
      weekday: weekday,
      hour: hour,
      updates: b['updates'] == true,
      setBy: user.id,
      setAt: now,
    );
    final old = home.maintenance;
    // Nothing changed and nobody refused: the client's yes stands.
    if (old != null && old.sameAs(plan) && old.approved != false) return;
    if (home.contract.approvals && _clientsOf(home).isEmpty) {
      throw _HttpError(409, 'approval_no_client');
    }
    home.maintenance = plan;
    store.log(user.id, 'maintenance.set', home.id, home.name);
    _askAboutPlan(home);
  }

  void _askAboutPlan(Home home) {
    final plan = home.maintenance;
    if (plan == null ||
        plan.state(needsYes: home.contract.approvals) != PlanState.pending) {
      return;
    }
    _tellClients(
      home,
      alerts.texts.askSubject(home),
      alerts.texts.maintenanceAsk(plan, _clientLink),
    );
  }

  void _decidePlan(Home home, ClientAccount c, Map<String, Object?> b) {
    final plan = home.maintenance;
    final yes = b['approve'];
    if (yes is! bool) throw _HttpError(400, 'required');
    // Only the plan they were looking at.
    if (plan == null ||
        !home.contract.approvals ||
        b['setAt'] != plan.setAt.toUtc().toIso8601String()) {
      throw _HttpError(409, 'plan_changed');
    }
    plan
      ..approved = yes
      ..decidedBy = c.id
      ..decidedAt = _clock()
      ..next = null
      ..trouble = null;
    store.log(
      c.id,
      yes ? 'maintenance.yes' : 'maintenance.no',
      home.id,
      home.name,
    );
  }
}
