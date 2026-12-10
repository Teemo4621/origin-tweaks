import 'dart:convert';

import 'package:flutter/material.dart';

/// What starts an automation. [key] is the stored id, matching AutomationService on the native side.
enum AutoTrigger {
  headphones('headphones', Icons.headphones),
  gamepad('gamepad', Icons.sports_esports),
  charger('charger', Icons.battery_charging_full),
  appOpened('app', Icons.apps),
  bluetooth('bluetooth', Icons.bluetooth),
  wifi('wifi', Icons.wifi),
  time('time', Icons.schedule),
  battery('battery', Icons.battery_alert),
  unlock('unlock', Icons.lock_open);

  const AutoTrigger(this.key, this.icon);

  final String key;
  final IconData icon;

  bool get needsApp => this == appOpened;

  /// Triggers with an opposite edge (disconnect, unplug, leave) can also run on it, or undo on it.
  bool get hasEnd => switch (this) {
        headphones || gamepad || charger || appOpened || bluetooth || wifi => true,
        time || battery || unlock => false,
      };

  static AutoTrigger? byKey(Object? key) => values.where((t) => t.key == key).firstOrNull;
}

/// How an action is set up in the editor.
enum ActionInput { app, toggle, percent, choice }

/// What an automation does. Percent and choice actions start at [defaultValue].
enum AutoActionKind {
  openApp('openApp', Icons.open_in_new, ActionInput.app),
  closeApp('closeApp', Icons.cancel_outlined, ActionInput.app),
  media('media', Icons.play_circle_outline, ActionInput.choice, choices: [0, 1, 2], defaultValue: 0),
  wifi('wifi', Icons.wifi, ActionInput.toggle),
  bluetooth('bluetooth', Icons.bluetooth, ActionInput.toggle),
  data('data', Icons.signal_cellular_alt, ActionInput.toggle),
  airplane('airplane', Icons.flight, ActionInput.toggle),
  rotation('rotation', Icons.screen_rotation, ActionInput.toggle),
  brightness('brightness', Icons.brightness_6, ActionInput.percent, defaultValue: 50),
  darkMode('darkMode', Icons.contrast, ActionInput.toggle),
  screenTimeout('screenTimeout', Icons.timer_outlined, ActionInput.choice,
      choices: [15, 30, 60, 120, 300, 600], defaultValue: 60),
  fps('fps', Icons.layers, ActionInput.choice, choices: [0, 60, 90, 120, 144], defaultValue: 144),
  dnd('dnd', Icons.dark_mode, ActionInput.toggle),
  ringer('ringer', Icons.notifications_active_outlined, ActionInput.choice, choices: [0, 1, 2], defaultValue: 1),
  mediaVolume('mediaVolume', Icons.music_note, ActionInput.percent, defaultValue: 50),
  ringVolume('ringVolume', Icons.volume_up, ActionInput.percent, defaultValue: 50),
  flashlight('flashlight', Icons.flashlight_on, ActionInput.toggle),
  batterySaver('batterySaver', Icons.battery_saver, ActionInput.toggle),
  wait('wait', Icons.hourglass_empty, ActionInput.choice, choices: [1, 3, 5, 10, 30, 60], defaultValue: 5);

  const AutoActionKind(this.key, this.icon, this.input, {this.choices = const [], this.defaultValue});

  final String key;
  final IconData icon;
  final ActionInput input;
  final List<int> choices;
  final int? defaultValue;

  bool get needsApp => input == ActionInput.app;

  bool get hasValue => input == ActionInput.percent || input == ActionInput.choice;

  static AutoActionKind? byKey(Object? key) => values.where((k) => k.key == key).firstOrNull;
}

@immutable
class AutoAction {
  const AutoAction(this.kind, {this.packageName, this.on = true, this.value});

  /// A new step with the kind's starting value.
  AutoAction.of(this.kind)
      : packageName = null,
        on = true,
        value = kind.defaultValue;

  final AutoActionKind kind;
  final String? packageName;
  final bool on;

  /// Percent, seconds, target FPS or a choice index, depending on [kind].
  final int? value;

  bool get isComplete => (!kind.needsApp || packageName != null) && (!kind.hasValue || value != null);

  AutoAction copyWith({String? packageName, bool? on, int? value}) =>
      AutoAction(kind, packageName: packageName ?? this.packageName, on: on ?? this.on, value: value ?? this.value);

  Map<String, Object?> toJson() =>
      {'kind': kind.key, 'package': ?packageName, 'on': on, if (kind.hasValue) 'value': ?value};

  static AutoAction? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = AutoActionKind.byKey(raw['kind']);
    if (kind == null) return null;
    return AutoAction(
      kind,
      packageName: raw['package'] as String?,
      on: raw['on'] != false,
      value: (raw['value'] as num?)?.toInt() ?? kind.defaultValue,
    );
  }
}

@immutable
class Automation {
  const Automation({
    required this.id,
    required this.trigger,
    this.off = false,
    this.triggerPackage,
    this.triggerValue,
    this.triggerLabel,
    this.number,
    this.days = allDays,
    this.onlyFrom,
    this.onlyTo,
    this.onlyCharging = false,
    this.revert = false,
    this.actions = const [],
    this.enabled = true,
  });

