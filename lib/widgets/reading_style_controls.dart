import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import '../theme/reading_palette.dart';
import '../utils/font_size_limits.dart';

/// Okuma görünümü ayarları; hem okuyucuda hem Ayarlar'da kullanılır.
class ReadingStyleControls extends StatelessWidget {
  const ReadingStyleControls({
    super.key,
    required this.settings,
    required this.onPreview,
    required this.onChanged,
  });

  final AppSettings settings;

  /// Kaydırıcı sürüklenirken; kalıcı değildir.
  final ValueChanged<AppSettings> onPreview;
  final ValueChanged<AppSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final app = MediaQuery.platformBrightnessOf(context);
    final ambient = switch (settings.themeMode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => app,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Sayfa rengi'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final theme in ReadingTheme.values)
              _PageSwatch(
                label: readingThemeLabel(theme),
                palette: ReadingPalette.of(theme, ambient),
                selected: settings.readingTheme == theme,
                onTap: () => onChanged(settings.copyWith(readingTheme: theme)),
              ),
          ],
        ),
        const _Label('Yazı tipi'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final font in ReadingFont.values)
              ChoiceTile(
                selected: settings.readingFont == font,
                onTap: () => onChanged(settings.copyWith(readingFont: font)),
                child: Text(
                  readingFontLabel(font),
                  style: readingFontStyle(font).copyWith(
                    fontSize: 17,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _StepSlider(
          label: 'Yazı boyutu',
          display: '${settings.fontSize.round()}',
          value: FontSizeLimits.clamp(settings.fontSize),
          min: FontSizeLimits.min,
          max: FontSizeLimits.max,
          step: 2,
          apply: (value) => settings.copyWith(fontSize: value),
          onPreview: onPreview,
          onChanged: onChanged,
        ),
        _StepSlider(
          label: 'Satır aralığı',
          display: settings.lineHeight.toStringAsFixed(1).replaceAll('.', ','),
          value: settings.lineHeight,
          min: AppSettings.minLineHeight,
          max: AppSettings.maxLineHeight,
          step: 0.1,
          apply: (value) => settings.copyWith(lineHeight: value),
          onPreview: onPreview,
          onChanged: onChanged,
        ),
        _StepSlider(
          label: 'Kenar boşluğu',
          display: '${settings.margin.round()}',
          value: settings.margin,
          min: AppSettings.minMargin,
          max: AppSettings.maxMargin,
          step: 4,
          apply: (value) => settings.copyWith(margin: value),
          onPreview: onPreview,
          onChanged: onChanged,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('İki yana yasla'),
          value: settings.justify,
          onChanged: (value) => onChanged(settings.copyWith(justify: value)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sayfa sayfa oku'),
          subtitle: const Text('Kapalıyken metin aşağı doğru kayar'),
          value: settings.paginated,
          onChanged: (value) => onChanged(settings.copyWith(paginated: value)),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// Seçilebilir dikdörtgen; seçili olan kalın kenarla ve metinle ayrılır.
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.background,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: background ?? Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(3),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outline,
            width: selected ? 2.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Center(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
      ),
    );
  }
}

class _PageSwatch extends StatelessWidget {
  const _PageSwatch({
    required this.label,
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final ReadingPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceTile(
      selected: selected,
      onTap: onTap,
      background: palette.background,
      child: Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelLarge!.copyWith(color: palette.foreground),
      ),
    );
  }
}

class _StepSlider extends StatelessWidget {
  const _StepSlider({
    required this.label,
    required this.display,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.apply,
    required this.onPreview,
    required this.onChanged,
  });

  final String label;
  final String display;
  final double value;
  final double min;
  final double max;
  final double step;
  final AppSettings Function(double value) apply;
  final ValueChanged<AppSettings> onPreview;
  final ValueChanged<AppSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    void nudge(double delta) =>
        onChanged(apply((value + delta).clamp(min, max)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: text.titleSmall)),
            Text(display, style: text.titleSmall),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: '$label: azalt',
              onPressed: value <= min + 1e-6 ? null : () => nudge(-step),
              icon: const Icon(Icons.remove),
            ),
            Expanded(
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: ((max - min) / step).round(),
                semanticFormatterCallback: (_) => display,
                onChanged: (next) => onPreview(apply(next)),
                onChangeEnd: (next) => onChanged(apply(next)),
              ),
            ),
            IconButton(
              tooltip: '$label: artır',
              onPressed: value >= max - 1e-6 ? null : () => nudge(step),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ],
    );
  }
}
