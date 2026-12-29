import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/devices/application/device_providers.dart';
import 'package:open_smart_home/features/devices/domain/smart_home_device.dart';
import 'package:open_smart_home/features/floor_plan/floor_plan.dart';
import 'package:open_smart_home/features/floor_plan/home_map.dart';
import 'package:open_smart_home/features/kiosk/data/kiosk_photo.dart';
import 'package:open_smart_home/features/kiosk/presentation/glass.dart';
import 'package:open_smart_home/features/rooms/presentation/room_photo.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';
import 'package:open_smart_home/integrations/home_assistant/mock/mock_camera_image.dart';

import '../../widgets/app_widget_test.dart'
    show goTo, pumpApp, settle, tapKey, unmount;

class _Store implements KioskPhotoStore {
  final files = <String, Uint8List>{};
  var _n = 0;

  @override
  bool get supported => true;

  @override
  Future<String> save(Uint8List bytes) async {
    final path = 'p${_n++}';
    files[path] = bytes;
    return path;
  }

  @override
  Future<void> delete(String path) async => files.remove(path);

  @override
  ImageProvider? image(String path) =>
      files[path] == null ? null : MemoryImage(files[path]!);
}

void main() {
  test('positions are kept relative, round trip', () {
    const p = FloorPlan(
      photo: 'x',
      aspect: 2,
      pins: {'light.a': Offset(0.25, 0.75)},
    );
    final back = FloorPlan.fromJson(p.toJson());
    expect(back.pins, p.pins);
    expect(back.aspect, 2);
  });

  test('a plan saved before there were rooms still opens', () {
    final p = FloorPlan.fromJson(const {
      'photo': 'x',
      'aspect': 1.2,
      'pins': {
        'light.a': [0.5, 0.5],
      },
    });
    expect(p.rooms, isEmpty);
    expect(p.byTemperature, isFalse);
    expect(p.pins, hasLength(1));
    // …and one with rooms comes back whole.
    final q = p.copyWith(
      rooms: const {'kitchen': Rect.fromLTWH(0.25, 0.5, 0.25, 0.5)},
      floorPhotos: const {'Sprat': (path: 'y', aspect: 2)},
      byTemperature: true,
    );
    final back = FloorPlan.fromJson(
      jsonDecode(jsonEncode(q.toJson())) as Map<String, Object?>,
    );
    expect(back.rooms, q.rooms);
    expect(back.floorPhotos, q.floorPhotos);
    expect(back.byTemperature, isTrue);
  });

  test('any number of rooms is laid out inside the map, none over another', () {
    for (var n = 0; n <= 24; n++) {
      final at = arrangeRooms([
        for (var i = 0; i < n; i++) Room(id: 'r$i', name: 'R$i'),
      ]);
      expect(at, hasLength(n));
      final list = at.values.toList();
      for (final (i, r) in list.indexed) {
        expect(snapToMap(r).left, closeTo(r.left, 1e-9), reason: '$n');
        expect(snapToMap(r).width, closeTo(r.width, 1e-9), reason: '$n');
        expect(snapToMap(r).height, closeTo(r.height, 1e-9), reason: '$n');
        for (final other in list.skip(i + 1)) {
          expect(r.deflate(1e-6).overlaps(other), isFalse, reason: '$n');
        }
      }
    }
  });

  test('a room stays inside the map and never gets too small', () {
    final r = snapToMap(const Rect.fromLTWH(0.95, -0.4, -0.2, 0.01));
    expect(r.right, lessThanOrEqualTo(1 + 1e-9));
    expect(r.top, 0);
    expect(r.width, closeTo(mapMinCells / mapColumns, 1e-9));
    expect(r.height, closeTo(mapMinCells / mapRows, 1e-9));
  });

  testWidgets('a map of my rooms: made, arranged, lit and opened', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: true, size: const Size(800, 1280));
    await settle(tester, 10);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    final server = c.read(mockHomeAssistantServerProvider);
    await goTo(tester, AppRoutes.rooms);
    await settle(tester, 4);
    await tapKey(tester, 'openHomeMap');
    await settle(tester, 4);
    await tapKey(tester, 'mapFromRooms');
    await settle(tester, 4);
    expect(c.read(floorPlanProvider).rooms.keys.toSet(), {
      for (final r in c.read(roomsProvider)) r.id,
    });
    // The ground floor first; the bedroom is upstairs.
    final living = find.byKey(const ValueKey('mapRoom-living_room'));
    expect(living, findsOneWidget);
    expect(find.byKey(const ValueKey('mapRoom-bedroom')), findsNothing);

    // A light lands in its room and moves along with it.
    await c
        .read(floorPlanProvider.notifier)
        .place(
          'light.living_room_main',
          spotIn(c.read(floorPlanProvider).rooms['living_room'], 0),
        );
    await settle(tester, 2);
    final before = c.read(floorPlanProvider);
    final corner = tester.getTopLeft(living) + const Offset(16, 16);
    await tester.dragFrom(corner, const Offset(120, 90));
    await settle(tester, 3);
    final after = c.read(floorPlanProvider);
    final moved =
        after.rooms['living_room']!.topLeft -
        before.rooms['living_room']!.topLeft;
    expect(moved.dx, greaterThan(0));
    final pinMoved =
        after.pins['light.living_room_main']! -
        before.pins['light.living_room_main']!;
    expect(pinMoved.dx, closeTo(moved.dx, 1e-9));
    expect(pinMoved.dy, closeTo(moved.dy, 1e-9));

    // Its corner makes it smaller.
    await tester.drag(
      find.byKey(const Key('mapResize')),
      const Offset(-90, -60),
    );
    await settle(tester, 3);
    expect(
      c.read(floorPlanProvider).rooms['living_room']!.width,
      lessThan(after.rooms['living_room']!.width),
    );
    await tapKey(tester, 'floorPlanDone');
    await settle(tester, 2);

    await tapKey(tester, 'mapFloor-Sprat');
    await settle(tester, 2);
    expect(find.byKey(const ValueKey('mapRoom-bedroom')), findsOneWidget);
    expect(living, findsNothing);
    await tapKey(tester, 'mapFloor-Prizemlje');
    await settle(tester, 2);

    // A long press switches the room's lights.
    expect(c.read(mapRoomStateProvider('living_room')).lightsOn, isPositive);
    await tester.longPressAt(tester.getTopLeft(living) + const Offset(16, 16));
    await settle(tester, 6);
    expect(c.read(mapRoomStateProvider('living_room')).lightsOn, 0);
    expect(server.stateForTest('light.living_room_main'), 'off');

    await tester.tapAt(tester.getTopLeft(living) + const Offset(16, 16));
    await settle(tester, 6);
    expect(
      find.byKey(const Key('floorPlanScreen')).hitTestable(),
      findsNothing,
    );
    await unmount(tester);
  });

  testWidgets('a plan, a light placed on it, a tap switches it', (
    tester,
  ) async {
    final store = _Store();
    await pumpApp(
      tester,
      signedIn: true,
      size: const Size(800, 1600),
      overrides: [
        kioskPhotoStoreProvider.overrideWithValue(store),
        roomPhotoPickerProvider.overrideWithValue(
          () async => mockCameraFrame(0, DateTime(2026)),
        ),
      ],
    );
    await settle(tester, 10);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    final server = container.read(mockHomeAssistantServerProvider);

    await tapKey(tester, 'openExtras');
    await settle(tester, 5);
    await tapKey(tester, 'extraFloorPlan');
    await settle(tester, 4);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('floorPlanPick')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(tester, 4);
    expect(container.read(floorPlanProvider).photo, isNotNull);

    await tapKey(tester, 'floorPlanEdit');
    await settle(tester, 2);
    await tapKey(tester, 'floorPlanAdd');
    await settle(tester, 4);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('floorAdd-light.living_room_main')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tapKey(tester, 'floorAdd-light.living_room_main');
    await settle(tester, 4);
    expect(
      container.read(floorPlanProvider).pins['light.living_room_main'],
      const Offset(0.5, 0.5),
    );
    // Drag it a little to the left.
    await tester.drag(
      find.byKey(const ValueKey('floorPin-light.living_room_main')),
      const Offset(-60, 0),
    );
    await settle(tester, 3);
    expect(
      container.read(floorPlanProvider).pins['light.living_room_main']!.dx,
      lessThan(0.5),
    );
    await tapKey(tester, 'floorPlanDone');
    await settle(tester, 2);

    await tester.tap(
      find.byKey(const ValueKey('floorPin-light.living_room_main')),
    );
    await settle(tester, 3);
    expect(server.stateForTest('light.living_room_main'), 'off');
    await unmount(tester);
  });
}
