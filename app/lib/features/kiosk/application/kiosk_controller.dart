import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/security/pin_guard.dart';
import '../../../core/security/pin_hasher.dart';
import '../../../core/storage/app_preferences.dart';
import '../../authentication/application/session_controller.dart';
import '../data/kiosk_settings.dart';
import 'kiosk_people.dart';

export '../../../core/security/pin_guard.dart' show PinCheck;

class KioskSettingsController extends Notifier<KioskSettings> {
  @override
  KioskSettings build() => KioskSettings.fromJson(
    ref.watch(appPreferencesProvider).kioskSettingsJson,
  );

  Future<void> update(KioskSettings Function(KioskSettings) change) async {
    state = change(state);
    await ref.read(appPreferencesProvider).setKioskSettingsJson(state.toJson());
  }

  /// Returns `false` when [pin] is not 4–8 digits.
  Future<bool> setPin(String pin) async {
    if (!PinHasher.validPin.hasMatch(pin)) return false;
    final salt = PinHasher.newSalt();
    final hash = await PinHasher.hashAsync(pin, salt);
    await update((s) => s.copyWith(pinHash: hash, pinSalt: salt));
    return true;
  }

  Future<void> removePin() => update((s) => s.copyWith(clearPin: true));
}

final kioskSettingsProvider =
    NotifierProvider<KioskSettingsController, KioskSettings>(
      KioskSettingsController.new,
    );

/// Whether kiosk mode is active. While it is, the router keeps the user on
/// kiosk routes; leaving requires the PIN (if one is set).
class KioskSessionController extends Notifier<bool> {
  static final _log = AppLogger('Kiosk');

  late final _guard = PinGuard(
    ref.read(appPreferencesProvider),
    'kiosk.pinGuard',
    () => now(),
  );

  /// Injectable clock for tests.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  @override
  bool build() {
    // Signing out (or wiping data) always leaves kiosk mode.
    ref.listen(sessionControllerProvider, (previous, next) {
      if (previous?.value != null && next.value == null) state = false;
    });
    return ref.read(kioskSettingsProvider).startInKiosk;
  }

  void enter() {
    _log.info('Entering kiosk mode');
    state = true;
  }

  Duration? get remainingLockout => _guard.remaining;

  /// Checks the PIN and leaves kiosk mode when it matches.
  Future<PinCheck> tryExit(String pin) => _check(pin, exit: true);

  /// Checks the PIN (with the same lockout), e.g. before editing the
  /// layout, without leaving kiosk mode.
  Future<PinCheck> verifyPin(String pin) => _check(pin, exit: false);

  /// Before a critical action: the panel's PIN or a member's own PIN
  /// (same lockout). Also returns whose PIN it was, if a member's.
  Future<(PinCheck, String?)> verifyCriticalPin(String pin) async {
    if (remainingLockout != null) return (PinCheck.lockedOut, null);
    final person = await ref
        .read(kioskPeopleProvider.notifier)
        .personWithPin(pin);
    if (person != null) {
      await _guard.succeeded();
      return (PinCheck.accepted, person);
    }
    // Only the panel's own PIN from here (none set: only members' PINs).
    if (!ref.read(kioskSettingsProvider).hasPin) return (await _fail(), null);
    return (await _check(pin, exit: false), null);
  }

  Future<PinCheck> _check(String pin, {required bool exit}) async {
    if (remainingLockout != null) return PinCheck.lockedOut;
    final settings = ref.read(kioskSettingsProvider);
    final ok =
        !settings.hasPin ||
        await PinHasher.match(pin, [(settings.pinSalt!, settings.pinHash!)]) ==
            0;
    if (ok) {
      await _guard.succeeded();
      if (exit) {
        state = false;
        _log.info('Left kiosk mode');
      }
      return PinCheck.accepted;
    }
    return _fail();
  }

  Future<PinCheck> _fail() {
    _log.warning('Wrong kiosk PIN');
    return _guard.failed();
  }

  /// Leaves kiosk mode without a PIN — only for sign-out / data wipe.
  void forceExit() => state = false;
}

final kioskActiveProvider = NotifierProvider<KioskSessionController, bool>(
  KioskSessionController.new,
);

/// `true` while the kiosk screensaver covers the screen; cameras stop
/// refreshing then.
final kioskDimmedProvider = NotifierProvider<KioskDimmedController, bool>(
  KioskDimmedController.new,
);

class KioskDimmedController extends Notifier<bool> {
  @override
  bool build() {
    // Leaving the kiosk while idle must not leave the cameras stopped.
    ref.listen(kioskActiveProvider, (_, active) {
      if (!active) state = false;
    });
    return false;
  }

  // ignore: use_setters_to_change_properties
  void set(bool dimmed) => state = dimmed;
}

/// `true` while a critical alert waits for someone on the wall panel: the
/// screen goes to full brightness, whatever the night setting says.
final kioskAlarmingProvider = NotifierProvider<KioskAlarmingController, bool>(
  KioskAlarmingController.new,
);

class KioskAlarmingController extends Notifier<bool> {
  @override
  bool build() => false;

  // ignore: use_setters_to_change_properties
  void set(bool alarming) => state = alarming;
}

/// The navigator of the kiosk's own pages (see [dismissKioskPanels]).
final kioskNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>(
  (ref) => GlobalKey<NavigatorState>(debugLabel: 'kiosk'),
);

/// Closes every open dialog and sheet. Those lie above the kiosk's own
/// layers: an open one would hide an alarm, the doorbell's camera or the
/// idle screen.
void dismissKioskPanels(BuildContext context, WidgetRef ref) {
  bool page(Route<Object?> route) => route is! PopupRoute;
  Navigator.maybeOf(context, rootNavigator: true)?.popUntil(page);
  ref.read(kioskNavigatorKeyProvider).currentState?.popUntil(page);
}

/// Platform side effects of kiosk mode, behind an interface so widget tests
/// do not touch platform channels.
abstract interface class KioskPlatform {
  Future<void> enterFullscreen();
  Future<void> exitFullscreen();
  Future<void> keepScreenOn(bool on);

  /// Screen brightness for this app's window, 0…1; `null` = the system's.
  Future<void> setBrightness(double? level);

  /// One loud alarm tone (about a second) on the alarm volume.
  Future<void> alarmTone();
}

class DefaultKioskPlatform implements KioskPlatform {
  static final _log = AppLogger('KioskPlatform');

  @override
  Future<void> enterFullscreen() => _safe(
    'fullscreen',
    () => SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
  );

  @override
  Future<void> exitFullscreen() => _safe(
    'fullscreen',
    () => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
  );

  @override
  Future<void> keepScreenOn(bool on) =>
      _safe('wakelock', () => WakelockPlus.toggle(enable: on));

  static const _brightness = MethodChannel('org.opensmarthome/kiosk');

  @override
  Future<void> setBrightness(double? level) => _safe(
    'brightness',
    () => _brightness.invokeMethod<void>('set', {'level': level ?? -1.0}),
  );

  @override
  Future<void> alarmTone() =>
      _safe('alarm tone', () => _brightness.invokeMethod<void>('alarmTone'));

  // Unsupported platforms (e.g. web on plain HTTP has no Wake Lock API)
  // must not break kiosk mode.
  Future<void> _safe(String what, Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      _log.warning('$what not available on this platform', e.runtimeType);
    }
  }
}

final kioskPlatformProvider = Provider<KioskPlatform>(
  (ref) => DefaultKioskPlatform(),
);
