/// Tickets, how much of the time each home answered, clients' accounts and
/// the remote actions they approve.
library;

import 'health.dart';

String? _at(DateTime? t) => t?.toUtc().toIso8601String();
DateTime? _from(Object? v) => v is String ? DateTime.tryParse(v) : null;
List<String> _strings(Object? v) => [
  if (v is List)
    for (final s in v)
      if (s is String) s,
];

/// Someone a message can be sent to: staff or a client.
abstract interface class Reachable {
  String get id;
  String get name;
  String get email;
  String get telegram;
}

// ------------------------------------------------------------ availability

/// Whether the home itself was gone. A refused token or a bad certificate
/// needs a technician, but the server did answer.
bool countsAsDown(FailureKind k) => switch (k) {
  FailureKind.network || FailureKind.timeout || FailureKind.server => true,
  FailureKind.auth || FailureKind.tls || FailureKind.notFound => false,
};

/// One stretch of time in which a home could not be read.
class Outage {
  Outage({
    required this.homeId,
    required this.from,
    required this.failure,
    this.to,
    this.ticketId,
  });

  final String homeId;
  final DateTime from;
  final FailureKind failure;
  DateTime? to;

  /// The ticket opened for it, so that there is one per outage.
  String? ticketId;

  Map<String, Object?> toJson() => {
    'homeId': homeId,
    'from': _at(from),
    'to': _at(to),
    'failure': failure.name,
    'ticketId': ticketId,
  };

  static Outage fromJson(Map<String, Object?> j) => Outage(
    homeId: j['homeId']! as String,
    from: _from(j['from'])!,
    to: _from(j['to']),
    failure: FailureKind.values.byName(j['failure']! as String),
    ticketId: j['ticketId'] as String?,
  );
}

/// Time in which the hub itself saw nothing: it was off or without
/// internet. It counts neither for nor against a home.
class BlindSpot {
  BlindSpot(this.from, [this.to]);

  final DateTime from;
  DateTime? to;

  Map<String, Object?> toJson() => {'from': _at(from), 'to': _at(to)};

  static BlindSpot fromJson(Map<String, Object?> j) =>
      BlindSpot(_from(j['from'])!, _from(j['to']));
}

/// How much of a period a home answered.
class Availability {
  const Availability({
    required this.watched,
    required this.down,
    required this.outages,
  });

  /// Time the hub really watched, without its own blind spots.
  final Duration watched;
  final Duration down;
  final int outages;

  /// `null` when nothing was watched. Never rounded up to 100.
  double? get percent {
    if (watched.inSeconds <= 0) return null;
    if (down.inSeconds <= 0) return 100;
    final p = 100 * (1 - down.inSeconds / watched.inSeconds);
    return p <= 0 ? 0 : (p * 100).floorToDouble() / 100;
  }

  Map<String, Object?> toJson() => {
    'percent': percent,
    'downMinutes': (down.inSeconds / 60).ceil(),
    'outages': outages,
  };

  static Availability of({
    required DateTime? since,
    required DateTime from,
    required DateTime to,
    required DateTime now,
    required Iterable<Outage> outages,
    required Iterable<BlindSpot> blind,
  }) {
    final start = since == null || since.isBefore(from) ? from : since;
    final end = to.isAfter(now) ? now : to;
    if (since == null || !start.isBefore(end)) {
      return const Availability(
        watched: Duration.zero,
        down: Duration.zero,
        outages: 0,
      );
    }
    final gaps = _merge([
      for (final b in blind) ?_clip(b.from, b.to ?? now, start, end),
    ]);
    // What is left of a stretch after the blind spots are cut out.
    Duration seen(DateTime a, DateTime b) {
      var d = b.difference(a);
      for (final (ga, gb) in gaps) {
        if (_clip(ga, gb, a, b) case (final x, final y)) d -= y.difference(x);
      }
      return d;
    }

    var down = Duration.zero;
    var count = 0;
    for (final (a, b) in _merge([
      for (final o in outages)
        if (countsAsDown(o.failure)) ?_clip(o.from, o.to ?? now, start, end),
    ])) {
      final d = seen(a, b);
      if (d > Duration.zero) {
        down += d;
        count++;
      }
    }
    return Availability(watched: seen(start, end), down: down, outages: count);
  }

  static (DateTime, DateTime)? _clip(
    DateTime a,
    DateTime b,
    DateTime from,
    DateTime to,
  ) {
    final x = a.isBefore(from) ? from : a;
    final y = b.isAfter(to) ? to : b;
    return x.isBefore(y) ? (x, y) : null;
  }

