part of 'dashboard_screen.dart';

class DashboardSummaryRow extends ConsumerWidget {
  const DashboardSummaryRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(dashboardSummaryProvider);
    final power = s.powerDeviceId == null
        ? null
        : ref.watch(deviceProvider(s.powerDeviceId!));
    final locale = l10n.localeName;
    final colors = context.statusColors;

    // The home sentence above already says the weather outside, how many
    // lights are on and whether everything is closed, and critical alerts
    // have their own banner on top: tiles add only what it does not say,
    // or a way in (lights, what is open, power).
    return LayoutBuilder(
      builder: (context, constraints) {
        // Two equal columns on phones; natural widths on larger screens.
        final compact =
            WindowSize.fromWidth(constraints.maxWidth) == WindowSize.compact;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _SummaryWrap(
            fullWidth: compact ? constraints.maxWidth : null,
            children: [
              _SummaryCard(
                icon: Icons.thermostat,
                label: l10n.summaryTemperature,
                value: s.averageTemperature == null
                    ? null
                    : formatNumber(locale, s.averageTemperature!, unit: '°'),
              ),
              _SummaryCard(
                icon: Icons.water_drop_outlined,
                label: l10n.summaryHumidity,
                value: s.averageHumidity == null
                    ? null
                    : formatNumber(locale, s.averageHumidity!, unit: '%'),
              ),
              // While lights are on, the "on now" chip says how many and
              // opens the same sheet; with all of them off, this is the way
              // to turn them on.
              if (s.lightsTotal > 0 && s.lightsOn == 0)
                _SummaryCard(
                  key: const Key('summaryLights'),
                  icon: Icons.lightbulb_outline,
                  label: l10n.summaryLightsAll,
                  value: l10n.summaryLightsAllOff,
                  onTap: () => showAllLightsSheet(context),
                ),
              // "All closed" is in the sentence; open ones get a tile that
              // says which.
              if (s.openingIds.isNotEmpty)
                _SummaryCard(
                  key: const Key('summaryOpenings'),
                  icon: Icons.door_front_door_outlined,
                  label: l10n.summaryOpenings,
                  value: l10n.summaryOpeningsOpen(s.openingIds.length),
                  color: colors.warning,
                  onTap: () => _showDeviceList(
                    context,
                    title: l10n.summaryOpenings,
                    ids: s.openingIds,
                  ),
                ),
              if (power != null)
                _SummaryCard(
                  key: const Key('summaryPower'),
                  icon: Icons.bolt,
                  label: l10n.summaryPower,
                  value: DevicePresentation.sensorValue(l10n, power.state),
                  tooltip: power.name,
                  onTap: () => context.push(AppRoutes.energy),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A link to a secondary screen (energy, messages, more). On phones the
/// icon sits above the label so they fit in one row.
class _QuickLink extends StatelessWidget {
  const _QuickLink({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.vertical = false,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String label;
  final bool vertical;

  _QuickLink stacked() => _QuickLink(
    key: key,
    onPressed: onPressed,
    icon: icon,
    label: label,
    vertical: true,
  );

  @override
  Widget build(BuildContext context) {
    if (!vertical) {
      return FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      );
    }
    return FilledButton.tonal(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(icon),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

/// Lays out summary cards: two equal columns on phones, where an odd last
/// card takes the whole row; natural widths otherwise. With large text
/// (130 %+) phones get one card per row, so values stay whole and readable.
class _SummaryWrap extends StatelessWidget {
  const _SummaryWrap({required this.fullWidth, required this.children});

  /// The row width on phones; `null` on larger screens.
  final double? fullWidth;
  final List<_SummaryCard> children;

  @override
  Widget build(BuildContext context) {
    final full = fullWidth;
    if (full == null) {
      return Wrap(spacing: 12, runSpacing: 12, children: children);
    }
    if (MediaQuery.textScalerOf(context).scale(10) >= 13) {
      return Column(
        spacing: 12,
        children: [for (final c in children) c.withWidth(full)],
      );
    }
    // Pairs of equal height, so a label on two lines does not leave its
    // neighbour shorter.
    final half = (full - 12) / 2;
    return Column(
      spacing: 12,
      children: [
        for (var i = 0; i < children.length; i += 2)
          if (i + 1 < children.length)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  children[i].withWidth(half),
                  children[i + 1].withWidth(half),
                ],
              ),
            )
          else
            children[i].withWidth(full),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    super.key,
    this.onTap,
    this.width,
    required this.icon,
    required this.label,
    required this.value,
    this.color,
    this.tooltip,
  });

  final double? width;
  final IconData icon;
  final String label;

  /// `null` = no such data in this home.
  final String? value;

  /// A status colour (warning, critical); `null` = a neutral reading.
  final Color? color;
  final String? tooltip;

  /// Tiles that open something show a chevron; the others are plain
  /// readings and do not pretend to be buttons.
  final VoidCallback? onTap;

  _SummaryCard withWidth(double? width) => _SummaryCard(
    key: key,
    onTap: onTap,
    width: width,
    icon: icon,
    label: label,
    value: value,
    color: color,
    tooltip: tooltip,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    // Colour is kept for state: a neutral reading is not tinted like a
    // warning.
    final iconColor = color ?? scheme.onSurfaceVariant;
    final iconBackground =
        color?.withValues(alpha: 0.14) ?? scheme.surfaceContainerHighest;
    final card = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          // Bounded width so long labels wrap instead of overflowing.
          constraints: width != null
              ? BoxConstraints.tightFor(width: width)
              : const BoxConstraints(minWidth: 150, maxWidth: 220),
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 14, onTap == null ? 14 : 6, 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: iconColor),
                ),
                const SizedBox(width: 12),
                Flexible(
                  // A set width: the chevron goes to the edge.
                  fit: width == null ? FlexFit.loose : FlexFit.tight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      // A changed value rolls in from below rather than
                      // jumping.
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position:
                                Tween(
                                  begin: const Offset(0, 0.4),
                                  end: Offset.zero,
                                ).animate(
                                  CurvedAnimation(
                                    parent: animation,
                                    curve: Curves.easeOutCubic,
                                  ),
                                ),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, ?current],
                        ),
                        // A long value wraps rather than shrinking, so the
                        // user's text size is respected.
                        child: Text(
                          value ?? '—',
                          key: ValueKey(value),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          semanticsLabel: value ?? l10n.valueNotAvailable,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? card : Tooltip(message: tooltip, child: card);
  }
}

/// A short list of devices (what is open), each opening its detail.
Future<void> _showDeviceList(
  BuildContext context, {
  required String title,
  required Iterable<String> ids,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => Consumer(
    builder: (sheetContext, ref, _) {
      final l10n = sheetContext.l10n;
      final kiosk = ref.watch(kioskActiveProvider);
      return SafeArea(
        child: Column(
          key: const Key('deviceListSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                title,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final id in ids)
                    if (ref.watch(deviceProvider(id)) case final d?)
                      ListTile(
                        leading: Icon(DevicePresentation.icon(d)),
                        title: Text(d.name),
                        subtitle: Text(DevicePresentation.status(l10n, d)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          context.push(AppRoutes.device(id, kiosk: kiosk));
                        },
                      ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  ),
);

/// Whether every label fits on one line in [width] (button text style and
/// the user's text size).
bool _labelsFit(BuildContext context, List<String> labels, double width) {
  final style = Theme.of(context).textTheme.labelLarge;
  final scaler = MediaQuery.textScalerOf(context);
  for (final label in labels) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textScaler: scaler,
      maxLines: 1,
      textDirection: Directionality.of(context),
    )..layout();
    final fits = painter.width <= width;
    painter.dispose();
    if (!fits) return false;
  }
  return true;
}
