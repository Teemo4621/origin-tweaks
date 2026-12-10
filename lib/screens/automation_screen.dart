import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/gen/app_localizations.dart';
import '../models/automation.dart';
import '../native/native_bridge.dart';
import '../theme.dart';
import '../widgets/panel.dart';
import 'profiles_screen.dart' show AppIcon, sortApps;

String clockText(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

/// Short weekday names, Monday first, in the app's language.
List<String> weekdayNames(BuildContext context) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return [for (var i = 0; i < 7; i++) DateFormat.E(locale).format(DateTime(2024, 1, 1 + i))];
}

String triggerKindTitle(AppLocalizations l10n, AutoTrigger trigger, {bool off = false}) => switch ((trigger, off)) {
      (AutoTrigger.headphones, false) => l10n.autoTriggerHeadphones,
      (AutoTrigger.headphones, true) => l10n.autoEndHeadphones,
      (AutoTrigger.gamepad, false) => l10n.autoTriggerGamepad,
      (AutoTrigger.gamepad, true) => l10n.autoEndGamepad,
      (AutoTrigger.charger, false) => l10n.autoTriggerCharger,
      (AutoTrigger.charger, true) => l10n.autoEndCharger,
      (AutoTrigger.appOpened, false) => l10n.autoTriggerApp,
      (AutoTrigger.appOpened, true) => l10n.autoEndApp,
      (AutoTrigger.bluetooth, false) => l10n.autoTriggerBluetooth,
      (AutoTrigger.bluetooth, true) => l10n.autoEndBluetooth,
      (AutoTrigger.wifi, false) => l10n.autoTriggerWifi,
      (AutoTrigger.wifi, true) => l10n.autoEndWifi,
      (AutoTrigger.time, _) => l10n.autoTriggerTime,
      (AutoTrigger.battery, _) => l10n.autoTriggerBattery,
      (AutoTrigger.unlock, _) => l10n.autoTriggerUnlock,
    };

/// The trigger with what it concerns filled in; [apps] maps package to label.
String triggerTitle(AppLocalizations l10n, Automation auto, Map<String, String> apps) {
  final off = auto.off;
  final pkg = auto.triggerPackage;
  final value = auto.triggerValue;
  final number = auto.number;
  return switch (auto.trigger) {
    AutoTrigger.appOpened when pkg != null =>
      off ? l10n.autoEndAppNamed(apps[pkg] ?? pkg) : l10n.autoTriggerAppNamed(apps[pkg] ?? pkg),
    AutoTrigger.bluetooth when value != null =>
      off ? l10n.autoBluetoothOff(auto.triggerLabel ?? value) : l10n.autoBluetoothOn(auto.triggerLabel ?? value),
    AutoTrigger.wifi when value != null => off ? l10n.autoWifiOff(value) : l10n.autoWifiOn(value),
    AutoTrigger.time when number != null => l10n.autoTimeAt(clockText(number)),
    AutoTrigger.battery when number != null => l10n.autoBatteryAt(number),
    _ => triggerKindTitle(l10n, auto.trigger, off: off),
  };
}

String actionKindTitle(AppLocalizations l10n, AutoActionKind kind) => switch (kind) {
      AutoActionKind.openApp => l10n.autoActionOpenApp,
      AutoActionKind.closeApp => l10n.autoActionCloseApp,
      AutoActionKind.media => l10n.autoActionMedia,
      AutoActionKind.wifi => l10n.autoActionWifi,
      AutoActionKind.bluetooth => l10n.autoActionBluetooth,
      AutoActionKind.data => l10n.autoActionData,
      AutoActionKind.airplane => l10n.autoActionAirplane,
      AutoActionKind.rotation => l10n.autoActionRotation,
      AutoActionKind.brightness => l10n.autoActionBrightness,
      AutoActionKind.darkMode => l10n.autoActionDarkMode,
      AutoActionKind.screenTimeout => l10n.autoActionScreenTimeout,
      AutoActionKind.fps => l10n.autoActionFps,
      AutoActionKind.dnd => l10n.autoActionDnd,
      AutoActionKind.ringer => l10n.autoActionRinger,
      AutoActionKind.mediaVolume => l10n.autoActionMediaVolume,
      AutoActionKind.ringVolume => l10n.autoActionRingVolume,
      AutoActionKind.flashlight => l10n.autoActionFlashlight,
      AutoActionKind.batterySaver => l10n.autoActionBatterySaver,
      AutoActionKind.wait => l10n.autoActionWait,
    };

