import 'dart:io';
import 'dart:ui' as ui;

import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/models/bookmark.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../test/support/app_shot.dart';

/// App Store'un kitaplık, işaret ve ayar görselleri:
/// `flutter test tool/app_store_shots_test.dart`
///
/// Okuma ekranı gerçek web görünümü ister; onu ios-simulator iş akışı çeker.
class _Device {
  const _Device(this.folder, this.size, this.ratio, this.top, this.bottom);
  final String folder;
  final Size size;
  final double ratio;

  /// Durum çubuğu ve ana ekran çizgisi için boş bırakılan yer.
  final double top;
  final double bottom;
}

// 1320 × 2868 ve 2064 × 2752 piksel.
const _devices = [
  _Device('iphone', Size(440, 956), 3, 62, 34),
  _Device('ipad', Size(1032, 1376), 2, 24, 20),
];

final _day = DateTime(2024, 3, 12);

/// Telif süresi dolmuş kitaplar.
List<Book> _books() {
  const shelf = [
    ('Aşk-ı Memnu', 'Halid Ziya Uşaklıgil', 1500, 0.42),
    ('Safahat', 'Mehmet Âkif Ersoy', 760, 0.15),
    ('Sergüzeşt', 'Samipaşazade Sezai', 300, 1.0),
    ('Araba Sevdası', 'Recaizade Mahmut Ekrem', 560, 0.0),
    ('Eylül', 'Mehmet Rauf', 700, 0.08),
    ('Mai ve Siyah', 'Halid Ziya Uşaklıgil', 880, 0.8),
    ('İntibah', 'Namık Kemal', 420, 0.0),
    ('Gulyabani', 'Hüseyin Rahmi Gürpınar', 340, 0.3),
    ('Zehra', 'Nabizade Nâzım', 310, 0.0),
    ('Kaşağı', 'Ömer Seyfettin', 180, 1.0),
    ('Felâtun Bey ile Râkım Efendi', 'Ahmet Midhat Efendi', 480, 0.55),
    ('Göl Saatleri', 'Ahmet Haşim', 160, 0.0),
    ('Kırık Hayatlar', 'Halid Ziya Uşaklıgil', 820, 0.0),
    ('Mürebbiye', 'Hüseyin Rahmi Gürpınar', 450, 0.22),
    ('Cezmi', 'Namık Kemal', 640, 0.0),
    ('Rübab-ı Şikeste', 'Tevfik Fikret', 380, 0.65),
    ('Karabibik', 'Nabizade Nâzım', 170, 1.0),
    ('Efruz Bey', 'Ömer Seyfettin', 520, 0.0),
    ('Şık', 'Hüseyin Rahmi Gürpınar', 260, 0.0),
    ('Çağlayanlar', 'Ahmet Hikmet Müftüoğlu', 360, 0.12),
    ('Küçük Paşa', 'Ebubekir Hâzım Tepeyran', 600, 0.0),
    ('Kuyruklu Yıldız Altında Bir İzdivaç', 'Hüseyin Rahmi Gürpınar', 400, 0.9),
    ('Şair Evlenmesi', 'Şinasi', 150, 1.0),
    ('Müşahedat', 'Ahmet Midhat Efendi', 620, 0.0),
    ('Şıpsevdi', 'Hüseyin Rahmi Gürpınar', 740, 0.35),
    ('Genç Kız Kalbi', 'Mehmet Rauf', 330, 0.0),
    ('Piyale', 'Ahmet Haşim', 160, 0.7),
    ('Muhadarat', 'Fatma Aliye', 560, 0.0),
    ('Altın Işık', 'Ziya Gökalp', 290, 0.0),
    ('Şehir Mektupları', 'Ahmet Rasim', 680, 0.18),
    ('Ferdi ve Şürekâsı', 'Halid Ziya Uşaklıgil', 390, 0.0),
    ('Ömer’in Çocukluğu', 'Muallim Naci', 200, 1.0),
    ('Taaşşuk-ı Talat ve Fitnat', 'Şemsettin Sami', 360, 0.0),
    ('Yüksek Ökçeler', 'Ömer Seyfettin', 310, 0.5),
    ('Hac Yolunda', 'Cenap Şahabettin', 430, 0.0),
    ('Metres', 'Hüseyin Rahmi Gürpınar', 590, 0.0),
    ('Vatan yahut Silistre', 'Namık Kemal', 240, 0.25),
    ('Udi', 'Fatma Aliye', 280, 0.0),
    ('Dürdane Hanım', 'Ahmet Midhat Efendi', 410, 0.0),
    ('Şermin', 'Tevfik Fikret', 170, 1.0),
    ('Nemide', 'Halid Ziya Uşaklıgil', 350, 0.0),
    ('Falaka', 'Ahmet Rasim', 260, 0.6),
    ('Cadı', 'Hüseyin Rahmi Gürpınar', 470, 0.0),
    ('Siyah İnciler', 'Mehmet Rauf', 230, 0.0),
    ('Kızıl Elma', 'Ziya Gökalp', 270, 0.1),
    ('Bize Göre', 'Ahmet Haşim', 220, 0.0),
    ('Hasan Mellah', 'Ahmet Midhat Efendi', 850, 0.0),
    ('Bomba', 'Ömer Seyfettin', 240, 0.45),
  ];
  return [
    for (final (i, (title, author, kilobytes, progress)) in shelf.indexed)
      Book(
        id: 'kitap-$i',
        title: title,
        author: author,
        filePath: '/k$i.epub',
        addedAt: _day.subtract(Duration(days: i)),
        lastOpenedAt: i == 0 ? _day : null,
        progressPercent: progress,
        textLength: kilobytes * 1000,
        clothIndex: i % 8,
      ),
  ];
}

