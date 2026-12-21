# Ürün → renk → fiziksel makara

Karar kaynağı: kullanıcı 23 Ekim 2026'da aynı Porima Silk PLA ürününün White, Silver, Rainbow gibi birden fazla rengi olmasını istedi; ürün grupları taslağını onaylayıp ayrı feature branch ve epic PR düzeninde uygulanmasını istedi.

## FG-01 — Gruplama, makara kimliği değildir

Marka ve ürün ailesi birlikte gösterilir; altında renkler, her rengin altında fiziksel makaralar vardır. Aynı renk birden fazla makarada bulunabilir. Durum ve isteğe bağlı ad makaraya aittir. Büyük/küçük harf ve boşluk farklarını görünümde gruplamak, kayıtları birleştirme veya geçmiş baskı ilişkilerini değiştirme izni değildir.

Gerekçe: White rengindeki açık ve yedek makara ayrı zamanlarda bitebilir. Kullanıcı hangi fiziksel makaranın kullanıldığını ayırt edebilmelidir. Eski kimlikler korunur; adsız makaraya kimliğinden kararlı bir görünür ad verilir.
Semboller: kit `FilamentProductGroup.group`, `FilamentColorGroup.group`, `Filament.displayLabel`; uygulama `FilamentsViewModel.selectedRows`.
Kabul: `FilamentGroupingTests.testColorsAndDuplicatePhysicalSpoolsKeepSeparateIdentityAndStatus`, `testVersionThreeMigrationPreservesSpoolAndJobReferences`.

## FG-02 — Renk yeniden kullanılabilir; yeni makara yeni kimliktir

Mevcut ürün/renk seçimi yeni makaranın marka, malzeme, renk ve uygun varsayılan profilini doldurur; önceki makaranın kimliği, adı veya bitmiş durumu kopyalanmaz. Kaydetme sonrası ilgili ürün ve renk seçilir. Yeni renk ve çok renkli görünüm desteklenir; Rainbow tek HEX değerine zorlanmaz.

Gerekçe: aynı malzemeyi her renkte baştan tanımlamak gereksiz tekrardır. Ancak dolu yeni makara, eski bitmiş makaranın devamı gibi kaydedilmemelidir.
Teknik tercih: ürünler mevcut makara kayıtlarından türetilir. Üründeki profiller farklıysa rastgele ortak profil seçilmez; farklı profil olduğu açıkça gösterilir ve her makaranın profili korunur. Böyle bir ürün seçilince formdaki profil üründe kullanılıyorsa kalır, kullanılmıyorsa boşalır.
Semboller: `SpoolFormModel.selectProduct`, `selectColor`, `FilamentFormViewModel.init`, `FilamentsViewModel.addSelectedColor`, ajan `AgentFilaments.add`; kit `FilamentDraft`, `FilamentColorStyle`.
Kabul: `SpoolFormModelTests`, `FilamentsViewModelTests.testProductColorSelectionAndNewSpoolTemplateKeepExistingIDs`, `FilamentGroupingTests.testMixedProfilesAreNeverSilentlyChosenAsACommonProfile`, `AgentCommandsTests.testAddFilamentTakesTheProductAndColorOfExistingSpoolsUnderANewID`.

## FG-03 — Makaraların ve ürün verisinin tek kaynağı kayıt deposudur

Karar kaynağı: kullanıcı 26 Ekim 2026'da filament bilgisinin tek yerden, Firebase'den yönetilmesini; uygulamanın değişken verisinin yerelden buluta taşınmasını istedi (A-25: makaralar ve ürünler; A-26: baskılar). 27 Ekim 2026'da her şey buluttan okunup yazıldığı için yerel kopyanın kalkmasını ve iki uygulamanın aynı servis katmanını kullanmasını istedi.

Makaralar `filaments`, ürünlerin üretici verisi (sıcaklık aralığı, kurutma, max hız, kaynak) `filament_products` koleksiyonundadır. Baskılar `jobs` koleksiyonundadır (kit `PrintJob`). Uygulama üç koleksiyonu `RecordData` ile dinler ve yazar; depo FG-07'deki kayıt dosyasıdır, başka kopya yoktur. Yazım kit `FilamentRules` ile dinleyicinin verdiği güncel listelere karşı denetlenir (kit FI-02); iş ve makaralar tek toplu yazımla gider. Listeler okunmadan yazım reddedilir (`RecordData.loadingMessage`); kayıtlar okunmadan gelen yazıcı raporu kaydedilmez, okuma hatası zaten gösterilmiştir. Yazıcı gözlemi yazım yanıtını beklemez; bekleyen yazım eski bir dinleyici yanıtıyla geri alınmaz, reddedilirse hata gösterilir ve liste kayıttaki haline döner. Aralık makaranın değil ürünündür, formda değişen aralık ürünün bütün makaralarına geçer. Gönderim rezervasyonu `sent` durumlu iş kaydıdır; makara gönderimden itibaren teyit bekler. Yazıcıdaki dosya adı ve yazıcı seri numarası kayıtlara yazılmaz; Mac arşivin makine durumunda (`.atolyem/machine.json`) tutar.

