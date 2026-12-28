import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/theme/app_theme.dart';
import 'package:epub_kutuphanesi/theme/cloth_palette.dart';
import 'package:epub_kutuphanesi/theme/reading_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final cloth in ClothPalette.all) {
    test('${cloth.name}: sırt yazısı ve vurgu okunur', () {
      expect(
        ClothPalette.contrast(cloth.foil, cloth.color),
        greaterThanOrEqualTo(4.5),
        reason: 'sırt yazısı',
      );
      for (final brightness in Brightness.values) {
        final scheme = AppTheme.build(brightness, cloth).colorScheme;
        for (final (name, front, back) in [
          ('vurgu', scheme.primary, scheme.surface),
          ('panel', scheme.primary, scheme.surfaceContainerLow),
          ('düğme', scheme.onPrimary, scheme.primary),
          ('ikincil', scheme.onSurfaceVariant, scheme.surface),
          ('hata', scheme.error, scheme.surface),
          ('bildirim', scheme.inversePrimary, scheme.inverseSurface),
        ]) {
          expect(
            ClothPalette.contrast(front, back),
            greaterThanOrEqualTo(4.5),
            reason: '$name, $brightness',
          );
        }
      }
      for (final theme in ReadingTheme.values) {
        for (final app in Brightness.values) {
          final palette = ReadingPalette.of(theme, app);
          expect(
            ClothPalette.contrast(palette.foreground, palette.background),
            greaterThanOrEqualTo(7),
          );
          expect(
            ClothPalette.contrast(palette.muted, palette.background),
            greaterThanOrEqualTo(4.5),
          );
          final chrome = palette.chrome(cloth);
          expect(
            ClothPalette.contrast(
              chrome.colorScheme.primary,
              palette.background,
            ),
            greaterThanOrEqualTo(4.5),
            reason: 'okuyucu vurgusu, $theme',
          );
        }
      }
    });
  }

  test('otomatik okuma teması uygulamanın parlaklığını izler', () {
    expect(
      ReadingPalette.of(ReadingTheme.auto, Brightness.dark).brightness,
      Brightness.dark,
    );
    expect(
      ReadingPalette.of(ReadingTheme.auto, Brightness.light).brightness,
      Brightness.light,
    );
  });
}
