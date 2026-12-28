# EPUB Kütüphanesi

Kişisel EPUB okuyucu (Flutter). Hazır `.epub` dosyaları çevrimdışı eklenir;
PDF seçilirse `converter/` servisi onu EPUB'a çevirir. Okuma her zaman
çevrimdışıdır: kaldığın yerden devam, işaretler, kitap içi arama, yazı tipi ve
sistemle birlikte değişen tema.

- **Paket / applicationId:** `com.epubkutuphanesi.app`
- **UI dili (v1):** Türkçe
- **Stack:** Riverpod, Hive, `flutter_epub_viewer`, `epubx`

Özellik planı ve kabul kriterleri: [KUTUPHANE.md](KUTUPHANE.md).  
AI ajan kuralları: [AGENTS.md](AGENTS.md).

## Çalıştırma

```bash
flutter pub get
flutter run -d android   # önerilen smoke hedefi
# flutter run -d macos   # okuyucu desteklenir
# flutter run -d linux   # kütüphane UI; okuyucu paket matrisi dışı olabilir
```

## v1 durum

Faz 1–3 uygulandı; PDF → EPUB dönüşümü `converter/` içindedir.

**Hariç / ertelenen:** cihazlar arası eşitleme, lugat, uygulama içi PDF görüntüleyici.

## Testler

```bash
flutter analyze
flutter test                       # birim, bileşen ve görüntü testleri
flutter test integration_test -d <cihaz>
cd converter && npm test && npm run test:worker
```

Görüntü testlerini yenilemek için:
`flutter test test/visual --update-goldens`.

Dönüşüm servisi: [converter/README.md](converter/README.md).

## Android sürümü

1. Anahtarı bir kez üretin ve yedekleyin; kaybolursa uygulama güncellenemez:
   `keytool -genkey -v -keystore android/surum.jks -keyalg RSA -keysize 2048 -validity 10000 -alias epub`
2. `android/key.properties` dosyasına `storeFile=surum.jks`, `storePassword`,
   `keyAlias=epub` ve `keyPassword` satırlarını yazın. İki dosya da depoya girmez.
3. `flutter build appbundle`. Anahtar yoksa çıkan paket imzasızdır.

Simgeler `python tool/make_icons.py` ile üretilir (Pillow gerekir).

## Smoke (Faz 1)

1. Geçerli EPUB ekle → kitaplıkta görünür  
2. Oku → font/tema değiştir  
3. Uygulamayı öldür → aynı CFI  
4. Bozuk dosya → Türkçe hata, yarım kayıt yok  

Okuyucu smoke: **Android** zorunlu; iOS/macOS mümkünse. Windows/Linux’ta
`flutter_epub_viewer` resmi olarak desteklenmez.
