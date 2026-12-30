/// Maintenance at an agreed time: when it is due and how each run went.
library;

enum Every { day, week, month }

/// How the client's side of a plan stands.
enum PlanState { on, pending, refused }

/// A backup, and the updates when so agreed, at a set hour of the hub's
/// clock. Where the client approves remote actions, one yes is good for
/// every run of the plan as it was shown, until they take it back.
class MaintenancePlan {
  MaintenancePlan({
    required this.every,
    required this.weekday,
    required this.hour,
    required this.updates,
    required this.setBy,
    required this.setAt,
    this.approved,
    this.decidedBy,
    this.decidedAt,
    this.next,
    this.trouble,
  });

  /// A run starts within this long of its hour, or not at all; no update is
  /// started after it either.
  static const window = Duration(hours: 3);

  final Every every;

  /// 1 (Monday) to 7; by the month, that day within the first seven days.
  final int weekday;
  final int hour;
  final bool updates;
  final String setBy;
  final DateTime setAt;
  bool? approved;
  String? decidedBy;
  DateTime? decidedAt;

  /// The start of the next run; `null` while it may not run.
  DateTime? next;

  /// Why the due run has not started yet.
  String? trouble;

  bool sameAs(MaintenancePlan o) =>
      every == o.every &&
      hour == o.hour &&
      updates == o.updates &&
      (every == Every.day || weekday == o.weekday);

  PlanState state({required bool needsYes}) => approved == false
      ? PlanState.refused
      : needsYes && approved == null
      ? PlanState.pending
      : PlanState.on;

  /// The first start after [now].
  DateTime nextAfter(DateTime now) {
    for (var i = 0; ; i++) {
      final d = DateTime(now.year, now.month, now.day + i, hour);
      final fits = switch (every) {
        Every.day => true,
        Every.week => d.weekday == weekday,
        Every.month => d.weekday == weekday && d.day <= 7,
      };
      if (fits && d.isAfter(now)) return d;
    }
  }

  Map<String, Object?> toJson() => {
    'every': every.name,
    'weekday': weekday,
    'hour': hour,
    'updates': updates,
    'setBy': setBy,
    'setAt': _text(setAt),
    'approved': approved,
    'decidedBy': decidedBy,
    'decidedAt': _text(decidedAt),
    'next': _text(next),
    'trouble': trouble,
  };

  static MaintenancePlan fromJson(Map<String, Object?> j) => MaintenancePlan(
    every: Every.values.byName(j['every']! as String),
    weekday: (j['weekday']! as num).toInt(),
    hour: (j['hour']! as num).toInt(),
    updates: j['updates'] == true,
    setBy: j['setBy'] as String? ?? '',
    setAt: _time(j['setAt'])!,
    approved: j['approved'] as bool?,
    decidedBy: j['decidedBy'] as String?,
    decidedAt: _time(j['decidedAt']),
    next: _time(j['next']),
    trouble: j['trouble'] as String?,
  );
}

enum RunStep { backup, update, settle, done, failed, missed }

/// One run, written down before every call so that a restart of the hub
/// neither repeats nor forgets anything.
class MaintenanceRun {
  MaintenanceRun({
    required this.id,
    required this.homeId,
    required this.at,
    required this.until,
    required this.stepAt,
    this.step = RunStep.backup,
    this.backupBefore,
    this.backupAt,
    this.endedAt,
    this.reason,
    this.ticketId,
    List<(String, String)>? queue,
    List<String>? installed,
    List<String>? faultsBefore,
    List<String>? broken,
    this.left = 0,
  }) : queue = queue ?? [],
       installed = installed ?? [],
       faultsBefore = faultsBefore ?? [],
       broken = broken ?? [];

  static const kept = 20;

  final String id;
  final String homeId;
  final DateTime at;

  /// The end of the window: nothing new is started after it.
  final DateTime until;
  RunStep step;
  DateTime stepAt;

  /// The newest backup before this run; a newer one proves ours.
  final DateTime? backupBefore;
  DateTime? backupAt;
  DateTime? endedAt;

  /// Why it failed or was missed: a code, see `AlertTexts.maintenanceWhy`.
  String? reason;
  String? ticketId;

  /// Updates still to do, `(entity id, name)`; the first is under way
  /// during [RunStep.update].
  List<(String, String)> queue;
  final List<String> installed;

  /// Devices silent before, to tell which fell silent after.
  List<String> faultsBefore;
  List<String> broken;

  /// Updates left for the next time because the window ended.
  int left;

  bool get active => endedAt == null;

  /// The home may restart now: its silence is expected.
  bool get mayBeSilent =>
      active && (step == RunStep.update || step == RunStep.settle);

  Map<String, Object?> toJson() => {
    'id': id,
    'homeId': homeId,
    'at': _text(at),
    'until': _text(until),
    'step': step.name,
    'stepAt': _text(stepAt),
    'backupBefore': _text(backupBefore),
    'backupAt': _text(backupAt),
    'endedAt': _text(endedAt),
    'reason': reason,
    'ticketId': ticketId,
    'queue': [
      for (final (id, name) in queue) [id, name],
    ],
    'installed': installed,
    'faultsBefore': faultsBefore,
    'broken': broken,
    'left': left,
  };

  /// For the pages: no entity ids.
  Map<String, Object?> toPublic() => {
    'at': _text(at),
    'step': step.name,
    'endedAt': _text(endedAt),
    'backupAt': _text(backupAt),
    'current': step == RunStep.update ? queue.firstOrNull?.$2 : null,
    'installed': installed,
    'broken': broken,
    'left': left,
    'reason': reason,
  };

  static MaintenanceRun fromJson(Map<String, Object?> j) {
    List<String> list(String k) => [
      for (final v in (j[k] as List<Object?>? ?? const []))
        if (v is String) v,
    ];
    return MaintenanceRun(
      id: j['id']! as String,
      homeId: j['homeId']! as String,
      at: _time(j['at'])!,
      until: _time(j['until'])!,
      step: RunStep.values.byName(j['step']! as String),
      stepAt: _time(j['stepAt'])!,
      backupBefore: _time(j['backupBefore']),
      backupAt: _time(j['backupAt']),
      endedAt: _time(j['endedAt']),
      reason: j['reason'] as String?,
      ticketId: j['ticketId'] as String?,
      queue: [
        for (final v in (j['queue'] as List<Object?>? ?? const []))
          if (v case [final String id, final String name]) (id, name),
      ],
      installed: list('installed'),
      faultsBefore: list('faultsBefore'),
      broken: list('broken'),
      left: (j['left'] as num?)?.toInt() ?? 0,
    );
  }
}

String? _text(DateTime? t) => t?.toUtc().toIso8601String();
DateTime? _time(Object? v) => v is String ? DateTime.parse(v).toLocal() : null;
