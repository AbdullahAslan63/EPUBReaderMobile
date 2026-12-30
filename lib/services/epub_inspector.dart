import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:epubx/epubx.dart';
// ignore: implementation_imports
import 'package:epubx/src/readers/package_reader.dart';
// ignore: implementation_imports
import 'package:epubx/src/readers/root_file_path_reader.dart';
import 'package:flutter/painting.dart' show Color, HSVColor;
import 'package:image/image.dart' as img;

import '../theme/cloth_palette.dart';

/// İçe aktarmada bir kez okunan EPUB bilgisi.
class EpubInspection {
  const EpubInspection({
    required this.title,
    required this.author,
    required this.spine,
    required this.textLength,
    required this.contentHash,
    this.coverJpg,
    this.clothIndex,
  });

  final String title;
  final String author;

  /// OPF okuma sırası; CFI'nin `/6/N` adımını dosyaya çevirir.
  final List<String> spine;
  final int textLength;
  final String contentHash;
  final Uint8List? coverJpg;
  final int? clothIndex;
}

/// EPUB çözümlemesi. Arayüzü dondurmamak için ayrı isolate'te çalışır ve
/// bölüm metinlerini belleğe açmaz.
abstract final class EpubInspector {
  static const coverWidth = 600;

  static Future<EpubInspection> inspect(String path) =>
      Isolate.run(() => _inspect(path));

  /// Yalnızca okuma sırası; önceki sürümde eklenmiş kitaplar için.
  static Future<List<String>> readSpine(String path) => Isolate.run(() async {
    final (_, package) = await _open(await File(path).readAsBytes());
    return _spine(package);
  });

  /// `EpubReader.openBook` içindekiler tablosunu da çözer ve tablo yoksa ya da
  /// OPF zip'in kökündeyse geçerli kitabı reddeder. Tablo burada kullanılmaz
  /// (içindekileri epub.js okur); yalnızca paket bilgisi açılır.
  static Future<(Archive, EpubPackage)> _open(List<int> bytes) async {
    final archive = ZipDecoder().decodeBytes(bytes);
    final root = await RootFilePathReader.getRootFilePath(archive);
    if (root == null) throw const FormatException('EPUB paketi bulunamadı.');
    return (archive, await PackageReader.readPackage(archive, root));
  }

  static Future<EpubInspection> _inspect(String path) async {
    final bytes = await File(path).readAsBytes();
    final (archive, package) = await _open(bytes);
    final spine = _spine(package);
    final sizes = <String, int>{
      for (final file in archive.files)
        if (file.isFile) _normalize(file.name): file.size,
    };

    var textLength = 0;
    var present = 0;
    for (final href in spine) {
      final size = _sizeOf(sizes, href);
      if (size == null) continue;
      present += 1;
      textLength += size;
    }
    if (present == 0) {
      throw const FormatException('EPUB okuma sırası boş.');
    }

    // Kapak bozuksa kitap yine eklenir; yer tutucu gösterilir.
    Uint8List? cover;
    int? cloth;
    try {
      final image = _readCover(package, archive);
      if (image != null) {
        cloth = _dominantCloth(image);
        final scaled = image.width > coverWidth
            ? img.copyResize(
                image,
                width: coverWidth,
                interpolation: img.Interpolation.average,
              )
            : image;
        cover = Uint8List.fromList(img.encodeJpg(scaled, quality: 85));
      }
    } catch (_) {
      cover = null;
      cloth = null;
    }

    return EpubInspection(
      title: package.Metadata?.Titles?.firstOrNull?.trim() ?? '',
      author: [
        for (final creator
            in package.Metadata?.Creators ?? <EpubMetadataCreator>[])
          ?creator.Creator,
      ].join(', ').trim(),
      spine: spine,
      textLength: textLength,
      contentHash: sha256.convert(bytes).toString(),
      coverJpg: cover,
      clothIndex: cloth,
    );
  }

  static List<String> _spine(EpubPackage package) {
    final hrefs = <String, String>{
      for (final item in package.Manifest?.Items ?? <EpubManifestItem>[])
        if (item.Id != null && item.Href != null) item.Id!: item.Href!,
    };
    return [
      for (final item in package.Spine?.Items ?? <EpubSpineItemRef>[])
        hrefs[item.IdRef] ?? '',
    ];
  }

  static img.Image? _readCover(EpubPackage package, Archive archive) {
    final items = package.Manifest?.Items ?? <EpubManifestItem>[];
    String? href;
    for (final item in items) {
      if ((item.Properties ?? '').split(' ').contains('cover-image')) {
        href = item.Href;
        break;
      }
    }
    if (href == null) {
      String? coverId;
      final metas = package.Metadata?.MetaItems;
      if (metas != null) {
        for (final meta in metas) {
          if (meta.Name?.toLowerCase() == 'cover') coverId = meta.Content;
        }
      }
      if (coverId != null) {
        for (final item in items) {
          if (item.Id?.toLowerCase() == coverId.toLowerCase()) href = item.Href;
        }
      }
    }
    if (href == null) return null;
    final wanted = _normalize(href);
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = _normalize(file.name);
      if (name == wanted || name.endsWith('/$wanted')) {
        return img.decodeImage(file.content as List<int>);
      }
    }
    return null;
  }

  static int? _dominantCloth(img.Image source) {
    final small = img.copyResize(source, width: 32, height: 32);
    final weights = List<double>.filled(12, 0);
    final reds = List<double>.filled(12, 0);
    final greens = List<double>.filled(12, 0);
    final blues = List<double>.filled(12, 0);
    var total = 0.0;
    for (var y = 0; y < small.height; y++) {
      for (var x = 0; x < small.width; x++) {
        final pixel = small.getPixel(x, y);
        final r = img.getRed(pixel);
        final g = img.getGreen(pixel);
        final b = img.getBlue(pixel);
        final hsv = HSVColor.fromColor(Color.fromARGB(255, r, g, b));
        final saturation = hsv.saturation;
        if (saturation < 0.2 || hsv.value < 0.12) continue;
        final bucket = (hsv.hue / 30).floor() % 12;
        weights[bucket] += saturation;
        reds[bucket] += r * saturation;
        greens[bucket] += g * saturation;
        blues[bucket] += b * saturation;
        total += saturation;
      }
    }
    // Kapağın en az ~%5'i renkli değilse kapak soluk sayılır.
    if (total < 32 * 32 * 0.05 * 0.5) return null;
    var best = 0;
    for (var i = 1; i < 12; i++) {
      if (weights[i] > weights[best]) best = i;
    }
    final weight = weights[best];
    return ClothPalette.nearest(
      (reds[best] / weight).round(),
      (greens[best] / weight).round(),
      (blues[best] / weight).round(),
    );
  }

  static int? _sizeOf(Map<String, int> sizes, String href) {
    final wanted = _normalize(href);
    if (wanted.isEmpty) return null;
    final direct = sizes[wanted];
    if (direct != null) return direct;
    for (final entry in sizes.entries) {
      if (entry.key.endsWith('/$wanted')) return entry.value;
    }
    return null;
  }

  static String _normalize(String name) {
    var value = name.replaceAll('\\', '/').split('#').first;
    try {
      value = Uri.decodeFull(value);
    } catch (_) {}
    while (value.startsWith('./') || value.startsWith('../')) {
      value = value.substring(value.indexOf('/') + 1);
    }
    return value.startsWith('/') ? value.substring(1) : value;
  }
}