Gerekçe: aynı ürün bilgisi pakette, skill'de ve arşivde ayrı kopyalardaydı ve birbirinden ayrışıyordu.
Semboller: `RecordData`, `RecordData.save`, `record`, `write`, `answerCheck`, `FilamentProduct.changed`, `AppModel.handle`, Mac `FilamentsViewModel.add`, `update`, `confirmDelete`, ajan `AgentFilaments.update`, kit `FilamentRules`, `ArchiveStore.observe`, `reserveSend`.
Kabul: `RecordDataTests`, `AppModelTests.testObservedPrintIsWrittenToTheRecords`, `testPrinterReportBeforeRecordsAreReadIsNotRecorded`, `FilamentsViewModelTests.testListComesFromTheRecordsWithoutAnArchive`, `testUsedSpoolKeepsItsProductAndCannotBeDeleted`, `AgentCommandsTests.testUpdateFilamentWritesTheProfileAndProductAndHoldsTheRangeForApproval`, `testUpdateFilamentRefusesAUsedSpoolProfileAndAnInvalidRange`.

## FG-04 — Projelerin ve sürümlerin kaydı kayıt deposundadır

Karar kaynağı: 26 Ekim 2026 kullanıcı kararı (değişken verinin hepsi Firebase'den okunup yazılır; 3MF dosyaları ve dosya yolları yerelde kalır). Firestore taşımasının üçüncü aşaması.

Projeler `projects` (kimlik, ad, durum), sürümler `versions` (kimlik, proje, varyant, numara, kaynak bağlantısı, not, tarih, nihai, model kimliği, reçete) koleksiyonundadır; `RecordData` ile dinlenir. Sürüm ve proje açılırken dosyalar arşive kopyalanır, kit kaydı döndürür, kayıt depoya yazılır. Listeler okunmadan dosya arşive kopyalanmaz. Sürümün dosya yolu ve SHA-256 özetleri sürüm klasörünün `version.json`'ındadır; kayıttaki sürümün dosyası arşivde yoksa gönderim, önizleme ve Finder bunu söyler. Numara projenin klasöründeki sürümlerden çıkar. Nihai onay, kaynak bağlantısı ve yazıcıdan alınan dosyanın sürümü kit'in döndürdüğü kayıtla yazılır. Kaynak yalnız MakerWorld bağlantısıdır; alanları `RecordSnapshotTests` sabitler.

Gerekçe: Mac'in özetini eşitlemeyle yazması ikinci bir kopya tutuyordu.
Semboller: `RecordData.write`, `AppModel.save`, `recordsReady`, `ImportVersionViewModel.save`, `PreparationViewModel.prepare`, `ReviewViewModel.save`, `PrintedFileCapture.capture`, kit `ArchiveVersion`, `VersionFiles`, `ArchiveStore.files`, `review`, `setSource`, `archivePrinted`.
Kabul: `RecordDataTests.testProjectsAndVersionsLoadAndWrite`, `RecordSnapshotTests`, `VersionRowViewModelTests.testRevealUsesTheArchivedFile`, kit `ArchiveStoreTests.testReconnectDuplicateFinishAndReview`, `testSourceIsRememberedForLaterPrintsOfSameModel`.

## FG-05 — Model kataloğu yereldir; geri bildirim ve öneriler kayıt deposundadır

Karar kaynağı: 26 Ekim 2026 kullanıcı kararı; 27 Ekim 2026 kullanıcı kararı (çok tablalı baskı grupları taşınmaz, silinir); 28 Ekim 2026 kullanıcı kararı (katalog MakerWorld'de zaten var, yerelde durur, Koleksiyonlar ekranındaki Güncelle ile yeniden çekilir).

Model kataloğu (kimlik, ad, tasarımcı, bağlantı, koleksiyonlar, kategoriler, süre, profil etiketleri, açıklama, güncelleme günü) uygulama klasöründeki `catalog.json`'dadır; pakete, repoya ve arşive girmez. Geri bildirim `feedback` (model, zaman, tür, not) ve günün önerisi `recommendations` (gün, ana aday, alternatif) kayıt deposundadır. Eski bulut kataloğu (`models`) 2026-10'da yerele taşındı; taşıma kodu kaldırıldı.

Güncelle: MakerWorld koleksiyonları uygulamaya kapalıdır (çoğu gizli, sayfa ve koleksiyon API'si tarayıcı dışı istemciye Cloudflare `403` döner; aşılmaz). Güncelle İndirilenler'de yeni bir `atolyem-koleksiyonlar*.json` yoksa kullanıcının koleksiyonlar sayfasını tarayıcıda açar; kullanıcı giriş yapmışken "Atölyem'e aktar" yer imine basar, dosya inince katalog kendiliğinden yenilenir. Koleksiyonda kalmayan model düşer; yalnız yeni modellerin ayrıntısı MakerWorld'ün herkese açık model bilgisinden okunur, bilinen model ayrıntısını korur. Kategoriler koleksiyon adından ve ad/etiket anahtar kelimelerinden çıkarılır. Boş dışa aktarım kataloğu silmez; aynı dışa aktarım ikinci kez alınmaz.

Arama, günlük seçim ve geri bildirimin denetimi kit `CatalogRules`'tadır: günün seçimi bir kez yazılır, geri bildirimi olan model tekrar önerilmez, aday yoksa gün kaydedilmez. Nihai onaylanan sürümün MakerWorld modeli `printed` olarak yazılır; kimliği baskıdan çıktığı için tekrar yazım çoğalmaz.

Gerekçe: katalog bulut verisinin kullanıcı başı ~%95'iydi (502 belge) ve MakerWorld'den yeniden üretilebilir; çok kullanıcıda her kullanıcıya bulut kopyası gereksiz maliyettir. Geri bildirim ve öneri kullanıcının kendi seçimidir ve küçüktür.
Semboller: `LocalCatalog`, `RecordData.catalog`, `RecordData.write`, `LibraryViewModel.update`, `MakerWorldCatalog`, `RecommendationsViewModel.load`, `ModelDetailViewModel.reject`, `openInStudio`, `ReviewViewModel.save`, kit `CatalogModel`, `CatalogFeedback`, `CatalogRecommendation`, `CatalogRules.refresh`, `CatalogRules.categories`, `ExternalLinks.makerWorldCollections`, `ArchiveStore.review`.
Kabul: `RecommendationsViewModelTests`, `ModelDetailViewModelTests.testStudioLinkAndRejectionAreConfirmedAndWrittenToTheRecords`, `LibraryViewModelTests.testCatalogModelsBecomeSectionsAndFollowSearch`, `LibraryViewModelTests.testUpdateWaitsForTheBrowserExportAndRefreshesTheCatalog`, `MakerWorldCatalogTests`, `RecordSnapshotTests`, kit `CatalogRulesTests`, `ArchiveStoreTests.testFinalVerdictRecordsPrintedFeedbackOnceForMakerWorldSource`.

Baskı beğenisi, Sonra ve yeniden açılış kuralları [filament-feedback.md](filament-feedback.md) belgesinde değişmeden geçerlidir.

Bakım tetikleyicisi: FG kurallarına referans veren sembollerin davranışı değişirse bu belge, test eşleştirmesi ve kayıt alan sözleşmesi aynı değişiklikte güncellenir. Onaylanan taslak, gerçek uygulama testi yerine geçmez.

## FG-06 — Arşivde yalnız makine durumu kalır

Karar kaynağı: 27 Ekim 2026 kullanıcı kararı (kişisel bilgi ve gizli anahtar dışındaki her şey Firebase'de; yerel kaynak en aza iner). Firestore taşımasının beşinci aşaması; taşıma bitince eski arşivi okuyan göç kodu ve SQLite da kaldırıldı (aynı gün kullanıcı kararı).

Aynı modelin kimliği (`design`: dosyadaki MakerWorld model numarası, yoksa yazıcıdan alınan baskıda `title:<ad>`) ve hazırlık reçetesi (`recipe`: kaynak, profil kimliği, yuva-makara-profil eşlemesi, değişen ayarlar, plaka) sürüm kaydındadır. Yazıcıdan alınan baskı projesini ve kaynak bağlantısını aynı `design`'ı taşıyan sürümlerden bulur; gönderimde plakanın makaraları sürümün reçetesinden denetlenir. Proje adı yalnız proje kaydındadır: yeni projenin manifesti adı taşımaz, README ve `PROJECT_CATALOG.md` satırı yazılmaz. Sürüm dosyalarının yolu ve özetleri sürüm klasörünün `version.json`'ından okunur; ayrı tablo yoktur. Arşivde veritabanı yoktur. Makineye özel durum `.atolyem/machine.json`'dadır (0600): izlenen iş ve gönderim rezervasyonu (anahtarı yazıcının seri numarasıdır), yazıcıdaki dosya adı. Durum dosyası bir hatada eski haline döner ve tek seferde yazılır. Durum dosyası Git dışıdır ve yedeklenmez. Eski arşiv biçimi (SQLite) okunmaz.

Kayıtların yedeği: uygulama günde bir kez kayıtları (`projects`, `versions`, `jobs`, `builds`, `filaments`, `filament_products`, `feedback`, `recommendations`, `cleanups`) arşivin Git'e giren `backup/cloud.json` dosyasına yazar (28 Ekim 2026 kullanıcı kararı; dosya adı bulut döneminden kalır). Yalnız dinleyicinin son verdiği listeler yazılır, ek okuma yapılmaz; yanıt bekleyen yazım girmez. Dosyada alan adı koleksiyon adıdır, her kayıt kimliği ve alanlarıyla durur; kimliğe ve anahtara göre sıralıdır, değişmeyen içerik dosyaya dokunmaz. Yedeğin alındığı gün `machine.json`'dadır. Yazılamayan yedek arşivi kapatmaz, o gün bir kez hata gösterilir. Geri yükleme yoktur; biçim (`format: 1`) belgeleri aynı yola geri yazmaya yeter.

Gerekçe: proje adı, model eşlemesi ve reçete yalnız bu diskte ya da iki yerde tutuluyordu; `version_files` dosyaların yanındaki `version.json`'ın kopyasıydı ve eski arşiv kökünü gösteren satır sürümü açılamaz bırakıyordu. Seri numarası ve dosya adı kayıtlara yazılmaz (`docs/kayitlar.md`).
Semboller: `PrintControlModel.requestSend`, `RecordBackup`, `RecordData.backup`, `RecordBackupWriter`, kit `ArchiveStore.backup`, `ArchiveVersion.design`, `ArchiveVersion.recipe`, `ArchiveStore.files`, `indexFiles`, `createProject`, `archivePrinted`, `setSource`, `saveRecipe`, `requiredFilamentIDs`, `ArchiveStore.state`, `transaction`.
Kabul: `RecordSnapshotTests`, `PreparationViewModelTests`, `AppModelTests.testRecordBackupIsWrittenOnceADayFromListenedRecords`, kit `ArchiveStoreTests.testBackupIsWrittenOncePerDayAndOnlyWhenChanged`, `testMachineStateIsPrivateAndSurvivesRestart`, `testProjectCreation`, `testReprintReusesVersionAndSameModelReusesProject`, `testSourceIsRememberedForLaterPrintsOfSameModel`, `PreparationReviewTests.testPlateSelectionUsesOnlyItsActualSlotsAndRequiresExactSpoolSet`.

## FG-07 — Kayıt deposu arşivdeki yerel dosyadır

Karar kaynağı: 10 Aralık 2026 kullanıcı kararı (açık repolar planı Faz 2: uygulama yalnız Mac'te, hesapsız ve internetsiz çalışır; bulut bir hafta dokunulmadan bekler, silinmesi ayrıca istenir).

FG-03, FG-04, FG-05 ve FG-06'daki dokuz koleksiyon (`projects`, `versions`, `jobs`, `builds`, `filaments`, `filament_products`, `feedback`, `recommendations`, `cleanups`) arşivin `.atolyem/records.json` dosyasındadır; biçim yedeğinkidir (`RecordBackup`, `format: 1`). Kayıtlar PR #94'te buluttan bu dosyaya bir kez taşındı; taşımanın sayıları ve farkları dosyanın yanındaki `migration-report.txt`'te kalır (0 fark). Ardından Firebase, hesap ve telefon istek kuyruğu uygulamadan kaldırıldı; uygulama ağa kayıt göndermez, açılışta kayıt dosyasını arşivden bulur (`LocalRecordStore.url(archive:)`). Buluttaki eski kayıtlar dokunulmadan bekler; silinmeleri ayrıca istenir.

Dosya geçici dosyaya yazılıp yerine konur; günün ilk yazımından önceki hal `records.previous.json`'da kalır. Eksik ya da okunamayan dosya boş liste sayılmaz, üstüne yazılmaz; uygulama dışında değişen dosyanın üstüne de yazılmaz. Kurallar ve dinleyici davranışı FG-03…06'daki gibidir.

Gerekçe: hesapsız kayıt, hazırlık ve gönderim çalışmıyordu; bulut tek kullanıcı için gereksiz bağımlılık ve maliyetti. Düz dosya elle okunur, eşitlenen klasörde veritabanı gibi bozulmaz.
Semboller: `LocalRecordStore`, `RecordData.start`, `AtolyemApp.init`, `TestHost`.
Kabul: `LocalRecordStoreTests`.
