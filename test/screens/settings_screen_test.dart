import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/providers/settings_provider.dart';
import 'package:epub_kutuphanesi/screens/settings/settings_screen.dart';
import 'package:epub_kutuphanesi/theme/app_theme.dart';
import 'package:epub_kutuphanesi/theme/cloth_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Settings extends AppSettingsNotifier {
  @override
  Future<AppSettings> build() async => const AppSettings();
}

class _FakeLauncher extends UrlLauncherPlatform {
  _FakeLauncher(this.answer);

  final Future<bool> Function() answer;
  final opened = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) {
    opened.add((url, options.mode));
    return answer();
  }
}

void main() {
  Future<_FakeLauncher> tapPrivacy(
    WidgetTester tester,
    Future<bool> Function() answer,
  ) async {
    final launcher = _FakeLauncher(answer);
    UrlLauncherPlatform.instance = launcher;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appSettingsProvider.overrideWith(_Settings.new)],
        child: MaterialApp(
          theme: AppTheme.build(Brightness.light, ClothPalette.all.first),
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final link = find.text('Gizlilik politikası');
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pump();
    return launcher;
  }

  testWidgets('gizlilik politikası tarayıcıda açılır', (tester) async {
    final launcher = await tapPrivacy(tester, () async => true);
    expect(launcher.opened, [
      (
        'https://siraze.vefayazilim.com/gizlilik/',
        PreferredLaunchMode.externalApplication,
      ),
    ]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('tarayıcı yoksa adres gösterilir', (tester) async {
    await tapPrivacy(tester, () async => false);
    expect(
      find.textContaining('siraze.vefayazilim.com/gizlilik'),
      findsOneWidget,
    );
  });

  testWidgets('platform hatasında da adres gösterilir', (tester) async {
    await tapPrivacy(tester, () async => throw PlatformException(code: 'yok'));
    expect(
      find.textContaining('siraze.vefayazilim.com/gizlilik'),
      findsOneWidget,
    );
  });
}
