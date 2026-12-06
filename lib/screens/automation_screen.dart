import 'package:flutter/material.dart';

import '../l10n/gen/app_localizations.dart';
import '../models/automation.dart';
import '../native/native_bridge.dart';
import '../theme.dart';
import '../widgets/panel.dart';
import 'profiles_screen.dart' show AppIcon, sortApps;

/// Names shown for each trigger and action; [apps] maps package to label.
String triggerTitle(AppLocalizations l10n, Automation auto, Map<String, String> apps) => switch (auto.trigger) {
      AutoTrigger.headphones => l10n.autoTriggerHeadphones,
      AutoTrigger.gamepad => l10n.autoTriggerGamepad,
      AutoTrigger.charger => l10n.autoTriggerCharger,
      AutoTrigger.appOpened => auto.triggerPackage == null
          ? l10n.autoTriggerApp
          : l10n.autoTriggerAppNamed(apps[auto.triggerPackage] ?? auto.triggerPackage!),
    };

String triggerKindTitle(AppLocalizations l10n, AutoTrigger trigger) =>
    triggerTitle(l10n, Automation(id: '', trigger: trigger), const {});

String actionTitle(AppLocalizations l10n, AutoAction action, Map<String, String> apps) => switch (action.kind) {
      AutoActionKind.openApp => action.packageName == null
          ? l10n.autoActionOpenApp
          : l10n.autoActionOpenAppNamed(apps[action.packageName] ?? action.packageName!),
      AutoActionKind.rotation => '${l10n.autoActionRotation} · ${action.on ? l10n.autoOn : l10n.autoOff}',
      AutoActionKind.dnd => '${l10n.autoActionDnd} · ${action.on ? l10n.autoOn : l10n.autoOff}',
    };

String actionKindTitle(AppLocalizations l10n, AutoActionKind kind) => switch (kind) {
      AutoActionKind.openApp => l10n.autoActionOpenApp,
      AutoActionKind.rotation => l10n.autoActionRotation,
      AutoActionKind.dnd => l10n.autoActionDnd,
    };

/// Ready-made rules for the empty state; open apps are left for the user to pick.
enum AutoTemplate {
  game(Icons.sports_esports, AutoTrigger.gamepad, [
    AutoAction(AutoActionKind.rotation),
    AutoAction(AutoActionKind.openApp),
  ]),
  music(Icons.headphones, AutoTrigger.headphones, [AutoAction(AutoActionKind.openApp)]),
  quiet(Icons.bedtime, AutoTrigger.charger, [AutoAction(AutoActionKind.dnd)]);

  const AutoTemplate(this.icon, this.trigger, this.actions);

  final IconData icon;
  final AutoTrigger trigger;
  final List<AutoAction> actions;

  String title(AppLocalizations l10n) => switch (this) {
        game => l10n.autoTemplateGame,
        music => l10n.autoTemplateMusic,
        quiet => l10n.autoTemplateQuiet,
      };

  Automation build() => Automation(id: Automation.newId(), trigger: trigger, actions: actions);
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
    var auto = Automation(id: Automation.newId(), trigger: trigger);
    if (trigger.needsApp) {
      final pkg = await pickApp(context, _apps);
      if (pkg == null || !mounted) return;
      auto = auto.copyWith(triggerPackage: pkg);
    }
    await _edit(auto, isNew: true);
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
                        _StepRow(
                          icon: template.icon,
                          title: template.title(l10n),
                          subtitle: [
                            triggerKindTitle(l10n, template.trigger),
                            for (final a in template.actions) actionKindTitle(l10n, a.kind),
                          ].join('  →  '),
                          trailing: const Icon(Icons.add_circle_outline, color: Palette.muted),
                          onTap: () => _edit(template.build(), isNew: true),
                        ),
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
    this.leading,
    this.trailing,
    this.onTap,
    this.dimmed = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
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

class _EditResult {
  const _EditResult.saved(Automation this.automation) : deleted = false;
  const _EditResult.deleted()
      : automation = null,
        deleted = true;

  final Automation? automation;
  final bool deleted;
}

/// Full-screen editor: a "When" block on top, the "Do" steps below, like a Shortcuts automation.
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

  void _setActions(List<AutoAction> actions) => setState(() => _auto = _auto.copyWith(actions: actions));

