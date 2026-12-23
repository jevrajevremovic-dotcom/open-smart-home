import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/features/cameras/application/camera_snapshots.dart';
import 'package:open_smart_home/features/devices/domain/device_kind.dart';
import 'package:open_smart_home/features/devices/domain/smart_home_device.dart';

SmartHomeDevice _d(String id, {String? device}) => SmartHomeDevice(
  id: id,
  sourceId: id,
  name: id,
  kind: id.startsWith('camera.') ? DeviceKind.camera : DeviceKind.motionSensor,
  available: true,
  capabilities: const {},
  state: const DeviceState(raw: 'on'),
  deviceId: device,
);

void main() {
  test('the time comes from the file name; other files are left alone', () {
    expect(
      snapshotTime('20261109-213005.jpg'),
      DateTime(2026, 11, 9, 21, 30, 5),
    );
    for (final other in ['photo.jpg', '20261109-213005.png', '../x.jpg', '']) {
      expect(snapshotTime(other), isNull);
    }
  });

  test('only sensors of the same physical camera take pictures', () {
    final camera = _d('camera.yard', device: 'a');
    final all = [
      camera,
      _d('binary_sensor.person', device: 'a'),
      _d('event.doorbell', device: 'a'),
      _d('sensor.signal', device: 'a'),
      _d('binary_sensor.elsewhere', device: 'b'),
    ];
    final sensors = cameraSensors(camera, all);
    expect(
      [for (final s in sensors) s.id],
      ['binary_sensor.person', 'event.doorbell'],
    );
    expect(cameraSensors(_d('camera.lone'), all), isEmpty);

    final config = snapshotAutomationConfig(camera, sensors, alias: 'Slike');
    expect(config['triggers'], [
      {'trigger': 'state', 'entity_id': 'binary_sensor.person', 'to': 'on'},
      {'trigger': 'state', 'entity_id': 'event.doorbell'},
    ]);
    expect('${config['actions']}', contains('/media/open_smart_home/yard/'));
    expect(snapshotAutomationId('camera.${'x' * 99}').length, 64);
  });
}
