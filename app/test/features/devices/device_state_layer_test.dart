import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/theme/app_theme.dart';
import 'package:open_smart_home/features/devices/domain/device_kind.dart';
import 'package:open_smart_home/features/devices/domain/smart_home_device.dart';
import 'package:open_smart_home/features/devices/presentation/device_state_layer.dart';

SmartHomeDevice device(
  DeviceKind kind,
  DeviceState state, {
  bool available = true,
}) => SmartHomeDevice(
  id: 'x.y',
  sourceId: 'x.y',
  name: 'x',
  kind: kind,
  available: available,
  capabilities: const {},
  state: state,
);

DeviceStateLayer layer(SmartHomeDevice d, {double? brightness}) =>
    DeviceStateLayer(
      device: d,
      swatch: DeviceAccents.light.of(DeviceAccent.light),
      ink: Colors.black,
      origin: Offset.zero,
      brightness: brightness,
      child: const SizedBox(),
    );

void main() {
  test('a lamp glows as bright as it is; off fades to nothing', () {
    final dim = device(
      DeviceKind.dimmableLight,
      const DeviceState(raw: 'on', isOn: true, brightnessPercent: 30),
    );
    expect(layer(dim).lightLevel, closeTo(0.3, 1e-9));
    expect(
      layer(dim, brightness: 80).lightLevel,
      closeTo(0.8, 1e-9),
      reason: 'follows the finger while dragging',
    );
    final plain = device(
      DeviceKind.light,
      const DeviceState(raw: 'on', isOn: true),
    );
    expect(layer(plain).lightLevel, 1, reason: 'on/off lamp: full');
    final off = device(
      DeviceKind.dimmableLight,
      const DeviceState(raw: 'off', isOn: false),
    );
    expect(layer(off).lightLevel, 0);
    expect(
      layer(
        device(
          DeviceKind.dimmableLight,
          const DeviceState(raw: 'on', isOn: true),
          available: false,
        ),
      ).lightLevel,
      isNull,
      reason: 'an unavailable lamp shows nothing it cannot know',
    );
  });

  test('a blind shows how far it is down; other devices show nothing', () {
    final half = device(
      DeviceKind.blind,
      const DeviceState(raw: 'open', coverState: CoverState.open, position: 40),
    );
    expect(layer(half).closedLevel, closeTo(0.6, 1e-9));
    expect(layer(half).lightLevel, isNull);
    final noPosition = device(
      DeviceKind.blind,
      const DeviceState(raw: 'open', coverState: CoverState.open),
    );
    expect(layer(noPosition).closedLevel, isNull);
    final plug = device(
      DeviceKind.outlet,
      const DeviceState(raw: 'on', isOn: true),
    );
    expect(layer(plug).lightLevel, isNull);
    expect(layer(plug).closedLevel, isNull);
  });

  testWidgets('the layer leaves other devices untouched', (tester) async {
    final plug = device(
      DeviceKind.outlet,
      const DeviceState(raw: 'on', isOn: true),
    );
    await tester.pumpWidget(layer(plug));
    expect(find.byType(CustomPaint), findsNothing);
    final blind = device(
      DeviceKind.blind,
      const DeviceState(raw: 'open', coverState: CoverState.open, position: 40),
    );
    await tester.pumpWidget(layer(blind));
    await tester.pumpAndSettle();
    expect(find.byType(CustomPaint), findsOneWidget);
  });
}
