# Güvenlik sınırları

İnternet isteği, arşiv, yazıcı istemcisi, MakerWorld içeriği ya da gizli değer işine dokunmadan önce okunur.

- Arşiv, 3MF doğrulama, yazıcı istemcisi ve komut kümesinin sınırları kit'tedir; uygulama yazıcıya ve arşive yalnız
  kit'in public API'si üzerinden gider.
- Uygulamanın internet istekleri MakerWorld önizlemesi, liste görseli, katalog ayrıntısı, Porima ürün doğrulamasıdır; kayıtlar
  arşivdeki yerel dosyadadır (`docs/kayitlar.md`). Model 3MF'ini uygulama indirmez (MakerWorld Cloudflare ile `403` döner, aşılmaya çalışılmaz);
  kullanıcı tarayıcıda indirir, `DownloadedModelFinder` İndirilenler'den bağlantıdaki model numarasıyla eşleşeni alır. Liste görselinde `CoverLoader`, `ExternalLinks.makerWorldDesign`'ın verdiği herkese açık
  model bilgisinden yalnız `coverUrl`'i okur; görsel yalnız `ExternalLinks.makerWorldCover`'ın kabul ettiği HTTPS
  hostlarından yüklenir. Bu isteğe arşiv verisi ya da kimlik eklenmez. MakerWorld koleksiyonları da uygulamaya kapalıdır
  (çoğu gizli; sayfa ve koleksiyon API'si `403`): kullanıcı giriş yaptığı tarayıcıda "Atölyem'e aktar" yer imiyle
  (`MakerWorldCatalog.bookmarklet`) `atolyem-koleksiyonlar.json`'u indirir, uygulama İndirilenler'den alır ve yalnız yeni
  modellerin ayrıntısını aynı herkese açık model bilgisinden okur.
- Erişim kodu yalnız Anahtar Zinciri'nde tutulur (`Secrets`). UserDefaults'a, arşive, log'a ve
  süreç argümanına yazılmaz.
- Testler gerçek yazıcıya bağlanmaz.

- FS-07 için yalnız sabit [Porima ürün sayfası](https://porima3d.com/products/porima-tpu-flex-esnek-98a-filament) okunur.
  İstekte makara, kullanıcı veya arşiv bilgisi yoktur. Yönlendirme izlenmez. Yanıt 2 MB ve 8 saniye ile sınırlıdır.
