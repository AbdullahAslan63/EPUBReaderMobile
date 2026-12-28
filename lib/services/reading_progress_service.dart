import 'package:hive/hive.dart';

import '../models/reading_progress.dart';
import 'hive_boxes.dart';

/// CFI ilerlemesi — debounce UI/controller katmanında yapılır.
///
/// Bu box CFI için tek doğruluk kaynağıdır. [Book.lastCfi] /
/// [Book.progressPercent] yalnızca kitaplık UI aynasıdır; resume
/// [resolveResumeCfi] ile buradan okunur.
///
/// Konum haritası ([getLocations]) ayrı kutudadır: yüzlerce KB olabilir ve
/// her sayfa çevirmede yeniden yazılmamalıdır.
class ReadingProgressService {
  ReadingProgressService({Box<Map>? progressBox, LazyBox<Map>? cacheBox})
    : _progress = progressBox ?? HiveBoxes.progressBox,
      _cache = cacheBox ?? HiveBoxes.readingCacheBox;

  final Box<Map> _progress;
  final LazyBox<Map> _cache;

  static const _locations = 'locations';
  static const _spine = 'spine';

  Future<void> saveProgress(ReadingProgress progress) async {
    await _adoptLegacyLocations(progress.bookId);
    await _progress.put(progress.bookId, progress.toMap());
  }

  Future<ReadingProgress?> getProgress(String bookId) async {
    final raw = _progress.get(bookId);
    if (raw == null) return null;
    return ReadingProgress.fromMap(Map<dynamic, dynamic>.from(raw));
  }

  Future<void> saveLocations(String bookId, String locationsJson) =>
      _merge(bookId, {_locations: locationsJson});

  Future<String?> getLocations(String bookId) async {
    await _adoptLegacyLocations(bookId);
    return (await _cache.get(bookId))?[_locations] as String?;
  }

  Future<void> saveSpine(String bookId, List<String> hrefs) =>
      _merge(bookId, {_spine: hrefs});

  Future<List<String>?> getSpine(String bookId) async {
    final raw = (await _cache.get(bookId))?[_spine];
    return raw is List ? raw.cast<String>() : null;
  }

  /// EPUB dosyası değişti: eski CFI ve konumlar yeni dosyayı göstermez.
  /// Yüzde Book kaydında kalır ve açılışta konuma çevrilir.
  Future<void> forgetFile(String bookId) async {
    await _progress.delete(bookId);
    await _cache.delete(bookId);
  }

  Future<void> _merge(String bookId, Map<String, Object?> values) async {
    final existing = await _cache.get(bookId);
    await _cache.put(bookId, {...?existing, ...values});
  }

  /// Önceki sürüm konumları ilerleme kaydının içinde tutuyordu.
  Future<void> _adoptLegacyLocations(String bookId) async {
    final raw = _progress.get(bookId);
    final legacy = raw?['locationsJson'];
    if (raw == null || !raw.containsKey('locationsJson')) return;
    if (legacy is String && legacy.isNotEmpty) {
      final existing = await _cache.get(bookId);
      if (existing?[_locations] == null) await saveLocations(bookId, legacy);
    }
    await _progress.put(bookId, Map.of(raw)..remove('locationsJson'));
  }
}