  static List<(DateTime, DateTime)> _merge(List<(DateTime, DateTime)> spans) {
    spans.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(DateTime, DateTime)>[];
    for (final s in spans) {
      if (out.isNotEmpty && !s.$1.isAfter(out.last.$2)) {
        if (s.$2.isAfter(out.last.$2)) out.last = (out.last.$1, s.$2);
      } else {
        out.add(s);
      }
    }
    return out;
  }
}

// ------------------------------------------------------------ tickets

enum TicketState { open, working, done }

enum TicketSource { auto, staff, client }

class TicketNote {
  TicketNote({
    required this.at,
    required this.by,
    required this.text,
    required this.public,
  });

  final DateTime at;

  /// A user id, a client id or `system`.
  final String by;
  final String text;

  /// The client sees it too.
  final bool public;

  Map<String, Object?> toJson() => {
    'at': _at(at),
    'by': by,
    'text': text,
    'public': public,
  };

  static TicketNote fromJson(Map<String, Object?> j) => TicketNote(
    at: _from(j['at'])!,
    by: j['by'] as String? ?? '',
    text: j['text'] as String? ?? '',
    public: j['public'] == true,
  );
}

class Ticket {
  Ticket({
    required this.id,
    required this.number,
    required this.homeId,
    required this.source,
    required this.title,
    required this.createdAt,
    required this.createdBy,
    this.text = '',
    this.urgent = false,
    this.public = true,
    this.state = TicketState.open,
    this.assignee,
    this.respondedAt,
    this.doneAt,
    this.backAt,
    this.respondHours,
    this.resolveHours,
    this.tell = false,
    this.tellAfter,
    List<TicketNote>? notes,
  }) : notes = notes ?? [];

  final String id;
  final int number;
  final String homeId;
  final TicketSource source;

  /// Empty for tickets the hub opened itself: the pages word those.
  final String title;
  final String text;
  bool urgent;

  /// The client sees the ticket (and the notes marked public).
  final bool public;
  final DateTime createdAt;
  final String createdBy;
  TicketState state;
  String? assignee;

  /// When staff first answered: took it, wrote to the client or closed it.
  DateTime? respondedAt;
  DateTime? doneAt;

  /// When the home answered again (tickets the hub opened).
  DateTime? backAt;

  /// What the agreement promised on the day the ticket was opened.
  final int? respondHours;
  final int? resolveHours;

  /// The client wrote; staff still have to be told.
  bool tell;
  DateTime? tellAfter;
  final List<TicketNote> notes;

  bool get isOpen => state != TicketState.done;

  DateTime? get respondBy => respondHours == null
      ? null
      : createdAt.add(Duration(hours: respondHours!));
  DateTime? get resolveBy => resolveHours == null
      ? null
      : createdAt.add(Duration(hours: resolveHours!));

  bool respondLate(DateTime now) => switch (respondBy) {
    final by? => (respondedAt ?? doneAt ?? now).isAfter(by),
    null => false,
  };
  bool resolveLate(DateTime now) => switch (resolveBy) {
    final by? => (doneAt ?? now).isAfter(by),
    null => false,
  };
  bool late(DateTime now) => respondLate(now) || resolveLate(now);

  /// Nobody has done anything about it yet.
  bool get untouched =>
      state == TicketState.open &&
      assignee == null &&
      notes.every((n) => n.by == 'system');

  void answered(DateTime now) => respondedAt ??= now;

  Map<String, Object?> toJson() => {
    'id': id,
    'number': number,
    'homeId': homeId,
    'source': source.name,
    'title': title,
    'text': text,
    'urgent': urgent,
    'public': public,
    'createdAt': _at(createdAt),
    'createdBy': createdBy,
    'state': state.name,
    'assignee': assignee,
    'respondedAt': _at(respondedAt),
    'doneAt': _at(doneAt),
    'backAt': _at(backAt),
    'respondHours': respondHours,
    'resolveHours': resolveHours,
    'tell': tell,
    'tellAfter': _at(tellAfter),
    'notes': [for (final n in notes) n.toJson()],
  };

  static Ticket fromJson(Map<String, Object?> j) => Ticket(
    id: j['id']! as String,
    number: (j['number']! as num).toInt(),
    homeId: j['homeId']! as String,
    source: TicketSource.values.byName(j['source']! as String),
    title: j['title'] as String? ?? '',
    text: j['text'] as String? ?? '',
    urgent: j['urgent'] == true,
    public: j['public'] == true,
    createdAt: _from(j['createdAt'])!,
    createdBy: j['createdBy'] as String? ?? '',
    state: TicketState.values.byName(j['state']! as String),
    assignee: j['assignee'] as String?,
    respondedAt: _from(j['respondedAt']),
    doneAt: _from(j['doneAt']),
    backAt: _from(j['backAt']),
    respondHours: (j['respondHours'] as num?)?.toInt(),
    resolveHours: (j['resolveHours'] as num?)?.toInt(),
    tell: j['tell'] == true,
    tellAfter: _from(j['tellAfter']),
    notes: [
      for (final n in (j['notes'] as List<Object?>? ?? const []))
        TicketNote.fromJson(n! as Map<String, Object?>),
    ],
  );
}

