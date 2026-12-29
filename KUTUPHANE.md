# KUTUPHANE.md — Proje Planı

## 1. Vizyon

Risale-i Nur Kütüphanesi tarzı esnek, konforlu bir okuma deneyimi sunan kişisel
kütüphane. Kullanıcı hazır EPUB yükler; PDF seçerse dosya `converter/` servisinde
OCR’dan geçip EPUB’a dönüşür ve okuyucu yalnızca bu EPUB’u açar. Sistem teması,
ayarlanabilir metin, kaldığın yerden devam etme ve işaretler EPUB üzerinden
çalışır.

PDF dönüşümü metni yeniden akıtır: sütunlar okuma sırasına konur, dipnotlar bağlanır,
sayfa düzeni birebir korunmaz. Okunamayan sayfa görüntü olarak eklenir.
Taranmış sayfalarda sonuç, tarama kalitesine bağlıdır. Uygulama içi PDF görüntüleyici
yoktur.

**Lugat / kelime anlamı** v1 kapsamında değildir. İleride ayrı bir sürümde
değerlendirilebilir; bu faza kadar sözlük, `onTextSelected` akışı veya Dictionary
servisi eklenmez.

## 2. Kimlik ve platformlar

| Alan | Karar |
|------|--------|
| Görünen ad | Şiraze |
| Uygulama kimliği (çalışma adı) | epub_kutuphanesi |
| Android / uygulama kimliği | `com.siraze.app` |
| UI dili (v1) | Türkçe |
| Kod tabanı | Flutter (stable), tek repo |

Hedef platformlar:

- Android, iOS (telefon)
- Windows, Linux (masaüstü)
- Masaüstü webview davranışı mobilden farklı olabilir — risk kabul edilir; okuma
  özellikleri Android + (Windows veya Linux) + mümkünse iOS’ta manuel smoke test edilir.

## 3. Sabit teknik kararlar

| Konu | Karar |
|------|--------|
| State management | **Riverpod** |
| Yerel veritabanı | **Hive** |
| EPUB render | `flutter_epub_viewer` |
| Metadata | `epubx` |
| Dosya seçimi / yollar | `file_picker` + `path_provider` |
| Paylaşma | `share_plus`; gelen dosya için yerel kanal (`OpenedFilesService`) |
| Lint | `analysis_options.yaml` — AidatPanel ile uyumlu flutter_lints / strict kurallar |

Bu tablodaki seçimler v1 boyunca değiştirilmez; alternatif paket önermek veya sessizce
swap etmek yasaktır (bkz. AGENTS.md).

## 4. v1 özellik listesi

### 4.1 Kitaplık
- [x] "Kitap Ekle" → `file_picker` ile `.epub` veya `.pdf` seçimi
- [x] Seçilen dosyanın uygulama belge klasörüne kopyalanması (orijinal taşınmaz/silinmez)
- [x] PDF: kayıt hemen `converting`; OCR + EPUB dönüşümü arka planda, kütüphane kilitlenmez
- [x] `epubx` ile metadata: başlık, yazar, kapak görseli (PDF’te indirme bitince)
- [x] Kapak yoksa / metadata eksikse anlamlı placeholder (dosya adı veya “Bilinmeyen”)
- [x] Kitaplık: raf (sırtlar), kapaklı ızgara, liste; tercih saklanır
- [x] Sıralama, çoklu ekleme, yinelenen kitabı fark etme, başlık/yazar düzenleme
- [x] Dönüşümde sayfa ilerlemesi ve kontrol edilmesi önerilen sayfa sayısı
- [x] Kitap silme (kopyalanmış dosya + Hive kaydı), “Geri al” ile
- [x] Başlık ve yazara göre arama (Türkçe harf farkları gözetilmeden)
- [x] Kitabı paylaşma: sistemin paylaşma penceresiyle EPUB gönderilir; kitaplıkta
      düzenlenen ad ve yazar gönderilen kopyaya yazılır (Linux hariç)