String _duration(AppLocalizations l10n, int seconds) =>
    seconds < 60 ? l10n.autoSeconds(seconds) : l10n.autoMinutes(seconds ~/ 60);

/// How a percent or choice value reads, such as "40%", "1 min" or "Vibrate".
String valueLabel(AppLocalizations l10n, AutoActionKind kind, int value) => switch (kind) {
      AutoActionKind.screenTimeout || AutoActionKind.wait => _duration(l10n, value),
      AutoActionKind.fps => value == 0 ? l10n.presetOff : l10n.presetFps(value),
      AutoActionKind.ringer => [l10n.autoRingerSilent, l10n.autoRingerVibrate, l10n.autoRingerNormal][value.clamp(0, 2)],
      AutoActionKind.media => [l10n.autoMediaPlayPause, l10n.autoMediaNext, l10n.autoMediaPrevious][value.clamp(0, 2)],
      _ => '$value%',
    };

String actionTitle(AppLocalizations l10n, AutoAction action, Map<String, String> apps) {
  final kind = action.kind;
  final pkg = action.packageName;
  final value = action.value;
  return switch (kind.input) {
    ActionInput.app when pkg != null => kind == AutoActionKind.openApp
        ? l10n.autoActionOpenAppNamed(apps[pkg] ?? pkg)
        : l10n.autoActionCloseAppNamed(apps[pkg] ?? pkg),
    ActionInput.toggle => '${actionKindTitle(l10n, kind)} · ${action.on ? l10n.autoOn : l10n.autoOff}',
    ActionInput.percent || ActionInput.choice when value != null =>
      '${actionKindTitle(l10n, kind)} · ${valueLabel(l10n, kind, value)}',
    _ => actionKindTitle(l10n, kind),
  };
}

/// "Mon Tue · 08:00–18:00 · While charging", or null when the rule always runs.
String? conditionsText(BuildContext context, Automation auto) {
  if (!auto.hasConditions) return null;
  final l10n = AppLocalizations.of(context);
  final names = weekdayNames(context);
  return [
    if (auto.days != Automation.allDays) [for (var i = 0; i < 7; i++) if (auto.days & (1 << i) != 0) names[i]].join(' '),
    if (auto.hasWindow) '${clockText(auto.onlyFrom!)}–${clockText(auto.onlyTo!)}',
    if (auto.onlyCharging) l10n.autoOnlyCharging,
  ].join(' · ');
}

/// Steps that go through Shizuku; the add sheet says so.
const _shellKinds = {
  AutoActionKind.closeApp,
  AutoActionKind.wifi,
  AutoActionKind.bluetooth,
  AutoActionKind.data,
  AutoActionKind.airplane,
  AutoActionKind.darkMode,
  AutoActionKind.batterySaver,
  AutoActionKind.dnd,
  AutoActionKind.brightness,
};

/// The add sheet's sections, in order.
List<(String, List<AutoActionKind>)> actionGroups(AppLocalizations l10n) => [
      (l10n.autoGroupApps, [AutoActionKind.openApp, AutoActionKind.closeApp, AutoActionKind.media]),
      (
        l10n.autoGroupConnections,
        [AutoActionKind.wifi, AutoActionKind.bluetooth, AutoActionKind.data, AutoActionKind.airplane],
      ),
      (
        l10n.autoGroupScreen,
        [
          AutoActionKind.rotation,
          AutoActionKind.brightness,
          AutoActionKind.darkMode,
          AutoActionKind.screenTimeout,
          AutoActionKind.fps,
        ],
      ),
      (
        l10n.autoGroupSound,
        [AutoActionKind.dnd, AutoActionKind.ringer, AutoActionKind.mediaVolume, AutoActionKind.ringVolume],
      ),
      (l10n.autoGroupDevice, [AutoActionKind.flashlight, AutoActionKind.batterySaver, AutoActionKind.wait]),
    ];

