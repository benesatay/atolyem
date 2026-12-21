# Baskı değerlendirmesi ve filament kontrolü

Karar kaynağı: kullanıcının 23 Ekim 2026 mesajları; FB-04'ün güncel hali 22 Kasım 2026 kararıdır. Kapsam: baskı sonrası sorular ve bağımsız makara yönetimi. Linkten hazırlama işinin yeniden başlatılması veya baskı gönderimi izni değildir.

## Kullanıcıdan gelen iş kuralları

### FB-01 — İki bağımsız kayıt

Kullanıcı: “filament sorusu ayrı baskıyı beğendim beğenmedim ayrı olmalı” ve “filament bilgisinin baskıdan bağımsız da tutulması gerekiyor”.

Baskı beğenisi ile makara envanteri ayrı sorumluluklardır. Eksik renk, bilinmeyen makara veya ertelenmiş filament kontrolü beğeni kaydını engellememelidir. Beğeniyi kaydetmek makaranın durumunu yanıtlamış sayılmaz. Makara ekleme ve renk/durum düzenleme için baskı zorunlu değildir; baskı–makara ilişkisi ayrıca korunabilir.

**Gerekçe:** kullanıcının amacı yalnız hangi baskıda hangi filamentin kullanıldığını arşivlemek değildir; elindeki fiziksel makaraları baskılardan bağımsız yönetmektir. Bir formun zorunlu alanlarını diğer forma taşımak bu bağımsızlığı bozar.

Beğeni işe bağlı baskıda işin beğenisidir: iş bütün tablaları basılınca bir kez sorulur, ara tablada sorulmaz; nihai sürüm
Sürümler'de ayrı bir işlemdir (kit memory bank'inde PB-05). İşe bağlanamayan eski baskı tek başına değerlendirilir. Beğeni işe yazılır.

Sorumlu semboller: `ReviewViewModel.save(liked:)`, `ReviewViewModel.canLike`, `ReviewViewModel.canDislike`, `BuildViewModel.review`, `RecordData.review(buildID:liked:)`, `VersionRowViewModel.markFinal`, `FilamentFormViewModel.save`. Veri bütünlüğü için kit memory bank'inde FI-01/FI-02.
Kabul: `ReviewViewModelTests.testMissingSpoolColorNeverBlocksReviewOrChangesInventory`, `BuildViewModelTests.testUnmatchedPrintIsAssignedOnceAndCompleteBuildIsReviewedOnce`.

### FB-02 — Sonra, filament sorusunu atlamaz

Kullanıcı: “beğendin mi sorusuna sonra desem dahi filament bilgisi istenmeli”.

Baskı sonrası beğeni ve filament soruları ayrı pencereler olmalıdır. İşe bağlı baskıda beğeni penceresi işin penceresidir ve
yalnız son tablada açılır; filament sorusu, kontrolü açık kalan her tablada açılır (FB-04). Beğeniye cevap verilmesi, Sonra denmesi veya pencerenin kapatılması, bekleyen filament sorusunu iptal etmez. Bu kural yalnız canlı baskı bitişinde değil, değerlendirme elle tekrar açıldığında da geçerlidir. Sonra hiçbir beğeni veya filament yanıtı üretmez. Önceden tamamlanmış filament kontrolü tekrar istenmez.

**Gerekçe:** “baskıyı sonra değerlendireceğim” demek “makaramı da kontrol etme” demek değildir. Filament kontrolünü başka sekmede elle bulunabilir bırakmak otomatik sorma gereksinimini karşılamaz.

Sorumlu semboller: `AppRouter.show`, `AppRouter.enqueueFilamentCheck`, `AppRouter.presentNextSheet`, `ContentView.body` sheet `onDismiss`.
Kabul: `AppRouterTests.testFinishedPrintAsksReviewThenFilamentEvenWhenReviewIsDeferred`, `testBuildPrintAsksBuildReviewOnlyOnTheLastPlate`, `testManuallyReopenedReviewStillAsksPendingFilamentAfterLater`, `testCompletedFilamentCheckIsNotAskedAfterManualReview`, `PrintControlModelTests` yazıcıdan alınan dosya akışı.

### FB-03 — Yeniden açılış yanıt yerine geçmez

Kullanıcı, soru gelmediğinde “kapattım açtım” diyerek yeniden açılışta da bekleyen kontrolün gelmesini beklediğini bildirdi.

