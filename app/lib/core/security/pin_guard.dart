import 'dart:math' as math;

import '../storage/app_preferences.dart';

/// Result of a PIN attempt.
enum PinCheck { accepted, wrong, lockedOut }

/// Counts wrong PINs and locks the PIN for a while after [maxAttempts],
/// longer each time (30 s, 1 min, 5 min, 15 min). Kept on the device, so
/// restarting the app does not give new tries.
class PinGuard {
  PinGuard(this._prefs, this._key, this._now);

  final AppPreferences _prefs;
  final String _key;
  final DateTime Function() _now;

  static const maxAttempts = 5;
  static const lockouts = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  static int _int(Object? v) => v is int && v > 0 ? v : 0;

  Map<String, Object?> get _saved => _prefs.readJson(_key) ?? const {};

  static Duration _lockout(int locks) =>
      lockouts[math.min(math.max(locks, 1), lockouts.length) - 1];

  /// How long the PIN stays locked; `null` when it can be tried.
  Duration? get remaining {
    final saved = _saved;
    final until = DateTime.tryParse('${saved['until']}');
    if (until == null) return null;
    final left = until.difference(_now());
    if (left <= Duration.zero) return null;
    // A clock set back must not lock the owner out for days.
    final most = _lockout(_int(saved['locks']));
    return left > most ? most : left;
  }

  Future<void> succeeded() async {
    if (_saved.isNotEmpty) await _prefs.writeJson(_key, null);
  }

  Future<PinCheck> failed() async {
    final saved = _saved;
    final failures = _int(saved['failures']) + 1;
    final locks = _int(saved['locks']);
    if (failures < maxAttempts) {
      await _prefs.writeJson(_key, {'failures': failures, 'locks': locks});
      return PinCheck.wrong;
    }
    await _prefs.writeJson(_key, {
      'failures': 0,
      'locks': locks + 1,
      'until': _now().add(_lockout(locks + 1)).toIso8601String(),
    });
    return PinCheck.lockedOut;
  }
}
