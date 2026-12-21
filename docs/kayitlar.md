# Kayıtlar

Kayıt dosyasına, kayıt tiplerine (`StoredRecord`), `RecordStore`/`RecordData` katmanına ya da yedeğe dokunmadan önce okunur.

- Projelerin, sürümlerin, makaraların, ürünlerin, baskıların, işlerin, temizliklerin, model geri bildiriminin ve önerilerin
  (`projects`, `versions`, `filaments`, `filament_products`, `jobs`, `builds`, `cleanups`, `feedback`, `recommendations`)
  tek kaynağı arşivin `.atolyem/records.json` dosyasıdır (memory bank FG-03..FG-07). Dosya `RecordBackup` biçimindedir; okuma
  ve yazma `LocalRecordStore`'dadır, yolu `LocalRecordStore.url(archive:)` arşivden türetir. Uygulama ağa kayıt göndermez.
- Yazım atomiktir; gün değişince önceki içerik bir kez `records.previous.json`'a kopyalanır. Dosya yoksa ya da çözülemiyorsa
  kayıtlar boş sayılmaz: listeler "Kayıtlar okunamadı" hatası verir, yazım yapılmaz. Bilinmeyen koleksiyon reddedilir.
- `RecordData` listeleri `start()` ile bir kez açar; dinleyici değişikliği aynı çağrıda verir. Listeler okunmadan baskı kaydı,
  makara düzenlemesi, sürüm ve proje eklemesi yapılmaz (`RecordData.ready()`, `RecordData.loadingMessage`).
  `AppModel.refresh` değişmeyen diziyi yeniden atamaz.
- Arşiv değişince `RecordData.use(_:)` eski dosyanın dinleyicilerini kapatır, listeleri yeni arşivin dosyasından okur. Boş klasör
  seçilirse arşivle birlikte boş kayıt dosyası kurulur (`ArchiveStore.prepare`, `LocalRecordStore.createEmpty`); başka içerik
  taşıyan klasör reddedilir ve açık arşiv değişmez.
- Proje adı, sürümün model kimliği (`design`) ve hazırlık reçetesi sürüm ve proje kaydındadır. Sürümün dosyaları ve SHA-256
  özetleri sürüm klasörünün `version.json`'ında; projenin klasörü ve manifesti `projects/<kimlik>`'te kalır. Sürümü ve
  baskısı olmayan projeyi kullanıcı onayıyla siler; kayıt listeden düşen projenin boş klasörü kaldırılır (kit PB-09).
  Ajanın temizliği silinen kayıtların kopyasını `cleanups` kaydında 30 gün tutar; geri alınınca dosyaları arşiv çöpünden
  yerine konur (kit PB-10). Yazıcının iş durumu, gönderim kaydı ve yazıcıdaki dosya adı makinede, `.atolyem/machine.json`'da kalır.
- Günlük yedek: Mac günde bir kez kayıtları arşivin `backup/cloud.json`'ına yazar (değişmeyen içerik dosyaya dokunmaz);
  arşivin Git'iyle saklanır. Koleksiyon eklenince `RecordBackup`'a ve `LocalRecordStore.collections`'a da eklenir (FG-06).
- Kayıtlara erişim kodu, yazıcı IP'si, seri numarası, `device_key` ve dosya yolu yazılmaz. Alanlar `StoredRecord` tiplerinin
  özellikleridir (`Shared/Records`); `SharedTests/RecordSnapshotTests` listeyi sabitler.
- Testler kayıt dosyasına dokunmaz: test şeması `ATOLYEM_OFFLINE=1` ve boş arşiv verir, host uygulama listeleri açmaz ve
  yazıcıya bağlanmaz (`TestHost`); testler `SharedTests/FakeRecordStore`'u ya da geçici klasörde `LocalRecordStore`'u kullanır.

Geçmiş: kayıtlar 2026-12'ye kadar Firebase'deydi; PR #94 onları bu dosyaya taşıdı (geçiş raporu arşivde), ardından Firebase,
hesap ekranı ve iPhone uygulaması kaldırıldı. Buluttaki eski kayıtlar ve proje ayrıca istenmeden silinmez.