  Future<void> _changeTrigger() async {
    final trigger = await pickTrigger(context, current: _auto.trigger);
    if (trigger == null || !mounted) return;
    String? pkg;
    if (trigger.needsApp) {
      pkg = await pickApp(context, widget.apps);
      if (pkg == null) return;
    }
    setState(() => _auto = _auto.copyWith(trigger: trigger, triggerPackage: pkg));
  }

  Future<void> _changeTriggerApp() async {
    final pkg = await pickApp(context, widget.apps);
    if (pkg != null) setState(() => _auto = _auto.copyWith(triggerPackage: pkg));
  }

  Future<void> _addAction() async {
    final kind = await _pick<AutoActionKind>(
      context,
      title: AppLocalizations.of(context).autoAddAction,
      options: AutoActionKind.values,
      icon: (k) => k.icon,
      label: (k) => actionKindTitle(AppLocalizations.of(context), k),
    );
    if (kind == null || !mounted) return;
    var action = AutoAction(kind);
    if (kind.needsApp) {
      final pkg = await pickApp(context, widget.apps);
      if (pkg == null) return;
      action = action.copyWith(packageName: pkg);
    }
    _setActions([..._auto.actions, action]);
  }

  Future<void> _changeActionApp(int index) async {
    final pkg = await pickApp(context, widget.apps);
    if (pkg != null) _setActions([..._auto.actions]..[index] = _auto.actions[index].copyWith(packageName: pkg));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = _labels;
    final complete = _auto.isComplete;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ground,
        surfaceTintColor: Colors.transparent,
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
              children: [
                _StepRow(
                  icon: _auto.trigger.icon,
                  title: triggerKindTitle(l10n, _auto.trigger),
                  trailing: const Icon(Icons.chevron_right, color: Palette.muted),
                  onTap: _changeTrigger,
                ),
                if (_auto.trigger.needsApp) ...[
                  const InsetDivider(indent: 72),
                  _AppStep(packageName: _auto.triggerPackage, labels: labels, onTap: _changeTriggerApp),
                ],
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
                    onToggle: (v) => _setActions([..._auto.actions]..[i] = action.copyWith(on: v)),
                    onPickApp: () => _changeActionApp(i),
                    onRemove: () => _setActions([..._auto.actions]..removeAt(i)),
                  ),
                ],
                if (_auto.actions.isNotEmpty) const InsetDivider(indent: 72),
                _StepRow(
                  icon: Icons.add,
                  title: l10n.autoAddAction,
                  onTap: _addAction,
                ),
              ],
            ),
          ),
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
}

class _AppStep extends StatelessWidget {
  const _AppStep({required this.packageName, required this.labels, required this.onTap});

  final String? packageName;
  final Map<String, String> labels;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pkg = packageName;
    return _StepRow(
      icon: Icons.apps,
      leading: pkg == null ? null : AppIcon(packageName: pkg, size: 40),
      title: pkg == null ? l10n.autoChooseApp : (labels[pkg] ?? pkg),
      subtitle: pkg == null ? l10n.autoNeedsApp : null,
      trailing: const Icon(Icons.chevron_right, color: Palette.muted),
      onTap: onTap,
    );
  }
}

class _ActionStep extends StatelessWidget {
  const _ActionStep({
    required this.action,
    required this.labels,
    required this.onToggle,
    required this.onPickApp,
    required this.onRemove,
  });

  final AutoAction action;
  final Map<String, String> labels;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickApp;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final kind = action.kind;
    final pkg = action.packageName;
    final remove = IconButton(
      onPressed: onRemove,
      tooltip: l10n.autoRemove,
      icon: const Icon(Icons.remove_circle_outline, color: Palette.muted),
    );

    if (kind.needsApp) {
      return _StepRow(
        icon: kind.icon,
        leading: pkg == null ? null : AppIcon(packageName: pkg, size: 40),
        title: actionTitle(l10n, action, labels),
        subtitle: pkg == null ? l10n.autoNeedsApp : null,
        onTap: onPickApp,
        trailing: remove,
      );
    }
    return _StepRow(
      icon: kind.icon,
      title: actionKindTitle(l10n, kind),
      subtitle: action.on ? l10n.autoTurnOn : l10n.autoTurnOff,
      onTap: () => onToggle(!action.on),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Switch(value: action.on, onChanged: onToggle), remove],
      ),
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

Future<T?> _pick<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required IconData Function(T) icon,
  required String Function(T) label,
  T? selected,
}) =>
    showModalBottomSheet<T>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
            const SizedBox(height: 8),
          ],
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
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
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
