import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;

/// Tek renkli PNG; [argb] 0xAARRGGBB.
List<int> solidPng(int width, int height, int argb) {
  final image = img.Image(width, height);
  img.fill(
    image,
    img.getColor((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF),
  );
  return img.encodePng(image);
}

({int width, int height}) imageSize(Uint8List bytes) {
  final image = img.decodeImage(bytes)!;
  return (width: image.width, height: image.height);
}

/// Testler için küçük ama geçerli bir EPUB 3. [folder] boşsa OPF zip'in
/// kökünde durur; [toc] kapalıysa içindekiler tablosu yoktur.
Uint8List buildEpub({
  required String title,
  String author = 'Test Yazar',
  List<int>? cover,
  Map<String, String>? chapters,
  String folder = 'OEBPS/',
  bool toc = true,
}) {
  final pages =
      chapters ??
      {
        'Birinci Bölüm': '<p>${'Kısa bir metin. ' * 40}</p>',
        'İkinci Bölüm': '<p>${'Devam eden metin. ' * 40}</p>',
      };
  final names = pages.keys.toList();
  final archive = Archive();
  void add(String path, List<int> bytes, {bool store = false}) {
    final file = ArchiveFile(path, bytes.length, bytes)..compress = !store;
    archive.addFile(file);
  }

  void text(String path, String value) => add(path, utf8.encode(value));

  add('mimetype', utf8.encode('application/epub+zip'), store: true);
  text(
    'META-INF/container.xml',
    '''
<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
<rootfiles><rootfile full-path="${folder}content.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>'''
        .trim(),
  );
  text(
    '${folder}content.opf',
    '''
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
<dc:identifier id="id">urn:test:$title</dc:identifier>
<dc:title>$title</dc:title><dc:creator>$author</dc:creator><dc:language>tr</dc:language>
<meta property="dcterms:modified">2024-01-01T00:00:00Z</meta>
</metadata>
<manifest>
${toc ? '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>' : ''}
${cover == null ? '' : '<item id="kapak" href="kapak.png" media-type="image/png" properties="cover-image"/>'}
${[for (var i = 0; i < names.length; i++) '<item id="c$i" href="c$i.xhtml" media-type="application/xhtml+xml"/>'].join('\n')}
</manifest>
<spine toc="ncx">${[for (var i = 0; i < names.length; i++) '<itemref idref="c$i"/>'].join()}</spine>
</package>'''
        .trim(),
  );
  text(
    '${folder}nav.xhtml',
    '''
<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>İçindekiler</title></head>
<body><nav epub:type="toc"><ol>${[for (var i = 0; i < names.length; i++) '<li><a href="c$i.xhtml">${names[i]}</a></li>'].join()}</ol></nav></body></html>'''
        .trim(),
  );
  text(
    '${folder}toc.ncx',
    '''
<?xml version="1.0" encoding="utf-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head><meta name="dtb:uid" content="urn:test:$title"/></head>
<docTitle><text>$title</text></docTitle><navMap>${[for (var i = 0; i < names.length; i++) '<navPoint id="n$i" playOrder="${i + 1}"><navLabel><text>${names[i]}</text></navLabel><content src="c$i.xhtml"/></navPoint>'].join()}</navMap></ncx>'''
        .trim(),
  );
  for (var i = 0; i < names.length; i++) {
    text(
      '${folder}c$i.xhtml',
      '''
<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="tr" lang="tr"><head><title>${names[i]}</title></head>
<body><h1>${names[i]}</h1>${pages[names[i]]}</body></html>'''
          .trim(),
    );
  }
  if (cover != null) add('${folder}kapak.png', cover);
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}
