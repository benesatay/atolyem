# Ajan erişimi

Ajan (MCP) araçlarına, soket/köprüye ya da baskı hazırlama akışına dokunmadan önce okunur.

- Ajan, Mac uygulamasını ekrana dokunmadan MCP ile kullanır. Ayarlar > Ajan erişimi açıkken uygulama
  `~/Library/Application Support/Atolyem/agent.sock`'u dinler (klasör 0700, soket 0600, bağlanan sürecin kullanıcısı denetlenir).
  Kapalıyken soket yoktur; varsayılanı kapalıdır. Aynı anda en çok 8 bağlantı işlenir, fazlası hemen kapatılır; okuma ve
  yazma 10 sn'de zaman aşımına uğrar ve bloklayan soket çağrısı Swift görev havuzunu değil GCD'yi tutar (`AgentSocketServer`).
- Köprü aynı ikilidir: `claude mcp add atolyem -- '<çalışma klasörü>/Atolyem.app/Contents/MacOS/Atolyem' --agent-bridge`
  (komut ve Codex'in `~/.codex/config.toml` girdisi Ayarlar'da yazar). Köprü tanışmayı ve araç listesini kendisi yanıtlar, `tools/call`'u sokete iletir; arşive ve
  yazıcıya dokunmaz.
- Claude ve Codex bağlantılarında köprü her yeni iletiden önce kurulu çalıştırılabilir dosyayı kontrol eder.
  Paket değişmişse yeni imzayı önceki uygulamanın imza koşuluna göre denetler ve ileti henüz okunmadan
  aynı süreçte yeni programı başlatır. İletişim kanalı açık kalır. Gönderilmiş istek tekrarlanmaz.
  Doğrulama başarısızsa işlem yapılmaz. Geçerli paket geri gelince sonraki ileti yeniden denetlenir.
  Otomatik geçişi desteklemeyen eski bir köprüyle açılmış bağlantı bir kez yenilenmelidir.
- Köprü tanışmada `tools.listChanged` desteğini bildirir. `notifications/initialized` sonrasında
  boşta da iki saniyede bir kurulumu kontrol eder. Doğrulanmış pakete geçince aynı kanala
  `notifications/tools/list_changed` gönderir. Listeyi yeniden istemek istemciye bağlıdır.
  Bildirim desteği gelmeden önce açılan bağlantılarda veya istemci listeyi saklıyorsa
  güncel araçları görmek için bağlantıyı yenilemek gerekebilir.
- Soketin iki ucu aynı kullanıcıyı ve çalışan ikilinin imza özetini denetler. Köprüyü başlatan
  istemcinin adı kanıt sayılmaz. Ajan erişimi açıkken durum, listeleme, arama, sekme geçişi,
  arşiv önizlemeleri ve Yazdır sayfasını açma ek izin istemez. Seçili arşivin `projects/` dizinindeki
  bağlantısız 3MF incelemesi, makara ekleme ve ajanın incelediği modeli dilimleyip arşivleme de bu kapsamdadır.
  Mevcut projeye, aynı `projects/<tasarım>/work/` klasöründeki aynı adlı `.3mf` ve `.gcode.3mf` çifti bağlantısız ve `sameJob=true` ile ek onaysız aktarılır. Harici dosya veya bağlantı inceleme, diğer sürüm aktarımları, mevcut makara değişikliği ve temizlik iki onay ister.
  Tek istisna, FS-07 kapsamında kayıtlı ürünün yalnız eksik sıcaklıklarını doğrulayıp tamamlayan istektir.
  Onay süresi toplam 60 saniyedir. Erişimi kapatmak bekleyen istekleri geçersiz kılar.
  Başlamış işlemler geri alınmaz. Günlüğe yalnız araç adı ve izin kararı yazılır.
- `open_screen` yalnız Sürümler ve Filamentlerim sekmelerini açar. `search_projects` adla eşleşen
  en fazla 20 proje adı ve kimliği döndürür. Önizleme arşiv verisinden üretilir. Ekran yakalama, pano ve başka
  uygulamaları yönetme aracı yoktur. Bu sınır yalnız Atölyem köprüsünde uygulanır.
