import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/value_list.dart';
import '../../authentication/application/session_controller.dart';
import '../../restricted/application/restricted_mode.dart';
import '../data/cache/snapshot_cache.dart';
import '../data/home_state_repository.dart';
import '../domain/device_kind.dart';
import '../domain/smart_home_device.dart';

/// Lives as long as the session's WebSocket manager.
final homeStateRepositoryProvider = Provider<HomeStateRepository?>((ref) {
  final manager = ref.watch(webSocketManagerProvider);
  if (manager == null) return null;
  final repository = HomeStateRepository(
    manager,
    cache: ref.watch(snapshotCacheProvider),
    serverId: ref.watch(activeProfileProvider)?.id,
  )..start();
  ref.onDispose(() => unawaited(repository.dispose()));
  return repository;
});

class HomeSnapshotController extends Notifier<HomeSnapshot> {
  @override
  HomeSnapshot build() {
    final repository = ref.watch(homeStateRepositoryProvider);
    if (repository == null) return HomeSnapshot.empty;
    final subscription = repository.snapshots.listen((s) => state = s);
    ref.onDispose(() => unawaited(subscription.cancel()));
    return repository.current;
  }
}

final homeSnapshotProvider =
    NotifierProvider<HomeSnapshotController, HomeSnapshot>(
      HomeSnapshotController.new,
    );

/// One device. Widgets watching it rebuild only when *this* device changes,
/// because the repository keeps unchanged devices identical.
final deviceProvider = Provider.family<SmartHomeDevice?, String>(
  (ref, id) => ref.watch(homeSnapshotProvider.select((s) => s.devices[id])),
);

final syncStatusProvider = Provider<SyncStatus>(
  (ref) => ref.watch(homeSnapshotProvider.select((s) => s.status)),
);

/// What devices the home has, without how they are doing: equal as long as
/// no device was added, removed, renamed, moved, or changed what it can do
/// or whether it answers. Lists watch this instead of every reading.
///
/// The devices inside are as of the last change of the home: read
/// `state` from [deviceProvider], never from here.
@immutable
class DeviceCatalog extends UnmodifiableMapView<String, SmartHomeDevice> {
  DeviceCatalog(super.devices);

  static bool _same(SmartHomeDevice a, SmartHomeDevice b) =>
      identical(a, b) ||
      (a.id == b.id &&
          a.name == b.name &&
          a.kind == b.kind &&
          a.roomId == b.roomId &&
          a.deviceId == b.deviceId &&
          a.available == b.available &&
          a.isAuxiliary == b.isAuxiliary &&
          a.metadata.haDeviceClass == b.metadata.haDeviceClass &&
          setEquals(a.capabilities, b.capabilities));

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DeviceCatalog || other.length != length) return false;
    for (final MapEntry(:key, :value) in entries) {
      final o = other[key];
      if (o == null || !_same(value, o)) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAllUnordered(keys);
}

final deviceCatalogProvider = Provider<DeviceCatalog>(
  (ref) =>
      DeviceCatalog(ref.watch(homeSnapshotProvider.select((s) => s.devices))),
);

/// Devices meant for normal lists: no auxiliary entities, no routines.
final visibleDeviceIdsProvider = Provider<ValueList<String>>((ref) {
  final devices = ref.watch(deviceCatalogProvider);
  final restricted = ref.watch(restrictedModeProvider);
  final visible =
      devices.values
          .where(
            (d) =>
                !d.isAuxiliary &&
                !d.kind.isRoutine &&
                d.kind != DeviceKind.unknown &&
                d.kind != DeviceKind.weather &&
                d.kind != DeviceKind.person &&
                d.kind != DeviceKind.todoList &&
                !restricted.hides(d),
          )
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return ValueList([for (final d in visible) d.id]);
});

/// Rooms sorted by name.
final roomsProvider = Provider<ValueList<Room>>((ref) {
  final rooms =
      ref.watch(homeSnapshotProvider.select((s) => s.rooms)).values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return ValueList(rooms);
});

/// Visible device ids per room id; devices without a room use `null`.
final deviceIdsByRoomProvider = Provider<Map<String?, ValueList<String>>>((
  ref,
) {
  final devices = ref.watch(deviceCatalogProvider);
  final result = <String?, List<String>>{};
  for (final id in ref.watch(visibleDeviceIdsProvider)) {
    result.putIfAbsent(devices[id]?.roomId, () => []).add(id);
  }
  return {for (final e in result.entries) e.key: ValueList(e.value)};
});
