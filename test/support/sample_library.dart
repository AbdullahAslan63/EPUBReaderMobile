import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/providers/library_provider.dart';

/// Diske dokunmayan kitaplık.
class SampleBooks extends BooksNotifier {
  SampleBooks(this.books);

  final List<Book> books;

  @override
  Future<List<Book>> build() async => books;
}

final _epoch = DateTime(2024);

Book _book(
  int index,
  String title,
  String author,
  int kilobytes, {
  double progress = 0,
  DateTime? opened,
  ConversionStatus status = ConversionStatus.ready,
}) => Book(
  id: 'kitap-$index',
  title: title,
  author: author,
  filePath: status == ConversionStatus.ready ? '/k$index.epub' : '',
  addedAt: _epoch.subtract(Duration(days: index)),
  lastOpenedAt: opened,
  progressPercent: progress,
  textLength: kilobytes * 1000,
  clothIndex: index % 8,
  conversionStatus: status,
);

List<Book> sampleBooks() => [
  _book(0, 'Tutunamayanlar', 'Oğuz Atay', 1500, progress: 0.42, opened: _epoch),
  _book(
    1,
    'Safahat',
    'Mehmet Âkif Ersoy',
    620,
    status: ConversionStatus.converting,
  ),
  _book(2, 'Kürk Mantolu Madonna', 'Sabahattin Ali', 260, progress: 1),
  _book(3, 'Saatleri Ayarlama Enstitüsü', 'Ahmet Hamdi Tanpınar', 830),
  _book(4, 'Çalıkuşu', 'Reşat Nuri Güntekin', 760, progress: 0.08),
  _book(5, 'İnce Memed', 'Yaşar Kemal', 900, progress: 0.65),
  _book(6, 'Aşk-ı Memnu', 'Halid Ziya Uşaklıgil', 880),
  _book(7, 'Dokuzuncu Hariciye Koğuşu', 'Peyami Safa', 180, progress: 0.3),
  _book(8, 'Sinekli Bakkal', 'Halide Edib Adıvar', 700),
  _book(9, 'Şerh Notları', 'Bilinmeyen', 300, status: ConversionStatus.failed),
  _book(10, 'Yaban', 'Yakup Kadri Karaosmanoğlu', 340, progress: 0.9),
  _book(11, 'Memleket Hikâyeleri', 'Refik Halid Karay', 310),
];
