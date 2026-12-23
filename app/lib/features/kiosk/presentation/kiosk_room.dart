part of 'kiosk_columns.dart';

// ---------------------------------------------------------------------------
// Middle: the room
// ---------------------------------------------------------------------------

class _RoomColumn extends ConsumerWidget {
  const _RoomColumn({required this.roomId, this.withDetail = false});

  final String? roomId;

  /// The right column is shown: the device in it is marked here, also
  /// when nothing was chosen and it shows the room's first device.
  final bool withDetail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (roomId == null) {
      return Center(child: Text(l10n.kioskColumnsNoRooms));
    }
    final room = ref
        .watch(roomsProvider)
        .where((r) => r.id == roomId)
        .firstOrNull;
    final area = _areaOf(roomId!);
    final summary = ref.watch(roomSummaryProvider(area));
    final ids = ref.watch(deviceIdsByRoomProvider)[area] ?? const <String>[];
    final devices = [for (final id in ids) ?ref.watch(deviceProvider(id))]
        .where((d) => !d.isAuxiliary && !d.kind.isRoutine)
        .toList();
    final media = devices
        .where(
          (d) =>
              d.kind == DeviceKind.mediaPlayer || d.kind == DeviceKind.speaker,
        )
        .firstOrNull;
    final cameras = devices.where((d) => d.kind == DeviceKind.camera).toList();
    // One card per physical device (its buttons, modes and sensors
    // together), not one per entity.
    final accessories = groupDevices([
      for (final d in devices)
        if (d.id != media?.id && d.kind != DeviceKind.camera) d,
    ]);
    final chosen = ref.watch(kioskColumnsDeviceProvider);
    final selected = !withDetail
        ? chosen
        : chosen != null &&
              (chosen.startsWith('group:') ||
                  devices.any((d) => d.id == chosen))
        ? chosen
        : _DetailColumn._fallback(devices);
    String n(double v, String unit) =>
        formatNumber(l10n.localeName, v, unit: unit);

