import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/gen/app_localizations.dart';
import '../models/widget_look.dart';
import '../native/native_bridge.dart';
import '../theme.dart';
import '../widgets/panel.dart';

const _styles = {
  'clock': ['split', 'thin', 'stack', 'calendar', 'analog'],
  'music': ['card', 'art', 'pill'],
  'battery': ['ring', 'bar'],
};

const fontNames = {
  'anton': 'Anton',
  'bebas': 'Bebas Neue',
  'kanitThin': 'Kanit Thin',
  'kanitLight': 'Kanit Light',
  'kanitBold': 'Kanit Bold',
  'outfit': 'Outfit',
  'playfair': 'Playfair',
  'bai': 'Bai Jamjuree',
  'mono': 'Plex Mono',
};

const _accents = [
  0xFFFFFFFF, 0xFFFF9F0A, 0xFFFF453A, 0xFFFF375F, 0xFFBF5AF2, //
  0xFF5E5CE6, 0xFF0A84FF, 0xFF64D2FF, 0xFF30D158, 0xFFFFD60A,
];

/// Size in dp a widget of [kind]/[style] gets by default, for previews.
(int, int) defaultSize(String kind, String style) => switch ((kind, style)) {
      ('clock', 'stack' || 'analog') || ('battery', _) || ('music', 'art') => (170, 170),
      ('music', 'pill') => (340, 84),
      _ => (340, 170),
    };

String styleName(AppLocalizations l10n, String style) => switch (style) {
      'split' => l10n.widgetStyleSplit,
      'thin' => l10n.widgetStyleThin,
      'stack' => l10n.widgetStyleStack,
      'calendar' => l10n.widgetStyleCalendar,
      'analog' => l10n.widgetStyleAnalog,
      'card' => l10n.widgetStyleCard,
      'art' => l10n.widgetStyleArt,
      'pill' => l10n.widgetStylePill,
      'ring' => l10n.widgetStyleRing,
      'bar' => l10n.widgetStyleBar,
      _ => style,
    };

String kindName(AppLocalizations l10n, String kind) => switch (kind) {
      'music' => l10n.widgetKindMusic,
      'battery' => l10n.widgetKindBattery,
      _ => l10n.widgetKindClock,
    };

class WidgetsScreen extends StatefulWidget {
  const WidgetsScreen({super.key, required this.refresh});

  final Listenable refresh;

  @override
  State<WidgetsScreen> createState() => _WidgetsScreenState();
}

class _WidgetsScreenState extends State<WidgetsScreen> {
  bool _access = true;
  bool _granting = false;
  List<PlacedWidget> _placed = const [];
  int _revision = 0;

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
    final access = await NativeBridge.widgetAccess();
    final placed = await NativeBridge.listWidgets();
    if (!mounted) return;
    setState(() {
      _access = access;
      _placed = placed;
      _revision++;
    });
  }

  Future<void> _grant() async {
    setState(() => _granting = true);
    final granted = await NativeBridge.grantWidgetAccess();
    if (!granted) await NativeBridge.openWidgetAccessSettings();
    if (!mounted) return;
    setState(() => _granting = false);
    await _load();
  }

  Future<void> _edit({PlacedWidget? placed, WidgetPreset? preset}) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final kind = placed?.kind ?? preset!.kind;
    final look = await showModalBottomSheet<WidgetLook>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Palette.surface,
      builder: (_) => WidgetEditor(
        kind: kind,
        initial: placed?.look ?? preset!.look,
        size: placed == null ? null : (placed.width, placed.height),
        saveLabel: placed == null ? l10n.widgetAddToHome : l10n.widgetSave,
      ),
    );
    if (look == null) return;
    if (placed != null) {
      await NativeBridge.saveWidget(placed.id, look);
    } else if (!await NativeBridge.pinWidget(preset!.provider, look)) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(l10n.widgetPinUnsupported)));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ScreenHeader(title: l10n.titleWidgets, subtitle: l10n.widgetsSubtitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_access) ...[
                  _AccessCard(busy: _granting, onGrant: _grant),
                  const SizedBox(height: 24),
                ],
                if (_placed.isNotEmpty) ...[
                  SectionLabel(l10n.widgetsOnHome, trailing: l10n.widgetsTapToEdit),
                  for (final placed in _placed) ...[
                    _PreviewTile(
                      key: ValueKey('placed-${placed.id}-$_revision'),
                      kind: placed.kind,
                      look: placed.look,
                      size: (placed.width, placed.height),
                      title: '${kindName(l10n, placed.kind)} · ${styleName(l10n, placed.look.style)}',
                      onTap: () => _edit(placed: placed),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 16),
                ],
                SectionLabel(l10n.widgetsGallery, trailing: l10n.widgetsGalleryHint),
                for (final preset in WidgetPreset.all) ...[
                  _PreviewTile(
                    key: ValueKey('preset-${preset.provider}-$_revision'),
                    kind: preset.kind,
                    look: preset.look,
                    size: defaultSize(preset.kind, preset.look.style),
                    title: '${kindName(l10n, preset.kind)} · ${styleName(l10n, preset.look.style)}',
                    onTap: () => _edit(preset: preset),
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 4),
                Text(l10n.widgetsFontNote, style: const TextStyle(fontSize: 12, height: 1.5, color: Palette.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessCard extends StatelessWidget {
  const _AccessCard({required this.busy, required this.onGrant});

  final bool busy;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Panel(
      color: Palette.accentSoft,
      borderColor: Palette.accentLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.widgetsAccessTitle, style: AppText.heading.copyWith(fontSize: 16)),
          const SizedBox(height: 6),
          Text(l10n.widgetsAccessBody, style: const TextStyle(fontSize: 13, height: 1.5, color: Palette.textSoft)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : onGrant,
            child: Text(busy ? l10n.widgetsAccessBusy : l10n.widgetsAccessGrant),
          ),
        ],
      ),
    );
  }
}

