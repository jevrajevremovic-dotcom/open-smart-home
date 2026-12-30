import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'desk.dart';
import 'health.dart';
import 'maintenance.dart';
import 'secrets.dart';

enum Role { admin, tech }

class User implements Reachable {
  User({
    required this.id,
    required this.username,
    required this.name,
    required this.role,
    required this.passwordHash,
    required this.createdAt,
    this.disabled = false,
    this.email = '',
    this.telegram = '',
    this.totpSealed,
    this.totpLastStep = 0,
    List<String>? recovery,
    this.allHomes = true,
    List<String>? homeIds,
    List<String>? regions,
  }) : recovery = recovery ?? [],
       homeIds = homeIds ?? [],
       regions = regions ?? [];

  @override
  final String id;
  final String username;
  @override
  String name;
  Role role;
  String passwordHash;
  bool disabled;
  final DateTime createdAt;

  /// Where alerts reach this person (either may be empty).
  @override
  String email;

  /// Telegram chat id.
  @override
  String telegram;

  /// A technician's homes: all of them, or only the ones listed and those
  /// in the listed regions. Administrators always see every home.
  bool allHomes;
  List<String> homeIds;
  List<String> regions;

  bool sees(Home home) =>
      role == Role.admin ||
      allHomes ||
      homeIds.contains(home.id) ||
      (home.region.isNotEmpty && regions.contains(home.region));

  /// The two-step sign-in secret, sealed like the homes' tokens.
  String? totpSealed;

  /// The last code step used: a code is never accepted twice.
  int totpLastStep;

  /// SHA-256 of the unused recovery codes.
  final List<String> recovery;

  bool get hasTotp => totpSealed != null;

  Map<String, Object?> toJson() => {
    'id': id,
    'username': username,
    'name': name,
    'role': role.name,
    'passwordHash': passwordHash,
    'disabled': disabled,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'email': email,
    'telegram': telegram,
    'totpSealed': totpSealed,
    'totpLastStep': totpLastStep,
    'recovery': recovery,
    'allHomes': allHomes,
    'homeIds': homeIds,
    'regions': regions,
  };

  /// What the browser may see.
  Map<String, Object?> toPublic() => {
    'id': id,
    'username': username,
    'name': name,
    'role': role.name,
    'disabled': disabled,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'email': email,
    'telegram': telegram,
    'totp': hasTotp,
    'recoveryLeft': recovery.length,
    'allHomes': role == Role.admin || allHomes,
    'homeIds': homeIds,
    'regions': regions,
  };

  static User fromJson(Map<String, Object?> j) => User(
    id: j['id']! as String,
    username: j['username']! as String,
    name: j['name']! as String,
    role: Role.values.byName(j['role']! as String),
    passwordHash: j['passwordHash']! as String,
    disabled: j['disabled'] == true,
    createdAt: DateTime.parse(j['createdAt']! as String),
    email: j['email'] as String? ?? '',
    telegram: j['telegram'] as String? ?? '',
    totpSealed: j['totpSealed'] as String?,
    totpLastStep: (j['totpLastStep'] as num?)?.toInt() ?? 0,
    recovery: [
      for (final r in (j['recovery'] as List<Object?>? ?? const []))
        if (r is String) r,
    ],
    // Accounts from before this existed saw every home.
    allHomes: j['allHomes'] != false,
    homeIds: _strings(j['homeIds']),
    regions: _strings(j['regions']),
  );
}

List<String> _strings(Object? v) => [
  if (v is List)
    for (final s in v)
      if (s is String) s,
];

/// A signed-in browser (a person, a client) or a paired office screen. Only the
/// SHA-256 of the cookie is kept.
class Session {
  Session({
    required this.hash,
    required this.created,
    required this.lastUsed,
    this.userId,
    this.displayId,
    this.clientId,
    this.agent = '',
    this.address = '',
  });

  /// Shown in the person's list of signed-in browsers.
  final String agent;
  final String address;

  /// Names the session in that list; says nothing about the cookie.
  String get id => hash.substring(0, 16);

  final String hash;
  final String? userId;
  final String? displayId;
  final String? clientId;
  final DateTime created;
  DateTime lastUsed;

