/// How one home is doing, read from its Home Assistant `/api/states`.
///
/// The same rules as the app's "All homes at a glance" (installer
/// overview), so the phone and the office screen agree.
library;

enum HomeLevel { ok, attention, down }

/// A backup older than this needs a look.
const backupMaxAge = Duration(days: 3);

/// Why a home could not be read.
enum FailureKind { network, timeout, auth, tls, server, notFound }

/// Domains whose "unavailable" is not a broken device.
const _notDevices = {
  'automation',
  'button',
  'conversation',
  'event',
  'image',
  'scene',
  'script',
  'stt',
  'tts',
  'update',
  'zone',
};

enum FaultKind { device, battery }

/// One device that needs a look.
class Fault {
  const Fault(this.kind, this.entityId, this.label);

  final FaultKind kind;
  final String entityId;

  /// Its name; for a battery with the percentage.
  final String label;

  /// What a [KnownFault] refers to.
  String get key => '${kind.name}:$entityId';

  Map<String, Object?> toJson() => {
    'key': key,
    'kind': kind.name,
    'entityId': entityId,
    'label': label,
  };

  static Fault? fromJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final kind = FaultKind.values.where((k) => k.name == j['kind']).firstOrNull;
    final id = j['entityId'];
    final label = j['label'];
    return kind == null || id is! String || label is! String
        ? null
        : Fault(kind, id, label);
  }
}

/// "I know about this": somebody of the firm has seen the fault (the part is
/// ordered, the client unplugged it), so it does not keep the home yellow.
/// Over by itself when the device is fine again.
class KnownFault {
  const KnownFault({required this.by, required this.at, this.note = ''});

  final String by;
  final DateTime at;
  final String note;

  Map<String, Object?> toJson() => {
    'by': by,
    'at': at.toUtc().toIso8601String(),
    'note': note,
  };

