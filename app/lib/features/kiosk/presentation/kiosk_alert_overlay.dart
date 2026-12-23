import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/l10n.dart';
import '../../../app/router/app_router.dart';
import '../../../core/utils/value_list.dart';
import '../../assist/application/voice_providers.dart';
import '../../dashboard/application/home_summaries.dart';
import '../../devices/application/device_providers.dart';
import '../../devices/domain/device_kind.dart';
import '../../devices/domain/smart_home_device.dart';
import '../../devices/presentation/device_presentation.dart';
import '../application/kiosk_controller.dart';

/// Covers the whole kiosk when something needs attention now: smoke, CO,
/// water, a triggered alarm, a jammed lock (red, with a tone and a spoken
/// warning until confirmed), or a door or window open for too long
/// (amber). "Got it" leaves a red bar until the danger clears; after
/// [remindAfter] the alert comes back if it has not.
class KioskAlertOverlay extends ConsumerStatefulWidget {
  const KioskAlertOverlay({super.key, required this.child});

  static const remindAfter = Duration(minutes: 10);

  final Widget child;

  @override
  ConsumerState<KioskAlertOverlay> createState() => _KioskAlertOverlayState();
}

class _KioskAlertOverlayState extends ConsumerState<KioskAlertOverlay> {
  /// Acknowledged alerts and when, until they clear.
  final Map<String, DateTime> _seen = {};

  /// Alerts that already took over (and woke) the screen.
  final Set<String> _announced = {};
  Timer? _tick;

  /// Every [_soundEvery] while a critical alert waits.
  Timer? _sound;
  static const _soundEvery = Duration(seconds: 3);
  int _soundStep = 0;
  List<SmartHomeDevice> _waiting = const [];

  @override
  void initState() {
    super.initState();
    // "Open too long" becomes true with time alone.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _sound?.cancel();
    super.dispose();
  }

  /// Critical and open-too-long devices, seen or not.
  (List<SmartHomeDevice>, List<SmartHomeDevice>) _active() {
    final settings = ref.watch(kioskSettingsProvider);
    if (!settings.alertOverlay || !ref.watch(kioskActiveProvider)) {
      return const ([], []);
    }
    // Only the devices that matter here: other changes do not rebuild.
    final candidates = ref.watch(
      homeSnapshotProvider.select(
        (s) => ValueList([
          for (final d in s.devices.values)
            if (!d.isAuxiliary && (isCriticalAlert(d) || isOpening(d))) d,
        ]),
      ),
    );
    final now = clock.now();
    final limit = Duration(minutes: settings.openAlertMinutes);
    return (
      candidates.where(isCriticalAlert).toList(),
      [
        for (final d in candidates)
          if (!isCriticalAlert(d) &&
              settings.openAlertMinutes > 0 &&
              d.metadata.lastChanged != null &&
              now.difference(d.metadata.lastChanged!) >= limit)
            d,
      ],
    );
  }

  /// After a frame: the critical alerts still waiting for someone.
  void _sync(List<SmartHomeDevice> waiting, List<SmartHomeDevice> open) {
    _waiting = waiting;
    if (ref.read(kioskAlarmingProvider) != waiting.isNotEmpty) {
      ref.read(kioskAlarmingProvider.notifier).set(waiting.isNotEmpty);
    }
    final fresh = waiting.where((d) => !_announced.contains(d.id)).toList();
    if ([...fresh, ...open].any((d) => _announced.add(d.id))) _wake();
    _announced.addAll(fresh.map((d) => d.id));
    if (waiting.isEmpty) {
      _sound?.cancel();
      _sound = null;
      return;
    }
    if (fresh.isEmpty) return;
    // An open dialog would hide it.
    dismissKioskPanels(context, ref);
    FocusManager.instance.primaryFocus?.unfocus();
    _say(fresh);
    _sound?.cancel();
    _sound = null;
    _soundStep = 0;
    if (ref.read(kioskSettingsProvider).alertSound) {
      _sound = Timer.periodic(_soundEvery, (_) => _soundTick());
    }
  }

  /// A round is 18 s: the spoken warning, a pause to hear it, four tones.
  void _soundTick() {
    if (!mounted) return;
    _soundStep = (_soundStep + 1) % 6;
    if (_soundStep == 0) return _say(_waiting);
    if (_soundStep >= 2) {
      unawaited(ref.read(kioskPlatformProvider).alarmTone());
    }
  }

  void _wake() {
    if (ref.read(kioskDimmedProvider)) {
      ref.read(kioskDimmedProvider.notifier).set(false);
    }
  }

  void _say(List<SmartHomeDevice> devices) {
    final speech = ref.read(speechOutputProvider);
    if (!speech.supported) return;
    final l10n = context.l10n;
    for (final d in devices) {
      unawaited(
        speech
            .speak(
              l10n.kioskAlertSpeech(d.name, DevicePresentation.status(l10n, d)),
              languageTag: l10n.localeName,
            )
            .catchError((Object _) => false),
      );
    }
  }

