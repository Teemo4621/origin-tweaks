/// A widget's look; mirrors WidgetStyle on the native side.
class WidgetLook {
  const WidgetLook({required this.style, this.font = 'anton', this.accent = 0xFFFF9F0A, this.showDate = true});

  factory WidgetLook.fromMap(Map<Object?, Object?> map) => WidgetLook(
        style: map['style'] as String? ?? 'split',
        font: map['font'] as String? ?? 'anton',
        accent: (map['accent'] as num?)?.toInt() ?? 0xFFFF9F0A,
        showDate: map['showDate'] as bool? ?? true,
      );

  final String style;
  final String font;
  final int accent;
  final bool showDate;

  WidgetLook copyWith({String? style, String? font, int? accent, bool? showDate}) => WidgetLook(
        style: style ?? this.style,
        font: font ?? this.font,
        accent: accent ?? this.accent,
        showDate: showDate ?? this.showDate,
      );

  Map<String, Object> toMap() => {'style': style, 'font': font, 'accent': accent, 'showDate': showDate};

  @override
  bool operator ==(Object other) =>
      other is WidgetLook && other.style == style && other.font == font && other.accent == accent && other.showDate == showDate;

  @override
  int get hashCode => Object.hash(style, font, accent, showDate);
}

/// One entry in the gallery; [provider] matches the native provider class name.
class WidgetPreset {
  const WidgetPreset(this.provider, this.kind, this.look);

  final String provider;
  final String kind;
  final WidgetLook look;

  static const all = [
    WidgetPreset('SplitClockWidget', 'clock', WidgetLook(style: 'split', font: 'anton', accent: 0xFFFFFFFF)),
    WidgetPreset('DigitalClockWidget', 'clock', WidgetLook(style: 'thin', font: 'outfit')),
    WidgetPreset('StackClockWidget', 'clock', WidgetLook(style: 'stack', font: 'bai')),
    WidgetPreset('AnalogClockWidget', 'clock', WidgetLook(style: 'analog')),
    WidgetPreset('CalendarClockWidget', 'clock', WidgetLook(style: 'calendar', font: 'kanitLight')),
    WidgetPreset('MusicWidget', 'music', WidgetLook(style: 'card')),
    WidgetPreset('BatteryWidget', 'battery', WidgetLook(style: 'ring', font: 'bai', accent: 0xFFFFFFFF)),
  ];
}

/// A widget already on the home screen.
class PlacedWidget {
  PlacedWidget.fromMap(Map<Object?, Object?> map)
      : id = (map['id'] as num).toInt(),
        kind = map['kind'] as String? ?? 'clock',
        width = (map['width'] as num?)?.toInt() ?? 320,
        height = (map['height'] as num?)?.toInt() ?? 160,
        look = WidgetLook.fromMap(map);

  final int id;
  final String kind;
  final int width;
  final int height;
  final WidgetLook look;
}
