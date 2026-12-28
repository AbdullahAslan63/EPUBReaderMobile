import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/bookmark.dart';
import 'services_provider.dart';

final bookmarksProvider =
    AsyncNotifierProvider<BookmarksNotifier, List<Bookmark>>(
      BookmarksNotifier.new,
    );

class BookmarksNotifier extends AsyncNotifier<List<Bookmark>> {
  @override
  Future<List<Bookmark>> build() {
    return ref.read(bookmarkServiceProvider).getAll();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => ref.read(bookmarkServiceProvider).getAll(),
    );
  }

  Future<void> addBookmark({
    required String bookId,
    required String cfi,
    String? note,
    String? excerpt,
    String? chapterTitle,
  }) async {
    final bookmark = Bookmark(
      id: const Uuid().v4(),
      bookId: bookId,
      cfi: cfi,
      note: note,
      excerpt: excerpt,
      chapterTitle: chapterTitle,
      createdAt: DateTime.now(),
    );
    await ref.read(bookmarkServiceProvider).add(bookmark);
    await refresh();
  }

  Future<void> deleteBookmark(String id) async {
    await ref.read(bookmarkServiceProvider).delete(id);
    await refresh();
  }

  /// Kaydeder veya günceller (not düzenleme, silmeyi geri alma).
  Future<void> put(Bookmark bookmark) async {
    await ref.read(bookmarkServiceProvider).add(bookmark);
    await refresh();
  }
}