  Map<String, Object?> toJson() => {
    'hash': hash,
    'userId': userId,
    'displayId': displayId,
    'clientId': clientId,
    'agent': agent,
    'address': address,
    'created': created.toUtc().toIso8601String(),
    'lastUsed': lastUsed.toUtc().toIso8601String(),
  };

  static Session fromJson(Map<String, Object?> j) => Session(
    hash: j['hash']! as String,
    userId: j['userId'] as String?,
    displayId: j['displayId'] as String?,
    clientId: j['clientId'] as String?,
    agent: j['agent'] as String? ?? '',
    address: j['address'] as String? ?? '',
    created: DateTime.parse(j['created']! as String),
    lastUsed: DateTime.parse(j['lastUsed']! as String),
  );
}

class Display {
  Display({
    required this.id,
    required this.name,
    required this.created,
    required this.approvedBy,
    this.lastSeen,
  });

  final String id;
  String name;
  final DateTime created;
  final String approvedBy;
  DateTime? lastSeen;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'created': created.toUtc().toIso8601String(),
    'approvedBy': approvedBy,
    'lastSeen': lastSeen?.toUtc().toIso8601String(),
  };

  static Display fromJson(Map<String, Object?> j) => Display(
    id: j['id']! as String,
    name: j['name']! as String,
    created: DateTime.parse(j['created']! as String),
    approvedBy: j['approvedBy'] as String? ?? '',
    lastSeen: j['lastSeen'] is String
        ? DateTime.parse(j['lastSeen']! as String)
        : null,
  );
}

enum ServiceKind { install, visit, remote, repair, other }

class ServiceEntry {
  ServiceEntry({
    required this.id,
    required this.at,
    required this.kind,
    required this.text,
    required this.by,
    this.minutes = 0,
    this.charge,
  });

  final String id;
  final DateTime at;
  final ServiceKind kind;
  final String text;
  final int minutes;
  final double? charge;

  /// The user id who wrote it.
  final String by;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'kind': kind.name,
    'text': text,
    'minutes': minutes,
    'charge': charge,
    'by': by,
  };

  static ServiceEntry fromJson(Map<String, Object?> j) => ServiceEntry(
    id: j['id']! as String,
    at: DateTime.parse(j['at']! as String),
    kind: ServiceKind.values.byName(j['kind']! as String),
    text: j['text']! as String,
    minutes: (j['minutes'] as num?)?.toInt() ?? 0,
    charge: (j['charge'] as num?)?.toDouble(),
    by: j['by'] as String? ?? '',
  );
}

/// The agreement with the home's owner.
class Contract {
  Contract({
    this.client = '',
    this.contact = '',
    this.monthlyFee,
    this.currency = 'RSD',
    this.since,
    this.paidUntil,
    this.notes = '',
    this.respondHours,
    this.resolveHours,
    this.approvals = false,
  });

  String client;
  String contact;
  double? monthlyFee;
  String currency;
  DateTime? since;
  DateTime? paidUntil;
  String notes;

  /// Promised to the client: an answer and a solution within this many
  /// hours of a report. `null`: nothing promised.
  int? respondHours;
  int? resolveHours;

  /// The client approves every remote action first.
  bool approvals;

  bool get hasSubscription => (monthlyFee ?? 0) > 0;

  /// Paid only up to a day that has passed.
  bool overdue(DateTime now) {
    if (!hasSubscription) return false;
    final until = paidUntil;
    if (until == null) return true;
    return !DateTime(now.year, now.month, now.day).isBefore(
      DateTime(until.year, until.month, until.day).add(const Duration(days: 1)),
    );
  }

  Map<String, Object?> toJson() => {
    'client': client,
    'contact': contact,
    'monthlyFee': monthlyFee,
    'currency': currency,
    'since': dayText(since),
    'paidUntil': dayText(paidUntil),
    'notes': notes,
    'respondHours': respondHours,
    'resolveHours': resolveHours,
    'approvals': approvals,
  };

