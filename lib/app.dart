import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/library_provider.dart';
import 'providers/navigation_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/bookmarks/bookmarks_screen.dart';
import 'screens/library/library_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'theme/app_theme.dart';
import 'theme/app_tokens.dart';
import 'theme/cloth_palette.dart';
import 'widgets/app_nav.dart';

/// Uygulamanın vurgu rengi: son okunan kitabın bezi.
final appClothProvider = Provider<Cloth>((ref) {
  final book = ref.watch(continueReadingProvider);
  if (book == null) return ClothPalette.all.first;
  return ClothPalette.of(id: book.id, index: book.clothIndex);
});

class EpubKutuphanesiApp extends ConsumerWidget {
  const EpubKutuphanesiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(
      appSettingsProvider.select(
        (value) => value.valueOrNull?.themeMode ?? ThemeMode.system,
      ),
    );
    final cloth = ref.watch(appClothProvider);

    return MaterialApp(
      title: 'EPUB Kütüphanesi',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.build(Brightness.light, cloth),
      darkTheme: AppTheme.build(Brightness.dark, cloth),
      themeMode: themeMode,
      home: const HomeShell(),
    );
  }
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(navigationIndexProvider);
    final wide = MediaQuery.sizeOf(context).width >= AppTokens.wideLayout;
    void select(int value) {
      FocusManager.instance.primaryFocus?.unfocus();
      ref.read(navigationIndexProvider.notifier).state = value;
    }

    final pages = IndexedStack(
      index: index,
      children: const [LibraryScreen(), BookmarksScreen(), SettingsScreen()],
    );
    return Scaffold(
      body: wide
          ? Row(
              children: [
                AppNav(index: index, onSelected: select, axis: Axis.vertical),
                Expanded(child: pages),
              ],
            )
          : pages,
      bottomNavigationBar: wide
          ? null
          : AppNav(index: index, onSelected: select),
    );
  }
}
