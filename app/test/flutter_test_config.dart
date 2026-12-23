import 'dart:async';

import 'package:open_smart_home/core/security/pin_hasher.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Widget tests run on a fake clock: another isolate would never answer.
  PinHasher.inBackground = false;
  await testMain();
}