  static Contract fromJson(Map<String, Object?>? j) => j == null
      ? Contract()
      : Contract(
          client: j['client'] as String? ?? '',
          contact: j['contact'] as String? ?? '',
          monthlyFee: (j['monthlyFee'] as num?)?.toDouble(),
          currency: j['currency'] as String? ?? 'RSD',
          since: parseDay(j['since']),
          paidUntil: parseDay(j['paidUntil']),
          notes: j['notes'] as String? ?? '',
          respondHours: (j['respondHours'] as num?)?.toInt(),
          resolveHours: (j['resolveHours'] as num?)?.toInt(),
          approvals: j['approvals'] == true,
        );
}

/// `YYYY-MM-DD`.
String? dayText(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A calendar day `YYYY-MM-DD` (or a full date) as a local date.
DateTime? parseDay(Object? v) {
  if (v is! String || v.isEmpty) return null;
  final d = DateTime.tryParse(v);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Paid for [months] more: from the paid-up day, or from today when that
/// has passed. The day is clamped to the month (31 Jan + 1 = 28 Feb).
DateTime extendPaid(DateTime? paidUntil, int months, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final from = paidUntil == null || paidUntil.isBefore(today)
      ? today
      : paidUntil;
  final month = from.month + months;
  final year = from.year + (month - 1) ~/ 12;
  final m = (month - 1) % 12 + 1;
  final last = DateTime(year, m + 1, 0).day;
  return DateTime(year, m, from.day > last ? last : from.day);
}

class Home {
  Home({
    required this.id,
    required this.name,
    required this.url,
    required this.sealedToken,
    required this.createdAt,
    this.remoteUrl,
    this.region = '',
    this.watchedSince,
    this.maintenance,
    Contract? contract,
    List<ServiceEntry>? entries,
  }) : contract = contract ?? Contract(),
       entries = entries ?? [];

  final String id;
  String name;
  String url;
  String? remoteUrl;

  /// A part of town or country, to share homes out among technicians.
  String region;

  /// Since when the hub keeps track of the home's outages.
  DateTime? watchedSince;

  /// The agreed maintenance, if any.
  MaintenancePlan? maintenance;

  /// The long-lived access token, sealed with AES-GCM (see `TokenSealer`).
  String sealedToken;
  final DateTime createdAt;
  Contract contract;
  final List<ServiceEntry> entries;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    'remoteUrl': remoteUrl,
    'region': region,
    'watchedSince': watchedSince?.toUtc().toIso8601String(),
    'sealedToken': sealedToken,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'maintenance': maintenance?.toJson(),
    'contract': contract.toJson(),
    'entries': [for (final e in entries) e.toJson()],
  };

  static Home fromJson(Map<String, Object?> j) => Home(
    id: j['id']! as String,
    name: j['name']! as String,
    url: j['url']! as String,
    remoteUrl: j['remoteUrl'] as String?,
    region: j['region'] as String? ?? '',
    watchedSince: j['watchedSince'] is String
        ? DateTime.parse(j['watchedSince']! as String)
        : null,
    sealedToken: j['sealedToken']! as String,
    createdAt: DateTime.parse(j['createdAt']! as String),
    maintenance: switch (j['maintenance']) {
      final Map<String, Object?> m => MaintenancePlan.fromJson(m),
      _ => null,
    },
    contract: Contract.fromJson(j['contract'] as Map<String, Object?>?),
    entries: [
      for (final e in (j['entries'] as List<Object?>? ?? const []))
        ServiceEntry.fromJson(e! as Map<String, Object?>),
    ],
  );
}

class AuditEvent {
  AuditEvent(
    this.at,
    this.by,
    this.action, [
    this.target = '',
    this.detail = '',
  ]);

  final DateTime at;

  /// A user id, `display:<id>`, or `system`.
  final String by;
  final String action;
  final String target;
  final String detail;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'by': by,
    'action': action,
    'target': target,
    'detail': detail,
  };

  static AuditEvent fromJson(Map<String, Object?> j) => AuditEvent(
    DateTime.parse(j['at']! as String),
    j['by'] as String? ?? '',
    j['action'] as String? ?? '',
    j['target'] as String? ?? '',
    j['detail'] as String? ?? '',
  );
}

/// Who is told when a home stops answering, how, and when.
class AlertSettings {
  bool enabled = false;

  /// A home silent this long raises an alert.
  int downMinutes = 10;

  /// Also "needs a look" that lasts [attentionHours] (never at night).
  bool attention = false;
  int attentionHours = 24;