/// Ready-made rules for the empty state; open apps are left for the user to pick.
enum AutoTemplate {
  game(Icons.sports_esports),
  music(Icons.headphones),
  quiet(Icons.bedtime),
  saver(Icons.battery_saver);

  const AutoTemplate(this.icon);

  final IconData icon;

  String title(AppLocalizations l10n) => switch (this) {
        game => l10n.autoTemplateGame,
        music => l10n.autoTemplateMusic,
        quiet => l10n.autoTemplateQuiet,
        saver => l10n.autoTemplateSaver,
      };

  Automation build() {
    final id = Automation.newId();
    return switch (this) {
      game => Automation(id: id, trigger: AutoTrigger.gamepad, revert: true, actions: const [
          AutoAction(AutoActionKind.rotation),
          AutoAction(AutoActionKind.fps, value: 144),
          AutoAction(AutoActionKind.openApp),
        ]),
      music => Automation(id: id, trigger: AutoTrigger.headphones, actions: const [
          AutoAction(AutoActionKind.mediaVolume, value: 40),
          AutoAction(AutoActionKind.openApp),
        ]),
      quiet => Automation(id: id, trigger: AutoTrigger.time, number: 22 * 60 + 30, actions: const [
          AutoAction(AutoActionKind.dnd),
          AutoAction(AutoActionKind.darkMode),
          AutoAction(AutoActionKind.brightness, value: 20),
        ]),
      saver => Automation(id: id, trigger: AutoTrigger.battery, number: 20, actions: const [
          AutoAction(AutoActionKind.batterySaver),
          AutoAction(AutoActionKind.brightness, value: 30),
        ]),
    };
  }
}

class AutomationScreen extends StatefulWidget {
  const AutomationScreen({super.key, required this.refresh});

  final Listenable refresh;

  @override
  State<AutomationScreen> createState() => _AutomationScreenState();
}

class _AutomationScreenState extends State<AutomationScreen> {
  List<Automation> _all = const [];
  List<AppEntry> _apps = const [];

