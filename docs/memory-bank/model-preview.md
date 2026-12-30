# Model önizlemesi — A-69

8 Aralık 2026 isteği: sürümün 3MF'indeki modelleri Bambu Studio'nun dilimlemeden önceki "Hazırla" görünümündeki gibi
Atölyem'de 3B görmek; yalnız modele bakmak için Studio'yu açmamak. Dilimlenmiş çıktının yol önizlemesi ve uygulamada model
düzenleme kapsam dışıdır. Okuma ve yerleşim kuralları kit reposunun `docs/memory-bank/version-previews.md` *Model önizlemesi*
bölümündedir (`ThreeMF.modelScene`).

## Görünüm

- Sürüm ayrıntısı (Sürümler > satırın küçük görseli ya da ⋯ > Modeli ve plakaları göster) açılınca seçili plakanın modeli
  gösterilir: parçalar tablaya yerleşmiş, filament rengiyle; sürükle döndür, ⌥/sağ tuş kaydır, kaydır/kıstır yakınlaş
  (`ModelPreviewViewModel`, `ModelRenderer`). Plaka galeriden seçilir; dilimlenmiş dosya yoksa plakalar modelin plakalarından
  seçilir (`PlatesViewModel.modelPlates`).
- Varsayılan görünüm Modeldir; "Katmanlar" seçilince dilimlenmiş G-code okunur (`PlatesViewModel.setMode`). G-code büyük
  olduğu için katmanlar istenmeden okunmaz.
- Sürümler'de seçili sürümün Model önizlemesinde ve ayrı plaka önizlemesinde en (X), derinlik (Y) ve yükseklik (Z) milimetre olarak
  gösterilir. Ölçüler ölçeklenmiş ve yerleştirilmiş model parçalarının ortak dış sınırından gelir. Tabla, G-code ve yardımcı
  hacimler ölçüye katılmaz. Model geometrisi yoksa satır gösterilmez (`ModelPlateScene.dimensionText`,
  `ModelPreviewViewModelTests.testDimensionsFollowTheSelectedPlateAndExcludeSupportVolumes`).
- Proje dosyası önce okunur; ağ yoksa (dışarıda dilimlenip `import_version` ile eklenen sürüm) dilimlenmiş dosyadaki ağ
  denenir (`ModelPreviewViewModel.scene`). Ajanın `prepare_run` ya da `import_version` ile eklediği sürüm ek adım olmadan
  görünür: okuma arşivdeki doğrulanmış dosyadan yapılır.
- Dosyada renk yoksa yuvalar yedek renklerle ayrılır (`ModelPlateScene.fallbackColors`); boyama (`paint_color`) okunmaz,
  parça yuvanın rengiyle çizilir.

## Çizici

- Parça başına bir köşe ve bir indis tamponu, tek indisli çizim; normal ağda olmadığından gölgelendirici ekran türevlerinden
  çıkarır (`ModelShaders`). Kamera ve fare hareketleri katman önizlemesiyle ortaktır (`ToolpathCamera`, `InteractiveMTKView`);
  kare yalnız görünüm değişince çizilir. Kamera tablayı ve parçaları içine alan kutuya oturur.
- Ölçüm (2026-12-08, Debug, gitar standı V6, 602 514 üçgen): tamponların kurulması 1,2 ms; 1600 × 1000 ekran dışı kare
  (4× MSAA, okuma dahil) medyan 11,5 ms. Dosyanın okunması ana iş parçacığı dışındadır (Release 0,64 sn, kit ölçümü).

Değişiklik tetikleyicisi: `ModelPreviewViewModel`, `ModelRenderer` ya da `PlatesViewModel.Mode` davranışı değişince bu belge
aynı değişiklikte güncellenir.