  /// Quiet hours: only homes that stopped answering wake anyone.
  int quietFrom = 22;
  int quietTo = 7;

  /// Not taken over in this long: the next on call and the administrators.
  int escalateMinutes = 15;

  /// On call in turn, [rotationDays] each, counted from [rotationStart].
  List<String> rotation = [];
  DateTime? rotationStart;
  int rotationDays = 7;

  String smtpHost = '';
  int smtpPort = 587;

  /// `true`: TLS from the start (465); `false`: STARTTLS, required.
  bool smtpSsl = false;
  String smtpUser = '';
  String? smtpPasswordSealed;
  String smtpFrom = '';
  String? telegramSealed;

  bool get smtpReady => smtpHost.isNotEmpty && smtpFrom.isNotEmpty;
  bool get telegramReady => telegramSealed != null;

  bool quiet(DateTime t) => quietFrom == quietTo
      ? false
      : quietFrom < quietTo
      ? t.hour >= quietFrom && t.hour < quietTo
      : t.hour >= quietFrom || t.hour < quietTo;

  Map<String, Object?> toJson({bool secrets = true}) => {
    'enabled': enabled,
    'downMinutes': downMinutes,
    'attention': attention,
    'attentionHours': attentionHours,
    'quietFrom': quietFrom,
    'quietTo': quietTo,
    'escalateMinutes': escalateMinutes,
    'rotation': rotation,
    'rotationStart': dayText(rotationStart),
    'rotationDays': rotationDays,
    'smtpHost': smtpHost,
    'smtpPort': smtpPort,
    'smtpSsl': smtpSsl,
    'smtpUser': smtpUser,
    'smtpFrom': smtpFrom,
    if (secrets) ...{
      'smtpPasswordSealed': smtpPasswordSealed,
      'telegramSealed': telegramSealed,
    } else ...{
      'smtpPasswordSet': smtpPasswordSealed != null,
      'telegramSet': telegramSealed != null,
    },
  };

  static AlertSettings fromJson(Map<String, Object?>? j) {
    final a = AlertSettings();
    if (j == null) return a;
    int n(String k, int d) => (j[k] as num?)?.toInt() ?? d;
    return a
      ..enabled = j['enabled'] == true
      ..downMinutes = n('downMinutes', 10)
      ..attention = j['attention'] == true
      ..attentionHours = n('attentionHours', 24)
      ..quietFrom = n('quietFrom', 22)
      ..quietTo = n('quietTo', 7)
      ..escalateMinutes = n('escalateMinutes', 15)
      ..rotation = [
        for (final r in (j['rotation'] as List<Object?>? ?? const []))
          if (r is String) r,
      ]
      ..rotationStart = parseDay(j['rotationStart'])
      ..rotationDays = n('rotationDays', 7)
      ..smtpHost = j['smtpHost'] as String? ?? ''
      ..smtpPort = n('smtpPort', 587)
      ..smtpSsl = j['smtpSsl'] == true
      ..smtpUser = j['smtpUser'] as String? ?? ''
      ..smtpPasswordSealed = j['smtpPasswordSealed'] as String?
      ..smtpFrom = j['smtpFrom'] as String? ?? ''
      ..telegramSealed = j['telegramSealed'] as String?;
  }
}

class HubSettings {
  /// Two-step sign-in is required for administrators / for everyone.
  bool totpForAdmins = true;
  bool totpForAll = false;
  AlertSettings alerts = AlertSettings();

  /// A home that stopped answering opens a ticket by itself.
  bool autoTickets = true;

  /// The password of the daily encrypted backups, sealed; `null`: off.
  String? backupPasswordSealed;

  bool totpRequired(User u) =>
      totpForAll || (totpForAdmins && u.role == Role.admin);

  Map<String, Object?> toJson({bool secrets = true}) => {
    'totpForAdmins': totpForAdmins,
    'totpForAll': totpForAll,
    'alerts': alerts.toJson(secrets: secrets),
    'autoTickets': autoTickets,
    if (secrets)
      'backupPasswordSealed': backupPasswordSealed
    else
      'backupOn': backupPasswordSealed != null,
  };

