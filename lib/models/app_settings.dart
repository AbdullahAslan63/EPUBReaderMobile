import 'package:flutter/material.dart';

/// Okuma teması. [auto] uygulamanın o anki açık/koyu durumunu izler.
enum ReadingTheme {
  auto,
  light,
  dark,
  sepia,

  /// Koyu zeminli, amber metin; gece okuması için.
  softDark,
}

/// Okuma yazı tipi. [publisher] kitabın kendi yazısını korur.
enum ReadingFont { publisher, literata, atkinson }

enum LibraryView { shelf, grid, list }

enum LibrarySort { recent, added, title }

/// Kalıcı uygulama + okuma varsayılanları.
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.readingTheme = ReadingTheme.auto,
    this.fontSize = 18,
    this.paginated = false,
    this.readingFont = ReadingFont.publisher,
    this.lineHeight = 1.5,
    this.margin = 20,
    this.justify = false,
    this.libraryView = LibraryView.shelf,
    this.librarySort = LibrarySort.recent,
  });

  /// 1: tema sabit koyu varsayılandı. 2: varsayılan sistem.
  /// 3: okuma düzeni varsayılanı sayfadan dikey kaydırmaya geçti.
  static const schemaVersion = 3;

  static const minLineHeight = 1.2;
  static const maxLineHeight = 2.2;
  static const minMargin = 8.0;
  static const maxMargin = 48.0;

  final ThemeMode themeMode;
  final ReadingTheme readingTheme;
  final double fontSize;
  final bool paginated;
  final ReadingFont readingFont;
  final double lineHeight;
  final double margin;
  final bool justify;
  final LibraryView libraryView;
  final LibrarySort librarySort;

  AppSettings copyWith({
    ThemeMode? themeMode,
    ReadingTheme? readingTheme,
    double? fontSize,
    bool? paginated,
    ReadingFont? readingFont,
    double? lineHeight,
    double? margin,
    bool? justify,
    LibraryView? libraryView,
    LibrarySort? librarySort,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      readingTheme: readingTheme ?? this.readingTheme,
      fontSize: fontSize ?? this.fontSize,
      paginated: paginated ?? this.paginated,
      readingFont: readingFont ?? this.readingFont,
      lineHeight: lineHeight ?? this.lineHeight,
      margin: margin ?? this.margin,
      justify: justify ?? this.justify,
      libraryView: libraryView ?? this.libraryView,
      librarySort: librarySort ?? this.librarySort,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': schemaVersion,
      'themeMode': themeMode.name,
      'readingTheme': readingTheme.name,
      'fontSize': fontSize,
      'paginated': paginated,
      'readingFont': readingFont.name,
      'lineHeight': lineHeight,
      'margin': margin,
      'justify': justify,
      'libraryView': libraryView.name,
      'librarySort': librarySort.name,
    };
  }

  factory AppSettings.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const AppSettings();
    final version = (map['schemaVersion'] as num?)?.toInt() ?? 1;
    var themeMode = _byName(
      ThemeMode.values,
      map['themeMode'],
      ThemeMode.system,
    );
    var readingTheme = _byName(
      ReadingTheme.values,
      map['readingTheme'],
      ReadingTheme.auto,
    );
    if (version < 2) {
      // Sürüm 1'de koyu varsayılandı; bilinçli seçimden ayırt edilemez.
      // Açık tema yalnızca elle seçilebildiği için korunur.
      if (themeMode != ThemeMode.light) themeMode = ThemeMode.system;
      if (readingTheme == ReadingTheme.dark ||
          readingTheme == ReadingTheme.light) {
        readingTheme = ReadingTheme.auto;
      }
    }
    return AppSettings(
      themeMode: themeMode,
      readingTheme: readingTheme,
      fontSize: (map['fontSize'] as num?)?.toDouble() ?? 18,
      // Sürüm 3'ten önce sayfa düzeni varsayılandı; bilinçli seçimden ayırt
      // edilemez.
      paginated: version >= 3 && (map['paginated'] as bool? ?? false),
      readingFont: _byName(
        ReadingFont.values,
        map['readingFont'],
        ReadingFont.publisher,
      ),
      lineHeight: ((map['lineHeight'] as num?)?.toDouble() ?? 1.5).clamp(
        minLineHeight,
        maxLineHeight,
      ),
      margin: ((map['margin'] as num?)?.toDouble() ?? 20).clamp(
        minMargin,
        maxMargin,
      ),
      justify: map['justify'] as bool? ?? false,
      libraryView: _byName(
        LibraryView.values,
        map['libraryView'],
        LibraryView.shelf,
      ),
      librarySort: _byName(
        LibrarySort.values,
        map['librarySort'],
        LibrarySort.recent,
      ),
    );
  }

  static T _byName<T extends Enum>(List<T> values, Object? raw, T fallback) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return fallback;
  }
}