    return ListView(
      key: ValueKey('kioskColumnsRoomView-$roomId'),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      children: [
        // The room's own photo (chosen on this tablet), when it has one.
        if (roomId case final id? when _areaOf(id) != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: RoomPhotoHeader(roomId: id, height: 200),
          ),
        // The room's name stays whole; its readings sit beside it when
        // there is room, and under it on a narrow panel.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 16,
          runSpacing: 4,
          children: [
            Text(
              roomId == kioskNoRoom ? l10n.roomNoRoom : room?.name ?? '',
              key: const Key('kioskColumnsRoomTitle'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (summary.humidity != null) ...[
                  Icon(
                    Icons.water_drop_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  CountUpText(
                    value: summary.humidity!,
                    format: (v) => n(v, '%'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(width: 14),
                ],
                if (summary.temperature != null) ...[
                  Icon(
                    Icons.thermostat,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  CountUpText(
                    value: summary.temperature!,
                    format: (v) => n(v, '°'),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            Text(l10n.kioskColumnsDevices, style: theme.textTheme.titleMedium),
            if (area != null && devices.where((d) => d.kind.isLight).length > 1)
              AllLightsButtons(roomId: area),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) {
            final columns = math.max(2, (c.maxWidth / 170).floor());
            final width = (c.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (i, g) in accessories.indexed)
                  SizedBox(
                    width: width,
                    // Taller with larger text: a two-line name is never cut.
                    height: math.max(
                      148,
                      64 + MediaQuery.textScalerOf(context).scale(70),
                    ),
                    // The room's cards arrive as a wave.
                    child: StaggeredEntrance(
                      index: i,
                      child: _AccessoryCard(
                        group: g,
                        selected:
                            g.key == selected ||
                            g.members.any((m) => m.id == selected),
                        roomName: room?.name,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (media != null) ...[
          const SizedBox(height: 16),
          SizedBox(height: 230, child: KioskMediaPanel(playerId: media.id)),
        ],
        if (cameras.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(l10n.camerasTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          for (final c in cameras) ...[
            _CameraCard(camera: c),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

/// A device in the room. One tap does the obvious thing: switches it on or
/// off (a sensor or anything without a switch shows its details instead);
/// the round info button shows its details on the right. Nothing hides
/// behind a long press. A switch shows progress on the icon while it runs,
/// and says what it did with an Undo, so a tap on the wrong card in passing
/// is harmless.
class _AccessoryCard extends ConsumerStatefulWidget {
  const _AccessoryCard({
    required this.group,
    required this.selected,
    this.roomName,
  });

  /// One entity, or all of one physical device (shown by its main entity).
  final DeviceBundle group;
  final bool selected;

  /// Left out of the name ("Living room – lamp" → "Lamp").
  final String? roomName;

  @override
  ConsumerState<_AccessoryCard> createState() => _AccessoryCardState();
}

class _AccessoryCardState extends ConsumerState<_AccessoryCard> {
  bool _busy = false;

  Future<void> _toggle(SmartHomeDevice d) async {
    if (_busy) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final service = ref.read(deviceCommandServiceProvider);
    final wasOn = d.state.isOn == true;
    final name = DevicePresentation.shortName(
      widget.group.name,
      widget.roomName,
    );
    setState(() => _busy = true);
    try {
      final done = await runDeviceCommand(
        context,
        ref,
        d,
        wasOn ? const TurnOff() : const TurnOn(),
      );
      if (!done || !mounted) return;
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              wasOn ? l10n.onNowTurnedOff(name) : l10n.kioskTurnedOn(name),
            ),
            // A safety net, not a question: it goes away by itself.
            persist: false,
            duration: const Duration(seconds: 10),
            action: SnackBarAction(
              key: const Key('kioskCardUndo'),
              label: l10n.undo,
              onPressed: () {
                final back = wasOn ? const TurnOn() : const TurnOff();
                // The card may be gone by now (another room): then
                // straight through the service.
                if (mounted) {
                  final now = ref.read(deviceProvider(d.id)) ?? d;
                  runDeviceCommand(context, ref, now, back);
                } else {
                  service?.execute(d, back).ignore();
                }
              },
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final selected = widget.selected;
    final roomName = widget.roomName;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final d = group.primary;
    final tone = DevicePresentation.tone(d);
    final on = tone == DeviceTone.active;
    final accent = DevicePresentation.swatch(context.deviceAccents, d);
    final iconBg = !d.available
        ? scheme.surfaceContainerHighest
        : on
        ? accent.icon
        : scheme.surfaceContainerHighest;
    final iconFg = on && d.available ? Colors.white : scheme.onSurfaceVariant;
    final quick = DevicePresentation.hasQuickToggle(d) && d.available;
    final status = !group.available
        ? l10n.stateUnavailable
        : DevicePresentation.status(l10n, d);
    void toggle() => _toggle(d);
    void showDetails() =>
        ref.read(kioskColumnsDeviceProvider.notifier).select(group.key);
    return Material(
      key: ValueKey('kioskColumnsDevice-${group.key}'),
      // As every card on the panel: white on linen, or the night card.
      color: scheme.surfaceContainerLow,
      elevation: selected ? 3 : 0,
      shadowColor: scheme.shadow.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.tileRadius),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      // Switching on, the device's colour spreads from the icon and
      // settles (the same moment as the phone's tile).
      child: SpreadWash(
        on: on,
        color: accent.container.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.22 : 0.45,
        ),
        origin: const Offset(40, 36),
        animate: kioskMotion(context, ref),
        // How bright the lamp is, how far the blind is down.
        child: DeviceStateLayer(
          device: d,
          swatch: accent,
          ink: scheme.onSurface,
          onPastel: false,
          // Centre of the icon disc (padding 16/12 + half of 48).
          origin: const Offset(40, 36),
          child: InkWell(
            onTap: quick ? toggle : showDetails,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      // Part of the card's tap (no target of its own). One
                      // physical device made of several parts (a sensor with
                      // temperature and humidity) wears a layers badge,
                      // named for long press and TalkBack, not a bare "2".
                      Badge(
                        isLabelVisible: group.isGroup,
                        backgroundColor: scheme.secondaryContainer,
                        textColor: scheme.onSecondaryContainer,
                        offset: const Offset(10, -6),
                        label: Tooltip(
                          message: l10n.kioskDeviceParts(group.members.length),
                          child: Semantics(
                            label: l10n.kioskDeviceParts(group.members.length),
                            excludeSemantics: true,
                            child: Row(
                              key: ValueKey('kioskColumnsParts-${group.key}'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.layers_outlined, size: 12),
                                const SizedBox(width: 2),
                                Text('${group.members.length}'),
                              ],
                            ),
                          ),
                        ),
                        child: Material(
                          key: ValueKey('kioskColumnsToggle-${d.id}'),
                          color: iconBg,
                          shape: const CircleBorder(),
                          child: SizedBox.square(
                            dimension: 48,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                LiveDeviceIcon(device: d, color: iconFg),
                                if (_busy)
                                  SizedBox.square(
                                    key: const Key('kioskCardBusy'),
                                    dimension: 46,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: on ? Colors.white : scheme.primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (d.state.raw == 'playing' && d.available)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: EqualizerBars(color: accent.icon),
                        ),
                      if (tone == DeviceTone.warning ||
                          tone == DeviceTone.critical)
                        Icon(
                          Icons.error_outline,
                          color: tone == DeviceTone.critical
                              ? context.statusColors.critical
                              : context.statusColors.warning,
                        ),
                      IconButton(
                        key: ValueKey('kioskColumnsInfo-${group.key}'),
                        tooltip: l10n.kioskDeviceDetails,
                        isSelected: selected,
                        onPressed: showDetails,
                        color: scheme.onSurfaceVariant,
                        selectedIcon: Icon(Icons.info, color: scheme.primary),
                        icon: const Icon(Icons.info_outline),
                      ),
                    ],
                  ),
                  // Name and state at the bottom; a long name gives up its
                  // second line rather than overflow the card.
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: Text(
                            DevicePresentation.shortName(group.name, roomName),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        // Read from across the room: body size, not small.
                        Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraCard extends StatelessWidget {
  const _CameraCard({required this.camera, this.aspectRatio = 16 / 9});

  final SmartHomeDevice camera;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black,
              child: CameraPicture(cameraId: camera.id, fit: BoxFit.cover),
            ),
            Positioned(
              left: 12,
              top: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    camera.name,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () =>
                      context.push(AppRoutes.device(camera.id, kiosk: true)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
