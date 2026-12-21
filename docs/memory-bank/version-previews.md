# Sürüm görselleri — A-13

24 Ekim 2026 kullanıcı isteği: Sürümler satırında modeli tanımaya yarayan küçük görsel; bulunamazsa sade placeholder. Kurulu uygulama, baskı ve canlı arşiv değiştirilmez.

## Kararlar ve gerekçeler

- Sürüm dosyasının görseli, aynı modelin genel kapağından daha doğrudan kanıttır. `VersionRowViewModel.loadPreview` önce kitin `ArchiveStore.versionPreview` API'sini kullanır. Dosya yolu veya proje adından model tahmini yapılmaz.
- `ThreeMF.preview` genel thumbnail'ı, yoksa yalnız tek tablalı dosyanın görselini seçer. Birden çok tablalı dosyada ilk tabla tüm sürümü temsil etmeyebilir; rastgele tabla seçilmez. Orijinal dosya, sonra dilimlenmiş dosya denenir.
- Yedek kapak yalnız sürümün açık MakerWorld kaynak bağlantısındaki sayısal kimlikle istenir (`ExternalLinks.makerWorldModelID`). Katalogdaki benzer başlıklar, proje adı ve dosya adı eşleme kanıtı değildir.
- `CoverLoader` ve `AppImage` Shared alanındadır. Yerel görsel 160 piksele indirilip bir kez `CGImage` olarak çözülür, `AppImage` her çizimde yeniden çözmez; `VersionPreviewLoader` 16 MB maliyet sınırı ve eşzamanlı istek birleştirmesi uygular. Okuma ana aktör dışında; hata satır eylemlerini engellemez. Yükleme ve hata aynı sabit boyutlu cube placeholder'ı kullanır.

## Doğrulama sözleşmesi

`VersionRowViewModelTests` yerel önceliği, tek yüklemeyi ve kaynak kimliğini; `VersionPreviewLoaderTests` küçük görsel önbelleği ile bozuk veri tekrarını; `RecordSnapshotTests` kayıt alan sınırı ve eski belge uyumunu sabitler. Kit güvenlik testleri kendi memory bank'indedir.

Gerçek veri kontrolü sürüm klasörlerinin `version.json`'ı ve ayrı salt okunur 3MF denemesiyle yapılır. Canlı `ArchiveStore` açılmaz (başlatıcısı `.atolyem/`'e izin ve `.gitignore` yazar). 24 Ekim kontrolü: 8 kayıttan 6’sının dosyasında uygun gömülü görsel okundu. Bir kaydın dosyası bulunamadı; bir kayıtta çok tabla ve kaynak yoktu. İki gerçek önizleme ayrıca görsel olarak incelendi; koyu saydam model için `VersionThumbnail` açık zemin kullanır. Bu kontrol tam ekran UI doğrulaması değildir.

Ağdaki MakerWorld yanıtları ve fiziksel cihazda görünüm otomatik testlerde taklit edilmez; bunlar ayrıca doğrulanmadıkça başarı iddiası kurulmaz.

Değişiklik tetikleyicisi: burada anılan semboller, kaynak önceliği veya kayıt alanları değiştiğinde bu kararlar ve kabul testleri aynı PR'da güncellenir. A-13 epic dalından ayrılmıştır; A-11/A-12'nin filament değişikliklerine bağımlı değildir, kit A-13 API'sini gerektirir.

## 24 Ekim doğrulama sonucu

Mac 134, iPhone Simulator (ad-hoc imzalı) 57 test geçti. İmzasız iPhone koşusunda mevcut Anahtar Zinciri testleri -34018 verdi; imzalı tam tekrar temiz. `pbxproj_check.py` tüm sayaçlarda sıfır; mimari denetimde yalnız `docs/mimari.md` içinde kayıtlı dört eski çoklu tip dosyası var. Tam ekran ve fiziksel iPhone üzerinde görsel doğrulama yapılmadı; ağdaki kapakların erişilebilirliği garanti edilmez.
