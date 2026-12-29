import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/l10n.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/utils/value_list.dart';
import '../../../core/widgets/responsive.dart';
import '../../add_device/data/zigbee_pairing.dart';
import '../../authentication/application/session_controller.dart';
import '../../devices/application/device_command_service.dart';
import '../../devices/application/device_providers.dart';
import '../../devices/domain/smart_home_device.dart';
import '../../devices/presentation/device_edit.dart';
import '../../devices/presentation/device_presentation.dart';
import '../../devices/presentation/device_grid.dart';
import '../domain/room_guide.dart';

/// Things that have no room yet, by name.
final homelessProvider = Provider<List<GuideItem>>((ref) {
  final ids = ref.watch(
    deviceIdsByRoomProvider.select(
      (m) => m[null] ?? ValueList<String>(const []),
    ),
  );
  final devices = ref.watch(homeSnapshotProvider.select((s) => s.devices));
  return guideItems([
    for (final id in ids)
      if (devices[id] case final d? when belongsInRoom(d)) d,
  ]);
});

/// "Rooms and names": every device without a room, one by one. A light can
/// be made to blink and a sensor says when it reacts, so it is clear which
/// one is which; then the room is one tap. Below: devices still called by
/// their code.
class RoomGuideScreen extends ConsumerStatefulWidget {
  const RoomGuideScreen({super.key});

  @override
  ConsumerState<RoomGuideScreen> createState() => _RoomGuideScreenState();
}

class _RoomGuideScreenState extends ConsumerState<RoomGuideScreen> {
  /// What each one said when it was first seen here (not `last_changed`:
  /// the clock of this device and the server's may differ).
  final _first = <String, String>{};
  final _reacted = <String>{};
  final _busy = <String>{};

  bool _hasReacted(GuideItem item) {
    // A light blinks instead; its own blinking would count.
    if (item.main.kind.isLight) return false;
    final first = _first.putIfAbsent(item.key, () => item.reading);
    if (first != item.reading) _reacted.add(item.key);
    return _reacted.contains(item.key);
  }

  /// Off and on twice, ending as it was.
  Future<void> _blink(GuideItem item) async {
    final service = ref.read(deviceCommandServiceProvider);
    final light = item.main;
    if (service == null || !_busy.add(item.key)) return;
    setState(() {});
    final failed = context.l10n.guideBlinkFailed;
    final messenger = ScaffoldMessenger.of(context);
    final wasOn = light.state.isOn == true;
    try {
      for (final on in [!wasOn, wasOn, !wasOn, wasOn]) {
        await service.setLights([light], on: on);
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
    if (mounted) setState(() => _busy.remove(item.key));
  }

  Future<void> _assign(GuideItem item, Room room) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(item.key));
    try {
      final deviceId = item.main.deviceId;
      if (deviceId != null) {
        final ws = ref.read(webSocketManagerProvider);
        if (ws == null) throw const AppFailure(FailureKind.webSocket);
        await DeviceRegistryEditor(ws).update(deviceId, areaId: room.id);
      } else {
        await updateEntityRegistry(ref, item.main.id, areaId: room.id);
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.guideAssigned(item.main.name, room.name)),
          ),
        );
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.setUpFailed)));
    }
    if (mounted) setState(() => _busy.remove(item.key));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final rooms = ref.watch(roomsProvider);
    final devices = ref.watch(homeSnapshotProvider.select((s) => s.devices));
    final homeless = ref.watch(homelessProvider);
    final coded = guideItems([
      for (final id in ref.watch(visibleDeviceIdsProvider))
        if (devices[id] case final d? when hasTechnicalName(d)) d,
    ]);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.guideTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ConstrainedContent(
            maxWidth: 720,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (homeless.isEmpty)
                  EmptyHint(
                    icon: Icons.check_circle_outline,
                    text: l10n.guideAllPlaced,
                  )
                else if (rooms.isEmpty)
                  EmptyHint(
                    icon: Icons.meeting_room_outlined,
                    text: l10n.guideNoRooms,
                  )
                else ...[
                  SectionHeader(l10n.guideWithoutRoom(homeless.length)),
                  Text(l10n.guideHint, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  for (final item in homeless)
                    _RoomRow(
                      key: ValueKey('guide-${item.key}'),
                      item: item,
                      rooms: rooms,
                      busy: _busy.contains(item.key),
                      reacted: _hasReacted(item),
                      onBlink: () => unawaited(_blink(item)),
                      onRoom: (r) => unawaited(_assign(item, r)),
                    ),
                ],
                if (coded.isNotEmpty) ...[
                  SectionHeader(l10n.guideCodes),
                  Text(l10n.guideCodesHint, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  for (final item in coded)
                    ListTile(
                      key: ValueKey('guideName-${item.key}'),
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(DevicePresentation.icon(item.main)),
                      title: Text(item.main.name),
                      subtitle: Text(
                        DevicePresentation.status(l10n, item.main),
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => editDevice(context, ref, item.main),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({
    super.key,
    required this.item,
    required this.rooms,
    required this.busy,
    required this.reacted,
    required this.onBlink,
    required this.onRoom,
  });

  final GuideItem item;
  final List<Room> rooms;
  final bool busy;
  final bool reacted;
  final VoidCallback onBlink;
  final ValueChanged<Room> onRoom;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final d = item.main;
    final guess = suggestedRoom(d.name, rooms);
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 8),
      color: reacted ? scheme.secondaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.only(left: 12),
              leading: Icon(DevicePresentation.icon(d)),
              title: Text(d.name),
              subtitle: Text(
                [
                  if (reacted) l10n.guideReacted,
                  DevicePresentation.status(l10n, d),
                ].join(' · '),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (guess != null)
                    FilledButton(
                      key: ValueKey('guideGuess-${item.key}'),
                      onPressed: busy ? null : () => onRoom(guess),
                      child: Text(guess.name),
                    ),
                  PopupMenuButton<Room>(
                    key: ValueKey('guideRoom-${item.key}'),
                    enabled: !busy,
                    tooltip: l10n.guideChooseRoom,
                    onSelected: onRoom,
                    itemBuilder: (_) => [
                      for (final r in rooms)
                        PopupMenuItem(value: r, child: Text(r.name)),
                    ],
                    child: IgnorePointer(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : () {},
                        icon: const Icon(Icons.meeting_room_outlined),
                        label: Text(
                          guess == null
                              ? l10n.guideChooseRoom
                              : l10n.guideOtherRoom,
                        ),
                      ),
                    ),
                  ),
                  if (d.kind.isLight && d.available)
                    TextButton.icon(
                      key: ValueKey('guideBlink-${item.key}'),
                      onPressed: busy ? null : onBlink,
                      icon: const Icon(Icons.lightbulb_outline),
                      label: Text(l10n.guideBlink),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
