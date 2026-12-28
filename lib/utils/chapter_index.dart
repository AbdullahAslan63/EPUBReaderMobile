import 'dart:convert';

import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';

/// Kitabın içinde bir bölüm başlangıcı.
class ChapterStop {
  const ChapterStop({required this.chapter, required this.position});

  final EpubChapter chapter;

  /// Kitap içindeki yeri, 0–1.
  final double position;
}

/// CFI'den bölüme geçiş.
///
/// CFI dosya adı taşımaz; `/6/N` adımı OPF okuma sırasındaki (spine) yeri
/// verir. Bölüm bu sıra üzerinden bulunur.
class ChapterIndex {
  ChapterIndex({required List<EpubChapter> chapters, required this.spine})
    : flat = flatten(chapters) {
    _files = [for (final chapter in flat) _spineIndexOfHref(chapter.href)];
  }

  static final empty = ChapterIndex(chapters: const [], spine: const []);

  final List<EpubChapter> flat;
  final List<String> spine;
  late final List<int?> _files;

  static List<EpubChapter> flatten(List<EpubChapter> chapters) => [
    for (final chapter in chapters) ...[chapter, ...flatten(chapter.subitems)],
  ];

  static final _step = RegExp(r'^epubcfi\(/\d+/(\d+)');

  /// `epubcfi(/6/8[c1]!/4/…)` → 3 (sıfırdan başlayan okuma sırası).
  static int? spineIndexOfCfi(String? cfi) {
    final match = cfi == null ? null : _step.firstMatch(cfi);
    if (match == null) return null;
    final index = int.parse(match.group(1)!) ~/ 2 - 1;
    return index < 0 ? null : index;
  }

  /// CFI'nin içinde bulunduğu bölüm. Aynı dosyada birden çok bölüm varsa ve
  /// [lastChosen] o dosyadaysa o, değilse dosyadaki ilk bölüm döner.
  EpubChapter? chapterAt(String? cfi, {EpubChapter? lastChosen}) {
    final here = spineIndexOfCfi(cfi);
    if (here == null) return null;
    if (lastChosen != null) {
      final chosen = flat.indexOf(lastChosen);
      if (chosen >= 0 && _files[chosen] == here) return lastChosen;
    }
    EpubChapter? best;
    var bestFile = -1;
    for (var i = 0; i < flat.length; i++) {
      final file = _files[i];
      if (file == null || file > here || file <= bestFile) continue;
      best = flat[i];
      bestFile = file;
    }
    return best;
  }

  /// Bölümlerin kitap içindeki yerleri. [locationsJson], epub.js'in eşit
  /// aralıklı CFI listesidir. Aynı dosyadaki bölümlerden ilki alınır.
  List<ChapterStop> stops(String? locationsJson) {
    if (locationsJson == null || locationsJson.isEmpty) return const [];
    final List<int?> places;
    try {
      places = [
        for (final cfi in jsonDecode(locationsJson) as List)
          spineIndexOfCfi(cfi as String?),
      ];
    } catch (_) {
      return const [];
    }
    if (places.length < 2) return const [];
    final result = <ChapterStop>[];
    final seen = <int>{};
    for (var i = 0; i < flat.length; i++) {
      final file = _files[i];
      if (file == null || !seen.add(file)) continue;
      final at = places.indexWhere((place) => place != null && place >= file);
      if (at < 0) continue;
      result.add(
        ChapterStop(chapter: flat[i], position: at / (places.length - 1)),
      );
    }
    result.sort((a, b) => a.position.compareTo(b.position));
    return result;
  }

  /// [position] konumundaki bölüm durağı.
  static ChapterStop? stopAt(List<ChapterStop> stops, double position) {
    ChapterStop? best;
    for (final stop in stops) {
      if (stop.position > position + 1e-9) break;
      best = stop;
    }
    return best;
  }

  int? _spineIndexOfHref(String href) {
    final wanted = _normalize(href);
    if (wanted.isEmpty) return null;
    final paths = [for (final item in spine) _normalize(item)];
    final exact = paths.indexOf(wanted);
    if (exact >= 0) return exact;
    // İçindekiler dosyası başka klasördeyse yolların yalnızca sonu tutar.
    final tail = paths.indexWhere(
      (path) =>
          path.isNotEmpty &&
          (path.endsWith('/$wanted') || wanted.endsWith('/$path')),
    );
    if (tail >= 0) return tail;
    final name = wanted.split('/').last;
    final byName = [
      for (var i = 0; i < paths.length; i++)
        if (paths[i].split('/').last == name) i,
    ];
    return byName.length == 1 ? byName.single : null;
  }

  static String _normalize(String href) {
    var value = href.trim().split('#').first;
    try {
      value = Uri.decodeFull(value);
    } catch (_) {}
    while (value.startsWith('./') || value.startsWith('../')) {
      value = value.substring(value.indexOf('/') + 1);
    }
    return value.startsWith('/') ? value.substring(1) : value;
  }
}
