# Durum

Son güncelleme: 30 Aralık 2026. Kurallar [CLAUDE.md](CLAUDE.md), mimari ve kararlar
[CONTEXT.md](CONTEXT.md) içindedir.

## Şu an

| Konu | Durum |
|---|---|
| Sürüm | `1.1.0+3` |
| Fazlar | 1–3'ün özellikleri tamam; 4 ertelendi |
| Play Store | Test kanalında |
| App Store | Kitaplık, işaret ve ayar görselleri hazır; okuma ekranı eksik; yayın durumu doğrulanmadı |
| Dönüştürücü | Yayında; 30 Aralık'ta `/health` olumlu yanıt verdi |
| Gizlilik sayfası | Yayında |

## Açık işler

- [ ] iOS: hiç denenmedi. Kaydırma ve CFI için **iOS simülatörü** iş akışı yazıldı, henüz
      çalıştırılmadı; "Şiraze ile aç" ve paylaşma gerçek iPhone ister
- [ ] Yayımlanmamış düzeltmeleri (aşağıda) yeni bir sürümle Play'e gönder; üretim yayınından önce
- [ ] Play test kanalındaki sürümün 1.1.0 olduğunu Play Console'da doğrula (imzalı paket
      29 Aralık'ta derlendi)
- [ ] Play Store üretim yayını
- [ ] App Store okuma ekranı görselleri: iOS iş akışının çıktısından `store/app-store/` altına;
      zorunlu iPhone boyutu yüklerken App Store Connect'te teyit edilir
- [ ] `material_ui` geçişi ertelendi (39 analiz notu; nedeni `CONTEXT.md`)

## Son doğrulama (30 Aralık 2026)

| Kontrol | Sonuç |
|---|---|
| `flutter test` | 110 test geçti (görüntü testleri dahil) |
| `converter`: `npm test` | 22 test geçti |
| `flutter analyze` | Hata ve uyarı yok; 39 bilgi notu, hepsi `material_ui` |
| `converter`: `npm run test:worker` | Çalıştırılmadı; bu bilgisayarda pypdfium2 ve Tesseract yok |
| `flutter test integration_test` | Üç test de Android 17 emülatöründe geçti; iOS'ta çalıştırılmadı |
| 1.1.0, elle | Android telefon ve emülatörde denendi |

## Fazlar

- **Faz 1, çekirdek:** kitap ekleme, kitaplık, okuma, kaldığın yerden devam. Tamam.
- **Faz 2, konfor:** işaretler, içindekiler, kitaplıkta arama. Tamam.
- **Faz 3, cilalama:** ayarlar, animasyonlar, boş durumlar. Tamam; App Store görselleri eksik.
- **Faz 4, eşitleme (v2):** başlanmadı, v1 kapsamı dışında.
- **Lugat:** ayrı bir sürüme bırakıldı.

## Kabul kriterleri (MVP)

Hepsi sağlanmadan bir sürüm bitmiş sayılmaz.

1. `.epub` seçilip uygulama klasörüne kopyalanır; orijinal dosya yerinde kalır.
2. Kitaplıkta başlık, yazar ve kapak ya da placeholder görünür.
3. Kitap açılır; yazı boyutu ve okuma teması değişir.
4. Uygulama öldürülüp açılınca aynı kitap **aynı CFI** konumunda açılır.
5. Bozuk EPUB'da kullanıcı uyarılır; yarım kayıt kalmaz.
6. 1–4 en az Android'de doğrulanır; mümkünse iOS veya macOS'ta da.

| Kriter | Otomatik test |
|---|---|
| 1, 2, 4, 5 | `test/smoke/cfi_resume_smoke_test.dart` (öldürme, Hive kapatılıp açılarak taklit edilir) |
| 3 | `integration_test/reader_test.dart` (cihazda) |
| 6 | `integration_test/` cihazda ve elle deneme |

30 Aralık 2026, Android 17 emülatörü, 1.1.0 ve yayımlanmamış düzeltmeler (hata ayıklama derlemesi):

| Kriter | Sonuç |
|---|---|
| 1 | Geçti: sistem seçicisinden eklendi, kopya asıl dosyayla aynı, asıl dosya yerinde |
| 2 | Geçti: başlık, yazar ve kapaksız kitapta yer tutucu göründü |
| 3 | Geçti: `reader_test.dart` |
| 4 | Geçti: `force-stop` öncesi ve sonrası CFI aynı, kitap aynı satırlarda açıldı |
| 5 | Geçti: Türkçe mesaj; kayıt, kopya ve önbellek dosyası kalmadı |
| 6 | Android'de geçti; iOS ve macOS'ta denenmedi |

## Tamamlanan özellikler

**Kitaplık**
- [x] EPUB ve PDF ekleme, çoklu seçim, yinelenen kitabı fark etme
- [x] PDF dönüşümü arka planda; sayfa ilerlemesi ve kontrol edilmesi önerilen sayfa sayısı
- [x] Raf, kapaklı ızgara ve liste görünümü; sıralama; tercih saklanır
- [x] Başlık ve yazara göre Türkçe arama; başlık ve yazar düzenleme
- [x] "Geri al" ile silme
- [x] Son okunan kitaba hızlı erişim ve okuma yüzdesi
- [x] Paylaşma (Linux hariç) ve "Şiraze ile aç" (Android, iOS)

**Okuma**
- [x] Kesintisiz dikey kaydırma; isteğe bağlı sayfa düzeni ve kenara dokunma
- [x] Yazı boyutu (iki parmakla da), yazı tipi, satır aralığı, kenar, hizalama
- [x] Açık, koyu, sepya, kehribar ve otomatik okuma teması
- [x] İçindekiler, bölüme atlama, önceki yere dönme, kitap içi arama
- [x] Dipnotu panelde açma, ekranı açık tutma
- [x] CFI ile kaldığın yerden devam

**İşaretler ve ayarlar**
- [x] Not eklenebilen CFI işaretleri; listeden konuma gitme
- [x] Uygulama teması, okuma varsayılanları, gizlilik politikası bağlantısı

## Sürüm günlüğü

- **Yayımlanmamış:** Kaydırmada okunan yer bazen paragrafın başına düşüyordu; düzeltildi.
  İçindekiler tablosu olmayan veya paketi zip kökünde duran geçerli EPUB'lar artık eklenir.
  Seçicinin önbellekte bıraktığı kitap kopyaları silinir.
- **1.1.0** (29 Aralık 2026): kitap paylaşma ve "Şiraze ile aç". Dönüşüm sürerken
  değiştirilen ad ve yazar korunur.
- **1.0.1** (29 Aralık 2026): varsayılan düzen kesintisiz dikey kaydırma. Konum sıçraması ve
  boş açılış düzeltildi.
- **1.0.0** (28–29 Aralık 2026): "Sırt ve Şiraze" tasarımı, Python dönüşüm hattı, Şiraze adı
  ve `com.siraze.app` kimliği, gizlilik politikası, GitHub Actions ile imzalama, Play görselleri.