  Map<String, String> get _labels => {for (final a in _apps) a.packageName: a.label};

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_load);
    _load();
    _loadApps();
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final all = await NativeBridge.automations();
    if (mounted) setState(() => _all = all);
  }

  Future<void> _loadApps() async {
    try {
      final apps = sortApps(await NativeBridge.listApps());
      if (mounted) setState(() => _apps = apps);
    } catch (_) {
      // The picker shows an empty list; rules still save without labels.
    }
  }

  Future<void> _save(List<Automation> all) async {
    setState(() => _all = all);
    await NativeBridge.setAutomations(all);
  }

  void _put(Automation auto) {
    final index = _all.indexWhere((a) => a.id == auto.id);
    _save(index < 0 ? [..._all, auto] : ([..._all]..[index] = auto));
  }

  /// New rules start like iOS Shortcuts: pick the trigger first, then the steps.
  Future<void> _create() async {
    final trigger = await pickTrigger(context);
    if (trigger == null || !mounted) return;
    await _edit(Automation(id: Automation.newId(), trigger: AutoTrigger.charger).withTrigger(trigger), isNew: true);
  }

  Future<void> _edit(Automation auto, {bool isNew = false}) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await Navigator.of(context).push<_EditResult>(MaterialPageRoute(
      builder: (_) => AutomationEditor(initial: auto, isNew: isNew, apps: _apps),
    ));
    if (result == null) return;
    if (result.deleted) {
      await _save(_all.where((a) => a.id != auto.id).toList());
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.autoDeleted)));
    } else {
      _put(result.automation!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = _labels;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ScreenHeader(title: l10n.titleAuto, subtitle: l10n.autoSubtitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel(l10n.autoSectionMine, trailing: _all.isEmpty ? null : '${_all.length}'),
                if (_all.isEmpty)
                  Panel(
                    child: Text(l10n.autoEmpty, style: const TextStyle(fontSize: 13, height: 1.5, color: Palette.muted)),
                  )
                else
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final (i, auto) in _all.indexed) ...[
                          if (i > 0) const InsetDivider(indent: 72),
                          _RuleRow(
                            automation: auto,
                            labels: labels,
                            onTap: () => _edit(auto),
                            onChanged: (v) => _put(auto.copyWith(enabled: v)),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.autoNew),
                ),
                const SizedBox(height: 28),
                SectionLabel(l10n.autoSectionStart),
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, template) in AutoTemplate.values.indexed) ...[
                        if (i > 0) const InsetDivider(indent: 72),
                        Builder(builder: (context) {
                          final sample = template.build();
                          return _StepRow(
                            icon: template.icon,
                            title: template.title(l10n),
                            subtitle: [
                              triggerTitle(l10n, sample, const {}),
                              for (final a in sample.actions) actionKindTitle(l10n, a.kind),
                            ].join('  →  '),
                            trailing: const Icon(Icons.add_circle_outline, color: Palette.muted),
                            onTap: () => _edit(template.build(), isNew: true),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.automation, required this.labels, required this.onTap, required this.onChanged});

  final Automation automation;
  final Map<String, String> labels;
  final VoidCallback onTap;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _StepRow(
      icon: automation.trigger.icon,
      title: l10n.autoWhenTitle(triggerTitle(l10n, automation, labels)),
      subtitle: automation.actions.map((a) => actionTitle(l10n, a, labels)).join(' · '),
      note: conditionsText(context, automation),
      dimmed: !automation.enabled,
      onTap: onTap,
      trailing: Switch(value: automation.enabled, onChanged: onChanged),
    );
  }
}

