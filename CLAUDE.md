# Atölyem

SwiftUI macOS uygulaması: `AtolyemApp/` (`Atolyem.xcodeproj`). Kaynaklar `App/` ve `Shared/`'da; testler `AppTests/`,
test yardımcıları `SharedTests/`'tedir.
Script'ler (`scripts/`), ikonlar (`Assets/`) ve test 3MF'leri (`TestFixtures/`) buradadır. Uygulama
paketinde Python yoktur.

Arşiv, katalog, modeller, `ExternalLinks` ve yazıcı istemcisi ayrı repodaki `AtolyemKit` paketindedir (GitHub
`atolyem-kit`). Xcode projesi onu sürüm etiketinden alır; kit bu reponun yanında klonluysa `verify.py` kiti yandaki
klasörden derleyen çalışma alanını üretir (`docs/build-ve-teslim.md`). Kit'in katman ve güvenlik kuralları kendi `CLAUDE.md`'sindedir;
kit'e dokunan bir değişiklik iki repoda ayrı commit'lenir.

## Build ve test

`Atolyem` şeması uygulamayı derler; base'in simulator destination adımı bu repoda uygulanmaz.

```bash
python3 AtolyemApp/scripts/verify.py          # diff'in dokunduğu takımlar
python3 AtolyemApp/scripts/verify.py --all    # uygulama (AppTests), kit (swift test), ham veri; merge öncesi
```

Takımların komutları `verify.py`'dedir; Xcode takımları base `xcode_run.py` ile koşar. `--all` yeşilse uygulama ve kit
ağacının hash'i git dizinindeki `tests-green` damgasına yazılır; `ship.py merge` damga bu ağaçla eşleşmezse durur.

## Kurallar

Her iş türünde (kod, baskı hazırlama, düzenleme, hata ayıklama) geçerli kalanlar aşağıdadır; konu ayrıntısı
`docs/`'tadır ve ilgili işe başlamadan önce okunur. Bu dosya 8.000 baytı geçmez (base `CLAUDE.md` *Başlangıç
Dosyalarının Bütçesi*).

- `main`'e doğrudan commit atılmaz; her iş kendi `feature/A-<n>` branch'inde yapılır ve PR ile girer
  (`python3 AtolyemApp/scripts/ship.py start|pr|merge`).
- Erişim kodu yalnız Anahtar Zinciri'nde tutulur (`Secrets`); UserDefaults'a, arşive, log'a ve süreç
  argümanına yazılmaz. Kayıt dosyasına erişim kodu, yazıcı IP'si, seri numarası, `device_key` ve dosya yolu yazılmaz.
- Testler gerçek yazıcıya bağlanmaz; testlerin host uygulaması gerçek arşivi ve kayıt dosyasını açmaz.
- Uygulama yazıcıya ve arşive yalnız `AtolyemKit`'in public API'si üzerinden gider.
- `prepare_run`'dan ya da dışarıda dilimlenip `import_version` ile eklenen sürümden önce `model-uyarlama` skill'inin
  *Baskı öncesi inceleme*'si yapılır ve raporlanır.

## İşe başlamadan önce oku

| İş | Oku |
|---|---|
| Branch açmak, commit sonrası push/PR/merge, kurulu paketi yenilemek, ikon/veri kaynağı, `bundle_resources` | `docs/build-ve-teslim.md` |
| Ekran, view model, coordinator, kayıt katmanı, test altyapısı | `docs/katmanlar.md` |
| Kayıt dosyası, koleksiyonları ve yedeği | `docs/kayitlar.md` |
| Ajan (MCP) aracı, baskı hazırlama, yazıcıya gönderim | `docs/ajan-erisimi.md` |
| İnternet isteği, MakerWorld, arşiv/3MF/yazıcı istemcisi sınırları | `docs/guvenlik-sinirlari.md` |
| İş kuralı (filament, baskı, katalog, ürün verisi) | `docs/memory-bank/README.md`; kodda `// İş kuralı: docs/memory-bank/... (kural kimliği).` tek satır referans, davranış değişirse belge aynı değişiklikte güncellenir |

Bu tablonun her satırı `.claude/rule_gate.json`'da tetikleyicisiyle yazılıdır; belge Read ile açılmadan ilgili araç
çağrısı reddedilir. Tabloya satır eklenince kapıya da kural eklenir (`precommit_scan.py` tutarsızlığı durdurur).

Yorumlar için base `~/.claude/standards/code-comment-standard.md` geçerlidir. Aşağıdaki yollar `AtolyemApp/`
klasörüne göredir.
