import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../utils/font_size_limits.dart';
import 'services_provider.dart';

final appSettingsProvider =
    AsyncNotifierProvider<AppSettingsNotifier, AppSettings>(
      AppSettingsNotifier.new,
    );

class AppSettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() {
    return ref.read(settingsServiceProvider).getSettings();
  }

  AppSettings get _current => state.valueOrNull ?? const AppSettings();

  /// Ekranda hemen gösterir, diske yazmaz (kaydırıcı sürüklenirken).
  void preview(AppSettings settings) {
    state = AsyncData(settings);
  }

  Future<void> save(AppSettings settings) async {
    final next = settings.copyWith(
      fontSize: FontSizeLimits.clamp(settings.fontSize),
    );
    state = AsyncData(next);
    await ref.read(settingsServiceProvider).saveSettings(next);
  }

  Future<void> change(AppSettings Function(AppSettings current) update) =>
      save(update(_current));

  Future<void> setThemeMode(ThemeMode mode) =>
      change((current) => current.copyWith(themeMode: mode));
}
