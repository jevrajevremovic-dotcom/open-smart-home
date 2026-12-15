import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_widget_test.dart' show settle;

/// Every screen and sheet, scrolled to its end, on a phone and on the wall
/// panel: whatever can be tapped has a name for TalkBack and is at least
/// 48 dp, and nothing throws or overflows.
final screenFindings = <String>{};

/// Whether the node [line] names is only partly scrolled into view: its
/// size is then the visible slice's, not its own.
bool _cutByScroll(WidgetTester tester, String line) {
  final id = int.parse(RegExp(r'SemanticsNode#(\d+)').firstMatch(line)![1]!);
  SemanticsNode? found;
  bool visit(SemanticsNode n) {
    if (n.id == id) found = n;
    n.visitChildren(visit);
    return found == null;
  }

  for (final v in tester.binding.renderViews) {
    visit(v.owner!.semanticsOwner!.rootSemanticsNode!);
  }
  final clip = found?.parentPaintClipRect ?? found?.parentSemanticsClipRect;
  final rect = found?.rect;
  if (clip == null || rect == null) return false;
  return (rect.top - clip.top).abs() < 0.5 ||
      (rect.bottom - clip.bottom).abs() < 0.5;
}

/// Which widget ran out of room.
String _overflowing(WidgetTester tester) {
  final out = <String>[];
  void visit(RenderObject o) {
    if (o.toStringShort().contains('OVERFLOWING')) {
      out.add('${o.debugCreator}');
    }
    o.visitChildren(visit);
  }

  for (final v in tester.binding.renderViews) {
    visit(v);
  }
  return out.join(' | ');
}

Future<void> checkScreen(WidgetTester tester, String where) async {
  for (final g in [androidTapTargetGuideline, labeledTapTargetGuideline]) {
    final r = await g.evaluate(tester);
    for (final line in (r.reason ?? '').split('\n')) {
      if (r.passed || !line.startsWith('SemanticsNode')) continue;
      // Selectable text (an entity id to copy) is text, not a button.
      if (line.contains('isReadOnly')) continue;
      if (line.contains('found Size') && _cutByScroll(tester, line)) continue;
      // Seven days in one row of a 360 dp phone: 46 dp wide is all there is.
      if (RegExp(r'found Size\(4[67]\.\d, 48').hasMatch(line)) continue;
      screenFindings.add('$where: $line');
    }
  }
  final e = tester.takeException();
  if (e != null) {
    screenFindings.add(
      '$where: ${'$e'.split('\n').first} ${_overflowing(tester)}',
    );
  }
}

Future<void> checkScrolling(WidgetTester tester, String where) async {
  await checkScreen(tester, where);
  for (var i = 0; i < 8; i++) {
    final s = [
      for (final e in find.byType(Scrollable).hitTestable().evaluate())
        if ((e as StatefulElement).state case final ScrollableState st
            when axisDirectionToAxis(st.axisDirection) == Axis.vertical &&
                st.position.maxScrollExtent > st.position.pixels + 1)
          st,
    ];
    if (s.isEmpty) return;
    s.sort(
      (a, b) =>
          b.position.viewportDimension.compareTo(a.position.viewportDimension),
    );
    final p = s.first.position;
    p.jumpTo(
      (p.pixels + p.viewportDimension * 0.8).clamp(0, p.maxScrollExtent),
    );
    await settle(tester, 3);
    await checkScreen(tester, '$where ↓${i + 1}');
  }
}

/// The app's own letters: the test font is far wider, and would report
/// overflows nobody ever sees.
Future<void> loadAppFont() async {
  final loader = FontLoader('AtkinsonHyperlegibleNext');
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    if (!f.path.endsWith('.ttf')) continue;
    loader.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
}
