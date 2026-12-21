# Baskıya giden filament ayarları

Karar kaynağı: kullanıcı, baskıya giden her ayarın kullanılan makaraya göre yapılmasını ve denetlenmesini istedi (A-24). Üretici aralığı makara kaydında durur; aralık dışı sıcaklık engeldir, aralık kayıtlı değilse uyarıdır. Kalibrasyon değerleri (flow ratio, pressure advance, max volumetric) bu kuralların kapsamında değildir.

Denetim `AtolyemKit`'teki `SlicedFilaments` tipindedir (kit sembolleri ve testleri kit reposunun `docs/memory-bank/filament-settings.md`'sinde): dilimlenmiş 3MF'in `project_settings.config`'inden yuva başına `filament_settings_id`, `filament_ids`, `filament_type`, `nozzle_temperature`, `nozzle_temperature_initial_layer`; plaka G-code'undan `curr_bed_type` ve ilk `M140` okunur. Bulgu `blocking` ya da `warning`'dir.

## FS-01 — Profil makaraya aittir

TPU Flex 98A, TPU ailesindedir. Porima TPU Flex 98A için yalnız makara ve profil kimlikleri GFU99 olduğunda Generic TPU @BBL A1 de kabul edilir. Diğer eşleşmelerde yuvanın profil adı (` @`'den önceki kısım) makaranın marka ve malzemesiyle aynıdır; profilin `filament_id`'si makaranın `profile` alanıyla aynıdır. Makarada kimlik yoksa yalnız ad denetlenir. Hazırlıkta seçenekler bu iki koşulla süzülür; elle verilen uymayan profil dilimlemeden önce reddedilir.

Gerekçe: Smart PLA, PLA ve xPLA kullanıcı profillerinin üçü de `GFL99`'dan türer; kimlik tek başına Smart PLA'yı Generic PLA'dan ayırmaz, ad tek başına başka profilden türeyen kullanıcı profilini yakalamaz.
Semboller: `SlicedFilaments.profileMatches`, `Preparation.validateAssignments`, `PreparationService.prepare`, `PreparationViewModel.profileNames`.
Kabul: kit belgesindeki `SlicedFilamentsTests` testleri; `PreparationViewModelTests.testSmartPLASpoolRefusesGenericPLAAndPETGProfilesAndOutOfRangeTemperatures`.

## FS-02 — Dilimlenen dosya atanan profili taşır

Dilimlemeden sonra her yuvanın `filament_settings_id`'si reçetede atanan profile eşittir; değilse sürüm arşive yazılmaz.

Gerekçe: Studio'ya verilen profil dosyası ile çıkan 3MF'teki profil ayrışırsa baskı, kullanıcının seçmediği ayarlarla gider.
Sembol: `Preparation.run`.
Kabul: kit belgesindeki `SlicedFilamentsTests` testleri.

## FS-03 — Sıcaklıklar makaranın üretici aralığındadır

Nozul ve ilk katman nozulu makaranın nozul aralığında, ilk `M140` tabla aralığındadır; dışındaysa engeldir. Makarada aralık yoksa ya da plaka tipi okunamazsa uyarıdır. Aralık ürünündür ve `filament_products` kaydında durur (FG-03); uygulama makarayı ürünün aralığıyla okur (`StoredFilament.spool(products:)`), ürün seçilince formda aynı ürünün aralığı gelir, formda değişen aralık ürüne yazılır.

Gerekçe: Studio profili üreticinin sınırını bilmez; yanlış profil ya da elle değiştirilmiş sıcaklık ancak üretici aralığıyla karşılaştırılınca yakalanır.
Semboller: `FilamentLimits`, `SlicedFilaments.findings`, `FilamentProduct`, `RecordData.filaments`, `SpoolFormModel.selectProduct`.
Kabul: kit belgesindeki `SlicedFilamentsTests` testleri; `SpoolFormModelTests.testProductSelectionCopiesMakerLimits`; `ImportVersionViewModelTests.testSlicedFileThatFitsNoSpoolIsNotImported`.

## FS-07 — A1 sınırları ve üretici doğrulaması

Bambu A1'in nozul tavanı 300 °C'dir (`FilamentLimits.a1NozzleCeiling`): üretici aralığı bunu aşamaz ve dosyadaki nozul ya da ilk katman nozulu tavanı aşıyorsa makaranın aralığı geniş olsa da engeldir. Reçeteli sürümde makaralar hazırlıkta doğrulanmıştır; plakanın sıcaklıkları gönderimde reçetedeki makaranın aralığına ve tavana karşı yeniden denetlenir (`PrintControlModel.filamentBlocker`) ve Yazdır sayfası nozul ile tabla sıcaklıklarını gösterir.

`update_filament` ve `add_filament` Porima TPU Flex 98A için eksik sınırları ancak kayıt veya istekte resmi ürün bağlantısı varsa, Mac uygulaması sayfada ürün adını ve iki aralığı birebir doğrularsa ve tabla 100 °C sınırını aşmazsa doğrudan tamamlar. Kayıtlı kaynakla yalnızca eksik aralıkları tamamlayan `update_filament` isteği iki erişim onayını da açmadan ayrı yazım yolunda sonuçlanır. Doğrulama başarısızsa hata döner ve yazılmaz. Profil, kaynak veya başka alan içeren güncellemeler ile mevcut sınırı değiştiren güncellemeler iki erişim onayı gerektirir. Genel yazım yolunda doğrulanamayan geçerli aralık isteği Filamentlerim ekranında onaya sunulur. Diğer alanlar hemen yazılır.

Gerekçe: aralık gönderimdeki sıcaklık denetiminin ölçüsüdür; ajan onu genişletirse denetim kendi kendini aşar.
Semboller: `FilamentLimits.a1NozzleCeiling`, `SlicedFilaments.temperatureFindings`, `PrintControlModel.recipeTemperatureBlocker`, `FilamentsViewModel.propose`.
Kabul: `testOnlyVerifiedMissingLimitsSkipBothSocketPrompts`, `testVerifiedFlexFillsExistingSpoolWithoutDuplication`, `testVerifiedNewFlexAndConflictingRange`, `testSourceAloneCannotAuthorizeFlex`, `testNozzleCeilingBlocksEvenWhenTheMakerRangeAllowsIt` (kit); `PrintControlModelTests.testPreparedVersionRechecksTemperaturesAgainstTheRecipeSpoolAtSend`; `AgentCommandsTests.testUpdateFilamentWritesTheProfileAndProductAndHoldsTheRangeForApproval`, `testUpdateFilamentRefusesARangeAboveTheA1Ceiling`, `testAddFilamentOfANewProductHoldsTheRangeForApproval`, `testAddFilamentRefusesMissingFieldsAndWritesNothing`.

## FS-04 — İçe aktarılan dosyaya uyan bir makara vardır

Dışarıda dilimlenip eklenen sürümde plakanın her kullanılan yuvası için FS-01 ve FS-03'ten engelsiz geçen kullanılabilir bir makara olmalıdır; yoksa sürüm eklenmez. Ekran ve `import_version` aynı denetimden geçer; uyarılar ajan yanıtında `filamentWarnings`'tir.

Sembol: `ImportVersionViewModel.checkFilaments`.
Kabul: `ImportVersionViewModelTests.testSlicedFileThatFitsNoSpoolIsNotImported`.

## FS-05 — Reçetesiz sürümde uymayan plaka gönderilmez

Yazdır sayfası reçetesiz sürümde yalnız plakanın yuva ayarlarına engelsiz uyan makaraları sunar. Uyan makara yoksa ya da dosyanın filament ayarları okunamazsa neden gösterilir ve gönderim durur.

Sembol: `PrintControlModel.filamentBlocker`.
Kabul: `PrintControlModelTests.testImportedVersionOffersOnlyMatchingSpoolsAndBlocksAPlateNoSpoolFits`.

## FS-06 — Yazıcıdaki makara farklıysa teyit istenir

Yazıcının bildirdiği harici makaranın (`vt_tray`) `tray_info_idx`'i ya da malzeme ailesi plakanın hiçbir yuvasıyla tutmuyorsa Yazdır sayfası farkı gösterir ve ayrıca teyit ister. Engel değildir: yazıcıya girilen makara bilgisi baskı sıcaklığını belirlemez, G-code belirler.

Sembol: `PrintControlModel.trayMismatch`.
Kabul: `PrintControlModelTests.testPrinterSpoolThatDiffersFromTheFileNeedsAcknowledgement`.