// ------------------------------------------------------------ clients

/// A home owner's sign-in to the client pages. Never a member of staff:
/// kept apart, with its own cookie and its own part of the API.
class ClientAccount implements Reachable {
  ClientAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.createdAt,
    this.passwordHash,
    this.inviteHash,
    this.inviteUntil,
    this.lastLogin,
    this.disabled = false,
    List<String>? homeIds,
  }) : homeIds = homeIds ?? [];

  @override
  final String id;
  @override
  String name;

  /// Also the username.
  @override
  String email;
  @override
  String get telegram => '';
  final DateTime createdAt;

  /// `null` until the client has opened the invitation and chosen one.
  String? passwordHash;

  /// SHA-256 of the one-time link's secret.
  String? inviteHash;
  DateTime? inviteUntil;
  DateTime? lastLogin;
  bool disabled;
  List<String> homeIds;

  bool get active => !disabled && passwordHash != null;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'createdAt': _at(createdAt),
    'passwordHash': passwordHash,
    'inviteHash': inviteHash,
    'inviteUntil': _at(inviteUntil),
    'lastLogin': _at(lastLogin),
    'disabled': disabled,
    'homeIds': homeIds,
  };

  /// What an administrator's browser may see.
  Map<String, Object?> toPublic(DateTime now) => {
    'id': id,
    'name': name,
    'email': email,
    'disabled': disabled,
    'active': active,
    'invited': inviteHash != null && (inviteUntil?.isAfter(now) ?? false),
    'lastLogin': _at(lastLogin),
    'homeIds': homeIds,
  };

  static ClientAccount fromJson(Map<String, Object?> j) => ClientAccount(
    id: j['id']! as String,
    name: j['name']! as String,
    email: j['email']! as String,
    createdAt: _from(j['createdAt'])!,
    passwordHash: j['passwordHash'] as String?,
    inviteHash: j['inviteHash'] as String?,
    inviteUntil: _from(j['inviteUntil']),
    lastLogin: _from(j['lastLogin']),
    disabled: j['disabled'] == true,
    homeIds: _strings(j['homeIds']),
  );
}

enum ApprovalState { pending, approved, refused, used, expired }

/// A remote action the client is asked about. A yes is good for one run
/// within [validFor], and only for the updates that were listed.
class Approval {
  Approval({
    required this.id,
    required this.homeId,
    required this.action,
    required this.by,
    required this.at,
    this.items = const [],
    this.updateIds = const [],
    this.decidedBy,
    this.decidedAt,
    this.approved,
    this.usedAt,
    this.tell = false,
    this.tellAfter,
  });

  static const validFor = Duration(days: 7);

  final String id;
  final String homeId;
  final String action;

  /// The names shown to the client, for updates.
  final List<String> items;
  final List<String> updateIds;
  final String by;
  final DateTime at;
  String? decidedBy;
  DateTime? decidedAt;
  bool? approved;
  DateTime? usedAt;
  bool tell;
  DateTime? tellAfter;

  ApprovalState state(DateTime now) {
    if (usedAt != null) return ApprovalState.used;
    if (approved == false) return ApprovalState.refused;
    if (now.difference(decidedAt ?? at) > validFor) {
      return ApprovalState.expired;
    }
    return approved == null ? ApprovalState.pending : ApprovalState.approved;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'homeId': homeId,
    'action': action,
    'items': items,
    'updateIds': updateIds,
    'by': by,
    'at': _at(at),
    'decidedBy': decidedBy,
    'decidedAt': _at(decidedAt),
    'approved': approved,
    'usedAt': _at(usedAt),
    'tell': tell,
    'tellAfter': _at(tellAfter),
  };

  static Approval fromJson(Map<String, Object?> j) => Approval(
    id: j['id']! as String,
    homeId: j['homeId']! as String,
    action: j['action']! as String,
    items: _strings(j['items']),
    updateIds: _strings(j['updateIds']),
    by: j['by'] as String? ?? '',
    at: _from(j['at'])!,
    decidedBy: j['decidedBy'] as String?,
    decidedAt: _from(j['decidedAt']),
    approved: j['approved'] as bool?,
    usedAt: _from(j['usedAt']),
    tell: j['tell'] == true,
    tellAfter: _from(j['tellAfter']),
  );
}
