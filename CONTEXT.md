# Bağlam

Yavaş değişen bilgi: ürünün kapsamı, mimarisi, kararları ve altyapısı. Kurallar
[CLAUDE.md](CLAUDE.md), güncel durum [PROGRESS.md](PROGRESS.md) içindedir.

## Ürün

Risale-i Nur Kütüphanesi tarzı esnek, konforlu bir okuma deneyimi sunan kişisel kütüphane.
Kullanıcı hazır EPUB ekler; PDF seçerse dosya sunucuda EPUB'a çevrilir ve okuyucu yalnızca
bu EPUB'u açar.

PDF dönüşümü metni yeniden akıtır: sütunlar okuma sırasına konur, dipnotlar bağlanır, sayfa
düzeni birebir korunmaz. Okunamayan sayfa görüntü olarak eklenir. Taranmış sayfada sonuç,
tarama kalitesine bağlıdır.

| Alan | Değer |
|---|---|
| Görünen ad | Şiraze |
| Android / iOS kimliği | `com.siraze.app` (mağaza yayınından sonra değiştirilemez) |
| Dart paketi ve çalıştırılabilir dosya adı | `epub_kutuphanesi` (bilerek eski kaldı) |
| Arayüz dili (v1) | Türkçe |

### Platformlar

Hedef: Android, iOS, Windows, Linux. `flutter_epub_viewer` resmi olarak Android, iOS, macOS
ve Web'i destekler. Windows ve Linux'ta okuyucu smoke'u, paket desteği gelene kadar zorunlu
değildir; kitaplık arayüzü ayrıca denenebilir. Web görünümünün masaüstünde farklı
davranması beklenen bir risktir.

### Kapsam dışı

- **Uygulama içi PDF görüntüleyici:** yok; PDF yalnızca sunucuda EPUB'a çevrilir.
- **Eşitleme (Faz 4, v2):** EPUB, ilerleme ve işaretler için Node/Express/Prisma/PostgreSQL
  ile Firebase Auth, AidatPanel deseninde. Ön şart: v1'in çevrimdışı davranışı stabil.
- **Lugat / kelime anlamı:** ayrı bir sürümde değerlendirilir. Lisans ve veri kaynağı o
  zaman kararlaştırılır.

## Mimari

```
lib/
  app.dart, main.dart   # tema, gezinme kabuğu; Hive ve lisansların açılışı
  config/               # dönüştürücü adresi
  models/               # Book, Bookmark, ReadingProgress, AppSettings
  providers/            # Riverpod: servisler, kitaplık, işaretler, ayarlar, gezinme
  services/             # içe aktarma, kitaplık, ilerleme, dönüşüm, paylaşma, yollar
  screens/              # library/, reader/, bookmarks/, settings/
  theme/                # belirteçler, cilt bezleri, okuma paletleri
  utils/                # Türkçe metin, bölüm bulma, raf yerleşimi, CFI seçimi
  widgets/              # BookSpine, SirazeBand, RibbonProgress, paylaşılan parçalar
converter/              # PDF → EPUB servisi
  src/                  # Express, kuyruk, işçinin yönetimi
  worker/               # Python işçisi ve testleri
  bench/                # doğruluk ölçümü
docs/                   # yayımlanan gizlilik sayfası
store/                  # mağaza görselleri
tool/make_icons.py      # uygulama simgeleri
```

Akış: ekran → provider → servis → Hive veya dosya. Servisler `services_provider.dart`
içinde kurulur; testlerde yerlerine sahteleri konur.

### Hive kutuları

Kayıtlar `Map` olarak yazılır, TypeAdapter yoktur (`lib/services/hive_boxes.dart`).

| Kutu | İçerik |
|---|---|
| `books`, `bookmarks`, `settings` | Kitaplar, işaretler, ayarlar |
| `progress` | Okuma yeri; CFI için tek doğruluk kaynağı |
| `reading_cache` (lazy) | Yeniden üretilebilir büyük veri: epub.js konum haritası, okuma sırası |

`AppSettings.schemaVersion` varsayılan değişikliklerini taşır (şu an 3). Varsayılan bir
ayar değişirse sürüm artırılır ve `fromMap` içinde geçiş yazılır.

### Okuma ve konum