Yanıtlanmamış kontrol uygulama kapanınca kaybolmamalıdır. Yeniden açılışta kayıtlardaki bekleyen kontrol kullanılmalıdır; yalnız bellekte tutulan pencere sırası yeterli değildir.

**Gerekçe:** pencerenin kapanması kullanıcı cevabı değildir. Bekleyen işin unutulması stok kaydını eksik bırakır.

Mevcut teknik tercih: başlangıçta en son bekleyen kontrol açılır; diğerleri Filamentlerim'de erişilebilir kalır. Kullanıcı bütün eski kontrollerin art arda açılmasını ayrıca istemedi. Bu tercih evrensel ürün şartı olarak yorumlanmamalıdır.
Sorumlu semboller: `AppModel.received`, `PrintJob.awaitsFilamentCheck`, `AppRoute.pendingFilamentChecks`, `AppRouter.show`.
Kabul: `AppRouterTests.testRestartRestoresUnansweredFilamentQuestionWithoutReview`; kit `FilamentLifecycleTests.testCancelledUnassignedPrintStillWaitsForFilamentCheckAfterRestart`.

### FB-04 — Makara sorusu yalnız gerektiğinde sorulur

22 Kasım 2026 kullanıcı kararı, 23 Ekim'deki "her baskı sonunda Bitti/Bitmedi ve renk sorulsun" kararının yerini alır: her baskıdan sonra filament sorusu sorulmaz. Uygulama makaranın kalan gramını tutar ve baskı bitince dilimdeki gramı düşer; yazıcı makaranın bittiğini bildirirse makara biter (kit FI-07, FI-08).

Soru yalnız makara bilinmiyorsa (yazıcı bildirmedi ya da birden çok makara uyuyor) ya da kalan 50 g'ın altına düştüyse açılır. Açılan kontrolde Bitti/Bitmedi istenir; bilinmeyen renk tamamlanır, kayıtlı renk dolu gelir ve düzeltilebilir. "Kapat" ve "Sonra" aynı kalır (FB-05, FB-02). Gram takibinden önce kalmış bekleyen kontroller yanıtlanabilir kalır. Bu zorunluluk beğeni formuna taşınmaz.

**Gerekçe:** tek makaralı A1'de makara ve gram baskıdan bellidir; her baskıdan sonra sorulan soru kullanıcıya yük oluyordu. Soru, uygulamanın bilemediği durumda anlamlıdır.

Kontrol ekranı makara listesi açmaz: A1'de tek dış makara vardır; yazıcının iş başında bildirdiği makara yazılı gösterilir, aday seçici yalnız bildirilen profil birden çok makaraya uyuyorsa ya da bilinmiyorsa çıkar (kit FI-05).
Yanıt `RecordData.answerCheck` ile iş ve makaralar tek yazımda kayıtlara gider.
Makara, baskının işteki tablasına yazılır (`PrintJob.build_plate`); dosyadaki tabla numarası ayrı kaynaktan hazırlanan tablada
işteki numarayla aynı değildir.
Sorumlu semboller: `AppModel.record`, `AppModel.slicedGrams`, `AppRouter.show` (`printFinished`), `SpoolFormFields`, `SpoolFormModel.setRemaining`, `FilamentCheckDraft.isComplete`, `FilamentCheckFields`, `SpoolCheckPlan`, `FilamentCheckViewModel.saveFilaments`, `RecordData.answerCheck`; kit `FilamentRules.answer`.
Kabul: `AppRouterTests.testFinishedPrintWithClosedFilamentCheckAsksOnlyReview`, `SpoolFormModelTests.testNewSpoolStartsFullAndWeighedRemainingClearsApproximate`, `FilamentCheckDraftTests.testOldRecordsWithoutStatusRemainReadable`, `FilamentCheckDraftTests.testKnownColorIsPrefilledButStatusMustBeAnsweredEveryTime`, `SpoolCheckPlanTests`, `ReviewViewModelTests.testReportedSpoolIsPreselectedAndAnswerBindsItToTheJob`; kit `FilamentLifecycleTests.testMissingColorIsRequiredEvenWhenSpoolIsEmptyAndNothingIsWrittenPartially`.

### FB-05 — Kontrol hangi baskıyı sorduğunu söyler; hatırlanmayan baskı kapatılır

