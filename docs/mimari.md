# Atölyem — mimari ve sonraki işler

## Yapı

```
<çalışma klasörü>/
  atolyem/          bu repo: SwiftUI macOS uygulaması (AtolyemApp/), belgeler (docs/)
  atolyem-kit/      AtolyemKit: arşiv, katalog, modeller, A1 istemcisi; ayrı repo, uygulamaya bağımlı değil
  atolyem-arsiv/    uygulamanın yazdığı arşiv (projeler, sürüm dosyaları, kayıtlar: .atolyem/records.json, makine durumu: .atolyem/machine.json)
  Atolyem.app       scripts/release.py'nin kurduğu kullanılan paket
```

- Kit ve uygulama yalnız Apple çerçevelerini kullanır; üçüncü taraf bağımlılığı ve Python çalışma zamanı yoktur.
  Python yalnız build sırasında ikonları pakete kopyalar (`scripts/bundle_resources.py`, standart kütüphane).
- A1 ile konuşan MQTT ve FTPS istemcisi Network.framework üzerinde kit'te yazıldı; ölçülen protokol değerleri
  kit reposunun `docs/a1-protokol.md`'sindedir.
- Kit AppKit/SwiftUI import etmez; macOS 14 ve iOS 17 için derlenir.

## Otomatik arşiv

1. Baskı sürerken raporun `gcode_file` ve `subtask_name`'i tutulur (bitiş raporunda `gcode_file` boş gelir).
2. İş bitip bir sürüme bağlı değilse dosya FTPS `RETR` ile `.atolyem/incoming_*.gcode.3mf`'e indirilir;
   `ArchiveStore.archivePrinted` onu `ThreeMF.validate`'ten geçirip tek dosyalı sürüm yapar ve işi `printer_file`
   kanıtıyla bağlar. Bellekteki ad yoksa (uygulama baskı sürerken yeniden açıldıysa) işin arşivdeki dosya adı kullanılır;
   dosyası alınamamış, değerlendirme bekleyen işler her bağlantıda bir kez daha denenir.
3. Proje adı ve profil Studio'nun 3MF'e yazdığı `Title`, `ProfileTitle`, `DesignModelId`'den gelir. Aynı
   `DesignModelId` aynı projeye düşer (sürüm kaydının `design` alanı); aynı özetli dosya yeni sürüm açmaz.
4. "Beğendin mi?" sorulur. MakerWorld adresi dosyadan üretilemediği için değerlendirme ekranında bir kez girilir
   ve aynı `design`'ı taşıyan sonraki sürümlere yazılır.
5. Uygulamadan gönderilen iş, gönderimden önce arşivle doğrulanan dosyanın adından bağlanır (`sent_from_app`);
   `stop` ile biten iş `CANCELLED` kaydedilir, değerlendirme beklemez.

Uygulama açılışta eşlenmiş ve erişim kodu kayıtlı yazıcıya kendiliğinden bağlanır.

Elle içe aktarma, dosya yazıcıda bulunamazsa ya da baskı başka yerden geldiyse yedek yoldur.

## Riskler

| Risk | Önlem |
|---|---|
| Protokol resmi değil; firmware güncellemesi bozabilir | Bambu'ya ait her değer kit'in `Printer/` klasöründe; payload'lar testli |
| Mac ya da uygulama kapalıyken biten baskı | Arşive girmez; elle içe aktarma yedek yoldur |
| BBL CA 1 Nisan 2032'de sona erer | O tarihten sonra yeniden eşleme reddedilir, kayıtlı pin çalışmaya devam eder. Studio'nun yeni `printer.cer`'iyle kökler güncellenir |
| Studio ile eşzamanlı bağlantı sınırı | Ölçülmedi; şimdiye kadar Studio açıkken sorun görülmedi |

## Mobil

iPhone uygulaması 2026-12'de kaldırıldı; kayıtlar yalnız Mac'teki arşivdedir (`docs/kayitlar.md`). Yeniden ele alınırsa
sınırı şunlar çizer: otomatik arşiv sürekli çalışan bir süreç ister (iOS arka planda yazıcıya bağlı kalmaz), arşivin
dosyaları ve dilimleme Mac'tedir, LAN-only modda telefon yazıcıya yalnız aynı ağdayken ulaşır.

## Mimari borç

Uygulama `docs/katmanlar.md`'deki yapıdadır. `arch_check.py`'nin saydığı, bilerek bırakılan borç:

| Sayaç | Yer |
|---|---|
| `types` | `DesignSystem.swift` (Card, CardList, SectionTitle), `BrandAssets.swift` (BrandMark), `MakerWorldPreview.swift` (MakerWorldPageState), `PrinterChannel.swift` (LivePrinterChannel) |
| Kit `types` | `ArchiveFiles.swift` (JSONText), `ZipArchive.swift` (CRC32), `PrinterCertificate.swift` (Once), test `FakeMQTTServer.swift` (EventRecorder) |
| Kit `typelen` | `ArchiveStore` 382 (2026-10-23), `PrinterMonitor` 303, `ArchiveStoreTests` 452 satır |

## Sonraki işler

| İş | Durum |
|---|---|
| Uygulamadan durdurma testi | Bir baskı durdurulduğunda denenir; "İptal" düşmeli, "Beğendin mi?" sorulmamalı |
| Studio'nun arka planda açılması | Sonraki baskıda canlı görülür |
| App Store / TestFlight | Uygulama yalnız kendi cihazına Xcode'dan kuruluyor; başkasıyla paylaşma başlayınca ele alınır |
| MakerWorld'e uygulama içinden giriş | Yapılmayacak; giriş MakerWorld'ün kendi sayfasında kalır |

## Teknik borç

Karşılaşılınca düzeltilir; ayrı iş açılmaz.

| Borç | Yer | Etkisi |
|---|---|---|
| Yükleme başarısız olunca gönderim kaydının silinmesi (`cancelSend`) hata verirse sessiz geçilir | `App/Printing/PrintControlModel.swift`, `try? … cancelSend` | Kayıt 30 dk açık kalır; bu sürede yazıcıda aynı adlı dosyayla başlayan iş yanlış sürüme `sent_from_app` ile bağlanabilir. Yükleme ve durum dosyası yazımının ikisinin birden düşmesini ister |