- `ReaderController` okuma mantığını, `ReaderScreen` görünümü taşır.
- CFI `progress` kutusuna yaklaşık 600 ms gecikmeyle yazılır. `Book.lastCfi` ve
  `Book.progressPercent` yalnızca kitaplık listesi için aynadır.
- Açılış konumunu `resolveResumeCfi` seçer. Dosya değişmişse eski CFI geçersizdir;
  saklanan yüzdeye gidilir.
- Varsayılan düzen kesintisiz dikey kaydırmadır. `scroll_flow.dart`, epub.js'in bölüm
  eklerken konumu sıçratmasını ve paragrafın yalnızca sonu görünürken okunan yeri
  paragrafın başı olarak bildirmesini düzeltir. Sayfa sayfa düzen isteğe bağlıdır.
- Okuma temaları: `auto`, `light`, `dark`, `sepia`, `softDark` (arayüzde "Kehribar").
- Yazı tipleri: yayıncının kendisi (varsayılan), Literata, Atkinson Hyperlegible Next.
  Arapça metin Amiri ile gösterilir.

### PDF dönüşümü

1. PDF `sources/` altına kopyalanır, kayıt hemen `converting` olarak görünür.
2. `PdfConversionService` dosyayı yükler ve işi sorgular. `conversionJobId` saklandığı
   için uygulama yeniden açılınca kaldığı yerden sürer.
3. EPUB indirilir, metadata ve kapak okunur, kayıt `ready` olur, yerel PDF silinir.
4. Sunucu işi tanımıyorsa (404) dosya bir kez yeniden yüklenir.
5. Sunucuya ulaşılamazsa birkaç kez yeniden denenir, sonra kayıt `failed` olur. Kayıt
   silinmez; kullanıcı karttan sürdürür.

Sunucu kısa (dijital) ve uzun (tarama) işleri iki ayrı kuyrukta yürütür; biten işleri
varsayılan olarak 24 saat sonra siler.

### Başka uygulamayla alışveriş

- **"Şiraze ile aç"** (Android, iOS): yerel taraf dosyanın geçici kopyasını alır,
  `com.siraze.app/opened_files` kanalıyla bildirir. Kitap zaten varsa kayıtlı olan açılır.
- **Paylaşma:** sistemin paylaşma penceresiyle EPUB gönderilir. Kitaplıkta düzenlenen ad ve
  yazar, gönderilen kopyaya yazılır. Linux'ta yoktur.

## Kararlar ve nedenleri

| Karar | Neden |
|---|---|
| CFI, sayfa numarası değil | Sayfa numarası yazı boyutuna ve ekrana göre değişir |
| Göreli dosya yolu | iOS kapsayıcı yolu her güncellemede değişir |
| Konum haritası ayrı kutuda | Yüzlerce KB olabilir; her kayıtta yeniden yazılmamalı |
| Eski dönüşüm hattı (ocrmypdf + Calibre) kaldırıldı | Taranmış PDF'ten metin çıkarmıyor, sayfa resmini koyuyordu |
| PyMuPDF yok | AGPL lisansı |
| `material_ui` paketine geçiş ertelendi | Yayın öncesi 39 yerde değişiklik riskine değmez; `material.dart` çalışıyor. Paket Dart 3.13+ ister. Analiz notları bastırılmaz |
| İçe aktarmada `epubx`'in yalnızca paket okuyucusu | `openBook` içindekiler tablosunu da çözer; tablo yoksa veya OPF zip'in kökündeyse geçerli kitabı reddeder. İçindekileri epub.js okur |
| `flutter_lints` ve sıkı const kuralları | AidatPanel projesiyle uyumlu kalsın |
| Sabit sunucu adresi, açık uçlar | Kullanıcıdan adres veya anahtar istenmez; IP başına sınır korur |

## Veri modeli

