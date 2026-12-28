import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import 'app_theme.dart';
import 'app_tokens.dart';
import 'cloth_palette.dart';

/// Kitap sayfasının renkleri. Örnek kutucuk, sayfa ve okuyucu denetimleri
/// aynı değerleri kullanır.
class ReadingPalette {
  const ReadingPalette({
    required this.brightness,
    required this.background,
    required this.foreground,
    required this.muted,
  });

  final Brightness brightness;
  final Color background;
  final Color foreground;
  final Color muted;

  static const _light = ReadingPalette(
    brightness: Brightness.light,
    background: Color(0xFFFAFBFA),
    foreground: Color(0xFF14201F),
    muted: Color(0xFF55625F),
  );
  static const _dark = ReadingPalette(
    brightness: Brightness.dark,
    background: Color(0xFF13181A),
    foreground: Color(0xFFD5DDDA),
    muted: Color(0xFF9DABA8),
  );
  static const _sepia = ReadingPalette(
    brightness: Brightness.light,
    background: Color(0xFFF1E4CB),
    foreground: Color(0xFF38291F),
    muted: Color(0xFF6B5747),
  );
  static const _softDark = ReadingPalette(
    brightness: Brightness.dark,
    background: Color(0xFF1C1713),
    foreground: Color(0xFFDFC9A6),
    muted: Color(0xFFAD9A7E),
  );

  static ReadingPalette of(ReadingTheme theme, Brightness app) =>
      switch (theme) {
        ReadingTheme.auto => app == Brightness.dark ? _dark : _light,
        ReadingTheme.light => _light,
        ReadingTheme.dark => _dark,
        ReadingTheme.sepia => _sepia,
        ReadingTheme.softDark => _softDark,
      };

  /// Okuyucu denetimleri uygulamanın değil sayfanın rengini alır.
  ThemeData chrome(Cloth cloth) {
    final base = AppTheme.build(brightness, cloth);
    final shelf = base.extension<ShelfTheme>()!;
    final raised = Color.lerp(background, foreground, 0.04)!;
    final line = Color.lerp(background, foreground, 0.16)!;
    return base.copyWith(
      scaffoldBackgroundColor: background,
      colorScheme: base.colorScheme.copyWith(
        surface: background,
        onSurface: foreground,
        onSurfaceVariant: muted,
        outline: Color.lerp(background, foreground, 0.32),
        outlineVariant: line,
      ),
      iconTheme: IconThemeData(color: foreground, size: 22),
      textTheme: base.textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      extensions: [shelf.copyWith(shelf: line, raised: raised)],
    );
  }
}

String readingThemeLabel(ReadingTheme theme) => switch (theme) {
  ReadingTheme.auto => 'Otomatik',
  ReadingTheme.light => 'Açık',
  ReadingTheme.dark => 'Koyu',
  ReadingTheme.sepia => 'Sepya',
  ReadingTheme.softDark => 'Kehribar',
};

String readingFontLabel(ReadingFont font) => switch (font) {
  ReadingFont.publisher => 'Kitabın yazısı',
  ReadingFont.literata => 'Literata',
  ReadingFont.atkinson => 'Atkinson',
};

String? readingFontFamily(ReadingFont font) => switch (font) {
  ReadingFont.publisher => null,
  ReadingFont.literata => 'Literata',
  ReadingFont.atkinson => 'Atkinson Hyperlegible Next',
};

/// Örnek metin için uygulama içi stil.
TextStyle readingFontStyle(ReadingFont font) =>
    TextStyle(fontFamily: readingFontFamily(font) ?? AppTokens.uiFont);
