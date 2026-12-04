enum ReaderThemePreset {
  paper,
  sepia,
  gray,
  dark,
}

enum ReaderFont { serif, sans }

class ReaderSettings {
  const ReaderSettings({
    this.theme = ReaderThemePreset.paper,
    this.fontSize = 18.0,
    this.lineHeight = 1.6,
    this.localeCode = 'en',
    this.font = ReaderFont.serif,
    this.margin = 16,
    this.pdfPageMode = false,
    this.refreshEvery = 0,
    this.ttsRate = 0.5,
  });

  final ReaderThemePreset theme;
  final double fontSize;
  final double lineHeight;
  final String localeCode;
  final ReaderFont font;

  /// Horizontal page margin for EPUB text, in logical pixels.
  final double margin;

  /// PDF: one page per swipe (true) instead of continuous pinch-zoom scroll.
  final bool pdfPageMode;

  /// Flash the screen black every N page turns to clear e-ink ghosting; 0 = off.
  final int refreshEvery;

  /// Text-to-speech speed for flutter_tts (0.0–1.0, 0.5 is normal on Android).
  final double ttsRate;

  ReaderSettings copyWith({
    ReaderThemePreset? theme,
    double? fontSize,
    double? lineHeight,
    String? localeCode,
    ReaderFont? font,
    double? margin,
    bool? pdfPageMode,
    int? refreshEvery,
    double? ttsRate,
  }) {
    return ReaderSettings(
      theme: theme ?? this.theme,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      localeCode: localeCode ?? this.localeCode,
      font: font ?? this.font,
      margin: margin ?? this.margin,
      pdfPageMode: pdfPageMode ?? this.pdfPageMode,
      refreshEvery: refreshEvery ?? this.refreshEvery,
      ttsRate: ttsRate ?? this.ttsRate,
    );
  }
}