/// A native-rendered preview on a wallpaper-like backdrop.
class WidgetPreviewImage extends StatefulWidget {
  const WidgetPreviewImage({super.key, required this.kind, required this.look, required this.size});

  final String kind;
  final WidgetLook look;
  final (int, int) size;

  @override
  State<WidgetPreviewImage> createState() => _WidgetPreviewImageState();
}

class _WidgetPreviewImageState extends State<WidgetPreviewImage> {
  Uint8List? _image;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _render();
  }

  @override
  void didUpdateWidget(WidgetPreviewImage old) {
    super.didUpdateWidget(old);
    if (old.look != widget.look || old.kind != widget.kind || old.size != widget.size) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 120), _render);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _render() async {
    final image = await NativeBridge.widgetPreview(widget.kind, widget.look, widget.size.$1, widget.size.$2);
    if (mounted && image != null) setState(() => _image = image);
  }

  @override
  Widget build(BuildContext context) {
    final (w, h) = widget.size;
    return AspectRatio(
      aspectRatio: w / h,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: _image == null
            ? const SizedBox.expand(key: ValueKey('empty'))
            : Image.memory(_image!, key: ValueKey(_image.hashCode), fit: BoxFit.contain, gaplessPlayback: true),
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          // A neutral stand-in for the wallpaper, so the widget's own colors are what stands out.
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2A2A2A), Color(0xFF121212)],
          ),
        ),
        child: child,
      );
}

class _PreviewTile extends StatelessWidget {
  const _PreviewTile({super.key, required this.kind, required this.look, required this.size, required this.title, required this.onTap});

  final String kind;
  final WidgetLook look;
  final (int, int) size;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final square = size.$1 <= size.$2 * 1.2;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Backdrop(
              child: Center(
                child: SizedBox(
                  width: square ? 150 : double.infinity,
                  child: WidgetPreviewImage(kind: kind, look: look, size: size),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 14))),
                  const Icon(Icons.tune, size: 18, color: Palette.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet that edits a [WidgetLook] with a live preview.
class WidgetEditor extends StatefulWidget {
  const WidgetEditor({super.key, required this.kind, required this.initial, required this.saveLabel, this.size});

  final String kind;
  final WidgetLook initial;
  final String saveLabel;
  final (int, int)? size;

  @override
  State<WidgetEditor> createState() => _WidgetEditorState();
}

class _WidgetEditorState extends State<WidgetEditor> {
  late WidgetLook _look = widget.initial;

  bool get _usesFont => !(widget.kind == 'clock' && _look.style == 'analog') && widget.kind != 'music';
  bool get _usesDate => widget.kind == 'clock' && (_look.style == 'split' || _look.style == 'thin');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = widget.size ?? defaultSize(widget.kind, _look.style);
    final square = size.$1 <= size.$2 * 1.2;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: Palette.line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 16),
          Text(kindName(l10n, widget.kind), style: AppText.heading.copyWith(fontSize: 20)),
          const SizedBox(height: 16),
          _Backdrop(
            child: Center(
              child: SizedBox(
                width: square ? 170 : double.infinity,
                child: WidgetPreviewImage(kind: widget.kind, look: _look, size: size),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _Label(l10n.widgetEditStyle),
          _Choices(
            values: _styles[widget.kind]!,
            selected: _look.style,
            label: (s) => styleName(l10n, s),
            onSelected: (s) => setState(() => _look = _look.copyWith(style: s)),
          ),
          if (_usesFont) ...[
            const SizedBox(height: 16),
            _Label(l10n.widgetEditFont),
            _Choices(
              values: fontNames.keys.toList(),
              selected: _look.font,
              label: (f) => fontNames[f]!,
              onSelected: (f) => setState(() => _look = _look.copyWith(font: f)),
            ),
          ],
          const SizedBox(height: 16),
          _Label(l10n.widgetEditColor),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final color in _accents)
                Semantics(
                  button: true,
                  selected: _look.accent == color,
                  label: '#${color.toRadixString(16).substring(2)}',
                  child: GestureDetector(
                    onTap: () => setState(() => _look = _look.copyWith(accent: color)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(color),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _look.accent == color ? Palette.text : Colors.transparent,
                          width: 3,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_usesDate) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.widgetEditDate, style: const TextStyle(fontSize: 15)),
              value: _look.showDate,
              onChanged: (v) => setState(() => _look = _look.copyWith(showDate: v)),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_look),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(widget.saveLabel)),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 13, color: Palette.muted)),
      );
}

class _Choices extends StatelessWidget {
  const _Choices({required this.values, required this.selected, required this.label, required this.onSelected});

  final List<String> values;
  final String selected;
  final String Function(String) label;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final value in values)
            ChoiceChip(
              label: Text(label(value)),
              selected: value == selected,
              onSelected: (_) => onSelected(value),
            ),
        ],
      );
}
