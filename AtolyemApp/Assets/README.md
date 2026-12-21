# Atölyem görsel varlıkları

Özgün ikon yerleşik ImageGen aracıyla üretildi. Kaynak görsel `atolyem_icon_master.png`; macOS simgesi `AppIcon.icns`; uygulama içi marka görseli `BrandMark.png`.

Üretim promptu: Create one polished macOS app icon for Atölyem, a personal 3D printing workshop and version archive. Square 1024x1024 composition. Deep graphite rounded-square tile with appropriate transparent outer corners; centered sculptural bright emerald green abstract A formed by precisely stacked 3D printed filament layers, subtle lime edge highlights, a tiny integrated warm ivory nozzle-shaped negative space at top suggesting fabrication. Premium restrained native Mac utility aesthetic, tactile satin material, very subtle depth and soft shadow, bold simple silhouette legible at 32px. No text, no letters besides the abstract architectural A, no logos, no watermark, no surrounding scene. Tile occupies 86% of canvas with consistent transparent margins. Deliver final icon artwork only.

`scripts/package_icon.py` kaynak görseli 16–1024 piksel standart macOS boyutlarına dönüştürür ve ICNS paketler. `scripts/bundle_resources.py` ICNS ve uygulama içi PNG'yi uygulamanın Resources klasörüne ekler. Görseller yereldir; görüntülenmeleri internet erişimi gerektirmez.
