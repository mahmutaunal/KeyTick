# KeyTick

<p align="center"><img src="docs/banner.tr.png" alt="KeyTick: 2FA kodlarınız bir tık uzağınızda. Mac için ücretsiz ve açık kaynak menü çubuğu uygulaması."></p>

macOS menü çubuğunda yaşayan hafif bir 2FA / TOTP uygulaması. Yerel SwiftUI; üçüncü taraf kütüphane, hesap veya bulut yok.

[English](README.md) · [Güvenlik](SECURITY.md) · [Lisans: GPL-3.0](LICENSE)

## Özellikler

- **Hızlı erişim:** Genel kısayolla açın (varsayılan ⌃⌥K), yazarak arayın, Return ile kopyalayın.
- **Kolay içe aktarma:** QR kodu Mac kamerasıyla, doğrudan ekrandan, görsel ve PDF'lerden veya panodan okuyun. Çok parçalı Google Authenticator aktarımları otomatik takip edilir. KeyTick yedekleri ve Ente Auth dosyaları da desteklenir.
- **Kolay dışa aktarma:** Google Authenticator uyumlu QR, her uygulama için tek tek QR, parolalı yedek veya düz metin.
- **Düzenli:** Özel başlıklar, renkli gruplar, sabitleme, sürükle-bırak ve sıralama.
- **Gizli:** Gizli anahtarlar macOS Keychain'de saklanır. İsteğe bağlı Touch ID kilidi vardır. Kopyalanan kodlar panodan temizlenir.
- **Türkçe ve İngilizce**, sistem dilinizi izler.

## Ekran görüntüleri

<p align="center"><img src="docs/panel.jpg" height="430" alt="KeyTick menu"> <img src="docs/accounts.jpg" height="430" alt="Örnek verilerle KeyTick hesaplar penceresi"></p>

## Gereksinimler

- Apple silicon işlemcili Mac (Intel desteklenmez)
- macOS 14 Sonoma veya üzeri. Liquid Glass görünümü macOS 26 ister.

## Kurulum

DMG'yi [Releases](https://github.com/mahmutaunal/KeyTick/releases) sayfasından indirin veya Homebrew kullanın:

```bash
brew tap mahmutaunal/keytick https://github.com/mahmutaunal/KeyTick
brew install --cask keytick
```

## Google Authenticator'dan geçiş

1. Telefonda: **Menü → Hesapları aktar → Hesapları dışa aktar**.
2. KeyTick'te: **Ayarlar → İçe Aktar → Kamerayı Aç**.
3. QR kodu kameraya gösterin. Başka kod varsa telefonda **İleri**'ye dokunun.

## Verilerim nerede?

| Veri | Yer |
| --- | --- |
| Gizli anahtarlar | macOS Keychain, `com.alpwarestudio.KeyTick.vault` kaydı |
| Adlar, gruplar, sıralama | `~/Library/Application Support/com.alpwarestudio.KeyTick/` |

Uygulamayı silmek bunları silmez. Parolalı bir yedek bulundurun: yedeğiniz yoksa bu Mac'i kaybetmek anahtarları kaybetmek demektir.

KeyTick yalnızca GitHub'a son sürüm numarasını sormak için internete çıkar; bunu da ancak *Şimdi Denetle*'ye bastığınızda veya günlük denetimi açtığınızda yapar.

## Derleme

Xcode 26 veya üzeri gerekir. Komutlar için [İngilizce README](README.md#building) dosyasına bakın.

## Lisans

Telif hakkı © 2026 AlpWare Studio. KeyTick, [GNU Genel Kamu Lisansı v3.0](LICENSE) ile dağıtılan özgür yazılımdır.
