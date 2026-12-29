import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show Rect;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:xml/xml.dart';

import '../models/book.dart';

/// Kitabı EPUB dosyası olarak başka bir uygulamaya verir.
class BookShareService {
  static const mimeType = 'application/epub+zip';

  /// Linux'ta dosya paylaşma penceresi yoktur.
  static bool get supported => defaultTargetPlatform != TargetPlatform.linux;

  /// [origin] iPad'de paylaşma penceresinin çıkacağı yerdir.
  Future<void> share(Book book, {Rect? origin}) async {
    final file = await prepare(book);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        subject: book.title,
        sharePositionOrigin: origin,
      ),
    );
  }

  /// Gönderilecek geçici kopyayı hazırlar; kitaplıktaki dosyaya dokunmaz.
  /// Kitaplıkta düzenlenen ad ve yazar kopyanın içine de yazılır, yoksa alıcı
  /// kitabı eski adıyla görür.
  Future<File> prepare(Book book) async {
    final temp = await getTemporaryDirectory();
    final dir = Directory(p.join(temp.path, 'siraze_paylas'));
    // Önceki paylaşımın kopyası; paylaşma penceresi kapanınca hemen silinmez,
    // çünkü alıcı uygulama dosyayı hâlâ okuyor olabilir.
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);

    final source = book.filePath;
    final target = p.join(dir.path, shareFileName(book.title));
    final title = book.title;
    final author = book.author == 'Bilinmeyen' ? null : book.author;
    var written = false;
    try {
      written = await Isolate.run(
        () => _writeRenamed(source, target, title: title, author: author),
      );
    } catch (_) {
      // Künyesi alışılmadık kitap olduğu gibi gönderilir.
    }
    if (!written) await File(source).copy(target);
    return File(target);
  }

  /// Her sistemde geçerli dosya adı.
  static String shareFileName(String title) {
    var name = title
        .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001f\u007f]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Android'de sınır 255 bayttır.
    if (name.runes.length > 80) {
      name = String.fromCharCodes(name.runes.take(80));
    }
    name = name.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
    return '${name.isEmpty ? 'Kitap' : name}.epub';
  }

  /// Künye zaten doğruysa `false` döner ve dosya yazmaz.
  static bool _writeRenamed(
    String source,
    String target, {
    required String title,
    required String? author,
  }) {
    final archive = ZipDecoder().decodeBytes(File(source).readAsBytesSync());
    final container = _xml(archive, 'META-INF/container.xml');
    final opfPath = container.descendantElements
        .firstWhere((element) => element.localName == 'rootfile')
        .getAttribute('full-path')!;
    final opf = _xml(archive, opfPath);
    final metadata = opf.descendantElements.firstWhere(
      (element) => element.localName == 'metadata',
    );
    final titleChanged = _setField(metadata, 'title', title);
    final authorChanged =
        author != null && _setField(metadata, 'creator', author);
    if (!titleChanged && !authorChanged) return false;

    final bytes = utf8.encode(opf.toXmlString());
    archive.addFile(ArchiveFile(opfPath, bytes.length, bytes));
    final output = OutputFileStream(target);
    try {
      // Sabit tarih: aynı kitap iki kez gönderilirse dosyalar da aynı olur,
      // alıcıda ikinci kez eklenmez.
      ZipEncoder().encode(archive, output: output, modified: DateTime(2000));
    } finally {
      output.closeSync();
    }
    return true;
  }

  static XmlDocument _xml(Archive archive, String path) {
    final text = utf8.decode(archive.findFile(path)!.content as List<int>);
    final document = XmlDocument.parse(text);
    final encoding = document.declaration?.encoding?.toLowerCase();
    if (encoding != null && encoding != 'utf-8') {
      throw FormatException('Desteklenmeyen kodlama: $encoding');
    }
    return document;
  }

  static const _dc = 'http://purl.org/dc/elements/1.1/';

  static bool _setField(XmlElement metadata, String name, String value) {
    final fields = metadata.findAllElements(name, namespace: _dc).toList();
    final current = fields
        .map((field) => field.innerText.trim())
        .where((text) => text.isNotEmpty);
    if (current.join(', ') == value ||
        (name == 'title' && current.firstOrNull == value)) {
      return false;
    }
    if (fields.isEmpty) {
      metadata.children.add(
        XmlElement(
          XmlName(name, 'dc'),
          [XmlAttribute(XmlName('dc', 'xmlns'), _dc)],
          [XmlText(value)],
        ),
      );
      return true;
    }
    fields.first.innerText = value;
    for (final extra in fields.skip(1)) {
      extra.remove();
    }
    return true;
  }
}