```
Book
- id, title, author
- filePath           // EPUB'un yerel yolu; dönüşüm bitene kadar boş
- coverImagePath     // nullable; yoksa arayüz placeholder gösterir
- addedAt, lastOpenedAt
- lastCfi, progressPercent   // `progress` kutusunun kitaplık için aynası
- conversionStatus   // ready | converting | failed (eski kayıtlarda ready)
- conversionJobId    // nullable; sunucudaki iş
- localSourcePath    // nullable; dönüşüm bitene kadar yerel PDF kopyası
- conversionError    // nullable; başarısız dönüşümün Türkçe nedeni
- clothIndex         // nullable; kapaktan eşlenen cilt bezi
- textLength         // nullable; sırt kalınlığı
- contentHash        // nullable; yinelenen kitabı fark etmek için
- reviewPages        // dönüşümde düşük güvenle okunan sayfa sayısı
- fileMissing        // kalıcı değil; kitaplık yüklenirken denetlenir

ReadingProgress
- bookId, cfi, percent, updatedAt

Bookmark
- id, bookId, cfi, createdAt
- note               // nullable
- excerpt, chapterTitle   // nullable; işaretlenen sayfanın cümlesi ve bölümü
```

EPUB dosyası değişince o kitabın konum haritası ve kayıtlı CFI'si silinir.

## Hata ve kenar durumları

| Durum | Beklenen davranış |
|---|---|
| Kullanıcı seçimi iptal etti | Sessizce çıkılır |
| Bozuk veya geçersiz EPUB | Türkçe mesaj; yarım kayıt kalmaz. Toplu eklemede dosyanın adı söylenir |
| Metadata veya kapak yok | Placeholder (dosya adı veya "Bilinmeyen") ile eklenir |
| Seçicinin geçici kopyaları (Android, iOS) | Ekleme bitince, hata olsa da silinir. Masaüstünde yol dosyanın aslıdır; dokunulmaz |
| Kopyalama veya disk hatası | Net mesaj; veritabanına yazılmaz |
| İzin reddi | Neden gerektiğini söyleyen mesaj |
| Kayıtlı dosya sonradan silinmiş | Kitaplıkta "dosya bulunamadı" ve yeniden ekleme yolu |
| Dönüşüm başarısız veya ağ koptu | Kayıt `failed`; yerel PDF durur; yarım EPUB ve yetim kapak silinir; karttan yeniden denenir |
| PDF henüz dönüşmedi | Okuyucu açılmaz; kartta "Dönüştürülüyor" |
| Dışarıdan açılan dosya bozuk | Dosya adıyla mesaj; kayıt ve geçici kopya kalmaz |

## İşlevsel olmayan hedefler

- EPUB ekleme ve okuma çevrimdışıdır. Yalnızca PDF dönüşümü sunucu ister.
- İlerleme kaydı ve dönüşüm arayüzü kilitlemez.
- Büyük EPUB'un ilk açılışı yavaş olabilir; çökme veya ANR olmamalıdır.

## Tasarım dili: "Sırt ve Şiraze"

Kitap bir sırt, ilerleme kurdele, seçim şiraze bandıdır. Zemin nötr ve soğuktur; renk
kitaplardan gelir. Vurgu rengi son okunan kitabın cilt bezidir. Arayüz yazısı Sofia Sans,
sırt yazısı Sofia Sans Condensed'dir. Belirteçler `lib/theme/` içindedir.

## Altyapı

- **Dönüştürücü:** `https://siraze-api.vefayazilim.com`, VPS'te `epub-converter` systemd
  birimi. Yükleme sınırı 150 MB'tır; Cloudflare'in ücretsiz planı 100 MB'ta kestiği için bu
  DNS kaydı vekilden geçmez. `CONVERTER_API_KEY` boşsa uçlar açık, doluysa Bearer
  zorunludur. Her iki durumda da IP başına sınır vardır.
- **Gizlilik politikası:** kaynağı `docs/gizlilik/index.html`, yayını
  `https://siraze.vefayazilim.com/gizlilik/`. Uygulamanın veya sunucunun veri davranışı
  değişirse bu metin de güncellenir.
- **Android sürümü:** `.github/workflows/android-release.yml` elle başlatılır. Derleme işi
  imza anahtarını görmez; anahtar yalnızca `play` ortamının gizli değerlerinden, ayrı
  imzalama işinde okunur.
- **iOS denemesi:** `.github/workflows/ios-simulator.yml` cihaz testlerini iPhone simülatöründe
  koşar, iPhone ve iPad'de App Store için okuma ekranını çeker. Elle veya `ios-deneme` dalına
  push ile başlar; gizli değer kullanmaz. "Şiraze ile aç" ve paylaşmayı denemez.
