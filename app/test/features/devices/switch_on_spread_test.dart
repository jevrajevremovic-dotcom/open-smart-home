import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/features/devices/presentation/switch_on_spread.dart';

Widget fill({required bool on, required bool animate}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: SizedBox(
      width: 160,
      height: 140,
      child: SpreadFill(
        key: const Key('fill'),
        color: on ? const Color(0xFFFFD98A) : Colors.white,
        on: on,
        origin: const Offset(34, 34),
        borderRadius: BorderRadius.circular(18),
        animate: animate,
        child: const SizedBox.expand(),
      ),
    ),
  ),
);

String painterOf(WidgetTester tester) => tester
    .widget<CustomPaint>(
      find.descendant(
        of: find.byKey(const Key('fill')),
        matching: find.byType(CustomPaint),
      ),
    )
    .painter
    .runtimeType
    .toString();

void main() {
  testWidgets('switching on spreads from the icon, then rests as a fill', (
    tester,
  ) async {
    await tester.pumpWidget(fill(on: false, animate: true));
    expect(painterOf(tester), '_FillPainter', reason: 'no motion at rest');
    await tester.pumpWidget(fill(on: true, animate: true));
    await tester.pump(const Duration(milliseconds: 200));
    expect(painterOf(tester), '_SpreadPainter');
    await tester.pumpAndSettle();
    expect(painterOf(tester), '_FillPainter');
  });

  testWidgets('switching off fades quickly, without a spread', (tester) async {
    await tester.pumpWidget(fill(on: true, animate: true));
    await tester.pumpWidget(fill(on: false, animate: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(painterOf(tester), '_FillPainter');
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.hasRunningAnimations, isFalse, reason: 'done in 200 ms');
  });

  testWidgets('reduced motion: a crossfade instead of the spread', (
    tester,
  ) async {
    await tester.pumpWidget(fill(on: false, animate: false));
    await tester.pumpWidget(fill(on: true, animate: false));
    await tester.pump(const Duration(milliseconds: 100));
    expect(painterOf(tester), '_FillPainter');
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the panel wash leaves nothing behind once settled', (
    tester,
  ) async {
    Widget wash(bool on) => Directionality(
      textDirection: TextDirection.ltr,
      child: SpreadWash(
        key: const Key('wash'),
        color: const Color(0x73FFD98A),
        on: on,
        origin: const Offset(40, 36),
        animate: true,
        child: const SizedBox(width: 200, height: 120),
      ),
    );
    await tester.pumpWidget(wash(false));
    await tester.pumpWidget(wash(true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.descendant(
        of: find.byKey(const Key('wash')),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('wash')),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });
}