- [x] “Şiraze ile aç”: başka uygulamadan gelen `.epub` kitaplığa kopyalanır ve
      açılır; kitap zaten varsa kayıtlı olan açılır (Android, iOS)

### 4.2 Okuma ekranı
- [x] `flutter_epub_viewer` entegrasyonu
- [x] Metin boyutu (pinch + ayarlar menüsü)
- [x] Koyu / açık / sepya okuma teması
- [x] Varsayılan dikey, bölümler arası kesintisiz kaydırma; isteyene sayfa sayfa düzen
- [x] TOC paneli, bölüme atlama, önceki yere dönme
- [x] Kitap içi arama
- [x] Yazı tipi (Literata, Atkinson Hyperlegible Next, yayıncının; Arapça Amiri), satır aralığı, kenar, hizalama
- [x] Kenara dokunarak sayfa çevirme, dipnotu panelde açma, ekranı açık tutma

### 4.3 Kaldığın yerden devam etme
- [x] `onRelocated` → CFI kaydı (debounce; her scroll event’inde yazma)
- [x] Kitaplıkta `% tamamlandı`
- [x] Açılışta son okunan kitaba hızlı erişim

### 4.4 İşaretler (bookmark)
- [x] CFI bazlı işaret ekleme
- [x] Opsiyonel not
- [x] İşaretler listesi → tıklanınca ilgili CFI’ye gitme

### 4.5 Ayarlar
- [x] Uygulama teması (sistem / koyu / açık); varsayılan **sistem**
- [x] Varsayılan okuma teması ve font boyutu
- [x] Yazı tipi seçimi

## 5. Veri modeli

```
Book
- id
- title
- author
- filePath           // kopyalanan epub’un yerel yolu; dönüşüm bitene kadar boş
- coverImagePath     // nullable; yoksa UI placeholder
- addedAt
- lastOpenedAt
- lastCfi            // kaldığın yer (CFI)
- progressPercent
- conversionStatus   // ready | converting | failed (eski kayıtlarda ready)
- conversionJobId    // nullable; sunucu işi, uygulama yeniden açılınca poll
- localSourcePath    // nullable; dönüşüm bitene kadar yerel PDF kopyası
- conversionError    // nullable; başarısız dönüşümün Türkçe nedeni
- clothIndex         // nullable; kapaktan eşlenen cilt bezi
- textLength         // nullable; sırt kalınlığı
- contentHash        // nullable; yinelenen kitabı fark etmek için
- reviewPages        // dönüşümde düşük güvenle okunan sayfa sayısı

Bookmark
- id
- bookId
- cfi
- note (opsiyonel)
- excerpt, chapterTitle // nullable; işaretlenen sayfanın cümlesi ve bölümü
- createdAt
```

Dosya yolları belge klasörüne **göreli** saklanır. epub.js konum haritası
(`locationsJson`) ayrı kutudadır; dosya değişince silinir.

Okuma konumu ve işaretler için **CFI tek doğruluk kaynağıdır**; sayfa numarasına
güvenilmez.

## 6. Hata ve kenar durumları (v1’de ele alınacak)

| Durum | Beklenen davranış |
|-------|-------------------|
| Kullanıcı seçimi iptal | Sessizce çık; hata gösterme |
| Bozuk / geçersiz EPUB | Snackbar/dialog; kütüphaneye yarım kayıt bırakma |
| Metadata veya kapak yok | Placeholder ile eklemeye devam |
| Dosya kopyalama / disk hatası | Kullanıcıya net mesaj; DB’ye yazma |
| İzin reddi (platform) | Neden gerektiğini söyleyen mesaj |
| Kayıtlı dosya sonradan silinmiş | Kitaplıkta “dosya bulunamadı”; yeniden ekleme yolu |
| PDF dönüşümü başarısız / ağ kopması | Kayıt `failed`; yerel PDF durur; yarım EPUB ve yetim kapak silinir; karttan yeniden deneme |
| Dışarıdan açılan dosya bozuk / okunamıyor | Dosya adıyla Türkçe mesaj; kayıt ve geçici kopya kalmaz |
| PDF henüz dönüşmedi | Okuyucu açılmaz; kartta “Dönüştürülüyor” |

