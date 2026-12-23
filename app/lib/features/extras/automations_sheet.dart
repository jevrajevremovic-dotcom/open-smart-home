import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/l10n.dart';
import '../../app/router/app_router.dart';
import '../devices/application/device_providers.dart';
import '../devices/domain/device_kind.dart';
import '../devices/presentation/device_presentation.dart';
import '../kiosk/application/kiosk_controller.dart';

/// The home's automations, latest run first: on the wall panel they live
/// under "More" rather than in the column of rooms.
Future<void> showAutomations(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _AutomationsSheet(),
    );

class _AutomationsSheet extends ConsumerWidget {
  const _AutomationsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final kiosk = ref.watch(kioskActiveProvider);
    final automations =
        ref
            .watch(homeSnapshotProvider.select((s) => s.devices))
            .values
            .where((d) => d.kind == DeviceKind.automation && !d.isAuxiliary)
            .toList()
          ..sort(
            (a, b) => (b.state.lastTriggered ?? DateTime(0)).compareTo(
              a.state.lastTriggered ?? DateTime(0),
            ),
          );
    final now = clock.now();
    return Column(
      key: const Key('automationsSheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(l10n.automationsTitle, style: theme.textTheme.titleLarge),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              for (final a in automations)
                ListTile(
                  key: ValueKey('automation-${a.id}'),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(
                    Icons.schedule,
                    color: a.state.isOn == true
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                  title: Text(a.name),
                  subtitle: Text(
                    [
                      a.state.isOn == true ? l10n.stateOn : l10n.stateOff,
                      if (a.state.lastTriggered case final last?)
                        DevicePresentation.relativeTime(l10n, last, now),
                    ].join(' · '),
                  ),
                  onTap: () {
                    // The sheet is gone after the pop: push from the router.
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.push(AppRoutes.device(a.id, kiosk: kiosk));
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
