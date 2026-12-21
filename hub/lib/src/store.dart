import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'health.dart';

enum Role { admin, tech }

class User {
  User({
    required this.id,
    required this.username,
    required this.name,
    required this.role,
    required this.passwordHash,
    required this.createdAt,
    this.disabled = false,
  });

  final String id;
  final String username;
  String name;
  Role role;
  String passwordHash;
  bool disabled;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'username': username,
    'name': name,
    'role': role.name,
    'passwordHash': passwordHash,
    'disabled': disabled,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  /// What the browser may see.
  Map<String, Object?> toPublic() => {
    'id': id,
    'username': username,
    'name': name,
    'role': role.name,
    'disabled': disabled,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  static User fromJson(Map<String, Object?> j) => User(
    id: j['id']! as String,
    username: j['username']! as String,
    name: j['name']! as String,
    role: Role.values.byName(j['role']! as String),
    passwordHash: j['passwordHash']! as String,
    disabled: j['disabled'] == true,
    createdAt: DateTime.parse(j['createdAt']! as String),
  );
}

/// A signed-in browser (a person) or a paired office screen. Only the
/// SHA-256 of the cookie is kept.
class Session {
  Session({
    required this.hash,
    required this.created,
    required this.lastUsed,
    this.userId,
    this.displayId,
  });

  final String hash;
  final String? userId;
  final String? displayId;
  final DateTime created;
  DateTime lastUsed;

  Map<String, Object?> toJson() => {
    'hash': hash,
    'userId': userId,
    'displayId': displayId,
    'created': created.toUtc().toIso8601String(),
    'lastUsed': lastUsed.toUtc().toIso8601String(),
  };

  static Session fromJson(Map<String, Object?> j) => Session(
    hash: j['hash']! as String,
    userId: j['userId'] as String?,
    displayId: j['displayId'] as String?,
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
  });

  String client;
  String contact;
  double? monthlyFee;
  String currency;
  DateTime? since;
  DateTime? paidUntil;
  String notes;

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
    'since': _day(since),
    'paidUntil': _day(paidUntil),
    'notes': notes,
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
        );
}

String? _day(DateTime? d) => d == null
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
    Contract? contract,
    List<ServiceEntry>? entries,
  }) : contract = contract ?? Contract(),
       entries = entries ?? [];

  final String id;
  String name;
  String url;
  String? remoteUrl;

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
    'sealedToken': sealedToken,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'contract': contract.toJson(),
    'entries': [for (final e in entries) e.toJson()],
  };

  static Home fromJson(Map<String, Object?> j) => Home(
    id: j['id']! as String,
    name: j['name']! as String,
    url: j['url']! as String,
    remoteUrl: j['remoteUrl'] as String?,
    sealedToken: j['sealedToken']! as String,
    createdAt: DateTime.parse(j['createdAt']! as String),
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

  static const auditKeep = 5000;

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
  };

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
    await tmp.writeAsString(
      const JsonEncoder.withIndent(' ').convert(toJson()),
      flush: true,
    );
    if (!Platform.isWindows) {
      await Process.run('chmod', ['600', tmp.path]);
    }
    if (await file.exists()) await file.copy('${file.path}.bak');
    await tmp.rename(file.path);
  }

  void log(String by, String action, [String target = '', String detail = '']) {
    audit.add(AuditEvent(DateTime.now(), by, action, target, detail));
    if (audit.length > auditKeep) {
      audit.removeRange(0, audit.length - auditKeep);
    }
  }

  User? userById(String? id) => users.where((u) => u.id == id).firstOrNull;
  Home? homeById(String? id) => homes.where((h) => h.id == id).firstOrNull;
}