/// Yalnızca okurun notları; yazarlara uydurma alıntı yakıştırılmaz.
List<Bookmark> _marks() {
  const notes = [
    (0, 'Yalıdaki ilk akşam', '2. Bölüm'),
    (0, 'Bu betimlemeye dön', '5. Bölüm'),
    (0, 'Kitap kulübünde konuşulacak', '9. Bölüm'),
    (1, 'Ezberlenecek', 'Birinci Kitap'),
    (5, 'Ahmet Cemil’in hayali', '1. Bölüm'),
    (5, 'Matbaa sahnesi', '7. Bölüm'),
    (10, 'İki karakterin karşılaştırması', '4. Bölüm'),
    (15, 'Sesli okumak için güzel', 'İlk şiirler'),
  ];
  return [
    for (final (i, (book, note, chapter)) in notes.indexed)
      Bookmark(
        id: '$i',
        bookId: 'kitap-$book',
        cfi: 'epubcfi(/6/${2 * i + 2})',
        note: note,
        chapterTitle: chapter,
        createdAt: _day.subtract(Duration(days: 3 * i)),
      ),
  ];
}

void main() {
  setUpAll(loadAppFonts);

  for (final device in _devices) {
    void shot(
      String name, {
      Brightness brightness = Brightness.light,
      LibraryView view = LibraryView.shelf,
      int tab = 0,
    }) {
      testWidgets('${device.folder} $name', (tester) async {
        final insets = FakeViewPadding(
          top: device.top * device.ratio,
          bottom: device.bottom * device.ratio,
        );
        tester.view
          ..physicalSize = device.size * device.ratio
          ..devicePixelRatio = device.ratio
          ..padding = insets
          ..viewPadding = insets;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);

        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: appWith(
              books: _books(),
              bookmarks: _marks(),
              view: view,
              tab: tab,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: device.ratio);
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          // App Store saydamlık kanalı olan görseli kabul etmez.
          final png = img.encodePng(
            img.Image.fromBytes(
              image.width,
              image.height,
              data!.buffer.asUint8List(),
              channels: img.Channels.rgb,
            ),
          );
          final file = File('store/app-store/${device.folder}/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png);
          image.dispose();
        });
      });
    }

    shot('1-raf');
    shot('2-kapaklar', view: LibraryView.grid);
    shot('3-isaretler', tab: 1);
    shot('4-ayarlar', tab: 2);
    shot('5-raf-koyu', brightness: Brightness.dark);
  }
}
