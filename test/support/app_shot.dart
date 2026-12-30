import 'package:epub_kutuphanesi/app.dart';
import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/models/bookmark.dart';
import 'package:epub_kutuphanesi/providers/bookmarks_provider.dart';
import 'package:epub_kutuphanesi/providers/library_provider.dart';
import 'package:epub_kutuphanesi/providers/navigation_provider.dart';
import 'package:epub_kutuphanesi/providers/settings_provider.dart';
import 'package:epub_kutuphanesi/services/pdf_conversion_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sample_library.dart';

class _Settings extends AppSettingsNotifier {
  _Settings(this.value);
  final AppSettings value;
  @override
  Future<AppSettings> build() async => value;
}

class _Marks extends BookmarksNotifier {
  _Marks(this.value);
  final List<Bookmark> value;
  @override
  Future<List<Bookmark>> build() async => value;
}

/// Test ortamı yazı tiplerini kendiliğinden yüklemez.
Future<void> loadAppFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load(file));
    }
    await loader.load();
  }

  await load('Sofia Sans', ['assets/fonts/SofiaSans.ttf']);
  await load('Sofia Sans Condensed', ['assets/fonts/SofiaSansCondensed.ttf']);
  await load('Literata', ['assets/fonts/Literata.ttf']);
  await load('Atkinson Hyperlegible Next', ['assets/fonts/AtkinsonNext.ttf']);
  await load('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
}

/// Diske dokunmadan, verilen kitaplarla açılan uygulama.
Widget appWith({
  required List<Book> books,
  required List<Bookmark> bookmarks,
  LibraryView view = LibraryView.shelf,
  int tab = 0,
  Map<String, ConversionProgress> conversions = const {},
}) => ProviderScope(
  overrides: [
    booksProvider.overrideWith(() => SampleBooks(books)),
    bookmarksProvider.overrideWith(() => _Marks(bookmarks)),
    appSettingsProvider.overrideWith(
      () => _Settings(AppSettings(libraryView: view)),
    ),
    navigationIndexProvider.overrideWith((ref) => tab),
    conversionProgressProvider.overrideWith((ref) => conversions),
  ],
  child: const EpubKutuphanesiApp(),
);
