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

class HomeHealth {
  HomeHealth({
    required this.checkedAt,
    this.failure,
    this.viaRemote = false,
    this.haVersion,
    this.unavailable = const [],
    this.lowBatteries = const [],
    this.updates = const [],
    this.updateIds = const [],
    this.lastBackup,
    this.backupKnown = false,
    this.lastOk,
    this.levelSince,
  });

  final DateTime checkedAt;
  final FailureKind? failure;
  final bool viaRemote;
  final String? haVersion;
  final List<String> unavailable;
  final List<String> lowBatteries;
  final List<String> updates;
  final List<String> updateIds;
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
    if (unavailable.isNotEmpty || lowBatteries.isNotEmpty || backupOld(now)) {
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
      unavailable: list('unavailable'),
      lowBatteries: list('lowBatteries'),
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
  final unavailable = <String>[];
  final low = <String>[];
  final updates = <String>[];
  final updateIds = <String>[];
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
      unavailable.add(label);
      continue;
    }
    if (domain == 'update' && state == 'on') {
      updates.add(label);
      updateIds.add(id);
    }
    final battery = attributes['device_class'] == 'battery';
    if (battery && domain == 'sensor') {
      final v = double.tryParse(state);
      if (v != null && v <= 15) low.add('$label (${v.round()} %)');
    } else if (battery && domain == 'binary_sensor' && state == 'on') {
      low.add(label);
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
    unavailable: unavailable..sort(),
    lowBatteries: low..sort(),
    updates: updates..sort(),
    updateIds: updateIds,
    lastBackup: backup,
    backupKnown: backupKnown,
    lastOk: now,
  );
}