/// The row used everywhere on this tab: round icon, title, optional subtitle, trailing control.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.note,
    this.leading,
    this.trailing,
    this.onTap,
    this.dimmed = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// A quieter second line, such as the rule's conditions.
  final String? note;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              leading ??
                  ExcludeSemantics(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(color: Palette.raised, shape: BoxShape.circle),
                      child: Icon(icon, size: 20, color: dimmed ? Palette.dim : Palette.text),
                    ),
                  ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 15, color: dimmed ? Palette.muted : Palette.text)),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: const TextStyle(fontSize: 12, height: 1.4, color: Palette.muted)),
                    ],
                    if (note != null) ...[
                      const SizedBox(height: 2),
                      Text(note!, style: const TextStyle(fontSize: 12, height: 1.4, color: Palette.dim)),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of pill buttons, one selected; used for every pick-one setting in the editor.
class _Segments<T> extends StatelessWidget {
  const _Segments({required this.values, required this.selected, required this.label, required this.onSelected});

  final List<T> values;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final value in values)
          Semantics(
            button: true,
            selected: value == selected,
            child: Material(
              color: value == selected ? Palette.text : Palette.raised,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onSelected(value),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 36, minWidth: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Text(
                      label(value),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: value == selected ? FontWeight.w600 : FontWeight.w400,
                        color: value == selected ? Palette.ground : Palette.textSoft,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _EditResult {
  const _EditResult.saved(Automation this.automation) : deleted = false;
  const _EditResult.deleted()
      : automation = null,
        deleted = true;

  final Automation? automation;
  final bool deleted;
}

/// Full-screen editor: "When", then the "Do" steps, then "Only when", like a Shortcuts automation.
class AutomationEditor extends StatefulWidget {
  const AutomationEditor({super.key, required this.initial, required this.isNew, required this.apps});

  final Automation initial;
  final bool isNew;
  final List<AppEntry> apps;

  @override
  State<AutomationEditor> createState() => _AutomationEditorState();
}

class _AutomationEditorState extends State<AutomationEditor> {
  late Automation _auto = widget.initial;

  Map<String, String> get _labels => {for (final a in widget.apps) a.packageName: a.label};

  void _update(Automation next) => setState(() => _auto = next);

  void _setActions(List<AutoAction> actions) => _update(_auto.copyWith(actions: actions));

  void _setAction(int index, AutoAction action) => _setActions([..._auto.actions]..[index] = action);

  Future<void> _changeTrigger() async {
    final trigger = await pickTrigger(context, current: _auto.trigger);
    if (trigger != null && trigger != _auto.trigger) _update(_auto.withTrigger(trigger));
  }

  Future<void> _changeTriggerApp() async {
    final pkg = await pickApp(context, widget.apps);
    if (pkg != null) _update(_auto.copyWith(triggerPackage: pkg));
  }

  Future<void> _changeDevice() async {
    final l10n = AppLocalizations.of(context);
    final devices = await NativeBridge.bluetoothDevices();
    if (!mounted) return;
    if (devices == null || devices.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.autoNoDevices)));
      return;
    }
    final picked = await _pick<({String address, String name})>(
      context,
      title: l10n.autoChooseDevice,
      options: devices,
      icon: (_) => Icons.bluetooth,
      label: (d) => d.name,
      selected: devices.where((d) => d.address == _auto.triggerValue).firstOrNull,
    );
    if (picked != null) _update(_auto.copyWith(triggerValue: picked.address, triggerLabel: picked.name));
  }

  Future<void> _changeWifi() async {
    final l10n = AppLocalizations.of(context);
    final networks = await NativeBridge.wifiNetworks();
    if (!mounted) return;
    // The empty string stands for "any network".
    final picked = await _pick<String>(
      context,
      title: l10n.autoChooseWifi,
      options: ['', ...networks],
      icon: (n) => n.isEmpty ? Icons.wifi_find : Icons.wifi,
      label: (n) => n.isEmpty ? l10n.autoAnyWifi : n,
      selected: _auto.triggerValue ?? '',
      footer: networks.isEmpty ? l10n.autoNoWifi : null,
    );
    if (picked != null) _update(_auto.copyWith(triggerValue: picked.isEmpty ? null : picked));
  }

  Future<int?> _pickTime(int minute) async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    return time == null ? null : time.hour * 60 + time.minute;
  }

  Future<void> _addAction() async {
    final kind = await pickActionKind(context);
    if (kind == null || !mounted) return;
    var action = AutoAction.of(kind);
    if (kind.needsApp) {
      final pkg = await pickApp(context, widget.apps);
      if (pkg == null) return;
      action = action.copyWith(packageName: pkg);
    }
    _setActions([..._auto.actions, action]);
  }

  Future<void> _changeActionApp(int index) async {
    final pkg = await pickApp(context, widget.apps);
    if (pkg != null) _setAction(index, _auto.actions[index].copyWith(packageName: pkg));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = _labels;
    final complete = _auto.isComplete;
    final trigger = _auto.trigger;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? l10n.autoNew : l10n.autoEdit, style: AppText.heading.copyWith(fontSize: 18)),
        actions: [
          TextButton(
            onPressed: complete ? () => Navigator.of(context).pop(_EditResult.saved(_auto)) : null,
            child: Text(l10n.autoSave),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          SectionLabel(l10n.autoWhen),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StepRow(
                  icon: trigger.icon,
                  title: triggerKindTitle(l10n, trigger),
                  trailing: const Icon(Icons.chevron_right, color: Palette.muted),
                  onTap: _changeTrigger,
                ),
                if (trigger.hasEnd)
                  _Inset(
                    child: _Segments<bool>(
                      values: const [false, true],
                      selected: _auto.off,
                      label: (off) => triggerKindTitle(l10n, trigger, off: off),
                      onSelected: (off) => _update(_auto.copyWith(off: off)),
                    ),
                  ),
                ..._triggerDetail(l10n, labels),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Icon(Icons.arrow_downward, size: 20, color: Palette.muted),
          ),
          SectionLabel(l10n.autoDo),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, action) in _auto.actions.indexed) ...[
                  if (i > 0) const InsetDivider(indent: 72),
                  _ActionStep(
                    action: action,
                    labels: labels,
                    onChanged: (a) => _setAction(i, a),
                    onPickApp: () => _changeActionApp(i),
                    onRemove: () => _setActions([..._auto.actions]..removeAt(i)),
                    onMoveUp: i == 0
                        ? null
                        : () => _setActions([..._auto.actions]
                          ..removeAt(i)
                          ..insert(i - 1, action)),
                  ),
                ],
                if (_auto.actions.isNotEmpty) const InsetDivider(indent: 72),
                _StepRow(icon: Icons.add, title: l10n.autoAddAction, onTap: _addAction),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SectionLabel(l10n.autoOnlyWhen),
          _Conditions(auto: _auto, onChanged: _update, pickTime: _pickTime),
          if (_auto.canRevert) ...[
            const SizedBox(height: 12),
            Panel(
              padding: EdgeInsets.zero,
              child: _SwitchRow(
                icon: Icons.undo,
                title: l10n.autoRevert,
                subtitle: l10n.autoRevertHint(triggerKindTitle(l10n, trigger, off: true)),
                value: _auto.revert,
                onChanged: (v) => _update(_auto.copyWith(revert: v)),
              ),
            ),
          ],
          if (!complete) ...[
            const SizedBox(height: 12),
            Text(l10n.autoIncomplete, style: const TextStyle(fontSize: 12, color: Palette.muted)),
          ],
          if (!widget.isNew) ...[
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(const _EditResult.deleted()),
              style: OutlinedButton.styleFrom(foregroundColor: Palette.heat, side: const BorderSide(color: Palette.heatLine)),
              icon: const Icon(Icons.delete_outline),
              label: Text(l10n.autoDelete),
            ),
          ],
        ],
      ),
    );
  }

  /// The extra setting each trigger needs: which app, device, network, time or level.
  List<Widget> _triggerDetail(AppLocalizations l10n, Map<String, String> labels) {
    final pkg = _auto.triggerPackage;
    final number = _auto.number;
    return switch (_auto.trigger) {
      AutoTrigger.appOpened => [
          const InsetDivider(indent: 72),
          _StepRow(
            icon: Icons.apps,
            leading: pkg == null ? null : AppIcon(packageName: pkg, size: 40),
            title: pkg == null ? l10n.autoChooseApp : (labels[pkg] ?? pkg),
            subtitle: pkg == null ? l10n.autoNeedsApp : null,
            trailing: const Icon(Icons.chevron_right, color: Palette.muted),
            onTap: _changeTriggerApp,
          ),
        ],
      AutoTrigger.bluetooth => [
          const InsetDivider(indent: 72),
          _StepRow(
            icon: Icons.bluetooth_searching,
            title: _auto.triggerLabel ?? l10n.autoChooseDevice,
            subtitle: _auto.triggerValue == null ? l10n.autoNeedsApp : null,
            trailing: const Icon(Icons.chevron_right, color: Palette.muted),
            onTap: _changeDevice,
          ),
        ],
      AutoTrigger.wifi => [
          const InsetDivider(indent: 72),
          _StepRow(
            icon: Icons.wifi_find,
            title: _auto.triggerValue ?? l10n.autoAnyWifi,
            trailing: const Icon(Icons.chevron_right, color: Palette.muted),
            onTap: _changeWifi,
          ),
        ],
      AutoTrigger.time when number != null => [
          const InsetDivider(indent: 72),
          InkWell(
            onTap: () async {
              final picked = await _pickTime(number);
              if (picked != null) _update(_auto.copyWith(number: picked));
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Text(clockText(number), style: AppText.dot.copyWith(fontSize: 64, height: 1.1)),
            ),
          ),
        ],
      AutoTrigger.battery => [
          _Inset(
            label: l10n.autoBatteryBelow,
            child: _Segments<int>(
              values: const [5, 10, 15, 20, 30, 50],
              selected: number,
              label: (p) => '$p%',
              onSelected: (p) => _update(_auto.copyWith(number: p)),
            ),
          ),
        ],
      _ => const [],
    };
  }
}

