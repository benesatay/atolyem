# Güvenlik denetimi — Atölyem bölgeleri

Denetim yöntemi bakımcının güvenlik denetimi aracındadır; bu belge yalnız Atölyem'in bölgelerini, rapor yerini ve temiz
bulunanları taşır. Denetim `atolyem` ve `atolyem-kit` reposunu birlikte kapsar; yollar `AtolyemApp/` (uygulama) ve
`../atolyem-kit/Sources/AtolyemKit/` (kit) köklerine göredir.

## Bölgeler (dört avcı)

| Bölge | Girdi ve sınır | Başlıca yerler |
|---|---|---|
| Kayıtlar | Kayıt dosyasından okunan kayıt güvenilmez girdidir; eksik ya da bozuk dosya reddedilir | `RecordData`, `LocalRecordStore`, `StoredFilament`, kayıt yedeği (`ArchiveStore+Backup`) |
| MCP ajan | Ajanın araç parametreleri ve sokete bağlanan süreç | `AgentCommands`, `AgentTools`, `AgentResults`, `AgentSocketServer`, `AgentHost`, `PrintControlModel` |
| 3MF ve arşiv | Dışarıdan gelen 3MF/ZIP, arşiv içi yol ve silme | kit `ZipArchive`, `ThreeMF*`, `ArchiveStore*`, `ArchiveFiles`, `Preparation*`, `StudioOverrides`, `DownloadedModelFinder`, `MakerWorldCatalog` |
| Yazıcı ve sır | Erişim kodu, IP, seri, sertifika pin'i, yazıcıya giden komut kümesi | `Shared/Secrets`, kit `FTPSClient`, `PrinterMonitor`, `PrinterTrust`, `PrinterProtocolValues`, `ConnectionViewModel` |

Keşif girdisi: `docs/ajan-erisimi.md`, `docs/kayitlar.md`, `docs/guvenlik-sinirlari.md`, `docs/mimari.md` ve
`docs/memory-bank/print-delivery.md` (PD kuralları).

## Rapor

Rapor repo dışına yazılır: `<çalışma klasörü>/denetim-raporu-<YYYY-MM-DD>.md` (repoların yan yana durduğu klasör). Önceki rapor yeni raporla karşılaştırılır
(kapanan, açık kalan, yeni).

## Temiz bulunanlar (karşılaştırma tabanı)

Gizli değerler (erişim kodu, IP, seri no, `device_key`) kayıt dosyasına, loga, arşive ve ajan çıktısına yazılmıyor; TLS pin'li;
yazıcıya giden komut kümesi kapalı; uygulama kayıtları ağa göndermez. Yeni denetim bunların hâlâ
doğru olduğunu yeniden izler; bir değişiklik bu listeyi bozuyorsa bulgu olur.
