# KeyTick

macOS (**Sonoma 14.0+ / Sequoia / ve üzeri**) için SwiftUI ile geliştirilmiş ultra hafif, modern ve %100 çevrimdışı **Menü Çubuğu 2FA / TOTP** uygulaması.

**AlpWare Studio** · `com.alpwarestudio.KeyTick` · © 2026

---

## Özellikler

- **Menü Çubuğu Tasarımı (`MenuBarExtra` · `.window`)**:
  - Yarı saydam macOS yerel `.regularMaterial` arka plan ve sade tipografi.
  - `LSUIElement = true` — Dock'ta yer kaplamaz, yalnızca menü çubuğunda yaşar.
  - Pencere açıldığında üstteki hızlı arama çubuğuna **otomatik odaklanır**.
- **Anlık Kod Erişimi & Klavye Kontrolü**:
  - Her satırda servis monogramı, servis adı, alt hesap bilgisi, biçimlendirilmiş 6/7/8 haneli kod (`123 456`) ve sağda dairesel **30 saniyelik geri sayım göstergesi** (son 10 sn turuncu, son 5 sn kırmızı).
  - Satıra tıklandığında (veya `Return` basıldığında) kodu panoya kopyalar, **`Kopyalandı`** geri bildirimi verir ve pencereyi otomatik kapatır.
  - `↑` / `↓` ile seçim, `Esc` ile aramayı temizleme veya pencereyi kapatma, `⌘,` ile Ayarlar, `⌘Q` ile çıkış.
- **macOS Keychain Güvenliği**:
  - Tüm Base32 gizli anahtarları **yalnızca macOS Keychain** içerisinde saklanır (`com.alpwarestudio.KeyTick.vault`).
  - Diskteki `accounts.json` dosyası (`0600` izinli) sadece gizli olmayan hesap metadatasını (servis adı, hesap adı, algoritma, hane, periyot, sabitleme sırası) tutar.
  - Tek Keychain kasası mimarisi sayesinde tekrarlayan Keychain izin pencereleri oluşmaz ve 1 saniyelik geri sayım tick'leri Keychain'e asla dokunmaz.
  - Kopyalanan kodlar `org.nspasteboard.ConcealedType` ve `TransientType` ile işaretlenir; isteğe bağlı olarak 30 saniye sonra panodan otomatik temizlenir.
- **Toplu İçe Aktarma (Ayarlar → İçe Aktar)**:
  - **QR Kod Görselleri** (`.png`, `.jpg`, `.heic`, `.tiff`, `.pdf`): Tek seferde birden fazla dosya seçme, sürükle-bırak veya panodaki ekran görüntüsünden doğrudan okuma (Apple Vision + CoreImage fallback).
  - **Google Authenticator Aktarım Formatı**: `otpauth-migration://offline?data=...` için sıfır bağımlılıklı, saf Swift Protobuf wire-format çözücü.
  - **Ente Auth Formatı**: Düz metin (`otpauth://totp/...` satırları) ve `.json` yedek dosyaları.
  - Önizleme ekranında otomatik mükerrer (duplicate) tespiti, HOTP/desteklenmeyen kayıt bilgilendirmesi ve tek tıkla atomik toplu içe aktarma.
- **Kamerayla QR Okuma**: Telefondaki QR kodu Mac kamerasına gösterin. Çok parçalı Google Authenticator aktarımları (`1/3`, `2/3`…) takip edilir ve bitince otomatik tamamlanır.
- **Dışa Aktarma**: Google Authenticator uyumlu toplu QR, tek tek `otpauth://` QR, parolalı `.keytick` yedeği (PBKDF2 + AES-256-GCM; başlık, grup ve sıralama korunur) ve düz metin. Öncesinde Touch ID / Mac parolası istenir.
- **Düzenleme**: Özel başlıklar, renkli gruplar, sürükle-bırak sıralama, A→Z / en yeni sıralama (geri alınabilir), çoklu seçimle toplu işlem.
- **Menü çubuğu simgesi**: 2FA rozeti, kalkan veya anahtar (Ayarlar → Genel).
- **Kriptografik Doğruluk**:
  - Apple `CryptoKit` tabanlı RFC 6238 / RFC 4226 / RFC 4648 (`SHA-1`, `SHA-256`, `SHA-512`, `6/7/8` hane).
  - Resmi RFC 6238 Appendix B test vektörleriyle doğrulanmıştır.

---

## Proje Yapısı

```text
KeyTick/
├── Package.swift
├── Resources/
│   ├── Info.plist
│   └── KeyTick.icns
├── Sources/
│   ├── KeyTickCore/              # Test edilebilir çekirdek motor
│   │   ├── Core/                 # Base32, TOTP, OTPAuthURI, Google Migration, ImportParser, QRScanner, Clipboard
│   │   ├── Storage/              # SecretStore, KeychainSecretStore, AccountRepository
│   │   └── Store/                # AuthenticatorStore
│   └── KeyTick/                  # macOS SwiftUI uygulaması
│       ├── App/                  # KeyTickApp (@main)
│       └── Views/                # MenuBarContentView, TokenRowView, CountdownRingView, Settings & Tabs
├── Tests/
│   └── KeyTickTests/             # Birim testler (RFC 6238, Base32, URI, Protobuf Migration, Parser, Store)
└── scripts/
    ├── generate-icon.swift       # Programatik macOS .icns üreticisi
    └── build-app.sh              # Release build + KeyTick.app paketleme + ad-hoc codesign
```

---

## Derleme, Test ve Çalıştırma

Örnek verilerle, gerçek kasaya dokunmadan denemek için: `swift run KeyTick --demo --tab accounts` (yalnızca debug).

### Birim Testleri
```bash
swift test
```

### `KeyTick.app` Oluşturma
```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

Uygulamayı başlatmak için:
```bash
open build/KeyTick.app
```

> Kalıcı kullanım ve "macOS açılışında başlat" (`SMAppService`) özelliği için `build/KeyTick.app` dosyasını `/Applications` klasörüne taşıyabilirsiniz.

---

## İmza & Lisans

**AlpWare Studio** — © 2026 Tüm hakları saklıdır.