  static HubSettings fromJson(Map<String, Object?>? j) {
    final s = HubSettings();
    if (j == null) return s;
    return s
      ..totpForAdmins = j['totpForAdmins'] != false
      ..totpForAll = j['totpForAll'] == true
      ..autoTickets = j['autoTickets'] != false
      ..backupPasswordSealed = j['backupPasswordSealed'] as String?
      ..alerts = AlertSettings.fromJson(j['alerts'] as Map<String, Object?>?);
  }
}

enum AlertKind { down, attention }

/// One problem at one home, from the moment someone is told until the home
/// is fine again.
class Alert {
  Alert({
    required this.id,
    required this.homeId,
    required this.kind,
    required this.openedAt,
    this.notifiedAt,
    List<String>? notified,
    this.escalated = false,
    this.tries = 0,
    this.retryAt,
    this.ackBy,
    this.ackAt,
    this.closedAt,
  }) : notified = notified ?? [];

  final String id;
  final String homeId;
  final AlertKind kind;

  /// When the problem started (the home's level-since).
  final DateTime openedAt;
  DateTime? notifiedAt;
  final List<String> notified;
  bool escalated;

  /// Messages that reached nobody so far, and when to try again.
  int tries;
  DateTime? retryAt;
  String? ackBy;
  DateTime? ackAt;
  DateTime? closedAt;

  bool get open => closedAt == null;

  Map<String, Object?> toJson() => {
    'id': id,
    'homeId': homeId,
    'kind': kind.name,
    'openedAt': openedAt.toUtc().toIso8601String(),
    'notifiedAt': notifiedAt?.toUtc().toIso8601String(),
    'notified': notified,
    'escalated': escalated,
    'tries': tries,
    'retryAt': retryAt?.toUtc().toIso8601String(),
    'ackBy': ackBy,
    'ackAt': ackAt?.toUtc().toIso8601String(),
    'closedAt': closedAt?.toUtc().toIso8601String(),
  };

  static Alert fromJson(Map<String, Object?> j) {
    DateTime? at(String k) =>
        j[k] is String ? DateTime.parse(j[k]! as String) : null;
    return Alert(
      id: j['id']! as String,
      homeId: j['homeId']! as String,
      kind: AlertKind.values.byName(j['kind']! as String),
      openedAt: at('openedAt')!,
      notifiedAt: at('notifiedAt'),
      notified: [
        for (final n in (j['notified'] as List<Object?>? ?? const []))
          if (n is String) n,
      ],
      escalated: j['escalated'] == true,
      tries: (j['tries'] as num?)?.toInt() ?? 0,
      retryAt: at('retryAt'),
      ackBy: j['ackBy'] as String?,
      ackAt: at('ackAt'),
      closedAt: at('closedAt'),
    );
  }
}

/// Everything the hub keeps, in one JSON file written atomically (a new
/// file renamed over the old one; the previous copy stays as `.bak`).
class HubStore {
  HubStore(this.file);

  final File file;

  final users = <User>[];
  final sessions = <Session>[];
  final displays = <Display>[];
  final homes = <Home>[];
  final health = <String, HomeHealth>{};
  final audit = <AuditEvent>[];
  final alerts = <Alert>[];
  final tickets = <Ticket>[];
  final outages = <Outage>[];
  final blind = <BlindSpot>[];
  final clients = <ClientAccount>[];
  final approvals = <Approval>[];
  final runs = <MaintenanceRun>[];

  /// The number of the last ticket; never used twice.
  int lastTicket = 0;

  /// The last round of reading that ended, to know how long the hub was off.
  DateTime? lastRound;
  HubSettings settings = HubSettings();

  static const auditKeep = 5000;

  /// Closed alerts older than this are dropped.
  static const alertsKeep = Duration(days: 90);

  /// Outages, closed tickets and decided approvals: a year and a bit.
  static const historyKeep = Duration(days: 400);

