# Plaka önizlemesi — A-54

22 Kasım 2026 kullanıcı isteği: gönderilecek plakaları Bambu Studio'da açmadan Atölyem'de görmek ("baskıya gidecek olan şeyi görmek istiyorum"). Kit'teki okuma kuralları kit reposunun `docs/memory-bank/version-previews.md` *Plaka önizlemesi* bölümündedir.

## Plaka görüntüsü

- Yazdır sayfası ve sürüm ayrıntısı (Sürümler > ⋯ > Modeli ve plakaları göster) her plakayı Studio'nun dilimde çizdiği `plate_<n>.png` ile, adı, süresi, gramı ve yuvalarıyla (renk, malzeme, gram) gösterir (`PlateGalleryViewModel`). Yazdır sayfasında gönderilecek plaka vurgulanır ve karta dokunmak plakayı seçer (`PrintControlModel.selectPlate`).
- Bu görüntü yalnız modeli gösterir; destek, brim ve dolgu görünmez. Basılacak olanın kanıtı katman önizlemesidir.

## Katman önizlemesi

- Seçili plakanın G-code'u kit `ThreeMF.toolpath` ile akış halinde okunur ve Metal ile 3B çizilir: tür başına renk (duvar, dolgu, destek, brim, köprü…), en üst katman kaydırıcısı, "Yalnız bu katman" ve türleri gizleyen açıklama (`ToolpathPreviewViewModel`, `ToolpathRenderer`). Yazdır sayfasında G-code büyük olduğundan önizleme kullanıcı açınca okunur; plaka değişince önceki okuma iptal edilir.
- Ölçüm (2026-11-22, Release, zürafa lamba V6; plaka 1 G-code'u 126 MB): plaka 1 0,86 sn'de 4,8 M nokta, 29 MB; sürecin en yüksek belleği 73 MB. Plaka 3 (61 MB) 0,44 sn, 13 MB. Debug derlemede plaka 1 ~16 sn sürer.
- Teknik seçim, plaka 1'in tamamı 1600 × 1000 ekran dışında çizilerek ölçüldü (GPU kare süresi, medyan):

  | Yol | Kare | Ek bellek | Not |
  |---|---|---|---|
  | Metal, parça başına 6 köşe, 4× MSAA | 22,4 ms | 28 MB | Seçilen |
  | Metal, örneklemeli (instanced) 4 köşe | 27,3 ms | 28 MB | |
  | SceneKit, `.line` ilkeli | 4,2 ms | 313 MB | 1 piksel çizgi, genişlik ve gölge yok |
  | RealityKit | ölçülmedi | ~640 MB (hesap) | yalnız üçgen ağı: parça başına 4 köşe × 28 B + 6 indis |

  SceneKit ve RealityKit genişlikli çizgiyi üçgenle kurmak zorunda; nokta başına bellek 6 bayttan 100+ bayta çıkar. Metal'de çizgi ekrana dönük, kesiti elips (genişlik × katman yüksekliği) olan bir şerittir ve tüp gibi gölgelenir; ekran yalnız görünüm değişince çizilir. 0,05 mm seyreltme noktaları yalnız %16 azalttığı için uygulanmadı.
- Gölgelendirici çalışırken derlenir (`ToolpathShaders.source`): `.metal` dosyası Xcode'un ayrı indirilen Metal araç zincirini gerektirir; bu makinede yoktu ve her derleme ortamına ek kurulum yükleyecekti.

## Süren baskı (A-56)

- Genel bakış, yazıcı RUNNING ya da PAUSE bildirirken süren baskının plakasını aynı katman önizlemesiyle gösterir (`LivePrintCardViewModel`); baskı yoksa bölüm yoktur.
- Basılan iş, sürüme bağlı ve en son başlamış süren iştir (`RunningPrint.job`, `PrintJob.version_id`); plaka, işin makaralarının ayrıldığı dilim plakasıdır (`JobFilament.plate`). Makarası olmayan işte plaka yalnız sürüm tek plakalıysa bulunur; çok plakalı sürümde tahmin edilmez, bölüm gösterilmez. Yazıcının raporu plaka numarası taşımaz.
- Görünüm yazıcının bildirdiği katmana (`layer_num`) kadar çizilir ve katman değişince güncellenir. Rapor saniyede birkaç kez gelir, katman dakikada birkaç kez değişir; yalnız katman değişince yeni kare çizilir (bir kare plaka 1'de ~22 ms), ek aralık gerekmez.
- Kaydırıcıyla veya adım düğmeleriyle başka bir katman seçilince önizleme seçilen katmanda kalır. “Canlıya dön” yalnız seçim yazıcının katmanından farklıyken görünür. Düğmeyle veya katmanlar yeniden eşleşince takip sürer.
- Kamera modelin kutusunu kare oranına göre sığdırır (`ToolpathCamera(fitting:aspect:)`); süren baskıda ve ajanın katmanlı görüntüsünde kutunun yüksekliği çizilen en üst katmandır (`ToolpathRenderer.fitsDrawnLayers`), basılmamış üst kısım boş kalmaz. Önceki küre sığdırma V6 plaka 3 katman 348'i 1200 × 800 karenin ortadaki üçte birinde bırakıyordu; yenisiyle katman 352 karenin yüksekliğini dolduruyor (2026-11-22, gerçek dosyadan ekran dışı çizim).

- Önizlemenin altında sürüm adı, plakanın filamentleri (yuva, tür, makara, gram), toplam/harcanan/kalan gram ve dilimleyicinin süre tahmini durur; başlık plakanın numarası ve adıdır. Değerler dilimlenmiş dosyanın `slice_info.config`'inden okunur (`ThreeMF.platePreviews`); okunamazsa yalnız sürüm adı ve işin makaraları gösterilir.
- Harcanan gram, plakanın toplam gramının yazıcının ilerleme yüzdesiyle (`mc_percent`) orantısıdır, tahmindir. Yüzde süre tahminine göredir; katman oranı alt katmanlar daha geniş olduğundan gerçeği daha kötü izler. G-code'un katman başına ekstrüzyonu okunmuyor.
- Yuvanın makarası sürümün hazırlık reçetesinin o yuvaya atadığı ve işe ayrılmış makaradır; reçetesiz sürümde yalnız tek yuva ve tek makara eşlenir, çok yuvada makara tahmin edilmez.
- Makara kaydı kalan gramı tutmaz; makaranın yetip yetmeyeceği gösterilmez.
- Katman, sıcaklıklar, yüzde ve kalan süre üstteki yazıcı kartındadır; tekrar edilmez. Kalan sürenin yanında tahmini bitiş saati durur (bugün değilse "yarın" ya da gün adı, `JobState.remainingText`).

## Ajan

- `preview_plates` plaka görüntülerini (PNG) ve özetini, `preview_toolpath` seçilen plakanın katman önizlemesini (JPEG, isteğe bağlı katman) MCP görsel içeriği olarak döner; ajan gönderimden önce destek ve brimi görebilir. Yanıtlarda dosya yolu yoktur (PD-05). Görseller soket mesaj sınırının dörtte üçüne kadar eklenir.


## Doğrulama

`PlateGalleryViewModelTests`, `LivePrintCardViewModelTests`, `RunningPrintTests`, `JobCardViewModelTests`, `ToolpathPreviewViewModelTests` (kamera sığdırma, renk tablosu, gölgelendiricinin derlenip çizdiği), `PlatesViewModelTests`, `PrintControlModelTests.testSendSheetShowsThePlatesAndSelectsOnlyAPlateOfTheFile`, `AgentCommandsTests` (`preview_plates`, `preview_toolpath`) ve `AgentSocketTests` sözleşmeyi sabitler. 22 Kasım: dalın Debug derlemesi gerçek arşivle açılıp V6'nın üç plakası `preview_plates`/`preview_toolpath` ile uygulamanın içinden çizildi; kartların yerleşimi aynı veriyle ekran dışı pencerede görüntülendi. Ekran kaydı izni olmadığından açık pencerenin ekran görüntüsü alınamadı.

Değişiklik tetikleyicisi: burada anılan semboller, araç adları ya da ölçülen sınırlar değişince belge aynı PR'da güncellenir.