  static const allDays = 0x7F;

  final String id;
  final AutoTrigger trigger;

  /// Runs on the trigger's end instead: unplugged, disconnected, left the app.
  final bool off;

  /// The app for [AutoTrigger.appOpened].
  final String? triggerPackage;

  /// Bluetooth address or Wi-Fi SSID; a null SSID means any network.
  final String? triggerValue;

  /// Display name for [triggerValue], such as the device's name.
  final String? triggerLabel;

  /// Minute of the day for [AutoTrigger.time], percent for [AutoTrigger.battery].
  final int? number;

  /// Weekdays the rule may run, bit 0 = Monday.
  final int days;

  /// Optional window in minutes of the day; it may wrap past midnight.
  final int? onlyFrom;
  final int? onlyTo;
  final bool onlyCharging;

  /// Put changed settings back when the trigger ends.
  final bool revert;
  final List<AutoAction> actions;
  final bool enabled;

  bool get hasWindow => onlyFrom != null && onlyTo != null;

  bool get canRevert => trigger.hasEnd && !off;

  bool get hasConditions => days != allDays || hasWindow || onlyCharging;

  bool get isComplete =>
      (!trigger.needsApp || triggerPackage != null) &&
      (trigger != AutoTrigger.bluetooth || triggerValue != null) &&
      (trigger != AutoTrigger.time && trigger != AutoTrigger.battery || number != null) &&
      days != 0 &&
      actions.isNotEmpty &&
      actions.every((a) => a.isComplete);

  /// Switching trigger starts its own settings over; the steps and conditions stay.
  Automation withTrigger(AutoTrigger next) => Automation(
        id: id,
        trigger: next,
        number: switch (next) {
          AutoTrigger.time => 22 * 60,
          AutoTrigger.battery => 20,
          _ => null,
        },
        days: days,
        onlyFrom: onlyFrom,
        onlyTo: onlyTo,
        onlyCharging: onlyCharging,
        actions: actions,
        enabled: enabled,
      );

  static const _keep = Object();

  /// Pass null to clear a nullable field; leave it out to keep it.
  Automation copyWith({
    bool? off,
    Object? triggerPackage = _keep,
    Object? triggerValue = _keep,
    Object? triggerLabel = _keep,
    Object? number = _keep,
    int? days,
    Object? onlyFrom = _keep,
    Object? onlyTo = _keep,
    bool? onlyCharging,
    bool? revert,
    List<AutoAction>? actions,
    bool? enabled,
  }) {
    final nextOff = off ?? this.off;
    return Automation(
      id: id,
      trigger: trigger,
      off: nextOff,
      triggerPackage: identical(triggerPackage, _keep) ? this.triggerPackage : triggerPackage as String?,
      triggerValue: identical(triggerValue, _keep) ? this.triggerValue : triggerValue as String?,
      triggerLabel: identical(triggerLabel, _keep) ? this.triggerLabel : triggerLabel as String?,
      number: identical(number, _keep) ? this.number : number as int?,
      days: days ?? this.days,
      onlyFrom: identical(onlyFrom, _keep) ? this.onlyFrom : onlyFrom as int?,
      onlyTo: identical(onlyTo, _keep) ? this.onlyTo : onlyTo as int?,
      onlyCharging: onlyCharging ?? this.onlyCharging,
      // Undoing only makes sense for rules that run when something starts.
      revert: (revert ?? this.revert) && trigger.hasEnd && !nextOff,
      actions: actions ?? this.actions,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'trigger': trigger.key,
        if (off) 'off': true,
        'triggerPackage': ?triggerPackage,
        'triggerValue': ?triggerValue,
        'triggerLabel': ?triggerLabel,
        'number': ?number,
        if (days != allDays) 'days': days,
        'onlyFrom': ?onlyFrom,
        'onlyTo': ?onlyTo,
        if (onlyCharging) 'onlyCharging': true,
        if (revert) 'revert': true,
        'actions': [for (final a in actions) a.toJson()],
        'enabled': enabled,
      };

  static Automation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final trigger = AutoTrigger.byKey(raw['trigger']);
    final id = raw['id'];
    if (trigger == null || id is! String) return null;
    final actions = raw['actions'];
    int? number(String key) => (raw[key] as num?)?.toInt();
    return Automation(
      id: id,
      trigger: trigger,
      off: raw['off'] == true,
      triggerPackage: raw['triggerPackage'] as String?,
      triggerValue: raw['triggerValue'] as String?,
      triggerLabel: raw['triggerLabel'] as String?,
      number: number('number'),
      days: number('days') ?? allDays,
      onlyFrom: number('onlyFrom'),
      onlyTo: number('onlyTo'),
      onlyCharging: raw['onlyCharging'] == true,
      revert: raw['revert'] == true,
      actions: [if (actions is List) ...actions.map(AutoAction.fromJson).nonNulls],
      enabled: raw['enabled'] != false,
    );
  }

  static String encodeAll(List<Automation> all) => jsonEncode([for (final a in all) a.toJson()]);

  /// Unknown or broken entries are dropped rather than failing the whole list.
  static List<Automation> decodeAll(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      return list is List ? list.map(fromJson).nonNulls.toList() : const [];
    } on FormatException {
      return const [];
    }
  }

  static String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
}