22 Kasım 2026 kullanıcı bildirimi: açılışta çıkan kontrol hangi baskıyı sorduğunu söylemiyordu; kullanıcı baskıyı ve makarayı hatırlamıyor, "Sonra" dediği için pencere her açılışta geri geliyor ve yanlış veri girmek istemiyor. Ölçüm (bulut `jobs`, aynı gün): kontrol bekleyen üç bitmiş baskı vardı, üçünde de yazıcı makara bildirmemiş ve makara bağlanmamıştı; açılışta en yenisi sorulur: `ergonomic_cable_winder` V2, 24 Ekim 2026 11:40–13:20. Diğerleri aynı projenin V1'i (23 Ekim 22:37 – 24 Ekim 02:11) ve `retractable_cable_organizer_with_stop_2` (23 Ekim 17:58–19:58).

Kontrol sorduğu baskının model adını, sürümünü, tablasını, başlama ve bitiş tarih-saatini ve sonucunu (Bitti, Yarıda kaldı, İptal) gösterir; ayrıca dilimdeki plakanın küçük görüntüsünü ve yuvalarını (renk, tür, gram) gösterir. Baskının dosyadaki plakası gönderimde makarayla birlikte yazılır; yazılmamışsa yalnız tek plakalı dosyada bellidir. Tabla numarası dosyanın plakası sayılmaz (FB-04'teki ayrım), bu durumda görüntü yerine "plakası bilinmiyor" yazılır.

"Kapat" hatırlamıyorum demektir ve kalıcıdır: baskı bir daha sorulmaz, makarası bilinmiyor olarak kalır, hiçbir makaraya Bitti/Bitmedi yazılmaz (kit FI-06). Karar iş kaydına yazılır; aynı baskı yeniden sorulmaz. "Sonra" bugünkü gibi yalnız erteler (FB-02, FB-03).

**Gerekçe:** baskıyı tanımadan verilen yanıt stok kaydını bozar; tanınmayan baskının tek çıkışı "Sonra" olunca soru hiç bitmez.

Sorumlu semboller: `CheckedPrint`, `CheckedPrintRows`, `DismissCheckNote`, `FilamentCheckViewModel.loadFilaments`, `FilamentCheckViewModel.dismissCheck`, `RecordData.dismissCheck`; kit `FilamentRules.dismiss`.
Kabul: `FilamentCheckViewModelTests` (bilgi alanları, tek plakalı dosya kuralı, Sonra'nın yazmadığı, kapatılanın yeniden sorulmadığı, reddedilen yazım); kit `FilamentLifecycleTests.testDismissedUnassignedCheckBindsNoSpoolAndIsNotAskedAgain`, `testDismissedSentSpoolIsReleasedWithoutAnAnswer`.

## Teknik kararlar ve nedenleri

- **D-01:** `FilamentCheckViewModel.loadFilaments` iş ve makaraları `RecordData`'nın dinlediği listelerden okur; arşivdeki başka bir işlem (`busy`) bu sorunun okunmasını engellememelidir. Kayıtlar okunmamışsa boş form yerine nedeni gösterilir (`testCheckNeedsTheRecordsBeforeItIsDrawn`). Gerçek pencere denemesinde başlıktan ibaret boş form görüldü. Hata/yeniden deneme ve yükleniyor durumu, sessiz boş formu önlemek içindir. Kabul: `ReviewViewModelTests.testFilamentReadStillLoadsWhileAnotherOperationIsBusy`.
- **D-02:** `ContentView.body` her sheet içeriğini `AppSheet.id` ile ayırır; birbirini izleyen formlar eski görünüm/yükleme yaşam döngüsünü paylaşmamalıdır. Sonraki pencere `onDismiss` sonrasında açılır; açık başka pencere kesilmez. Kabul: `AppRouterTests.testFinishedPrintWaitsForExistingSheetInsteadOfInterruptingIt` ve gerçek arayüzde aşağıdaki geçiş.

## Doğrulama ve bakım

23 Ekim 2026 gerçek arayüz kabulü: yeni uygulama sürecinde son eSUN PETG kontrolü alanlarıyla otomatik açıldı. Kontrol ertelendi; son baskının Beğendin mi? penceresi elle açılıp Sonra seçildi; eSUN PETG'nin durum ve renk alanları otomatik göründü. Agent yanıt kaydetmedi. Bu gözlem sonraki sürümler için otomatik doğrulama sayılmaz.

Bakım tetikleyicisi: FB/D kimliklerini referanslayan kod, test veya bu ürün kararları değişirse bu belge aynı değişiklikte gözden geçirilir. Kaynak otoritesi yukarıdaki kullanıcı kararlarıdır; testlerin geçmesi tek başına pencerenin görünür olduğunu kanıtlamaz. Kod referansları ve test adları satır numarasıyla değiştirilmez.
