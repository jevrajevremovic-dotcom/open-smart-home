part of 'kiosk_columns.dart';

// ---------------------------------------------------------------------------
// Left: home, tools, people, search (Assist), scenes, rooms
// ---------------------------------------------------------------------------

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.roomId});

  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title =
        ref.watch(homeSnapshotProvider.select((s) => s.locationName)) ??
        ref.watch(serverConfigProvider).value?.locationName ??
        Brand.name(l10n);
    final rooms = ref.watch(roomsProvider);
    // Only the scenes themselves: not rebuilt by every sensor.
    final scenes = [
      for (final id
          in ref
              .watch(dashboardSummaryProvider.select((s) => s.sceneIds))
              .take(8))
        ?ref.watch(deviceProvider(id)),
    ];
    final alarm = ref.watch(kioskAlarmProvider);
    final messages = ref.watch(familyMessagesProvider.select((m) => m.length));

    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final tools = [
      _ToolTile(
        key: const Key('kioskTimer'),
        icon: Icons.timer_outlined,
        label: l10n.timerTitle,
        onTap: () => showTimerPicker(context, ref),
      ),
      if (alarm != null)
        _ToolTile(
          key: const Key('kioskAlarm'),
          icon:
              alarm.state.alarmState == AlarmState.disarmed ||
                  alarm.state.alarmState == null
              ? Icons.shield_outlined
              : Icons.shield,
          label: l10n.kioskToolAlarm,
          tooltip: DevicePresentation.status(l10n, alarm),
          onTap: () => showKioskAlarm(context),
        ),
      _ToolTile(
        key: const Key('kioskLeaving'),
        icon: Icons.directions_walk,
        label: l10n.kioskLeaving,
        onTap: () => showKioskLeaving(context),
      ),
      _ToolTile(
        key: const Key('kioskMessages'),
        icon: Icons.forum_outlined,
        label: l10n.familyMessages,
        badge: messages,
        onTap: () => showFamilyMessages(context),
      ),
      _ToolTile(
        key: const Key('kioskExtras'),
        icon: Icons.apps,
        label: l10n.extrasTitle,
        onTap: () => showExtras(context),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            key: const Key('kioskColumnsLeft'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  // For whoever looks after the panel: quiet, behind a PIN.
                  IconButton(
                    key: const Key('kioskExit'),
                    tooltip: l10n.kioskExit,
                    onPressed: () async {
                      if (await showKioskExitDialog(context, ref) &&
                          context.mounted) {
                        context.go(AppRoutes.home);
                      }
                    },
                    icon: Icon(
                      Icons.lock_outline,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Who is at the panel: their greeting and quick controls; tapping
              // again (or a while untouched) goes back to everyone.
              Wrap(
                spacing: 4,
                runSpacing: 8,
                children: [
                  for (final id in ref.watch(peopleIdsProvider).take(6))
                    _PersonButton(personId: id),
                ],
              ),
              const SizedBox(height: 12),
              // The rooms come first: what the panel is used for most.
              _HomeRow(selected: roomId == null),
              for (final r in rooms)
                _RoomRow(
                  key: ValueKey('kioskColumnsRoom-${r.id}'),
                  roomId: r.id,
                  name: r.name,
                  icon: r.icon,
                  selected: r.id == roomId,
                ),
              // Devices Home Assistant has in no area: still reachable.
              if ((ref.watch(deviceIdsByRoomProvider)[null] ?? const [])
                  .isNotEmpty)
                _RoomRow(
                  key: const ValueKey('kioskColumnsRoom-none'),
                  roomId: kioskNoRoom,
                  name: l10n.roomNoRoom,
                  icon: null,
                  selected: roomId == kioskNoRoom,
                ),
              const SizedBox(height: 16),
              _ToolGrid(tools: tools),
              if (scenes.isNotEmpty) ...[
                label(l10n.scenesTitle),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final s in scenes) _ScenePill(scene: s)],
                ),
              ],
            ],
          ),
        ),
        // Always in reach, however many rooms there are.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: const Key('kioskAssist'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => showAssist(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                child: Row(
                  children: [
                    Icon(Icons.search, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.kioskAssistShort,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('kioskAssistMic'),
                      tooltip: l10n.assistMic,
                      onPressed: () => showAssist(context, listen: true),
                      icon: Icon(
                        Icons.mic_none,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The tools with their names, in rows of about three; a last row with
/// fewer shares the width, so none stands alone beside a gap.
class _ToolGrid extends StatelessWidget {
  const _ToolGrid({required this.tools});

  final List<Widget> tools;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const gap = 8.0;
      final perRow = largeText(context) || c.maxWidth < 220 ? 2 : 3;
      final rows = (tools.length / perRow).ceil();
      // 5 → 3 + 2, 4 → 2 + 2, 7 → 3 + 2 + 2.
      final counts = [
        for (var r = 0; r < rows; r++) (tools.length + rows - 1 - r) ~/ rows,
      ];
      var next = 0;
      return Column(
        spacing: gap,
        children: [
          for (final n in counts)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  for (var k = 0; k < n; k++) Expanded(child: tools[next++]),
                ],
              ),
            ),
        ],
      );
    },
  );
}

