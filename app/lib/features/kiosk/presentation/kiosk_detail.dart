part of 'kiosk_columns.dart';

// ---------------------------------------------------------------------------
// Right: the chosen device, this week's energy
// ---------------------------------------------------------------------------

class _DetailColumn extends ConsumerWidget {
  const _DetailColumn({required this.roomId});

  final String? roomId;

  /// The room's climate device, else a light, else any device.
  static String? _fallback(List<SmartHomeDevice> devices) {
    for (final pick in [
      (SmartHomeDevice d) =>
          d.kind == DeviceKind.climate || d.kind == DeviceKind.thermostat,
      (SmartHomeDevice d) => d.kind.isLight,
      (SmartHomeDevice d) => d.kind != DeviceKind.camera,
    ]) {
      final d = devices.where(pick).firstOrNull;
      if (d != null) return d.id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // On the home overview: the home's thermostat.
    final thermostat = ref.watch(kioskThermostatIdProvider);
    final ids = roomId == null
        ? [?thermostat]
        : ref.watch(deviceIdsByRoomProvider)[_areaOf(roomId!)] ??
              const <String>[];
    final devices = [for (final id in ids) ?ref.watch(deviceProvider(id))]
        .where((d) => !d.isAuxiliary && !d.kind.isRoutine)
        .toList();
    final chosen = ref.watch(kioskColumnsDeviceProvider);
    // A whole physical device chosen in the middle.
    if (chosen != null && chosen.startsWith('group:')) {
      final bundle = groupDevices(devices)
          .where((b) => b.key == chosen)
          .firstOrNull;
      if (bundle != null) {
        return ListView(
          key: const Key('kioskColumnsDetail'),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [KioskBundleDetail(bundle: bundle)],
        );
      }
    }
    final id = devices.any((d) => d.id == chosen) ? chosen : _fallback(devices);
    final d = id == null ? null : ref.watch(deviceProvider(id));
    final climate =
        d != null &&
        (d.kind == DeviceKind.climate || d.kind == DeviceKind.thermostat);
    final overview = roomId == null;
    final history = d == null
        ? null
        : d.kind.isSensor || d.state.numericValue != null
        ? d
        : overview
        ? null
        : climate
        ? devices
                  .where((x) => x.kind == DeviceKind.temperatureSensor)
                  .firstOrNull ??
              d
        : d;
    // Home overview: the devices chosen to keep at hand come first; while
    // none are chosen, the thermostat leads and the invitation follows.
    final quickFirst =
        overview && ref.watch(kioskQuickControlsProvider).isNotEmpty;

    return ListView(
      key: const Key('kioskColumnsDetail'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        if (quickFirst) ...[
          const KioskQuickControls(),
          const SizedBox(height: 24),
        ],
        if (d != null) ...[
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: context.deviceAccents
                    .of(DevicePresentation.accent(d))
                    .icon,
                child: Icon(DevicePresentation.icon(d), color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.name,
                      key: const Key('kioskColumnsDetailName'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      DevicePresentation.status(l10n, d),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.kioskOpenDevice,
                onPressed: () =>
                    context.push(AppRoutes.device(d.id, kiosk: true)),
                icon: const Icon(Icons.open_in_full),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (climate)
            SizedBox(height: 340, child: KioskThermostatPanel(deviceId: d.id))
          else
            for (final w in deviceControlsFor(d)) CardChips(child: w),
          // The last day (or week) as a chart: for a room's heating the
          // room's own temperature says more than "heating, off".
          if (history != null) ...[
            const SizedBox(height: 16),
            DeviceHistorySection(
              key: ValueKey('kioskColumnsHistory-${history.id}'),
              device: history,
            ),
          ],
          const SizedBox(height: 20),
        ],
        if (overview && !quickFirst) ...[
          const KioskQuickControls(),
          const SizedBox(height: 24),
        ],
        // The week's energy belongs to the home, not to one device.
        if (overview) const _WeekEnergyCard(),
      ],
    );
  }
}

class _WeekEnergyCard extends ConsumerWidget {
  const _WeekEnergyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final report = ref.watch(_weekEnergyProvider).value;
    if (report == null || report.buckets.isEmpty) {
      return const SizedBox.shrink();
    }
    final values = [for (final b in report.buckets) b.consumption ?? 0];
    final top = values.fold<double>(0, math.max);
    final today = DateUtils.dateOnly(clock.now());
    return Card(
      key: const Key('kioskColumnsWeek'),
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.energyWeek,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 110,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, b) in report.buckets.indexed)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: top <= 0
                                    ? 0.02
                                    : math.max(0.02, values[i] / top),
                                child: Container(
                                  width: 10,
                                  decoration: BoxDecoration(
                                    color: DateUtils.isSameDay(b.start, today)
                                        ? scheme.primary
                                        : scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            DateFormat.E(l10n.localeName)
                                .format(b.start)
                                .substring(0, 1)
                                .toUpperCase(),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: DateUtils.isSameDay(b.start, today)
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (report.consumption != null)
              CountUpText(
                value: report.consumption!,
                format: (v) => formatKwh(l10n.localeName, v),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
