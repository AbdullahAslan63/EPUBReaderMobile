import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'cloth_palette.dart';

/// Rafın ve kitaptan gelen vurgunun renkleri.
class ShelfTheme extends ThemeExtension<ShelfTheme> {
  const ShelfTheme({
    required this.cloth,
    required this.shelf,
    required this.shelfEdge,
    required this.raised,
    required this.accent,
    required this.thread,
  });

  /// Son okunan kitabın bezi.
  final Cloth cloth;
  final Color shelf;
  final Color shelfEdge;
  final Color raised;
  final Color accent;

  /// Şirazenin ikinci ipliği.
  final Color thread;

  static ShelfTheme of(BuildContext context) =>
      Theme.of(context).extension<ShelfTheme>()!;

  @override
  ShelfTheme copyWith({
    Cloth? cloth,
    Color? shelf,
    Color? shelfEdge,
    Color? raised,
    Color? accent,
    Color? thread,
  }) => ShelfTheme(
    cloth: cloth ?? this.cloth,
    shelf: shelf ?? this.shelf,
    shelfEdge: shelfEdge ?? this.shelfEdge,
    raised: raised ?? this.raised,
    accent: accent ?? this.accent,
    thread: thread ?? this.thread,
  );

  @override
  ShelfTheme lerp(ShelfTheme? other, double t) {
    if (other == null) return this;
    return ShelfTheme(
      cloth: t < 0.5 ? cloth : other.cloth,
      shelf: Color.lerp(shelf, other.shelf, t)!,
      shelfEdge: Color.lerp(shelfEdge, other.shelfEdge, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      thread: Color.lerp(thread, other.thread, t)!,
    );
  }
}

abstract final class AppTheme {
  static ThemeData build(Brightness brightness, Cloth cloth) {
    final dark = brightness == Brightness.dark;
    final ground = dark ? AppTokens.darkGround : AppTokens.lightGround;
    final shelf = dark ? AppTokens.darkShelf : AppTokens.lightShelf;
    final edge = dark ? AppTokens.darkShelfEdge : AppTokens.lightShelfEdge;
    final raised = dark ? AppTokens.darkRaised : AppTokens.lightRaised;
    final ink = dark ? AppTokens.darkInk : AppTokens.lightInk;
    final muted = dark ? AppTokens.darkInkMuted : AppTokens.lightInkMuted;
    final error = dark ? AppTokens.darkError : AppTokens.lightError;
    final accent = cloth.accent(brightness);
    final onAccent = dark ? AppTokens.darkGround : AppTokens.lightRaised;
    final outline = Color.lerp(shelf, muted, dark ? 0.35 : 0.3)!;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: shelf,
      onPrimaryContainer: ink,
      secondary: muted,
      onSecondary: ground,
      secondaryContainer: shelf,
      onSecondaryContainer: ink,
      error: error,
      onError: dark ? AppTokens.darkGround : AppTokens.lightRaised,
      errorContainer: Color.lerp(ground, error, 0.18),
      onErrorContainer: ink,
      surface: ground,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerLowest: raised,
      surfaceContainerLow: raised,
      surfaceContainer: raised,
      surfaceContainerHigh: shelf,
      surfaceContainerHighest: shelf,
      outline: outline,
      outlineVariant: shelf,
      inverseSurface: ink,
      onInverseSurface: ground,
      inversePrimary: dark ? cloth.onLight : cloth.onDark,
      surfaceTint: Colors.transparent,
    );
    final text = _text(ink, muted);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTokens.radius),
    );
    const touch = Size(AppTokens.minTouch, AppTokens.minTouch);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: AppTokens.uiFont,
      scaffoldBackgroundColor: ground,
      splashFactory: InkSparkle.splashFactory,
      textTheme: text,
      extensions: [
        ShelfTheme(
          cloth: cloth,
          shelf: shelf,
          shelfEdge: edge,
          raised: raised,
          accent: accent,
          thread: cloth.thread,
        ),
      ],
      iconTheme: IconThemeData(color: ink, size: 22),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: ink,
        contentTextStyle: text.bodyMedium!.copyWith(color: ground),
        actionTextColor: dark ? cloth.onLight : cloth.onDark,
        shape: shape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: raised,
        elevation: 0,
        shape: shape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: raised,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: raised,
        elevation: 6,
        shape: shape,
        textStyle: text.bodyLarge,
      ),
      dividerTheme: DividerThemeData(color: shelf, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: shelf,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3,
        activeTrackColor: accent,
        inactiveTrackColor: outline,
        thumbColor: accent,
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? onAccent : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? accent : shelf,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? accent : outline,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: UnderlineInputBorder(borderSide: BorderSide(color: outline)),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: accent, width: 2),
        ),
        labelStyle: text.bodyMedium!.copyWith(color: muted),
        hintStyle: text.bodyLarge!.copyWith(color: muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: touch,
          backgroundColor: accent,
          foregroundColor: onAccent,
          shape: shape,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: touch,
          foregroundColor: accent,
          shape: shape,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: touch),
      ),
    );
  }

  static TextTheme _text(Color ink, Color muted) {
    TextStyle style(int weight, double size, double height, Color color) =>
        weighted(weight).copyWith(
          fontSize: size,
          height: height,
          color: color,
          letterSpacing: 0,
        );
    return TextTheme(
      headlineLarge: style(750, 34, 1.05, ink).copyWith(letterSpacing: -0.6),
      headlineMedium: style(720, 27, 1.1, ink).copyWith(letterSpacing: -0.3),
      titleLarge: style(700, 21, 1.2, ink),
      titleMedium: style(650, 17, 1.25, ink),
      titleSmall: style(650, 15, 1.3, ink),
      bodyLarge: style(420, 17, 1.4, ink),
      bodyMedium: style(420, 15, 1.4, ink),
      bodySmall: style(420, 14, 1.35, muted),
      labelLarge: style(650, 16, 1.2, ink),
      labelMedium: style(600, 14, 1.25, muted),
      labelSmall: style(600, 13, 1.2, muted),
    );
  }
}