/// A member of the household: their face and first name.
class _PersonButton extends ConsumerWidget {
  const _PersonButton({required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chosen = ref.watch(kioskUserProvider) == personId;
    final name = ref.watch(deviceProvider(personId).select((d) => d?.name));
    return Semantics(
      button: true,
      selected: chosen,
      label: name == null ? null : context.l10n.kioskPersonButton(name),
      child: InkWell(
        key: ValueKey('kioskPerson-$personId'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => ref.read(kioskUserProvider.notifier).toggle(personId),
        child: SizedBox(
          width: largeText(context) ? 112 : 72,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: chosen ? scheme.primary : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: PersonAvatar(personId: personId, size: 44),
              ),
              const SizedBox(height: 2),
              // Said already by the button's label.
              ExcludeSemantics(
                child: Text(
                  name == null ? '' : firstName(name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: chosen ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: chosen ? FontWeight.w700 : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Ana Petrović" → "Ana".
String firstName(String name) => name.trim().split(RegExp(r'\s+')).first;

/// A tool in the left column: icon with its name under it, big enough to
/// read and hit from across the room.
class _ToolTile extends StatelessWidget {
  const _ToolTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// More than the label says (the alarm's state).
  final String? tooltip;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final glyph = Icon(icon, color: scheme.primary, size: 26);
    final tile = Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (badge > 0)
                  Badge.count(count: badge, child: glyph)
                else
                  glyph,
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? tile : Tooltip(message: tooltip, child: tile);
  }
}

/// A scene in its own colours, with its name beside it.
class _ScenePill extends ConsumerWidget {
  const _ScenePill({required this.scene});

  final SmartHomeDevice scene;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Material(
      key: ValueKey('kioskColumnsScene-${scene.id}'),
      color: theme.colorScheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => runDeviceCommand(context, ref, scene, const Activate()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SceneSwatch(
                sceneId: scene.id,
                icon: DevicePresentation.icon(scene),
                size: 40,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  scene.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Home": back to the overview.
class _HomeRow extends ConsumerWidget {
  const _HomeRow({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        key: const Key('kioskColumnsHome'),
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            ref.read(kioskColumnsRoomProvider.notifier).select(null);
            ref.read(kioskColumnsDeviceProvider.notifier).select(null);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(
                  Icons.home_outlined,
                  color: selected ? fg : scheme.primary,
                ),
                const SizedBox(width: 14),
                Text(
                  l10n.navHome,
                  style: theme.textTheme.titleMedium?.copyWith(color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomRow extends ConsumerWidget {
  const _RoomRow({
    super.key,
    required this.roomId,
    required this.name,
    required this.icon,
    required this.selected,
  });

  final String roomId;
  final String name;
  final String? icon;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = ref.watch(roomSummaryProvider(_areaOf(roomId)));
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    final look = roomLookOf(ref, _areaOf(roomId), icon, name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            ref.read(kioskColumnsRoomProvider.notifier).select(roomId);
            ref.read(kioskColumnsDeviceProvider.notifier).select(null);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(look.icon, color: selected ? fg : look.color),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(color: fg),
                  ),
                ),
                if (summary.lightsOn > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.lightbulb,
                      size: 18,
                      semanticLabel: context.l10n.onNowLights(summary.lightsOn),
                      color: selected
                          ? fg
                          : context.deviceAccents.of(DeviceAccent.light).icon,
                    ),
                  ),
                if (summary.alertCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Tooltip(
                      message: context.l10n.kioskRoomAlert,
                      child: Icon(
                        Icons.error,
                        size: 20,
                        semanticLabel: context.l10n.kioskRoomAlert,
                        color: selected ? fg : context.statusColors.critical,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
