import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/l10n.dart';
import '../../../app/router/app_router.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/utils/value_list.dart';
import '../../../core/widgets/edge_fade.dart';
import '../../devices/application/device_command_service.dart';
import '../../devices/application/device_providers.dart';
import '../../devices/domain/device_command.dart';
import '../../devices/domain/device_kind.dart';
import '../../devices/domain/smart_home_device.dart';
import '../../devices/presentation/all_lights.dart';
import '../../devices/presentation/device_actions.dart';
import '../../devices/presentation/device_presentation.dart';
import '../../kiosk/application/kiosk_controller.dart';

/// Kinds that are "on" in a way worth turning off on the way out: not
/// sensors, locks or covers (those have their own checks).
bool _switchable(SmartHomeDevice d) => switch (d.kind) {
  DeviceKind.switchDevice ||
  DeviceKind.outlet ||
  DeviceKind.fan ||
  DeviceKind.airPurifier ||
  DeviceKind.humidifier ||
  DeviceKind.dehumidifier ||
  DeviceKind.climate ||
  DeviceKind.thermostat ||
  DeviceKind.mediaPlayer ||
  DeviceKind.speaker ||
  DeviceKind.television ||
  DeviceKind.vacuum ||
  DeviceKind.siren => true,
  _ => false,
};

/// What is on right now: the number of lights, and every other device
/// that is on (ids, by name).
final onNowProvider = Provider<({int lights, ValueList<String> others})>((ref) {
  final visible = ref.watch(visibleDeviceIdsProvider);
  return ref.watch(
    homeSnapshotProvider.select((s) {
      var lights = 0;
      final others = <String>[];
      for (final id in visible) {
        final d = s.devices[id];
        if (d == null || !d.available || d.state.isOn != true) continue;
        if (d.kind.isLight) {
          lights++;
        } else if (_switchable(d)) {
          others.add(id);
        }
      }
      return (lights: lights, others: ValueList(others));
    }),
  );
});

/// Reports what was turned off, with an Undo that turns it back on.
typedef _Said = void Function(String text, {Future<void> Function()? undo});

/// A row of chips: what is on now. A tap opens it; the power button at the
/// end of each chip (or a long press) turns it off, with Undo in the snack
/// bar. Nothing on: nothing shown.
class OnNowStrip extends ConsumerWidget {
  const OnNowStrip({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(onNowProvider);
    if (now.lights == 0 && now.others.isEmpty) return const SizedBox.shrink();
    final messenger = ScaffoldMessenger.maybeOf(context);
    void said(String text, {Future<void> Function()? undo}) => messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          // Undo is a safety net, not a question: it goes away by itself.
          persist: false,
          duration: const Duration(seconds: 10),
          action: undo == null
              ? null
              : SnackBarAction(
                  key: const Key('onNowUndo'),
                  label: l10n.undo,
                  onPressed: () async {
                    try {
                      await undo();
                    } on AppFailure catch (e) {
                      messenger.showSnackBar(
                        SnackBar(content: Text(failureMessage(l10n, e))),
                      );
                    }
                  },
                ),
        ),
      );

    Future<void> lightsOff() async {
      unawaited(HapticFeedback.mediumImpact());
      final service = ref.read(deviceCommandServiceProvider);
      // Exactly the lights that were on, so Undo does not light up rooms
      // that were dark.
      final wereOn = [
        for (final d in ref.read(homeSnapshotProvider).devices.values)
          if (d.kind.isLight &&
              !d.isAuxiliary &&
              d.available &&
              d.state.isOn == true)
            d,
      ];
      await setAllLights(context, ref, on: false, wholeHome: true);
      said(
        l10n.onNowLightsOff,
        undo: service == null
            ? null
            : () => service.setLights(wereOn, on: true),
      );
    }

    return Padding(
      padding: padding,
      child: Semantics(
        container: true,
        label: l10n.onNowTitle,
        child: EdgeFade(
          child: SingleChildScrollView(
            key: const Key('onNowStrip'),
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                if (now.lights > 0)
                  _OnChip(
                    key: const Key('onNowLights'),
                    offKey: const Key('onNowLightsOff'),
                    icon: Icons.lightbulb,
                    label: l10n.onNowLights(now.lights),
                    offTooltip: l10n.onNowTurnOff(l10n.onNowLights(now.lights)),
                    swatch: context.deviceAccents.of(DeviceAccent.light),
                    onTap: () => showAllLightsSheet(context),
                    onOff: lightsOff,
                  ),
                for (final id in now.others) _DeviceChip(id: id, said: said),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeviceChip extends ConsumerWidget {
  const _DeviceChip({required this.id, required this.said});

  final String id;
  final _Said said;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(deviceProvider(id));
    if (d == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return _OnChip(
      key: ValueKey('onNow-$id'),
      offKey: ValueKey('onNowOff-$id'),
      icon: DevicePresentation.icon(d),
      label: d.name,
      offTooltip: l10n.onNowTurnOff(d.name),
      swatch: DevicePresentation.swatch(context.deviceAccents, d),
      onTap: () => context.push(
        AppRoutes.device(id, kiosk: ref.read(kioskActiveProvider)),
      ),
      onOff: () async {
        unawaited(HapticFeedback.mediumImpact());
        final service = ref.read(deviceCommandServiceProvider);
        final ok = await runDeviceCommand(context, ref, d, const TurnOff());
        if (ok) {
          said(
            l10n.onNowTurnedOff(d.name),
            undo: service == null
                ? null
                : () => service.execute(d, const TurnOn()),
          );
        }
      },
    );
  }
}

/// One chip: the device (tap opens it) and a power button that turns it
/// off. Long press on the chip does the same, for those who know. While
/// the command is on its way the button shows progress and ignores more
/// taps, so a slow network does not get the command twice.
class _OnChip extends StatefulWidget {
  const _OnChip({
    super.key,
    required this.offKey,
    required this.icon,
    required this.label,
    required this.offTooltip,
    required this.swatch,
    required this.onTap,
    required this.onOff,
  });

  final Key offKey;
  final IconData icon;
  final String label;
  final String offTooltip;
  final AccentSwatch swatch;
  final VoidCallback onTap;
  final Future<void> Function() onOff;

  @override
  State<_OnChip> createState() => _OnChipState();
}

class _OnChipState extends State<_OnChip> {
  bool _busy = false;

  Future<void> _off() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onOff();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final swatch = widget.swatch;
    return Material(
      color: swatch.container,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        // A full 48 dp touch target for both parts of the chip.
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              onLongPressHint: l10n.onNowHint,
              child: InkWell(
                onTap: widget.onTap,
                onLongPress: _busy ? null : _off,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      Icon(widget.icon, size: 18, color: swatch.onContainer),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: swatch.onContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              key: widget.offKey,
              tooltip: widget.offTooltip,
              onPressed: _busy ? null : _off,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.only(right: 4),
              iconSize: 20,
              color: swatch.onContainer,
              disabledColor: swatch.onContainer,
              icon: _busy
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: swatch.onContainer,
                      ),
                    )
                  : const Icon(Icons.power_settings_new),
            ),
          ],
        ),
      ),
    );
  }
}
