import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the app's picture out of the list of recent apps while the app
/// lock is on: a locked home should not be readable there. Android 13+
/// hides only that picture; older versions can only block screenshots too.
class RecentsPrivacy {
  static const _channel = MethodChannel('org.opensmarthome/app_lock');

  Future<void> hide({required bool on}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('hideInRecents', on);
    } on MissingPluginException {
      // Tests and older builds.
    } on PlatformException {
      // The lock itself does not depend on it.
    }
  }
}

final recentsPrivacyProvider = Provider<RecentsPrivacy>(
  (ref) => RecentsPrivacy(),
);