  static KnownFault fromJson(Map<String, Object?> j) => KnownFault(
    by: j['by'] as String? ?? '',
    at:
        DateTime.tryParse(j['at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    note: j['note'] as String? ?? '',
  );
}

class HomeHealth {
  HomeHealth({
    required this.checkedAt,
    this.failure,
    this.viaRemote = false,
    this.haVersion,
    this.faults = const [],
    this.fine = const {},
    Map<String, KnownFault>? known,
    this.updates = const [],
    this.updateIds = const [],
    this.unattended = const {},
    this.installing = const {},
    this.lastBackup,
    this.backupKnown = false,
    this.lastOk,
    this.levelSince,
  }) : known = known ?? {};

  final DateTime checkedAt;
  final FailureKind? failure;
  final bool viaRemote;
  final String? haVersion;
  final List<Fault> faults;

  /// The keys of everything this reading saw working (not kept on disk):
  /// what ends a [KnownFault]. A device missing from the reading, as after
  /// a restart of Home Assistant, ends nothing.
  final Set<String> fine;

  /// By [Fault.key].
  final Map<String, KnownFault> known;

  List<String> _labels(FaultKind kind, {bool open = false}) => [
    for (final f in faults)
      if (f.kind == kind && !(open && known.containsKey(f.key))) f.label,
  ];

  List<String> get unavailable => _labels(FaultKind.device);
  List<String> get lowBatteries => _labels(FaultKind.battery);

  /// Those nobody has said they know about.
  List<String> get openUnavailable => _labels(FaultKind.device, open: true);
  List<String> get openLowBatteries => _labels(FaultKind.battery, open: true);

  /// Takes over what was known at the [previous] reading, without what
  /// works again.
  void inherit(HomeHealth? previous) {
    previous?.known.forEach((key, value) {
      if (!fine.contains(key)) known[key] = value;
    });
  }

  final List<String> updates;
  final List<String> updateIds;

  /// Of those, what may be installed with nobody watching: `{id: name}`.
  /// Not the firmware of devices, nor what Home Assistant cannot install
  /// itself. Only from a fresh reading, as [installing].
  final Map<String, String> unattended;

  /// Updates Home Assistant says are being installed right now.
  final Set<String> installing;
  final DateTime? lastBackup;
  final bool backupKnown;

  /// The last time the home answered (kept across failures).
  DateTime? lastOk;

  /// Since when the home is at its current level.
  DateTime? levelSince;

  bool backupOld(DateTime now) =>
      !backupKnown ||
      lastBackup == null ||
      now.difference(lastBackup!) > backupMaxAge;

  HomeLevel level(DateTime now) {
    if (failure != null) return HomeLevel.down;
    if (faults.any((f) => !known.containsKey(f.key)) || backupOld(now)) {
      return HomeLevel.attention;
    }
    return HomeLevel.ok;
  }

  Map<String, Object?> toJson([DateTime? now]) => {
    'checkedAt': checkedAt.toUtc().toIso8601String(),
    'failure': failure?.name,
    'viaRemote': viaRemote,
    'haVersion': haVersion,
    'unavailable': unavailable,
    'lowBatteries': lowBatteries,
    'faults': [for (final f in faults) f.toJson()],
    'known': {for (final e in known.entries) e.key: e.value.toJson()},
    'updates': updates,
    'updateIds': updateIds,
    'lastBackup': lastBackup?.toUtc().toIso8601String(),
    'backupKnown': backupKnown,
    'lastOk': lastOk?.toUtc().toIso8601String(),
    'levelSince': levelSince?.toUtc().toIso8601String(),
    if (now != null) ...{'level': level(now).name, 'backupOld': backupOld(now)},
  };

  static HomeHealth fromJson(Map<String, Object?> j) {
    List<String> list(String k) => [
      if (j[k] case final List<Object?> l)
        for (final v in l)
          if (v is String) v,
    ];
    DateTime? at(String k) =>
        j[k] is String ? DateTime.tryParse(j[k]! as String) : null;
    return HomeHealth(
      checkedAt: at('checkedAt') ?? DateTime.fromMillisecondsSinceEpoch(0),
      failure: FailureKind.values
          .where((f) => f.name == j['failure'])
          .firstOrNull,
      viaRemote: j['viaRemote'] == true,
      haVersion: j['haVersion'] as String?,
      faults: [
        if (j['faults'] case final List<Object?> l)
          for (final f in l) ?Fault.fromJson(f)
        // Written before faults had their ids: until the next reading.
        else ...[
          for (final n in list('unavailable')) Fault(FaultKind.device, n, n),
          for (final n in list('lowBatteries')) Fault(FaultKind.battery, n, n),
        ],
      ],
      known: {
        if (j['known'] case final Map<String, Object?> m)
          for (final e in m.entries)
            if (e.value case final Map<String, Object?> v)
              e.key: KnownFault.fromJson(v),
      },
      updates: list('updates'),
      updateIds: list('updateIds'),
      lastBackup: at('lastBackup'),
      backupKnown: j['backupKnown'] == true,
      lastOk: at('lastOk'),
      levelSince: at('levelSince'),
    );
  }
}

/// The counts of [HomeHealth] from a home's `/api/states` list.
HomeHealth summarizeStates(
  List<Object?> states, {
  required DateTime now,
  String? haVersion,
  bool viaRemote = false,
}) {
  final faults = <Fault>[];
  final fine = <String>{};
  final updates = <String>[];
  final updateIds = <String>[];
  final unattended = <String, String>{};
  final installing = <String>{};
  DateTime? backup;
  var backupKnown = false;
  for (final raw in states) {
    if (raw is! Map<String, Object?>) continue;
    final id = raw['entity_id'];
    final state = raw['state'];
    if (id is! String || state is! String) continue;
    final attributes = raw['attributes'] is Map<String, Object?>
        ? raw['attributes']! as Map<String, Object?>
        : const <String, Object?>{};
    final label = switch (attributes['friendly_name']) {
      final String n when n.isNotEmpty => n,
      _ => id,
    };
    final domain = id.split('.').first;
    if (state == 'unavailable' && !_notDevices.contains(domain)) {
      faults.add(Fault(FaultKind.device, id, label));
      continue;
    }
    // "unknown" right after a restart proves nothing.
    if (state != 'unknown') fine.add('${FaultKind.device.name}:$id');
    if (domain == 'update' && state == 'on') {
      updates.add(label);
      updateIds.add(id);
      final can = attributes['supported_features'];
      if (attributes['device_class'] != 'firmware' && can is int && can.isOdd) {
        unattended[id] = label;
      }
      if (attributes['in_progress'] == true) installing.add(id);
    }
    final battery = attributes['device_class'] == 'battery';
    if (battery && domain == 'sensor') {
      final v = double.tryParse(state);
      if (v != null && v <= 15) {
        faults.add(Fault(FaultKind.battery, id, '$label (${v.round()} %)'));
      } else if (v != null) {
        fine.add('${FaultKind.battery.name}:$id');
      }
    } else if (battery && domain == 'binary_sensor') {
      if (state == 'on') {
        faults.add(Fault(FaultKind.battery, id, label));
      } else if (state == 'off') {
        fine.add('${FaultKind.battery.name}:$id');
      }
    }
    if (domain == 'sensor' &&
        id.startsWith('sensor.backup_') &&
        id.endsWith('last_successful_automatic_backup')) {
      backupKnown = true;
      backup = DateTime.tryParse(state);
    }
  }
  return HomeHealth(
    checkedAt: now,
    viaRemote: viaRemote,
    haVersion: haVersion,
    faults: faults..sort((a, b) => a.label.compareTo(b.label)),
    fine: fine,
    updates: updates..sort(),
    updateIds: updateIds,
    unattended: unattended,
    installing: installing,
    lastBackup: backup,
    backupKnown: backupKnown,
    lastOk: now,
  );
}