/// Indented content under a row, with an optional caption.
class _Inset extends StatelessWidget {
  const _Inset({required this.child, this.label});

  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(label!, style: const TextStyle(fontSize: 12, color: Palette.muted)),
            const SizedBox(height: 8),
          ],
          child,
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.icon, required this.title, required this.value, required this.onChanged, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => _StepRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => onChanged(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      );
}

/// Days, an hour window and "while charging".
class _Conditions extends StatelessWidget {
  const _Conditions({required this.auto, required this.onChanged, required this.pickTime});

  final Automation auto;
  final ValueChanged<Automation> onChanged;
  final Future<int?> Function(int minute) pickTime;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final names = weekdayNames(context);
    final from = auto.onlyFrom;
    final to = auto.onlyTo;

    Widget timeButton(String label, int minute, ValueChanged<int> onPicked) => Expanded(
          child: OutlinedButton(
            onPressed: () async {
              final picked = await pickTime(minute);
              if (picked != null) onPicked(picked);
            },
            child: Text('$label  ${clockText(minute)}'),
          ),
        );

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Inset(
            label: auto.days == Automation.allDays ? '${l10n.autoDays} · ${l10n.autoEveryDay}' : l10n.autoDays,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 7; i++)
                    _DayDot(
                      label: names[i],
                      on: auto.days & (1 << i) != 0,
                      onTap: () => onChanged(auto.copyWith(days: auto.days ^ (1 << i))),
                    ),
                ],
              ),
            ),
          ),
          const InsetDivider(indent: 72),
          _SwitchRow(
            icon: Icons.schedule,
            title: l10n.autoTimeWindow,
            value: auto.hasWindow,
            onChanged: (on) => onChanged(on
                ? auto.copyWith(onlyFrom: 8 * 60, onlyTo: 18 * 60)
                : auto.copyWith(onlyFrom: null, onlyTo: null)),
          ),
          if (from != null && to != null)
            _Inset(
              child: Row(
                children: [
                  timeButton(l10n.autoWindowFrom, from, (m) => onChanged(auto.copyWith(onlyFrom: m))),
                  const SizedBox(width: 8),
                  timeButton(l10n.autoWindowTo, to, (m) => onChanged(auto.copyWith(onlyTo: m))),
                ],
              ),
            ),
          const InsetDivider(indent: 72),
          _SwitchRow(
            icon: Icons.power,
            title: l10n.autoOnlyCharging,
            value: auto.onlyCharging,
            onChanged: (v) => onChanged(auto.copyWith(onlyCharging: v)),
          ),
        ],
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? Palette.text : Palette.raised,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox.square(
              dimension: 40,
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: on ? Palette.ground : Palette.muted),
                ),
              ),
            ),
          ),
        ),
      );
}

