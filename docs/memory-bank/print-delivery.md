# Baskı paketi ve gönderim

## PD-02 — A1 cihaz metaverisi gönderimden önce doğrulanır

CLI başarı kodu, ZIP CRC ve G-code MD5 tek başına firmware uyumluluğu kanıtı değildir. Hazırlanan her plakanın model kimliği A1 (`N2S`) olmalıdır. Yalnız eksik kimlik, kullanılan makine profilinin A1 0.4 mm olduğu doğrulandığında tamamlanabilir; farklı bir cihaz kimliği dönüştürülmez. Studio'nun XML'i yeniden yazılmaz: yalnız boş `printer_model_id` değeri `N2S` olur, alan sayısı plakalardaki boş kimlik sayısını tutmazsa çıktı reddedilir. Model geometrisi, G-code, önizlemeler ve kaynak dosya bu işlemde değişmemelidir.

Gerekçe: Studio CLI çıktısında model kimliği boş kalır (Studio 02.08.02.61 CLI'sı A1 0.4 mm profiliyle ölçüldü; arayüzden dilimlenen dosyada `N2S` yazar); bilgisayarda okunabilen arşiv yazıcıya uygun olmayabilir. `A1OutputMetadata.normalize`, kit `ThreeMF.validateA1Printer` ve `A1OutputMetadataTests` (yalnız `Metadata/slice_info.config` değişir, diğer ZIP girdileri bayt bayt aynı kalır) bu sözleşmeyi korur.

## PD-03 — Yüklenen dosya bağımsız doğrulanır

Başlatma komutu yalnız SD karttan geri okunan dosyanın boyutu ve SHA-256'sı arşivde doğrulanan dosyayla eşleşirse gönderilir. İndirme, bulunamayan dosya veya özet farkı baskıyı başlatmamalı, gönderim rezervasyonunu bırakmalıdır. Salt okunur sürüm karşılaştırması yükleme veya başlatma yapmamalıdır.

Gerekçe: FTP aktarım sonu yanıtı tek başına cihazdaki baytların aynı olduğunu kanıtlamaz. `PrintControlModel.confirmSend`, `verifyStoredFile`, `PrintControlModelTests` ve kit `PrinterFileVerificationTests` sözleşmeyi sabitler. Karşılaştırma arşivdeki yerel dosyayla yapılır.

## PD-04 — Ret ile belirsiz onay ayrılır

Yazıcının kesin komut reddi rezervasyonu bırakır. Zaman aşımı veya bağlantı kopması işi başlatmış olabileceğinden rezervasyonu korur; otomatik yeniden deneme yapılmaz. Bilinen dosya parse reddi için kit PD-01 kuralındaki ayrı kullanıcı teyidi gerekir; gönderim formu açıldığında teyit sıfırlanır.

Gerekçe: sessiz tekrar çift baskı riski yaratır; kesin ret ise yeni denemeyi kilitlememelidir. `PrintControlModel.confirmSend`, `readinessConfirmed` ve onay kaybı / kesin ret testleri bu ayrımı korur.

## PD-05 — Ajan baskıyı başlatamaz

Ajan erişimi (Ayarlar > Ajan erişimi, varsayılanı kapalı) hazırlık, sürüm ekleme, durum okuma ve basılmamış kayıtların geri alınabilir temizliğini (kit PB-10) açar. Görüntüleme, arama, izinli sekmelere geçiş ve Yazdır sayfasını açma ek izin istemez. Arşivin projects dizinindeki bağlantısız 3MF incelemesi, ajanın incelediği modelin dilimlenip arşivlenmesi ve makara ekleme ek izin istemez. Mevcut projeye, aynı `projects/<tasarım>/work/` klasöründeki aynı adlı `.3mf` ve `.gcode.3mf` çifti bağlantısız ve `sameJob=true` ile ek onaysız aktarılır. Harici dosya veya bağlantı inceleme, diğer sürüm aktarımları, FS-07 kapsamındaki eksik sıcaklık tamamlama dışında mevcut makara değişiklikleri ve temizlik iki onay gerektirir. Üretici sıcaklık aralığı için FS-07 geçerlidir. Ajan Yazdır sayfasını açabilir ve sürümü eşleşen, gönderimi başlamamış Yazdır sayfasını kapatabilir. Etkin baskı sırasında ajan sayfayı kapatamaz. Tabla ve makara teyidi ile gönderim kullanıcının elindedir. Duraklat, devam ve durdur ajana açık değildir. Ajana dönen yanıtlar erişim kodu, IP, seri, `device_key`, özet ve dosya yolu taşımaz.

Gerekçe: yazıcıya giden her komut fiziksel sonuç doğurur ve tabladaki durumu yalnız kullanıcı görür. `AgentTools` araç listesini, `AgentCommands.requestPrint` açılışı ve `PrintControlModel.closePendingSend` kapatma sınırını, `AgentResult` yanıt alanlarını taşır; `AgentCommandsTests` (onay sayfası açılır, kanala yükleme ve komut gitmez; durum, inceleme, hazırlık ve önizleme yanıtlarının alan listesi sabittir; yerel dosya yolu yalnız girdidir, yanıta dosya adı girer) ve `AgentSocketTests` (araç listesi) sözleşmeyi sabitler.

## PD-06 — Silinen sürüm gönderilmez

Yazdır sayfasındaki sürüm silinirse (ajan temizliği, Sürümler ekranı, ya da proje silme) sayfa kapanır ve kullanıcıya sürümün silindiği söylenir. Gönderim sürerken sayfa kapanmaz; başlatma komutundan hemen önce sürüm kaydı yeniden denetlenir, kayıt yoksa komut gitmez ve gönderim rezervasyonu bırakılır. Liste kayıtlar okunurken eksik gelebileceğinden denetim yükleme bittikten sonra yapılır.

Gerekçe: silinen sürümün dosyası çöp kutusundadır; açık kalan sayfa o dosyayı gönderilebilir gösterir ve ajanın yeni sürüm için `request_print`'ini "Yazdır sayfası zaten açık" diye reddettirir (2026-12-06, ZTE modem askısı v09 temizlendikten sonra ölçüldü). `PrintControlModel` sürüm listesini dinler (`closeIfDeleted`) ve `confirmSend` başlatmadan önce denetler; `PrintControlModelTests` (silinen sürümün sayfası kapanır; yükleme sırasında silinen sürüme başlatma komutu gitmez) ve `AgentCommandsTests` (temizlikten sonra sayfa kapanır, yeni sürümün sayfası açılır) sözleşmeyi sabitler.

Bakım: adı geçen semboller veya gönderim sözleşmesi değiştiğinde belge, ilgili kit kuralları ve kabul testleri aynı değişiklikte güncellenir.
