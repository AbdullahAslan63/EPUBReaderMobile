import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Hive'daki göreli yollar ile bellekteki mutlak yollar arasında çevirir.
///
/// iOS uygulama kapsayıcısının yolu her güncellemede değişir; mutlak yol
/// saklanırsa bütün kitaplar "bulunamadı" görünür.
class DocumentPaths {
  DocumentPaths({Future<Directory> Function()? root})
    : _load = root ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _load;
  String? _root;

  static const _folders = {'epubs', 'covers', 'sources'};

  Future<String> root() async => _root ??= (await _load()).path;

  /// Kökün altındaki yolu göreli yapar; dışındaki yola dokunmaz.
  String? toStored(String? path, String root) {
    if (path == null || path.isEmpty || !p.isAbsolute(path)) return path;
    if (!p.isWithin(root, path)) return path;
    return p.split(p.relative(path, from: root)).join('/');
  }

  /// Kayıtlı yolu mutlak yapar. Eski mutlak kayıt artık yoksa dosya aynı
  /// adla bu kökün altında aranır.
  String? toAbsolute(String? stored, String root) {
    if (stored == null || stored.isEmpty) return stored;
    final parts = stored.split(RegExp(r'[/\\]'));
    final absolute = p.isAbsolute(stored) || stored.startsWith('/');
    if (!absolute) return p.joinAll([root, ...parts]);
    if (parts.length >= 2 && _folders.contains(parts[parts.length - 2])) {
      final moved = p.join(root, parts[parts.length - 2], parts.last);
      if (File(moved).existsSync() || !File(stored).existsSync()) return moved;
    }
    return stored;
  }
}
