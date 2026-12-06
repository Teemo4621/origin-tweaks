import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origin_tweaks/models/automation.dart';
import 'package:origin_tweaks/screens/automation_screen.dart';

import 'support.dart';

const _apps = [
  {'package': 'com.spotify.music', 'label': 'Spotify', 'isGame': false},
  {'package': 'com.game.pubg', 'label': 'PUBG', 'isGame': true},
];

Future<void> _pump(WidgetTester tester, {Locale locale = th}) async {
  await usePhone(tester, size: const Size(360, 1400));
  await tester.pumpWidget(localized(Scaffold(body: AutomationScreen(refresh: ValueNotifier(0))), locale: locale));
  await tester.pumpAndSettle();
}

List<Automation> _saved(FakeNative native) =>
    Automation.decodeAll(native.called('setAutomations').last.arguments['json'] as String);

void main() {
  test('round-trips through JSON and drops broken entries', () {
    const auto = Automation(
      id: 'a',
      trigger: AutoTrigger.gamepad,
      actions: [AutoAction(AutoActionKind.rotation, on: false), AutoAction(AutoActionKind.openApp, packageName: 'x.y')],
    );
    final back = Automation.decodeAll(Automation.encodeAll([auto]));
    expect(back.single.toJson(), auto.toJson());
    expect(Automation.decodeAll('[{"id":"b","trigger":"nope"}, 3]'), isEmpty);
    expect(Automation.decodeAll('not json'), isEmpty);
    expect(auto.isComplete, isTrue);
    expect(auto.copyWith(actions: const [AutoAction(AutoActionKind.openApp)]).isComplete, isFalse);
    expect(const Automation(id: 'c', trigger: AutoTrigger.appOpened, actions: [AutoAction(AutoActionKind.dnd)]).isComplete,
        isFalse);
  });

  testWidgets('creates an automation: trigger, then an app action, then save', (tester) async {
    final native = FakeNative(tester, handlers: {'listApps': (_) => _apps});
    await _pump(tester);
    final t = l10nTh();
    expect(find.text(t.autoEmpty), findsOneWidget);

    await tester.tap(find.text(t.autoNew));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoTriggerHeadphones));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.autoAddAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoActionOpenApp).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spotify'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.autoSave));
    await tester.pumpAndSettle();

    final saved = _saved(native).single;
    expect(saved.trigger, AutoTrigger.headphones);
    expect(saved.actions.single.packageName, 'com.spotify.music');
    expect(find.text(t.autoWhenTitle(t.autoTriggerHeadphones)), findsOneWidget);
    expect(find.text(t.autoActionOpenAppNamed('Spotify')), findsOneWidget);
  });

  testWidgets('a template needs its app before it can be saved', (tester) async {
    FakeNative(tester, handlers: {'listApps': (_) => _apps});
    await _pump(tester);
    final t = l10nTh();
    await tester.tap(find.text(t.autoTemplateGame));
    await tester.pumpAndSettle();
    expect(find.text(t.autoIncomplete), findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, t.autoSave)).onPressed, isNull);

    await tester.tap(find.text(t.autoNeedsApp));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PUBG'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, t.autoSave)).onPressed, isNotNull);
  });

  testWidgets('toggles and deletes a saved automation', (tester) async {
    const stored = Automation(id: 'a', trigger: AutoTrigger.charger, actions: [AutoAction(AutoActionKind.dnd)]);
    final native = FakeNative(tester, handlers: {
      'getAutomations': (_) => Automation.encodeAll([stored]),
    });
    await _pump(tester, locale: en);
    final t = l10nEn();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(_saved(native).single.enabled, isFalse);

    await tester.tap(find.text(t.autoWhenTitle(t.autoTriggerCharger)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoDelete));
    await tester.pumpAndSettle();
    expect(_saved(native), isEmpty);
    expect(find.text(t.autoEmpty), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