  void _confirm(String id) => setState(() => _seen[id] = clock.now());

  @override
  Widget build(BuildContext context) {
    final (critical, open) = _active();
    final now = clock.now();
    final active = {
      for (final d in [...critical, ...open]) d.id,
    };
    // Cleared alerts may come back later, and a danger that lasts returns
    // (a jammed lock is no danger: its bar is enough).
    _seen.removeWhere(
      (id, at) =>
          !active.contains(id) ||
          (now.difference(at) >= KioskAlertOverlay.remindAfter &&
              critical.any((d) => d.id == id && d.kind != DeviceKind.lock)),
    );
    _announced.removeWhere((id) => !active.contains(id));
    final waiting = critical.where((d) => !_seen.containsKey(d.id)).toList();
    final confirmed = critical.where((d) => _seen.containsKey(d.id)).toList();
    _announced.removeAll(confirmed.map((d) => d.id));
    final alerts = [
      for (final d in waiting) (d, true),
      for (final d in open)
        if (!_seen.containsKey(d.id)) (d, false),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _sync(waiting, [
        for (final (d, critical) in alerts)
          if (!critical) d,
      ]);
    });
    return Stack(
      children: [
        Column(
          children: [
            if (confirmed.isNotEmpty) _DangerBar(devices: confirmed),
            Expanded(
              key: const ValueKey('kioskAlertChild'),
              child: MediaQuery.removePadding(
                context: context,
                removeTop: confirmed.isNotEmpty,
                child: widget.child,
              ),
            ),
          ],
        ),
        if (alerts.isNotEmpty)
          Positioned.fill(
            child: _AlertScreen(
              device: alerts.first.$1,
              critical: alerts.first.$2,
              more: alerts.length - 1,
              onSeen: () => _confirm(alerts.first.$1.id),
            ),
          ),
      ],
    );
  }
}

const _dangerRed = Color(0xFFB3261E);

/// Someone confirmed the alert, but the danger is still there.
class _DangerBar extends StatelessWidget {
  const _DangerBar({required this.devices});

  final List<SmartHomeDevice> devices;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700);
    return Material(
      key: const Key('kioskDangerBar'),
      color: _dangerRed,
      child: InkWell(
        onTap: () => unawaited(
          context.push(AppRoutes.device(devices.first.id, kiosk: true)),
        ),
        child: SafeArea(
          bottom: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.warning_rounded, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      [
                        for (final d in devices)
                          '${d.name}: ${DevicePresentation.status(l10n, d)}',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AlertScreen extends ConsumerWidget {
  const _AlertScreen({
    required this.device,
    required this.critical,
    required this.more,
    required this.onSeen,
  });

  final SmartHomeDevice device;
  final bool critical;
  final int more;
  final VoidCallback onSeen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final bg = critical ? _dangerRed : const Color(0xFFB86E00);
    final rooms = ref.watch(roomsProvider);
    final room = rooms
        .where((r) => r.id == device.roomId)
        .map((r) => r.name)
        .firstOrNull;
    final changed = device.metadata.lastChanged;
    final minutes = changed == null
        ? null
        : clock.now().difference(changed).inMinutes;
    final status = critical || minutes == null
        ? DevicePresentation.status(l10n, device)
        : l10n.kioskAlertOpenFor(minutes);
    const white = Colors.white;
    return Material(
      key: Key(critical ? 'kioskAlertCritical' : 'kioskAlertOpen'),
      color: bg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      critical
                          ? Icons.warning_rounded
                          : DevicePresentation.icon(device),
                      size: 120,
                      color: white,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      device.name,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [?room, status].join(' · '),
                      key: const Key('kioskAlertStatus'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: white.withValues(alpha: 0.9),
                      ),
                    ),
                    if (more > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        l10n.kioskAlertMore(more),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                    Wrap(
                      spacing: 16,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          key: const Key('kioskAlertSeen'),
                          style: FilledButton.styleFrom(
                            backgroundColor: white,
                            foregroundColor: bg,
                            minimumSize: const Size(220, 64),
                            textStyle: theme.textTheme.titleLarge,
                          ),
                          onPressed: onSeen,
                          icon: const Icon(Icons.check_rounded),
                          label: Text(l10n.kioskAlertAck),
                        ),
                        OutlinedButton.icon(
                          key: const Key('kioskAlertDevice'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: white,
                            side: const BorderSide(color: white, width: 2),
                            minimumSize: const Size(220, 64),
                            textStyle: theme.textTheme.titleLarge,
                          ),
                          onPressed: () {
                            onSeen();
                            unawaited(
                              context.push(
                                AppRoutes.device(device.id, kiosk: true),
                              ),
                            );
                          },
                          icon: const Icon(Icons.open_in_new_rounded),
                          label: Text(l10n.kioskAlertShow),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