- `print_history` ajan erişimi açıkken ek onay istemeden sona eren baskıları (`FINISH`, `FAILED`, `CANCELLED`)
  en yeniden başlayarak listeler. Kayıtlar okunmadan geçmiş boş kabul edilmez. İsteğe bağlı
  `project`, `version` ve `job` kimlikleri birlikte süzer. `offset` sıfırdan başlar. `limit` 1–10 arasındadır,
  varsayılanı 10'dur. Yanıtın `attempts` listesi ileti boyutuna göre kısalabilir. `nextOffset` varsa aynı
  filtrelerle sonraki sayfanın `offset` değeri olarak kullanılır.
  - Yazıcının `state` değeri fiziksel kaliteyi kanıtlamaz. `jobVerdict` tek baskının, `buildVerdict` bütün
    işin kullanıcı değerlendirmesidir. `filaments` baskının makara kimliklerini envanterle eşler, kayıtlı baskı
    rengine öncelik verir. `plate` yalnız gönderimle bilinen dosya plakasıdır (kit PB-11).
  - `lesson` yerel arşivin bu deneme ve sürümle eşleşen kaydıdır. Doğrulanan bilgi, gözlem, deney önerisi
    ve bilinmeyenler ayrı tutulur. Geçersiz kayıtta `issue` döner, eksik kayıtta `detailsPending` açıktır.
    `status.recentJobs` bitmiş baskılar için bu bayrağı da verir. Serbest baskı notu ve dosya yolu yanıta eklenmez.
  - Aynı geçmiş Mac'te Sürümler'de seçili plakanın altında görünür. Plakası bilinmeyen denemeler ayrıca
    belirtilir. Yerel kayıt sonradan eklendiyse Yenile ile tekrar okunur.
    Köprü, yetki, alan sınırı ve plaka ayrımı sırasıyla `AgentSocketTests`, `AgentAccessTests`,
    `AgentCommandsTests` ve `VersionBrowserTests` kapsamındadır.
- Araçlar `App/Agent/AgentTools`'tadır ve ekranların view model'lerinden geçer: hazırlık `PreparationViewModel`, sürüm ekleme
  `ImportVersionViewModel`, Yazdır sayfası `PrintControlModel.requestSend`. Ajanın baskı sınırı memory bank PD-05'tir.
- Makaranın Studio profili ve ürünün üretici verisi (aralık, kurutma, max hacimsel hız, kaynak) `update_filament` ile
  Filamentlerim ekranının yazım yolundan (`RecordData.save`, kit `FilamentRules`) kayıt dosyasına yazılır; dosyaya doğrudan yazılmaz.
  Üreticiden doğrulanan eksik aralıklar FS-07 koşullarıyla tamamlanır. Diğer aralık değişiklikleri kullanıcı onayına sunulur.
- Kullanıcının taktığı yeni makarayı `add_filament` aynı yazım yolundan ekler; her çağrı yeni kimlikli bir makaradır (FG-02).
  Marka ve malzeme var olan bir ürünse ad, profil ve aralık o üründen, renk varsa renk kodu o renkten gelir (`SpoolFormModel`);
  ürünün makaralarında tek profil yoksa profil istenir. Yeni ürünün aralığı da `update_filament`'teki gibi denetlenir.
  Makara silmek ve rengini değiştirmek kullanıcıdadır.
- `cleanup` hiç gönderilmemiş sürümleri ve sürümü, baskısı, alt projesi kalmayan projeleri ayrı kullanıcı teyidiyle tek çağrıda siler
  (kit PB-10, `CleanupRules`). Hepsi ya da hiçbiri: gönderilmiş ya da basılmış bir kayıt bütün çağrıyı durdurur; onları yalnız
  kullanıcı Sürümler ekranından siler. Dosyalar arşivin `.atolyem/trash/`'ine taşınır, kayıtlar temizlik kaydıyla
  (`cleanups`) aynı yazımda silinir (`AgentCleanups`); kayıt yazımı düşerse dosyalar geri konur. Temizlik 30 gün
  "Son temizlikler" listesinden geri alınır.
  Temizlenen sürümün Yazdır sayfası açıksa kapanır (PD-06).
- `newProjectTitle` ile açılan proje ilk sürümüyle birlikte yazılır; dilim, ekleme ya da kayıt yazımı düşerse klasör geri alınır.
  Ad var olan bir projeyle aynı kimliğe çıkıyorsa çağrı reddedilir, sürüm `project` ile o projeye eklenir (kit PB-09). Boş kalan
  proje `cleanup` ile silinir.
- `prepare_run`'dan ya da dışarıda dilimlenip `import_version` ile eklenen sürümden önce `model-uyarlama` skill'inin
  *Baskı öncesi inceleme*'si yapılır ve raporlanır.
- `prepare_run` için `dryRun: true`, incelenmiş kaynakla geçici bir dilim üretir. Proje hedefi, makara, profil ve ayar denetimleri
  normal hazırlıkla aynıdır. Plaka özetleri ve makara uyarıları döner. Yanıtta `dryRun` true olur ve `version` alanı bulunmaz.
  Deneme geçici dosyalarıyla birlikte kapanır, proje veya sürüm oluşturmaz. Aynı incelemeden tekrar denenebilir.
  Her deneme incelenen kaynağın ayarlarından başlar. Karşılaştırılan her çağrıda hedefi, makara atamalarını ve denenecek ayarları yeniden ver.
  - İsteğe bağlı `supportSplitZ` (mm) yalnız denemede kullanılır. `supportInterface` her plaka için sınırın altındaki (`below`) ve
    sınır dahil üstündeki (`atOrAbove`) destek arayüzü yolunu özetler. Her bölgede segment sayısı, varsa en düşük ve en yüksek
    baskı yüksekliği ve ölçülen yolun SHA-256 özeti döner. Yaylar doğrusal parçalara bölünerek sayılır. Özet yalnız yol
    geometrisini kapsar. Aynı bölgeyi karşılaştırmak için aynı sınırı kullan.
