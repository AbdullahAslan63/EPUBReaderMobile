import 'package:epub_kutuphanesi/utils/chapter_index.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:flutter_test/flutter_test.dart';

EpubChapter ch(String title, String href, [List<EpubChapter> sub = const []]) =>
    EpubChapter(title: title, href: href, id: '', subitems: sub);

void main() {
  const spine = [
    'kapak.xhtml',
    'Text/b1.xhtml',
    'Text/b1-devam.xhtml',
    'Text/b2.xhtml',
  ];

  test('CFI okuma sırasına çevrilir', () {
    expect(ChapterIndex.spineIndexOfCfi('epubcfi(/6/2!/4/2/1:0)'), 0);
    expect(ChapterIndex.spineIndexOfCfi('epubcfi(/6/8[id12]!/4/2)'), 3);
    expect(ChapterIndex.spineIndexOfCfi('Text/b1.xhtml'), isNull);
    expect(ChapterIndex.spineIndexOfCfi(null), isNull);
  });

  test('dosya adı içermeyen CFI doğru bölümü bulur', () {
    final index = ChapterIndex(
      chapters: [ch('Bir', 'Text/b1.xhtml'), ch('İki', 'Text/b2.xhtml')],
      spine: spine,
    );
    expect(index.chapterAt('epubcfi(/6/2!/4)'), isNull);
    expect(index.chapterAt('epubcfi(/6/4!/4/2)')?.title, 'Bir');
    // İçindekilerde olmayan devam dosyası önceki bölüme aittir.
    expect(index.chapterAt('epubcfi(/6/6!/4/2)')?.title, 'Bir');
    expect(index.chapterAt('epubcfi(/6/8!/4/2)')?.title, 'İki');
  });

  test('içindekiler başka klasördeyken ve kodlanmışken eşleşir', () {
    final index = ChapterIndex(
      chapters: [ch('Giriş', '../Text/b%C3%B6l%C3%BCm%201.xhtml#a')],
      spine: const ['Text/bölüm 1.xhtml'],
    );
    expect(index.chapterAt('epubcfi(/6/2!/4)')?.title, 'Giriş');
  });

  test('aynı dosyada seçilen alt bölüm korunur', () {
    final second = ch('1.2', 'Text/b1.xhtml#iki');
    final index = ChapterIndex(
      chapters: [
        ch('1', 'Text/b1.xhtml', [ch('1.1', 'Text/b1.xhtml#bir'), second]),
      ],
      spine: spine,
    );
    expect(index.chapterAt('epubcfi(/6/4!/4)')?.title, '1');
    expect(
      index.chapterAt('epubcfi(/6/4!/4)', lastChosen: second)?.title,
      '1.2',
    );
    expect(index.chapterAt('epubcfi(/6/8!/4)', lastChosen: second)?.title, '1');
  });

  test('bölüm durakları konum listesinden hesaplanır', () {
    final index = ChapterIndex(
      chapters: [ch('Bir', 'Text/b1.xhtml'), ch('İki', 'Text/b2.xhtml')],
      spine: spine,
    );
    final stops = index.stops(
      '["epubcfi(/6/2!/4)","epubcfi(/6/4!/4/1)","epubcfi(/6/4!/4/2)",'
      '"epubcfi(/6/6!/4)","epubcfi(/6/8!/4)"]',
    );
    expect(stops.map((s) => s.position), [0.25, 1.0]);
    expect(ChapterIndex.stopAt(stops, 0.1), isNull);
    expect(ChapterIndex.stopAt(stops, 0.6)?.chapter.title, 'Bir');
    expect(index.stops('bozuk'), isEmpty);
  });
}
