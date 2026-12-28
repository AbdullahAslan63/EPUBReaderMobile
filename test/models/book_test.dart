import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/models/book.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('eski Hive kaydı dönüşüm alanlarını ready kabul eder', () {
    final book = Book.fromMap({
      'id': 'eski',
      'title': 'Kitap',
      'author': 'Yazar',
      'filePath': '/kitap.epub',
      'addedAt': '2024-01-01T00:00:00.000',
    });

    expect(book.conversionStatus, ConversionStatus.ready);
    expect(book.conversionJobId, isNull);
    expect(book.localSourcePath, isNull);
    expect(book.conversionError, isNull);
    expect(book.isReady, isTrue);
  });

  test('dönüşüm alanları kayda yazılıp temizlenebilir', () {
    final book = Book(
      id: 'pdf',
      title: 'Tarama',
      author: 'Bilinmeyen',
      filePath: '',
      addedAt: DateTime.utc(2024, 5, 1),
      conversionStatus: ConversionStatus.failed,
      conversionJobId: 'job-1',
      localSourcePath: '/sources/pdf.pdf',
      conversionError: 'OCR başarısız.',
    );

    final loaded = Book.fromMap(book.toMap());
    expect(loaded.conversionStatus, ConversionStatus.failed);
    expect(loaded.conversionJobId, 'job-1');
    expect(loaded.localSourcePath, '/sources/pdf.pdf');
    expect(loaded.conversionError, 'OCR başarısız.');

    final cleared = loaded.copyWith(
      conversionStatus: ConversionStatus.ready,
      conversionJobId: null,
      localSourcePath: null,
      conversionError: null,
      filePath: '/epubs/pdf.epub',
    );
    expect(cleared.conversionJobId, isNull);
    expect(cleared.localSourcePath, isNull);
    expect(cleared.conversionError, isNull);
    expect(cleared.isReady, isTrue);
  });

  test('eski ayar kaydı okuma alanlarını korur', () {
    final settings = AppSettings.fromMap({
      'themeMode': 'dark',
      'readingTheme': 'sepia',
      'fontSize': 20,
      'paginated': false,
      'converterBaseUrl': 'http://eski',
      'converterApiKey': 'eski-anahtar',
    });

    expect(settings.readingTheme, ReadingTheme.sepia);
    // Eski varsayılan koyuydu; bilinçli seçimden ayırt edilemez.
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.fontSize, 20);
    expect(settings.paginated, isFalse);
    expect(settings.toMap().containsKey('converterBaseUrl'), isFalse);
  });

  test('yeni kurulumda metin aşağı doğru kayar', () {
    expect(const AppSettings().paginated, isFalse);
    expect(AppSettings.fromMap(null).paginated, isFalse);
  });

  test('eski sayfa düzeni kaydırmaya geçer', () {
    final settings = AppSettings.fromMap({
      'schemaVersion': 2,
      'themeMode': 'dark',
      'paginated': true,
    });
    expect(settings.paginated, isFalse);
    expect(settings.themeMode, ThemeMode.dark);
  });

  test('güncel sürümde seçilen sayfa düzeni korunur', () {
    final loaded = AppSettings.fromMap(
      const AppSettings(paginated: true).toMap(),
    );
    expect(loaded.paginated, isTrue);
  });

  test('yeni kurulumda tema sistemi izler', () {
    final settings = AppSettings.fromMap(null);
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.readingTheme, ReadingTheme.auto);
  });

  test('eskiden elle seçilen açık tema korunur', () {
    final settings = AppSettings.fromMap({'themeMode': 'light'});
    expect(settings.themeMode, ThemeMode.light);
  });

  test('güncel sürümde seçilen koyu tema geri alınmaz', () {
    const chosen = AppSettings(
      themeMode: ThemeMode.dark,
      readingTheme: ReadingTheme.dark,
    );
    final loaded = AppSettings.fromMap(chosen.toMap());
    expect(loaded.themeMode, ThemeMode.dark);
    expect(loaded.readingTheme, ReadingTheme.dark);
  });
}
