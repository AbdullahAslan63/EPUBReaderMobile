import 'dart:convert';

import 'package:flutter/services.dart';

import '../../models/app_settings.dart';
import '../../theme/reading_palette.dart';

/// Kitap sayfasına uygulanan stil, epub.js'in kural haritası biçiminde.
class ReadingCss {
  const ReadingCss({
    required this.settings,
    required this.palette,
    this.fontFaces = const [],
  });

  final AppSettings settings;
  final ReadingPalette palette;
  final List<Map<String, String>> fontFaces;

  /// Arapça harfler için; Latin yazı tiplerinin arkasında yedektir.
  static const arabicFamily = 'Amiri';

  static const _blocks = 'p, li, blockquote, dd, dt, td, th, figcaption';
  static const _everyText =
      'body, p, li, blockquote, dd, dt, td, th, div, span, a, em, i, b, '
      'strong, cite, figcaption, h1, h2, h3, h4, h5, h6';

  Map<String, dynamic> rules() {
    final background = _hex(palette.background);
    final foreground = _hex(palette.foreground);
    final family = readingFontFamily(settings.readingFont);
    return {
      if (fontFaces.isNotEmpty) '@font-face': fontFaces,
      'body': {
        'background': '$background !important',
        'color': '$foreground !important',
      },
      // Kitabın kendi siyah metni koyu sayfada kaybolmasın.
      'p, li, blockquote, dd, dt, td, th, div, span, em, i, b, strong, cite, '
          'figcaption, h1, h2, h3, h4, h5, h6': {
        'color': 'inherit !important',
        'background-color': 'transparent !important',
      },
      'a, a:visited': {'color': 'inherit !important'},
      _blocks: {
        'line-height': '${settings.lineHeight.toStringAsFixed(2)} !important',
        if (settings.justify) 'text-align': 'justify',
      },
      // Arapça metin Latin yazı tipine zorlanmaz.
      if (family != null)
        _everyText: {
          'font-family': '"$family", "$arabicFamily", serif !important',
        },
      ':lang(ar), :lang(ota), [dir="rtl"], [dir="rtl"] *': {
        'font-family': '"$arabicFamily", serif !important',
      },
    };
  }

  static String _hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static final _cache = <ReadingFont, List<Map<String, String>>>{};

  /// Gömülü yazı tiplerini sayfanın içine taşınabilir (data URI) hâle getirir.
  /// Amiri `unicode-range` ile yalnızca Arapça harf varsa kullanılır.
  static Future<List<Map<String, String>>> loadFaces(ReadingFont font) async {
    final file = switch (font) {
      ReadingFont.publisher => null,
      ReadingFont.literata => 'Literata',
      ReadingFont.atkinson => 'AtkinsonNext',
    };
    return _cache[font] ??= [
      if (file != null)
        for (final (suffix, style) in const [
          ('', 'normal'),
          ('-Italic', 'italic'),
        ])
          {
            'font-family': '"${readingFontFamily(font)}"',
            'font-style': style,
            'font-weight': '400 700',
            'src': await _source('$file$suffix'),
          },
      {
        'font-family': '"$arabicFamily"',
        'src': await _source('Amiri'),
        'unicode-range':
            'U+0600-06FF, U+0750-077F, U+08A0-08FF, '
            'U+FB50-FDFF, U+FE70-FEFF',
      },
    ];
  }

  static Future<String> _source(String file) async {
    final bytes = await rootBundle.load('assets/fonts/$file.ttf');
    final data = base64Encode(Uint8List.sublistView(bytes));
    return 'url(data:font/ttf;base64,$data) format("truetype")';
  }
}