  Future<void> load() async {
    if (!await file.exists()) return;
    final j = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    List<Map<String, Object?>> list(String k) => [
      for (final v in (j[k] as List<Object?>? ?? const []))
        v! as Map<String, Object?>,
    ];
    users.addAll(list('users').map(User.fromJson));
    sessions.addAll(list('sessions').map(Session.fromJson));
    displays.addAll(list('displays').map(Display.fromJson));
    homes.addAll(list('homes').map(Home.fromJson));
    audit.addAll(list('audit').map(AuditEvent.fromJson));
    alerts.addAll(list('alerts').map(Alert.fromJson));
    tickets.addAll(list('tickets').map(Ticket.fromJson));
    outages.addAll(list('outages').map(Outage.fromJson));
    blind.addAll(list('blind').map(BlindSpot.fromJson));
    clients.addAll(list('clients').map(ClientAccount.fromJson));
    approvals.addAll(list('approvals').map(Approval.fromJson));
    runs.addAll(list('runs').map(MaintenanceRun.fromJson));
    lastTicket = (j['lastTicket'] as num?)?.toInt() ?? 0;
    lastRound = j['lastRound'] is String
        ? DateTime.parse(j['lastRound']! as String)
        : null;
    settings = HubSettings.fromJson(j['settings'] as Map<String, Object?>?);
    if (j['health'] case final Map<String, Object?> h) {
      for (final MapEntry(:key, :value) in h.entries) {
        health[key] = HomeHealth.fromJson(value! as Map<String, Object?>);
      }
    }
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'users': [for (final u in users) u.toJson()],
    'sessions': [for (final s in sessions) s.toJson()],
    'displays': [for (final d in displays) d.toJson()],
    'homes': [for (final h in homes) h.toJson()],
    'health': {for (final e in health.entries) e.key: e.value.toJson()},
    'audit': [for (final a in audit) a.toJson()],
    'alerts': [for (final a in alerts) a.toJson()],
    'tickets': [for (final t in tickets) t.toJson()],
    'outages': [for (final o in outages) o.toJson()],
    'blind': [for (final b in blind) b.toJson()],
    'clients': [for (final c in clients) c.toJson()],
    'approvals': [for (final a in approvals) a.toJson()],
    'runs': [for (final r in runs) r.toJson()],
    'lastTicket': lastTicket,
    'lastRound': lastRound?.toUtc().toIso8601String(),
    'settings': settings.toJson(),
  };

  String encode() => const JsonEncoder.withIndent(' ').convert(toJson());

  Future<void>? _writing;
  var _again = false;

  /// Writes soon; calls in quick succession make one write.
  Future<void> save() async {
    if (_writing != null) {
      _again = true;
      return _writing;
    }
    final done = Completer<void>();
    _writing = done.future;
    try {
      do {
        _again = false;
        await _write();
      } while (_again);
      done.complete();
    } catch (e, s) {
      done.completeError(e, s);
      rethrow;
    } finally {
      _writing = null;
    }
  }

  Future<void> _write() async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(encode(), flush: true);
    await ownerOnly(tmp);
    if (await file.exists()) await file.copy('${file.path}.bak');
    await tmp.rename(file.path);
  }

  void log(String by, String action, [String target = '', String detail = '']) {
    audit.add(AuditEvent(DateTime.now(), by, action, target, detail));
    if (audit.length > auditKeep) {
      audit.removeRange(0, audit.length - auditKeep);
    }
  }

  /// Drops what is older than [historyKeep].
  void prune(DateTime now) {
    final keep = now.subtract(historyKeep);
    bool old(DateTime? t) => t != null && t.isBefore(keep);
    outages.removeWhere((o) => old(o.to));
    blind.removeWhere((b) => old(b.to));
    tickets.removeWhere((t) => !t.isOpen && old(t.doneAt));
    approvals.removeWhere((a) => old(a.decidedAt ?? a.at));
  }

  /// A home leaves with everything about it.
  void removeHome(Home home) {
    homes.remove(home);
    health.remove(home.id);
    outages.removeWhere((o) => o.homeId == home.id);
    tickets.removeWhere((t) => t.homeId == home.id);
    approvals.removeWhere((a) => a.homeId == home.id);
    runs.removeWhere((r) => r.homeId == home.id);
    for (final u in users) {
      u.homeIds.remove(home.id);
    }
    for (final c in clients) {
      c.homeIds.remove(home.id);
    }
  }

  ClientAccount? clientById(String? id) =>
      clients.where((c) => c.id == id).firstOrNull;
  User? userById(String? id) => users.where((u) => u.id == id).firstOrNull;
  Home? homeById(String? id) => homes.where((h) => h.id == id).firstOrNull;
}
