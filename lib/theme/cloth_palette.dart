import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Bir cilt bezi: sırtın rengi ve iki temada metin/ikon olarak okunabilen tonu.
class Cloth {
  const Cloth({
    required this.name,
    required this.color,
    required this.thread,
    required this.onLight,
    required this.onDark,
  });

  final String name;
  final Color color;

  /// Şirazede bezle eşleşen ikinci iplik rengi.
  final Color thread;

  /// Açık zeminde vurgu (metin için ≥ 4,5:1).
  final Color onLight;

  /// Koyu zeminde vurgu (metin için ≥ 4,5:1).
  final Color onDark;

  /// Bezin üstündeki yaldız/baskı rengi.
  Color get foil => ClothPalette.contrast(color, ClothPalette.lightFoil) >= 4.5
      ? ClothPalette.lightFoil
      : ClothPalette.darkFoil;

  Color accent(Brightness brightness) =>
      brightness == Brightness.dark ? onDark : onLight;
}

/// Kitap ciltlerinde kullanılan bezler. Uygulamanın vurgu rengi buradan,
/// yani okunan kitaptan gelir.
abstract final class ClothPalette {
  static const lightFoil = Color(0xFFF2F5F3);
  static const darkFoil = Color(0xFF14201F);

  static const all = <Cloth>[
    Cloth(
      name: 'çivit',
      color: Color(0xFF27407A),
      thread: Color(0xFFD9A441),
      onLight: Color(0xFF27407A),
      onDark: Color(0xFF9DB4EC),
    ),
    Cloth(
      name: 'güvez',
      color: Color(0xFF7A2338),
      thread: Color(0xFF8FB8AE),
      onLight: Color(0xFF7A2338),
      onDark: Color(0xFFEBA0B1),
    ),
    Cloth(
      name: 'zümrüt',
      color: Color(0xFF1F5B4A),
      thread: Color(0xFFE08A6A),
      onLight: Color(0xFF1F5B4A),
      onDark: Color(0xFF86CDB6),
    ),
    Cloth(
      name: 'hardal',
      color: Color(0xFFB9832A),
      thread: Color(0xFF27407A),
      onLight: Color(0xFF785011),
      onDark: Color(0xFFE6B768),
    ),
    Cloth(
      name: 'kiremit',
      color: Color(0xFFA9482C),
      thread: Color(0xFF9CC3CB),
      onLight: Color(0xFF93391F),
      onDark: Color(0xFFF0A48C),
    ),
    Cloth(
      name: 'patlıcan',
      color: Color(0xFF4B2A55),
      thread: Color(0xFFD9A441),
      onLight: Color(0xFF4B2A55),
      onDark: Color(0xFFCFA9DB),
    ),
    Cloth(
      name: 'petrol',
      color: Color(0xFF1E5566),
      thread: Color(0xFFE6B768),
      onLight: Color(0xFF1E5566),
      onDark: Color(0xFF8CC7DA),
    ),
    Cloth(
      name: 'kurşun',
      color: Color(0xFF4A5157),
      thread: Color(0xFFE08A6A),
      onLight: Color(0xFF3F464C),
      onDark: Color(0xFFB4BEC6),
    ),
  ];

  /// Kayıtlı bez yoksa kimlikten sabit bir bez seçilir (rastgele görünür ama
  /// her açılışta aynıdır).
  static Cloth of({required String id, int? index}) {
    if (index != null && index >= 0 && index < all.length) return all[index];
    return all[stableHash(id) % all.length];
  }

  static int stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  /// Baskın renge en yakın bez. Renk soluksa (beyaz, gri, siyah kapak) `null`;
  /// o zaman bez kimlikten seçilir, raf tek renge düşmez.
  static int? nearest(int red, int green, int blue) {
    final source = HSVColor.fromColor(Color.fromARGB(255, red, green, blue));
    if (source.saturation < 0.18 || source.value < 0.12) return null;
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < all.length; i++) {
      final cloth = HSVColor.fromColor(all[i].color);
      if (cloth.saturation < 0.25) continue;
      final delta = (cloth.hue - source.hue).abs();
      final hue = math.min(delta, 360 - delta) / 180;
      final value = (cloth.value - source.value).abs();
      final distance = hue * 3 + value * 0.35;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  static double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }
}
