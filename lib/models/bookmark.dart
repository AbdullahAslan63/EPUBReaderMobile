const _unset = Object();

class Bookmark {
  const Bookmark({
    required this.id,
    required this.bookId,
    required this.cfi,
    this.note,
    this.excerpt,
    this.chapterTitle,
    required this.createdAt,
  });

  final String id;
  final String bookId;
  final String cfi;
  final String? note;

  /// İşaretlenen sayfanın ilk cümlesi; eski kayıtlarda yoktur.
  final String? excerpt;
  final String? chapterTitle;
  final DateTime createdAt;

  Bookmark copyWith({
    String? id,
    String? bookId,
    String? cfi,
    Object? note = _unset,
    String? excerpt,
    String? chapterTitle,
    DateTime? createdAt,
  }) {
    return Bookmark(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      cfi: cfi ?? this.cfi,
      note: identical(note, _unset) ? this.note : note as String?,
      excerpt: excerpt ?? this.excerpt,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'bookId': bookId,
      'cfi': cfi,
      'note': note,
      'excerpt': excerpt,
      'chapterTitle': chapterTitle,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory Bookmark.fromMap(Map<dynamic, dynamic> map) {
    return Bookmark(
      id: map['id'] as String,
      bookId: map['bookId'] as String,
      cfi: map['cfi'] as String,
      note: map['note'] as String?,
      excerpt: map['excerpt'] as String?,
      chapterTitle: map['chapterTitle'] as String?,
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }
}
