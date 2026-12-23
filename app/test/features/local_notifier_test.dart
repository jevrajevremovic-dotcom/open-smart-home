import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/features/alerts/alert_notifications.dart';

/// What the app really hands to Android's notification plugin.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  var broken = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls.clear();
    broken = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (broken) throw PlatformException(code: 'broken');
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'requestNotificationsPermission' => true,
        'getNotificationAppLaunchDetails' => {
          'notificationLaunchedApp': true,
          'notificationResponse': {
            'notificationId': 1,
            'notificationResponseType': 0,
            'payload': 'lock.front_door',
          },
        },
        _ => null,
      };
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  Map<Object?, Object?> android(MethodCall c) =>
      (c.arguments as Map)['platformSpecifics'] as Map;

  test('the tap that opened the app arrives; set up only once', () async {
    final n = LocalAlertNotifier();
    expect(n.supported, isTrue);
    final tap = n.taps.first;
    await n.initialize();
    await n.initialize();
    expect((await tap).payload, 'lock.front_door');
    expect(calls.where((c) => c.method == 'initialize'), hasLength(1));
    expect(await n.requestPermission(), isTrue);
  });

  test('an alert is loud, private and replaces itself', () async {
    final n = LocalAlertNotifier();
    await n.show('sensor.smoke', 'Dim', 'Otkriven');
    await n.show('sensor.smoke', 'Dim', 'Otkriven');
    await n.cancel('sensor.smoke');
    final shown = calls.where((c) => c.method == 'show').toList();
    expect(
      (shown[0].arguments as Map)['id'],
      (shown[1].arguments as Map)['id'],
    );
    expect(android(shown[0])['channelId'], 'critical_alerts');
    expect(android(shown[0])['importance'], Importance.max.value);
    expect(
      android(shown[0])['visibility'],
      NotificationVisibility.private.index,
      reason: 'the lock screen does not say what happened',
    );
    final cancel = calls.singleWhere((c) => c.method == 'cancel');
    expect((cancel.arguments as Map)['id'], (shown[0].arguments as Map)['id']);
  });

  test('messages have their own channel and at most three buttons', () async {
    final n = LocalAlertNotifier();
    await n.showMessage(
      'k',
      'Veš',
      'Gotovo',
      actions: [for (var i = 0; i < 5; i++) ('$i', 'Dugme $i')],
    );
    await n.showMessage('k2', null, 'Hitno', critical: true);
    final shown = calls.where((c) => c.method == 'show').toList();
    expect(android(shown[0])['channelId'], 'ha_messages');
    expect(android(shown[0])['actions'], hasLength(3));
    expect(android(shown[1])['channelId'], 'critical_alerts');
  });

  test('a failing plugin never reaches the caller', () async {
    broken = true;
    final n = LocalAlertNotifier();
    await n.initialize();
    await n.show('a', 'b', 'c');
    await n.showMessage('a', 'b', 'c');
    await n.cancel('a');
    expect(await n.requestPermission(), isFalse);
  });
}