- `prepare_run` `overrides` desteklenen Studio ayarlarını anahtar adıyla alır (kit `StudioOverrides`). Bu değerler form
  ayarlarının (`settings`) üstüne yazılır ve kayıt yapılırsa reçetede kalır. Normal hazırlık, çağrıda belirtilmeyen form ayarlarını
  korur. Studio'nun ayarları okuduğu katmanlar 2026-11-22'de CLI ile G-code'dan ölçüldü.
  - `process` → `process.json` (`--load-settings`). Studio verilen işlem profilini bütünüyle kullanır; kaynağın
    `different_settings_to_system` listesi korunmaz, girdinin `project_settings.config`'ini elle düzenlemek bu yolda gereksizdir.
    Studio CLI bu profili sistem profili sayar ve çıktının listesine yalnız kendi değiştirdiğini yazar; listelenmeyen ayar
    dosya Studio'da açılınca sistem değerine döner. Bu yüzden dilimden sonra çıktının listesine sistemden farklı işlem
    anahtarları ve yuvaya verilen filament anahtarları eklenir (kit `StudioDifferences`, 2026-12-08 ölçüldü). Filament
    listesini profil dosyasıyla vermek Studio CLI'yi çökertir.
  - `filament` → yuvanın `filament_<n>.json`'u (`--load-filaments`); tabla/nozul sıcaklığı, geri çekme, fan burada. Sıcaklıklar dilimden
    sonra üretici aralığına karşı denetlenir (kit `SlicedFilaments`).
  - `objects` → kaynağın geçici kopyasında `Metadata/model_settings.config` nesne metadata'sı; `plate` verilirse plakanın bütün nesneleri.
    Nesne kimlikleri `prepare_inspect` `objects`'tedir. G-code başlığındaki ayar dökümü nesne değerini değil genel değeri gösterir.
  - `heightRanges` → `Metadata/layer_config_ranges.xml`; Studio nesneyi `3D/3dmodel.model` `<build>` sırasıyla tanır ve aralıkta
    `layer_height` yoksa çöker, eksikse nesnenin katmanı yazılır.
    Studio 02.09.02.65, `support_interface_spacing` değerini bu aralıkta uygulamadığı için Atölyem bu isteği reddeder.
  - Bu dört katman dışında kalan `overrides` alanları reddedilir. Buna `modifier` ve `modifiers` dahildir.
  - G-code, betik (`post_process`), profil kimliği ve yuva (`extruder`) anahtarları reddedilir; anahtar yanlış katmandaysa doğru katman söylenir.
  - Kaynakta katmana eklenmiş serbest G-code varsa inceleme reddedilir; yalnız yazıcının duraklatması ve renk değişimi kabul edilir,
    yükseklikleri `prepare_inspect` `layerStops`'ta döner ve dilimlenen dosyada bulunmayabilir (kit PD-07).
  - Yapılamayanlar: nesneyi başka plakaya taşımak, değişken katman profili (Adaptive/Smooth VLH), boyama.
- Bir projenin plakaları tek dosyadadır: `prepare_run` `plate` ve `plateName` olmadan çağrılır, bütün plakalar tek sürümde
  dilimlenir. Plaka başına ayrı sürüm üretilmez; kural kapısı (`tek-dosya`) bu parametrelerle gelen çağrıyı reddeder.
  Sürümde bir plakanın yeniden dilimlenmesi gerekirse bütün proje yeniden dilimlenir.
- `request_print` yalnız Atölyem'in Yazdır sayfasını açar. Ajan kullanıcıya sürümü bildirir.
  Atölyem izni Bambu Studio'yu kapsamaz. Ajan dilimli dosyayı Bambu Studio'da yalnız kullanıcı bu işlem için
  ayrıca açık izin verirse ve güvenlik denetimi izin veriyorsa açabilir. Denetim engellerse başka yoldan denemez.
  Baskıyı yalnız kullanıcı Atölyem'in Yazdır sayfasından başlatır. Studio'nun Yazdır düğmesi kullanılmaz.
  Gönderimde Atölyem arşivdeki dosyanın kayıtlı özetini doğrular. Studio'da açık dosyaya bakmaz.
- `close_print_dialog`, `status.printDialog.version` ile eşleşen açık Yazdır sayfasını Vazgeç işlemiyle kapatır.
  Ajan erişimi yeterlidir. Gönderim başlamışsa veya yazıcıda etkin baskı varsa istek reddedilir.
  Temizlik ayrıca çağrılır ve iki kullanıcı onayı ister (PD-05).
- `preview_plates` plakaların Studio görüntüsünü, `preview_toolpath` plakanın katman önizlemesini görsel olarak döner; `request_print`'ten önce
  gönderilecek plakaya bunlarla bakılabilir (memory bank *Plaka önizlemesi*).
