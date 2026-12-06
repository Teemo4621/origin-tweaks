import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origin_tweaks/screens/island_screen.dart';

import 'support.dart';

Future<void> _pump(WidgetTester tester, {Locale locale = th}) async {
  await usePhone(tester, size: const Size(360, 1600));
  await tester.pumpWidget(localized(Scaffold(body: IslandScreen(refresh: ValueNotifier(0))), locale: locale));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists every feature with its saved state', (tester) async {
    FakeNative(tester, handlers: {'getIsland': (_) => {'idle': true, 'focus': true, 'vivo': true}});
    await _pump(tester);
    final t = l10nTh();
    for (final feature in IslandFeature.values) {
      expect(find.text(feature.title(t)), findsOneWidget);
    }
    final switches = tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value).toList();
    expect(switches, [true, false, true, false]);
    expect(find.text(t.islandNotVivo), findsNothing);
  });

  testWidgets('toggling a feature saves it by key', (tester) async {
    final native = FakeNative(tester);
    await _pump(tester);
    await tester.tap(find.byType(Switch).at(2));
    await tester.pumpAndSettle();
    final call = native.called('setIsland').single;
    expect(call.arguments, {'key': 'focus', 'enabled': true});
  });

  testWidgets('tapping an alert plays it in the preview and on the device', (tester) async {
    final native = FakeNative(tester);
    await _pump(tester);
    final t = l10nTh();
    await tester.tap(find.text(IslandFeature.focus.title(t)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(native.called('testIsland').single.arguments, {'key': 'focus'});
    expect(find.text(t.islandPreviewOn), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text(t.islandPreviewOn), findsNothing);
  });

  testWidgets('warns on non-vivo phones, and fits a phone in English', (tester) async {
    FakeNative(tester, handlers: {'getIsland': (_) => {'vivo': false}});
    await _pump(tester, locale: en);
    expect(find.text(l10nEn().islandNotVivo), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
