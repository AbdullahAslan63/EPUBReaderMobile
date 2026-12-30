# Şiraze

Flutter ile yazılmış kişisel EPUB okuyucu (`com.siraze.app`). Okuma her zaman çevrimdışı
ve yalnızca EPUB'dur; PDF seçilirse `converter/` servisi onu EPUB'a çevirir.

## Belgeler

- [PROGRESS.md](PROGRESS.md): sürüm, yayın durumu, kabul kriterleri, açık işler. Yeni bir
  işe başlarken okuyun.
- [CONTEXT.md](CONTEXT.md): mimari, veri modeli, kararların nedenleri, hata davranışları,
  altyapı. Bir servise, modele veya okuyucuya dokunmadan önce ilgili bölümünü okuyun.
- [converter/README.md](converter/README.md): servis uçları, dönüşüm adımları, kurulum.

İş bitince `PROGRESS.md`, bir karar veya davranış değişince `CONTEXT.md` güncellenir.
Aynı bilgi iki dosyaya yazılmaz.

## Komutlar

```bash
flutter pub get
flutter run -d android
flutter analyze
flutter test                                   # birim, bileşen ve görüntü testleri
flutter test test/utils/turkish_text_test.dart # tek dosya
flutter test test/visual --update-goldens      # yalnızca bilinçli tasarım değişikliğinde
flutter test integration_test -d <cihaz>       # gerçek web görünümü ister
cd converter && npm test
cd converter && npm run test:worker            # Python bağımlılıkları ve Tesseract ister
```

## Kilitli yığın

Riverpod, Hive, `flutter_epub_viewer`, `epubx`, `file_picker` + `path_provider`,
`share_plus`. Dönüştürücü: Express, disk kuyruğu ve Python işçisi (pypdfium2, Tesseract).
Bunları değiştirmeyin, yerlerine başka paket önermeyin (Hive↔Drift, Riverpod↔Provider gibi).

## Kesin kurallar

1. **Okuma yalnızca EPUB.** Uygulama içi PDF render paketi (pdfx, Syncfusion vb.) eklenmez.
2. **Orijinal dosya taşınmaz ve silinmez.** Seçilen dosya belge klasörüne kopyalanır. PDF
   kopyası ancak EPUB indirilip metadata yazılınca silinebilir.
3. **CFI tek doğruluk kaynağıdır** (ilerleme ve işaretler). Sayfa numarasına güvenilmez.
   `onRelocated` kayıtları debounce edilir; her kaydırmada Hive'a yazılmaz.
4. **Lugat yok (v1).** `onTextSelected` anlam akışı, DictionaryService, sözlük paketi veya
   anlam penceresi eklenmez. Önce `CONTEXT.md`'deki kapsam kararı değişmelidir.
5. **Faz 4 yok (v1).** Cihazlar arası eşitleme ve Firebase Auth eklenmez, iskeleti kurulmaz.
   `converter/` bir eşitleme servisi değildir.
6. **İçe aktarma hatası iz bırakmaz.** Kullanıcı Türkçe mesaj görür; yarım Hive kaydı veya
   yetim dosya kalmaz. Kapak veya metadata yoksa placeholder ile devam edilir. PDF
   dönüşümü başarısızsa kayıt `failed` olur, yerel PDF durur, yarım EPUB ve yetim kapak
   silinir.
7. **Tema ikilidir.** Uygulamanın `ThemeMode`'u ile epub `displaySettings` ayrı ama senkron
   yönetilir. İkisinin de varsayılanı sistemdir.
8. **AGPL kitaplık (PyMuPDF) eklenmez.**
9. **Dönüştürücü adresi** `lib/config/converter_config.dart` içinde sabittir; kullanıcıdan
   adres veya anahtar istenmez.

## Kod stili

- Widget'lar küçük ve tek sorumluluklu. Okuma mantığı `ReaderController` ve servislerde
  durur, widget içinde değil.
- Arayüz metinleri Türkçedir.
- Kitap dosyası yolları Hive'a **göreli** yazılır (`DocumentPaths`); iOS'ta mutlak yol
  güncellemede bozulur.
- Türkçe karşılaştırma ve arama `lib/utils/turkish_text.dart` ile yapılır; `toLowerCase()`
  I/ı ve İ/i'yi yanlış çevirir.
- Renk ve ölçüler `lib/theme/` belirteçlerinden alınır; widget içinde sabit renk yazılmaz.
- Lint kuralları `analysis_options.yaml` içindedir.
- Tarayıcı depolama API'leri (`localStorage` vb.) kullanılmaz.

## Test beklentisi

- Servis katmanındaki değişikliğe (içe aktarma, ilerleme, silme) birim testi yazılır.
- "Kod derleniyor" bitti demek değildir; ölçüt `PROGRESS.md`'deki kabul kriterleridir.
- Okuma özelliği değişince elle smoke: EPUB ekle → oku → uygulamayı öldür → aynı CFI'de
  açılır; bozuk dosya Türkçe hata verir. Android zorunlu, iOS/macOS mümkünse.
- Windows ve Linux'ta yalnızca kitaplık arayüzü denenir; `flutter_epub_viewer` bu
  platformları resmi olarak desteklemez.

## Git

Commit ve push yalnızca kullanıcı isteyince yapılır. `.env`, `key.properties` ve anahtar
dosyaları commit edilmez.
