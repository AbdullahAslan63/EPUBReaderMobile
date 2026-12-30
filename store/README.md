# Mağaza görselleri

`play/` Play Store görsellerini içerir:

| Dosya | Kullanım |
|---|---|
| `simge-512.png` | Uygulama simgesi |
| `ozellik-1024x500.png` | Özellik grafiği |
| `telefon-1-raf.png` … `telefon-4-raf-koyu.png` | Telefon ekran görüntüleri |

`app-store/iphone/` (1320 × 2868) ve `app-store/ipad/` (2064 × 2752) App Store
görsellerini içerir; saydamlık kanalı yoktur:

| Dosya | Kullanım |
|---|---|
| `1-raf.png`, `2-kapaklar.png`, `5-raf-koyu.png` | Kitaplık |
| `3-isaretler.png`, `4-ayarlar.png` | İşaretler ve ayarlar |
| `6-okuma.jpg` … `8-okuma-sepya.jpg` | Okuma ekranı; henüz çekilmedi |

İlk beşi `flutter test tool/app_store_shots_test.dart` ile Windows'ta üretilir. Okuma ekranını
**iOS simülatörü** iş akışı çeker (`ios-simulator` çıktısı).
