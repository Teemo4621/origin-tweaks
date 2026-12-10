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

  test('new rule fields survive JSON and keep their rules', () {
    final auto = const Automation(id: 'n', trigger: AutoTrigger.charger)
        .withTrigger(AutoTrigger.wifi)
        .copyWith(
          triggerValue: 'Home',
          days: 0x1F,
          onlyFrom: 22 * 60,
          onlyTo: 6 * 60,
          onlyCharging: true,
          revert: true,
          actions: [AutoAction.of(AutoActionKind.brightness), const AutoAction(AutoActionKind.wifi, on: false)],
        );
    final back = Automation.decodeAll(Automation.encodeAll([auto])).single;
    expect(back.toJson(), auto.toJson());
    expect(back.revert, isTrue);
    expect(back.actions.first.value, 50);
    // Running on the end edge can't also undo on it.
    expect(back.copyWith(off: true).revert, isFalse);
    expect(const Automation(id: 'b', trigger: AutoTrigger.bluetooth, actions: [AutoAction(AutoActionKind.dnd)]).isComplete,
        isFalse);
    expect(const Automation(id: 't', trigger: AutoTrigger.charger).withTrigger(AutoTrigger.time).number, 22 * 60);
  });

  testWidgets('a timed rule with a value step and conditions saves them all', (tester) async {
    final native = FakeNative(tester, handlers: {'listApps': (_) => _apps});
    await _pump(tester, locale: en);
    final t = l10nEn();

    await tester.tap(find.text(t.autoNew));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoTriggerTime));
    await tester.pumpAndSettle();
    expect(find.text('22:00'), findsOneWidget);

    await tester.tap(find.text(t.autoAddAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoActionScreenTimeout));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoMinutes(5)));
    await tester.pumpAndSettle();

    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text(t.autoOnlyCharging), 200, scrollable: list);
    await tester.tap(find.text(t.autoOnlyCharging));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sun'));
    await tester.pumpAndSettle();
    expect(find.text(t.autoRevert), findsNothing, reason: 'a time has no end to undo on');

    await tester.tap(find.text(t.autoSave));
    await tester.pumpAndSettle();
    final saved = _saved(native).single;
    expect(saved.trigger, AutoTrigger.time);
    expect(saved.number, 22 * 60);
    expect(saved.actions.single.value, 300);
    expect(saved.onlyCharging, isTrue);
    expect(saved.days, 0x3F);
    expect(find.text('Mon Tue Wed Thu Fri Sat · ${t.autoOnlyCharging}'), findsOneWidget);
  });

  testWidgets('undo is offered on the start edge only', (tester) async {
    final native = FakeNative(tester);
    await _pump(tester, locale: en);
    final t = l10nEn();
    await tester.tap(find.text(t.autoNew));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoTriggerCharger));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoAddAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoActionRotation));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text(t.autoRevert), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text(t.autoRevert));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoSave));
    await tester.pumpAndSettle();
    expect(_saved(native).single.revert, isTrue);

    await tester.tap(find.text(t.autoWhenTitle(t.autoTriggerCharger)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.autoEndCharger));
    await tester.pumpAndSettle();
    expect(find.text(t.autoRevert), findsNothing);
    await tester.tap(find.text(t.autoSave));
    await tester.pumpAndSettle();
    final saved = _saved(native).single;
    expect(saved.off, isTrue);
    expect(saved.revert, isFalse);
  });
}
