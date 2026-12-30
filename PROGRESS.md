# Durum

Son güncelleme: 30 Aralık 2026. Kurallar [CLAUDE.md](CLAUDE.md), mimari ve kararlar
[CONTEXT.md](CONTEXT.md) içindedir.

## Şu an

| Konu | Durum |
|---|---|
| Sürüm | `1.1.0+3` |
| Fazlar | 1–3'ün özellikleri tamam; 4 ertelendi |
| Play Store | Test kanalında |
| App Store | Görseller hazır değil; yayın durumu doğrulanmadı |
| Dönüştürücü | Yayında; 30 Aralık'ta `/health` olumlu yanıt verdi |
| Gizlilik sayfası | Yayında |

## Açık işler

- [ ] iOS: 1.1.0 hiç denenmedi ("Şiraze ile aç", paylaşma, kaydırma, CFI)
- [ ] Play test kanalındaki sürümün 1.1.0 olduğunu doğrula
- [ ] Play Store üretim yayını
- [ ] App Store görselleri (`store/` içinde yalnızca Play görselleri var)
- [ ] `flutter analyze` notları: 39'u Flutter'ın `material.dart` yerine `material_ui` paketini
      önermesi (yeni bağımlılık kararı gerektirir), 2'si `prefer_initializing_formals`

## Son doğrulama (30 Aralık 2026)

| Kontrol | Sonuç |
|---|---|
| `flutter test` | 106 test geçti (görüntü testleri dahil) |
| `converter`: `npm test` | 22 test geçti |
| `flutter analyze` | Hata ve uyarı yok; 41 bilgi notu |
| `converter`: `npm run test:worker` | Çalıştırılmadı; bu bilgisayarda pypdfium2 ve Tesseract yok |
| `flutter test integration_test` | Çalıştırılmadı; bağlı cihaz ister |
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

1.1.0'ın Android'de denendiği biliniyor; altı kriterin tek tek sonucu kayıtlı değil.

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

- **1.1.0** (29 Aralık 2026): kitap paylaşma ve "Şiraze ile aç". Dönüşüm sürerken
  değiştirilen ad ve yazar korunur.
- **1.0.1** (29 Aralık 2026): varsayılan düzen kesintisiz dikey kaydırma. Konum sıçraması ve
  boş açılış düzeltildi.
- **1.0.0** (28–29 Aralık 2026): "Sırt ve Şiraze" tasarımı, Python dönüşüm hattı, Şiraze adı
  ve `com.siraze.app` kimliği, gizlilik politikası, GitHub Actions ile imzalama, Play görselleri.
