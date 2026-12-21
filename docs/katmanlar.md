# Katmanlar

Kod yazmadan ya da değiştirmeden önce okunur (ekran, view model, coordinator, kayıt katmanı, test altyapısı).

Yapı MVVM-C'dir: ekran, view model ve akışı yöneten coordinator. Ölçülmüş
borç `docs/mimari.md` *Mimari borç*'tadır.

- Ekranlar `App/Screens/<Ekran>/` altında view'ı, `ScreenModel`'den türeyen view model'i ve `Cards/<Kart>/`'ı
  taşır; iki ekranın kullandığı kart `App/Cards/`'tadır. Kart view model'leri `CardModel`'den türer ve
  `AppModel`'i alır. `Shared/` ve `SharedTests/` eski ortak klasörlerdir; uygulama hedefine derlenir.
- Gezinme `Shared/Navigation/Coordinator.swift` protokolündedir. Mac'te `AppRouter` uygular: seçili sekme ve açık
  sheet (`AppRoute`, `AppSheet`) onda durur. Sekme ekranlarının view model'lerini pencere boyunca `ContentViewModel`
  tutar.
- `AppModel` yalnız uygulama geneli state'i taşır: arşiv erişimi (`archive`, `perform`, `run`, 3 sn'lik snapshot)
  ve yazıcı bağlantısı (`monitor`, `channel`, `connect`). Hata metni `ArchiveError.describe`'dan gelir; arşiv kökü izin yüzünden okunamıyorsa `ArchiveAccess` nedenini ve Sistem Ayarları yolunu verir.
- Hata ve toast `Shared/Feedback`'tedir. Kök view çizer; toast'u VoiceOver'a çizen view okur.
- Finder, Bambu Studio, pano ve bildirimler `Workspace` protokolünden gider; view model'ler AppKit görmez.
- Yazıcıya gönderim ve çalışan işin kontrolleri `PrintControlModel`'dedir; yazıcıya giden yol `PrinterChannel`
  protokolüdür (`AppModel.channel`, testlerde sahte kanal).
  Hangi `gcode_state`'te hangi komutun geçerli olduğu `JobState`'ten okunur.
- Kayıt ağacı `RecordStore` protokolüdür; uygulamada `LocalRecordStore` (arşivin `.atolyem/records.json`'u, `docs/kayitlar.md`),
  testlerde `SharedTests/FakeRecordStore`. Projeleri, sürümleri, makaraları, ürün verisini ve baskıları `Shared/Records/RecordData`
  dinler ve yazar; kurallar kit `FilamentRules` ve `ArchiveStore`'dadır. Model geri bildirimini ve önerileri de `RecordData`
  dinler (`catalog`); katalog `LocalCatalog`'dadır. Katalog yenileme, arama, öneri ve geri bildirim kuralları kit
  `CatalogRules`'tadır. Testlerin host uygulaması kayıtları açmaz ve yazıcıya bağlanmaz (`TestHost`).
- Uygulama testleri uygulamanın gerçek UserDefaults alanında koşar. `AppModel`'i ve `ConnectionViewModel`'i testte
  `AppTests/Support/TestApp` kurar: geçici bir UserDefaults suite'i ve sahte `Workspace` verir. Suite'ler ve geçici
  klasörler test paketi bitince `TestLeftovers` ile silinir.
- Bakımcının commit kancası her commit'te dokunulan dosyalardaki yeni mimari sayımı durdurur. Önceden kalan sayım *Mimari borç*'tadır. Görseller yalnız `AppImage` ile yüklenir, gölge `floatingShadow()` ile verilir.