## 7. Non-functional (v1 hedefleri)

- EPUB ekleme ve okuma **çevrimdışı**. PDF dönüşümü uygulama içindeki sabit sunucuya gider (`ConverterConfig`); dönüşmüş kitabın okuması yine çevrimdışıdır. Kullanıcıdan adres/anahtar istenmez.
- Dönüştürme servisi `converter/`: Express, disk kuyruğu ve sayfa düzenini anlayan Python işçisi (`converter/README.md`). `CONVERTER_API_KEY` boşsa uçlar açık, doluysa Bearer zorunludur; her durumda IP başına sınır vardır. VPS’te `epub-converter` systemd birimi çalışır; adresi `siraze-api.vefayazilim.com`. Yükleme sınırı 150 MB olduğu için bu DNS kaydı Cloudflare vekilinden geçmez (ücretsiz plan 100 MB’ta keser).
- Faz 4 çoklu cihaz senkronu ve Firebase Auth bu servisin kapsamında değildir.
- İlerleme kaydı UI’yi kilitlemez (debounce’lu arka plan yazımı).
- Büyük EPUB’larda ilk açılış yavaş olabilir; crash / ANR olmamalı.
- Uygulama genel `ThemeMode` ile epub `displaySettings` senkron tutulur.

## 8. Fazlandırma / yol haritası

**Faz 1 — Çekirdek (MVP)**  
Kitap ekleme, kitaplık, temel okuma (font + tema), kaldığın yerden devam (CFI).

**Faz 2 — Konfor**  
İşaretler, TOC, kitaplık içi arama.

**Faz 3 — Cilalama**  
Ayarlar genişletme, animasyonlar, boş durum ekranları, mağaza görselleri.

**Faz 4 — Senkronizasyon (v2, planlanan / v1 dışı)**  
Node/Express/Prisma/PostgreSQL + Firebase Auth; epub + ilerleme + işaretler.
AidatPanel backend deseni. Şart: v1 offline davranışı stabil.

**İleride (ayrı sürüm, şu an kapsam dışı)**  
Lugat / kelime anlamı (`onTextSelected`, cihaz içi veya sunucu sözlük). Lisans ve
veri kaynağı o sürümde ayrıca kararlaştırılır.

## 9. MVP kabul kriterleri (Faz 1 “bitti” tanımı)

Aşağıdakilerin **hepsi** sağlanmadan Faz 1 tamamlanmış sayılmaz:

1. `.epub` seçilip uygulama klasörüne kopyalanır; orijinal dosya yerinde kalır.
2. Kitaplıkta başlık/yazar (veya placeholder) ve kapak/placeholder görünür.
3. Kitap açılır; font boyutu ve okuma teması değişir.
4. Uygulama kill edilip yeniden açılınca aynı kitap **aynı CFI** konumunda açılır.
5. Bozuk EPUB eklenmeye çalışılınca kullanıcı uyarılır; yarım/bozuk kütüphane kaydı kalmaz.
6. Smoke: en az **Android** üzerinde 1–4 doğrulanır; mümkünse **iOS veya macOS**.
   `flutter_epub_viewer` resmi matrisi Android / iOS / macOS / Web’dir — Windows ve
   Linux okuyucu smoke’u paket desteği gelene kadar zorunlu değildir (kütüphane UI
   masaüstünde ayrı denenebilir).

## 10. Bilinçli ertelemeler

- Lugat → ilerideki sürüm
- Uygulama içi PDF görüntüleyici yok; PDF yalnızca sunucuda EPUB’a çevrilir
- Çoklu cihaz sync → Faz 4 (v2)
