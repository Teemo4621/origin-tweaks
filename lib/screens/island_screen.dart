import 'package:flutter/material.dart';

import '../l10n/gen/app_localizations.dart';
import '../native/native_bridge.dart';
import '../theme.dart';
import '../widgets/panel.dart';

/// iOS system colors, matching what the service sends to the island.
abstract final class _IosColors {
  static const red = Color(0xFFFF453A);
  static const blue = Color(0xFF0A84FF);
  static const indigo = Color(0xFF5E5CE6);
  static const gray = Color(0xFF8E8E93);
}

/// One island behaviour. [key] matches IslandService's feature ids.
enum IslandFeature {
  idle('idle', Icons.panorama_wide_angle, _IosColors.gray),
  ringer('ringer', Icons.notifications_off, _IosColors.red),
  focus('focus', Icons.dark_mode, _IosColors.indigo),
  audio('audio', Icons.headphones, _IosColors.blue);

  const IslandFeature(this.key, this.icon, this.color);

  final String key;
  final IconData icon;
  final Color color;

  String title(AppLocalizations l10n) => switch (this) {
        idle => l10n.islandIdle,
        ringer => l10n.islandRinger,
        focus => l10n.islandFocus,
        audio => l10n.islandAudio,
      };

  String body(AppLocalizations l10n) => switch (this) {
        idle => l10n.islandIdleBody,
        ringer => l10n.islandRingerBody,
        focus => l10n.islandFocusBody,
        audio => l10n.islandAudioBody,
      };

  /// What the preview pill shows: left label, right value. Idle shows nothing.
  (String, String)? preview(AppLocalizations l10n) => switch (this) {
        idle => null,
        ringer => (l10n.islandPreviewRinger, l10n.islandPreviewSilent),
        focus => (l10n.islandPreviewFocus, l10n.islandPreviewOn),
        audio => (l10n.islandPreviewAudio, l10n.islandPreviewConnected),
      };
}

class IslandScreen extends StatefulWidget {
  const IslandScreen({super.key, required this.refresh});

  final Listenable refresh;

  @override
  State<IslandScreen> createState() => _IslandScreenState();
}

class _IslandScreenState extends State<IslandScreen> {
  Map<String, bool> _state = const {'vivo': true};
  IslandFeature? _previewing;
  int _previewToken = 0;

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final state = await NativeBridge.island();
    if (mounted) setState(() => _state = state);
  }

  bool _on(IslandFeature feature) => _state[feature.key] ?? false;

  Future<void> _set(IslandFeature feature, bool enabled) async {
    setState(() => _state = {..._state, feature.key: enabled});
    await NativeBridge.setIsland(feature.key, enabled);
  }

  /// Plays the alert in the preview and on the real island for the same 3 s.
  Future<void> _test(IslandFeature feature) async {
    final token = ++_previewToken;
    setState(() => _previewing = feature);
    await NativeBridge.testIsland(feature.key);
    await Future<void>.delayed(const Duration(seconds: 3));
    if (mounted && token == _previewToken) setState(() => _previewing = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final alerts = IslandFeature.values.where((f) => f != IslandFeature.idle);
    final idleOn = _on(IslandFeature.idle);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ScreenHeader(title: l10n.titleIsland, subtitle: l10n.islandSubtitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IslandPreview(
                  content: _previewing?.preview(l10n),
                  feature: _previewing,
                  visible: _previewing != null || idleOn,
                ),
                if (_state['vivo'] == false) ...[
                  const SizedBox(height: 12),
                  _Notice(text: l10n.islandNotVivo),
                ],
                const SizedBox(height: 28),
                SectionLabel(l10n.islandSectionIdle),
                Panel(
                  padding: EdgeInsets.zero,
                  radius: 18,
                  child: _FeatureRow(
                    feature: IslandFeature.idle,
                    enabled: idleOn,
                    onChanged: (v) => _set(IslandFeature.idle, v),
                  ),
                ),
                const SizedBox(height: 28),
                SectionLabel(l10n.islandSectionAlerts, trailing: l10n.islandTapToTest),
                Panel(
                  padding: EdgeInsets.zero,
                  radius: 18,
                  child: Column(
                    children: [
                      for (final (i, feature) in alerts.indexed) ...[
                        if (i > 0) const InsetDivider(indent: 72),
                        _FeatureRow(
                          feature: feature,
                          enabled: _on(feature),
                          onChanged: (v) => _set(feature, v),
                          onTest: () => _test(feature),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.islandOverlapNote,
                  style: const TextStyle(fontSize: 12, height: 1.5, color: Palette.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A phone-top mock: the island grows from an idle pill into an alert, like iOS.
class IslandPreview extends StatelessWidget {
  const IslandPreview({super.key, required this.content, required this.feature, required this.visible});

  final (String, String)? content;
  final IslandFeature? feature;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final content = this.content;
    final expanded = content != null;
    final color = feature?.color ?? _IosColors.gray;

    return Container(
      height: 120,
      decoration: BoxDecoration(color: Palette.surface, borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: const DotGrid(),
        child: Center(
          child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: visible ? 1 : 0.25,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          width: expanded ? 280 : 120,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF2C2C2E)),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: !expanded
                ? const SizedBox.shrink()
                : Row(
                    key: ValueKey(feature),
                    children: [
                      const SizedBox(width: 6),
                      Icon(feature!.icon, size: 18, color: color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          content.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
                        child: Text(
                          content.$2,
                          style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.feature, required this.enabled, required this.onChanged, this.onTest});

  final IslandFeature feature;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onTest;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return InkWell(
      onTap: onTest,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: Palette.raised, shape: BoxShape.circle),
                child: Icon(feature.icon, size: 20, color: Palette.text),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(feature.title(l10n), style: const TextStyle(fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(feature.body(l10n), style: const TextStyle(fontSize: 12, height: 1.4, color: Palette.muted)),
                ],
              ),
            ),
            if (onTest != null)
              IconButton(
                onPressed: onTest,
                tooltip: l10n.islandTest,
                icon: const Icon(Icons.play_circle_outline, color: Palette.muted),
              ),
            Switch(value: enabled, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Panel(
        radius: 14,
        padding: const EdgeInsets.all(12),
        color: Palette.heatSoft,
        borderColor: Palette.heatLine,
        child: Row(
          children: [
            const Icon(Icons.info_outline, size: 18, color: Palette.heatText),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 12, color: Palette.heatText))),
          ],
        ),
      );
}
