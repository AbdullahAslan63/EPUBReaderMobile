import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/app_settings.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/app_page_header.dart';
import '../../widgets/reading_style_controls.dart';

final _versionProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).version,
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _modes = {
    ThemeMode.system: 'Sistem',
    ThemeMode.light: 'Açık',
    ThemeMode.dark: 'Koyu',
  };

  static final _privacyUrl = Uri.parse(
    'https://siraze.vefayazilim.com/gizlilik/',
  );

  static Future<void> _openPrivacy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(
        _privacyUrl,
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException {
      // Tarayıcı yok; adres aşağıda gösterilir.
    }
    if (opened) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Tarayıcı açılamadı. Adres: siraze.vefayazilim.com/gizlilik',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(appSettingsProvider).valueOrNull ?? const AppSettings();
    final notifier = ref.read(appSettingsProvider.notifier);
    final text = Theme.of(context).textTheme;
    final version = ref.watch(_versionProvider).valueOrNull;
    return Column(
      children: [
        const AppPageHeader(title: 'Ayarlar'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Uygulama teması', style: text.titleLarge),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final entry in _modes.entries)
                            ChoiceTile(
                              selected: settings.themeMode == entry.key,
                              onTap: () => notifier.setThemeMode(entry.key),
                              child: Text(entry.value, style: text.labelLarge),
                            ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      Text('Okuma görünümü', style: text.titleLarge),
                      ReadingStyleControls(
                        settings: settings,
                        onPreview: notifier.preview,
                        onChanged: notifier.save,
                      ),
                      const SizedBox(height: 32),
                      Text('Şiraze', style: text.titleLarge),
                      const SizedBox(height: 6),
                      Text(
                        'Kitaplarınız ve işaretleriniz bu cihazda saklanır. '
                        'Yalnızca PDF dosyaları, çevrilmek üzere sunucuya '
                        'gönderilir.',
                        style: text.bodyMedium,
                      ),
                      if (version != null) ...[
                        const SizedBox(height: 8),
                        Text('Sürüm $version', style: text.bodySmall),
                      ],
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => _openPrivacy(context),
                          child: const Text('Gizlilik politikası'),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => showLicensePage(
                            context: context,
                            applicationName: 'Şiraze',
                            applicationVersion: version,
                          ),
                          child: const Text('Açık kaynak lisansları'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
