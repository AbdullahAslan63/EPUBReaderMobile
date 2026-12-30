# Şiraze

Kişisel EPUB okuyucu (Flutter). Hazır `.epub` dosyaları çevrimdışı eklenir;
PDF seçilirse `converter/` servisi onu EPUB'a çevirir. Okuma her zaman
çevrimdışıdır: kaldığın yerden devam, işaretler, kitap içi arama, yazı tipi ve
sistemle birlikte değişen tema.

- **Paket / applicationId:** `com.siraze.app`
- **UI dili (v1):** Türkçe
- **Stack:** Riverpod, Hive, `flutter_epub_viewer`, `epubx`

## Belgeler

- [PROGRESS.md](PROGRESS.md): güncel durum, kabul kriterleri, açık işler
- [CONTEXT.md](CONTEXT.md): kapsam, mimari, veri modeli, kararlar
- [CLAUDE.md](CLAUDE.md): geliştirme kuralları ve komutlar
- [converter/README.md](converter/README.md): PDF dönüşüm servisi

## Çalıştırma

```bash
flutter pub get
flutter run -d android   # önerilen smoke hedefi
# flutter run -d macos   # okuyucu desteklenir
# flutter run -d linux   # kütüphane UI; okuyucu paket matrisi dışı olabilir
```

## Testler

```bash
flutter analyze
flutter test                       # birim, bileşen ve görüntü testleri
flutter test integration_test -d <cihaz>
cd converter && npm test && npm run test:worker
```

Görüntü testlerini yenilemek için:
`flutter test test/visual --update-goldens`.

## Android sürümü

Play'e yüklenecek paket GitHub Actions'taki **Android sürümü** iş akışıyla çıkar:

1. `pubspec.yaml` içindeki sürümü artırın; `+` sonrasındaki sayı her yüklemede büyümelidir.
2. İş akışını elle başlatın. İmza anahtarı `play` ortamının gizli değerlerinden okunur.
3. `siraze-aab` çıktısını indirip Play Console'a yükleyin (7 gün saklanır).

Yerelde imzalamak için `android/key.properties` dosyasına `storeFile`, `storePassword`,
`keyAlias` ve `keyPassword` yazıp `flutter build appbundle` çalıştırın. Play yalnızca kayıtlı
yükleme anahtarıyla imzalanan paketi kabul eder; yeni üretilen bir anahtar işe yaramaz.
Anahtar dosyaları depoya girmez. `key.properties` yoksa paket imzasız çıkar.

Simgeler `python tool/make_icons.py` ile üretilir (Pillow gerekir).