/// One "Do" step with its own control: a switch, a slider, pills or an app.
class _ActionStep extends StatelessWidget {
  const _ActionStep({
    required this.action,
    required this.labels,
    required this.onChanged,
    required this.onPickApp,
    required this.onRemove,
    this.onMoveUp,
  });

  final AutoAction action;
  final Map<String, String> labels;
  final ValueChanged<AutoAction> onChanged;
  final VoidCallback onPickApp;
  final VoidCallback onRemove;
  final VoidCallback? onMoveUp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final kind = action.kind;
    final pkg = action.packageName;
    final value = action.value ?? kind.defaultValue ?? 0;
    final tools = [
      if (onMoveUp != null)
        IconButton(
          onPressed: onMoveUp,
          tooltip: l10n.autoMoveUp,
          icon: const Icon(Icons.arrow_upward, size: 20, color: Palette.dim),
        ),
      IconButton(
        onPressed: onRemove,
        tooltip: l10n.autoRemove,
        icon: const Icon(Icons.remove_circle_outline, color: Palette.muted),
      ),
    ];

    final header = _StepRow(
      icon: kind.icon,
      leading: kind.needsApp && pkg != null ? AppIcon(packageName: pkg, size: 40) : null,
      title: kind.needsApp ? actionTitle(l10n, action, labels) : actionKindTitle(l10n, kind),
      subtitle: switch (kind.input) {
        ActionInput.app when pkg == null => l10n.autoNeedsApp,
        ActionInput.percent => '$value%',
        _ => null,
      },
      onTap: switch (kind.input) {
        ActionInput.app => onPickApp,
        ActionInput.toggle => () => onChanged(action.copyWith(on: !action.on)),
        _ => null,
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (kind.input == ActionInput.toggle) Switch(value: action.on, onChanged: (v) => onChanged(action.copyWith(on: v))),
          ...tools,
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (kind.input == ActionInput.percent)
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 0, 8, 8),
            child: Slider(
              value: value.toDouble().clamp(0, 100),
              max: 100,
              divisions: 20,
              label: '$value%',
              onChanged: (v) => onChanged(action.copyWith(value: v.round())),
            ),
          ),
        if (kind.input == ActionInput.choice)
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 0, 16, 16),
            child: _Segments<int>(
              values: kind.choices,
              selected: value,
              label: (v) => valueLabel(l10n, kind, v),
              onSelected: (v) => onChanged(action.copyWith(value: v)),
            ),
          ),
      ],
    );
  }
}

