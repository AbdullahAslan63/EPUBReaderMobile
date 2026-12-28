import 'package:flutter/material.dart';

/// "Sırt ve Şiraze": kitaplık bir raf, her kitap bir sırt. Zemin nötr ve
/// soğuktur; renk yalnızca kitaplardan gelir.
abstract final class AppTokens {
  static const uiFont = 'Sofia Sans';
  static const spineFont = 'Sofia Sans Condensed';

  /// Cilt köşesi gibi: neredeyse keskin.
  static const radius = 3.0;
  static const chromeAnim = Duration(milliseconds: 220);
  static const openAnim = Duration(milliseconds: 620);
  static const minTouch = 48.0;
  static const wideLayout = 720.0;

  static const lightGround = Color(0xFFECEFEE);
  static const lightShelf = Color(0xFFD3D9D7);
  static const lightShelfEdge = Color(0xFFB4BEBB);
  static const lightRaised = Color(0xFFF8FAF9);
  static const lightInk = Color(0xFF14201F);
  static const lightInkMuted = Color(0xFF4C5A58);
  static const lightError = Color(0xFF9E2A1C);

  static const darkGround = Color(0xFF13181A);
  static const darkShelf = Color(0xFF22292C);
  static const darkShelfEdge = Color(0xFF0B0E0F);
  static const darkRaised = Color(0xFF1B2225);
  static const darkInk = Color(0xFFE3E9E7);
  static const darkInkMuted = Color(0xFF9DABA8);
  static const darkError = Color(0xFFF2A497);

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration motion(BuildContext context, Duration duration) =>
      reduceMotion(context) ? Duration.zero : duration;
}

/// Sofia Sans değişken fonttur; ağırlık hem [FontWeight] hem eksenle verilir.
TextStyle weighted(int weight, {String family = AppTokens.uiFont}) => TextStyle(
  fontFamily: family,
  fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
  fontVariations: [FontVariation('wght', weight.toDouble())],
);
