# Build, paket ve teslim

Build paketine, ikon/veri kaynaklarına, branch açmaya, PR/merge'e ve kurulu paketi yenilemeye dokunmadan önce okunur.

- `Shared/` ve `SharedTests/` uygulama ve test hedefine derlenir.
- Uygulama hedefinin "Bundle Icons" Run Script fazı `/usr/bin/python3` ile `scripts/bundle_resources.py`'yi
  çalıştırır: ikonlar `Contents/Resources`'a gider; eski paketlerden kalan `python/`, `backend/`, `licenses/`,
  `filaments.json` ve `seed.json` silinir.
- Makaraların (`filaments`) ve ürünlerin üretici verisinin (`filament_products`: sıcaklık aralığı, kurutma, max hız, kaynak)
  tek kaynağı arşivin kayıt dosyasıdır (`docs/kayitlar.md`); pakette ve repoda kopyası tutulmaz. Ürün verisi uygulamadan ya da ajanın `update_filament`
  ve `add_filament` araçlarıyla güncellenir (memory bank FG-03, FS-03).
- Geri bildirimin (`feedback`) ve günlük önerilerin (`recommendations`) tek kaynağı da kayıt dosyasıdır. Model kataloğu
  (MakerWorld koleksiyonları) yalnız Mac'te, `~/Library/Application Support/Atolyem/catalog.json`'dadır; pakette, repoda
  ve arşivde tutulmaz, Koleksiyonlar ekranındaki Güncelle ile MakerWorld'den yenilenir (memory bank FG-05).
- Faz her build'de koşar (`alwaysOutOfDate`) ve `ENABLE_USER_SCRIPT_SANDBOXING = NO`'dur: önceki paketin kalıntısını
  silmesi gerekir.
- Şemanın test eylemi `ATOLYEM_ARCHIVE`'ı var olmayan bir yola verir; testler için açılan host uygulama
  gerçek arşivi açmaz. `TestFixtures` test paketine kopyalanır ve oradan okunur; host uygulama Masaüstü'ndeki kaynak
  klasörüne dokunup izin istemez.
- İmza `Config/Signing.xcconfig`'tedir: varsayılan ad-hoc imzadır, temiz klon geliştirici hesabı olmadan derlenir ve
  testleri koşar. Takım kimliği git'e girmeyen `Config/Signing.local.xcconfig`'e yazılır (`DEVELOPMENT_TEAM`,
  `CODE_SIGN_IDENTITY = Apple Development`). `.claude/worktrees/<ad>` iş kopyaları bu dosyayı ana kopyadan okur; yoksa
  derleme ad-hoc imzalanır ve macOS Masaüstü iznini her yeni derlemede yeniden sorar. Teslim aracı takım imzası olmayan paketi kurmaz: ajan köprüsü yeni paketi
  önceki uygulamanın imza koşuluna göre denetler (`docs/ajan-erisimi.md`).
- Xcode projesi `AtolyemKit`'i GitHub'daki `atolyem-kit` sürüm etiketinden alır (`0.1.x`); çözülen sürüm
  `Package.resolved`'dadır ve takip edilir. Kit yanında klonluysa `verify.py` ve teslim aracı git'e girmeyen
  `Atolyem.xcworkspace`'i üretir ve kiti yandaki klasörden derler; testler ve kurulu paket bu kitle çalışır. Kit'e
  dokunan işte kit dalının son commit'ine yeni sürüm etiketi verilip push edilir ve uygulama dalında `Package.resolved`
  o commit'e güncellenir; `ship.py merge` sabitlenen commit kit dalının son commit'i değilse durur. Kırıcı kit
  değişikliğinde küçük sürüm artar (`0.2.0`) ve projedeki en düşük sürüm de güncellenir.
- Doğrudan paket kurulumu kapalıdır. Teslim aracı ana dizinde test edilen uygulama ve kit ağaçlarını
  birleşen kaynakla karşılaştırır. Arşivden hazırlanan imzalı kopya kurulduktan sonra uygulamayı yeniden
  başlatır, imzayı ve çalıştırılabilir dosyanın özetini tekrar doğrular. Yarım kalan kurulum
  `ship.py resume` ile sürdürülür. Kök dizindeki dilimleyici çıktısı `result.json` kaynak değildir.
- `main`'e doğrudan commit atılmaz; bu repoda ve kit'te her iş kendi branch'inde yapılır ve `main`'e PR ile girer.
  Branch adı `feature/A-<n>`'dir; `n` iki repoda ortak sıradır: iki repoya dokunan iş aynı numarayı ikisinde de
  kullanır. Sıradaki numara iki reponun branch'lerindeki ve PR'larındaki en büyük numaranın bir fazlasıdır;
  `python3 AtolyemApp/scripts/ship.py start [--kit]` hesaplar ve `.claude/worktrees/A-<n>` worktree'sini açar. Aynı işin sonradan çıkan düzeltmesi yeni numara almaz; PR'ı merge edilmiş olsa da aynı
  branch `main`'le güncellenip orada yapılır ve yeni bir PR açılır.
- Atılan commit sorulmadan branch'e push edilir ve PR açık değilse aynı adımda açılır (`ship.py pr`). Merge'in koşulu
  base'tedir; kit'e dokunan işte iki reponun PR'ı birlikte merge edilir (`ship.py merge`). Crash düzeltmesinde doğrulanan senaryo, çöken akışın
  düzeltilmiş ikiliyle yeniden çalıştırılıp çökmemesidir.
- `~/.claude` base'i olmayan makinede `ship.py` push, PR ve merge'ü doğrudan `git` ve `gh` ile, `verify.py` testleri
  doğrudan `xcodebuild` ile koşar; base'in PR metni denetimi ve merge kapıları bu yolda yoktur. Kit yanında klonlu
  değilse kit takımı koşmaz, damga yalnız uygulama ağacını taşır ve `ship.py merge` durur.
- Uygulamanın ya da kit'in kodunu değiştiren bir PR `main`'e merge edilince kurulu paket sorulmadan yenilenir
  (yalnız `.md` değişen PR'da paket aynı kalır). Ana kopya ve kit birleştirme öncesinde temiz olmalıdır.
  İzole iş kopyası yerine ana çalışma dizininde özellik dalı kullanılmışsa birleştirme sonrası ana dala dönülür.
  `delivery-pending` kaydı yalnız doğrulama başarılı olunca kaldırılır.
- Çalışma klasörü (repoların yan yana klonlandığı üst klasör) üç ayrı repo taşır: bu uygulama reposu (`atolyem/`), kit (`atolyem-kit/`) ve
  uygulamanın yazdığı arşiv (`atolyem-arsiv/`, GitHub `atolyem-arsiv`). Arşivde `.atolyem/`, `backup/`, sürüm klasörleri ve proje
  klasörlerinin adları yalnız uygulama üzerinden değişir; yolların listesi arşivin `AGENTS.md`'sindedir.