Future<AutoTrigger?> pickTrigger(BuildContext context, {AutoTrigger? current}) {
  final l10n = AppLocalizations.of(context);
  return _pick<AutoTrigger>(
    context,
    title: l10n.autoChooseTrigger,
    options: AutoTrigger.values,
    icon: (t) => t.icon,
    label: (t) => triggerKindTitle(l10n, t),
    selected: current,
  );
}

/// The add-step sheet, grouped like iOS Shortcuts' action list.
Future<AutoActionKind?> pickActionKind(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showModalBottomSheet<AutoActionKind>(
    context: context,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(l10n.autoAddAction, style: AppText.heading.copyWith(fontSize: 17)),
          ),
          for (final (title, kinds) in actionGroups(l10n)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
              child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Palette.muted)),
            ),
            for (final kind in kinds)
              _StepRow(
                icon: kind.icon,
                title: actionKindTitle(l10n, kind),
                note: _shellKinds.contains(kind) ? l10n.autoNeedsShizuku : null,
                onTap: () => Navigator.of(context).pop(kind),
              ),
          ],
        ],
      ),
    ),
  );
}

Future<T?> _pick<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required IconData Function(T) icon,
  required String Function(T) label,
  T? selected,
  String? footer,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(title, style: AppText.heading.copyWith(fontSize: 17)),
              ),
              for (final option in options)
                _StepRow(
                  icon: icon(option),
                  title: label(option),
                  trailing: option == selected ? const Icon(Icons.check, color: Palette.text) : null,
                  onTap: () => Navigator.of(context).pop(option),
                ),
              if (footer != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                  child: Text(footer, style: const TextStyle(fontSize: 12, color: Palette.muted)),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );

/// Searchable app list in a tall sheet; returns the chosen package.
Future<String?> pickApp(BuildContext context, List<AppEntry> apps) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _AppPicker(apps: apps),
    );

class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.apps});

  final List<AppEntry> apps;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final q = _query.toLowerCase();
    final apps = widget.apps
        .where((a) => q.isEmpty || a.label.toLowerCase().contains(q) || a.packageName.contains(q))
        .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: l10n.autoSearchApps,
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Palette.raised,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: controller,
              itemCount: apps.length,
              itemBuilder: (context, i) {
                final app = apps[i];
                return ListTile(
                  leading: AppIcon(packageName: app.packageName, size: 36),
                  title: Text(app.label),
                  onTap: () => Navigator.of(context).pop(app.packageName),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
