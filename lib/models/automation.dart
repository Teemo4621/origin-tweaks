import 'dart:convert';

import 'package:flutter/material.dart';

/// What starts an automation. [key] is the stored id; [needsApp] triggers carry a package.
enum AutoTrigger {
  headphones('headphones', Icons.headphones),
  gamepad('gamepad', Icons.sports_esports),
  charger('charger', Icons.battery_charging_full),
  appOpened('app', Icons.apps);

  const AutoTrigger(this.key, this.icon);

  final String key;
  final IconData icon;

  bool get needsApp => this == appOpened;

  static AutoTrigger? byKey(Object? key) => values.where((t) => t.key == key).firstOrNull;
}

/// What an automation does. Switch-like actions carry [AutoAction.on]; [openApp] carries a package.
enum AutoActionKind {
  openApp('openApp', Icons.open_in_new),
  rotation('rotation', Icons.screen_rotation),
  dnd('dnd', Icons.dark_mode);

  const AutoActionKind(this.key, this.icon);

  final String key;
  final IconData icon;

  bool get needsApp => this == openApp;

  static AutoActionKind? byKey(Object? key) => values.where((k) => k.key == key).firstOrNull;
}

@immutable
class AutoAction {
  const AutoAction(this.kind, {this.packageName, this.on = true});

  final AutoActionKind kind;
  final String? packageName;
  final bool on;

  bool get isComplete => !kind.needsApp || packageName != null;

  AutoAction copyWith({String? packageName, bool? on}) =>
      AutoAction(kind, packageName: packageName ?? this.packageName, on: on ?? this.on);

  Map<String, Object?> toJson() => {'kind': kind.key, 'package': ?packageName, 'on': on};

  static AutoAction? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = AutoActionKind.byKey(raw['kind']);
    if (kind == null) return null;
    return AutoAction(kind, packageName: raw['package'] as String?, on: raw['on'] != false);
  }
}

@immutable
class Automation {
  const Automation({
    required this.id,
    required this.trigger,
    this.triggerPackage,
    this.actions = const [],
    this.enabled = true,
  });

  final String id;
  final AutoTrigger trigger;
  final String? triggerPackage;
  final List<AutoAction> actions;
  final bool enabled;

  bool get isComplete =>
      (!trigger.needsApp || triggerPackage != null) && actions.isNotEmpty && actions.every((a) => a.isComplete);

  Automation copyWith({AutoTrigger? trigger, String? triggerPackage, List<AutoAction>? actions, bool? enabled}) {
    final nextTrigger = trigger ?? this.trigger;
    return Automation(
      id: id,
      trigger: nextTrigger,
      // A package only belongs to the app trigger; switching away drops it.
      triggerPackage: nextTrigger.needsApp ? (triggerPackage ?? this.triggerPackage) : null,
      actions: actions ?? this.actions,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'trigger': trigger.key,
        'triggerPackage': ?triggerPackage,
        'actions': [for (final a in actions) a.toJson()],
        'enabled': enabled,
      };

  static Automation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final trigger = AutoTrigger.byKey(raw['trigger']);
    final id = raw['id'];
    if (trigger == null || id is! String) return null;
    final actions = raw['actions'];
    return Automation(
      id: id,
      trigger: trigger,
      triggerPackage: raw['triggerPackage'] as String?,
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
