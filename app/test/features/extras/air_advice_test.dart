import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/features/extras/air_advice.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';

import '../../widgets/app_widget_test.dart' show en, pumpApp, settle, unmount;

void main() {
  testWidgets('stuffy bedroom: advice in the home sentence; aired: gone', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: true, size: const Size(800, 1600));
    await settle(tester, 10);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    final server = container.read(mockHomeAssistantServerProvider);
    expect(container.read(airAdviceProvider).single.co2, isTrue);
    // The phone says it in the sentence, not in a card of its own.
    expect(find.textContaining(en.homeSayAir('Spavaća soba')), findsOneWidget);
    expect(find.byKey(const Key('airAdvice')), findsNothing);

    server.setStateForTest('sensor.bedroom_co2', '640');
    await settle(tester, 3);
    expect(container.read(airAdviceProvider), isEmpty);
    expect(find.textContaining(en.homeSayAir('Spavaća soba')), findsNothing);

    // Damp living room.
    server.setStateForTest('sensor.living_room_humidity', '74');
    await settle(tester, 3);
    final damp = container.read(airAdviceProvider).single;
    expect(damp.co2, isFalse);
    expect(damp.value, 74);
    expect(find.textContaining(en.homeSayDamp(damp.place)), findsOneWidget);
    await unmount(tester);
  });
}
