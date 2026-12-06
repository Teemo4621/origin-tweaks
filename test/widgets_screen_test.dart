import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origin_tweaks/models/widget_look.dart';
import 'package:origin_tweaks/screens/widgets_screen.dart';

import 'support.dart';

Future<void> _pump(WidgetTester tester) async {
  await usePhone(tester, size: const Size(400, 2400));
  await tester.pumpWidget(localized(Scaffold(body: WidgetsScreen(refresh: ValueNotifier(0)))));
  await tester.pumpAndSettle();
}

void main() {
  test('looks round-trip through the channel map', () {
    const look = WidgetLook(style: 'thin', font: 'kanitThin', accent: 0xFF30D158, showDate: false);
    expect(WidgetLook.fromMap(look.toMap()), look);
  });

  testWidgets('without access it offers to turn widgets on', (tester) async {
    final native = FakeNative(tester, handlers: {'widgetAccess': (_) => false, 'grantWidgetAccess': (_) => true});
    await _pump(tester);
    final t = l10nTh();
    await tester.tap(find.text(t.widgetsAccessGrant));
    await tester.pumpAndSettle();
    expect(native.called('grantWidgetAccess'), hasLength(1));
    expect(native.called('openWidgetAccessSettings'), isEmpty);
  });

  testWidgets('falls back to settings when Shizuku cannot grant', (tester) async {
    final native = FakeNative(tester, handlers: {'widgetAccess': (_) => false, 'grantWidgetAccess': (_) => false});
    await _pump(tester);
    await tester.tap(find.text(l10nTh().widgetsAccessGrant));
    await tester.pumpAndSettle();
    expect(native.called('openWidgetAccessSettings'), hasLength(1));
  });

  testWidgets('adding from the gallery pins the edited look', (tester) async {
    final native = FakeNative(tester, handlers: {'widgetAccess': (_) => true, 'pinWidget': (_) => true});
    await _pump(tester);
    final t = l10nTh();
    await tester.tap(find.text('${t.widgetKindClock} · ${t.widgetStyleSplit}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bebas Neue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.widgetAddToHome));
    await tester.pumpAndSettle();
    final call = native.called('pinWidget').single;
    expect(call.arguments['provider'], 'SplitClockWidget');
    expect((call.arguments['style'] as Map)['font'], 'bebas');
  });

  testWidgets('a placed widget saves to its own id', (tester) async {
    final native = FakeNative(tester, handlers: {
      'widgetAccess': (_) => true,
      'listWidgets': (_) => [
            {'id': 42, 'kind': 'music', 'width': 340, 'height': 170, 'style': 'card', 'font': 'anton', 'accent': 0xFFFF9F0A, 'showDate': true},
          ],
      'saveWidget': (_) => true,
    });
    await _pump(tester);
    final t = l10nTh();
    expect(find.text(t.widgetsOnHome), findsOneWidget);
    await tester.tap(find.text('${t.widgetKindMusic} · ${t.widgetStyleCard}').first);
    await tester.pumpAndSettle();
    expect(find.text(t.widgetEditFont), findsNothing);
    await tester.tap(find.text(t.widgetStylePill));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.widgetSave));
    await tester.pumpAndSettle();
    final call = native.called('saveWidget').single;
    expect(call.arguments['id'], 42);
    expect((call.arguments['style'] as Map)['style'], 'pill');
  });
}
