import Foundation
import AtolyemKit

/// Ajanın görebildiği araçlar. Köprü bu listeyi uygulamaya sormadan verir; uygulama kapalıyken de ajan araçları görür.
/// Baskıyı başlatan, duraklatan ya da durduran bir araç yoktur: `request_print` yalnız Yazdır sayfasını açar.
enum AgentTools {
    static let openScreen = "open_screen"
    static let searchProjects = "search_projects"
    static let status = "status"
    static let printHistory = "print_history"
    static let historyLimit = 10
    static let listProjects = "list_projects"
    static let listVersions = "list_versions"
    static let cleanup = "cleanup"
    static let listFilaments = "list_filaments"
    static let addFilament = "add_filament"
    static let updateFilament = "update_filament"
    static let prepareInspect = "prepare_inspect"
    static let prepareRun = "prepare_run"
    static let importVersion = "import_version"
    static let requestPrint = "request_print"
    static let closePrintDialog = "close_print_dialog"
    static let previewPlates = "preview_plates"
    static let previewToolpath = "preview_toolpath"

    static var definitions: [[String: Any]] {
        [
            tool(openScreen, "Atölyem'de Sürümler veya Filamentlerim sekmesine geçer.",
                 ["screen": ["type": "string", "enum": ["versions", "filaments"]] as [String: Any]], required: ["screen"]),
            tool(searchProjects, "Adında aranan metin geçen ilk 20 projenin adını ve kimliğini getirir.",
                 ["query": string("Proje adının bir bölümü")], required: ["query"]),
            tool(status, "Yazıcının bağlantı ve iş durumu, Yazdır sayfasının durumu ve son baskılar. Ayrıntısı beklenen baskılar için `detailsPending` ve `print_history` kullanılır."),
            tool(printHistory, "Biten, yarıda kalan ve iptal edilen baskıları en yeniden başlayarak listeler. `attempts` içinde baskı sonucu, baskı ve iş değerlendirmeleri, kullanılan makaralar ve varsa yerel gözlemler yer alır. FINISH kalite onayı değildir. `nextOffset` varsa sonraki sayfanın `offset` değeridir.",
                 ["project": string("Proje kimliği"), "version": string("Sürüm kimliği"), "job": string("Baskı kimliği"),
                  "offset": ["type": "integer", "minimum": 0] as [String: Any],
                  "limit": ["type": "integer", "minimum": 1, "maximum": historyLimit] as [String: Any]]),
            tool(listProjects, "Arşivdeki projeler."),
            tool(listVersions, "Arşivdeki sürümler; proje verilirse yalnız o projenin. Kaynak bağlantısını ve hazırlık reçetesini (bağlantı, profil kimliği, plaka, makara ve profil atamaları) taşır.",
                 ["project": string("Proje kimliği")]),
            tool(cleanup, "Yazıcıya hiç gönderilmemiş sürümleri ve sürümü, baskısı, alt projesi kalmayan projeleri kullanıcı teyidiyle tek seferde siler; dosyalar ve kayıtları birlikte gider. Projeyle birlikte o çağrıdaki sürümleri de silinebilir. Gönderilmiş ya da basılmış bir sürüm ya da işi olan proje varsa hiçbiri silinmez, çağrı nedenleriyle reddedilir; bunları yalnız kullanıcı Sürümler ekranından siler. Temizlik 30 gün boyunca Sürümler ekranındaki \"Son temizlikler\" listesinden geri alınabilir. En fazla \(CleanupRules.itemLimit) kayıt.",
                 ["versions": array("Silinecek sürüm kimlikleri", items: type("string")), "projects": array("Silinecek proje kimlikleri", items: type("string"))]),
            tool(listFilaments, "Makaralar: kimlik, malzeme, renk, durum, Studio profili ve ürünün üretici verisi (nozul ve tabla aralığı °C, kurutma, max hacimsel hız, kaynak)."),
            tool(addFilament, "Kullanıcının taktığı yeni makarayı Filamentlerim ekranının kurallarıyla kayıtlara ekler; her çağrı yeni bir fiziksel makaradır. Marka ve malzeme var olan bir ürünse (büyük/küçük harf farkı gözetilmez) adı, Studio profili ve üretici verisi o üründen, renk üründe varsa renk kodu o renkten gelir. Ürünün makaralarında tek profil yoksa `profile` verilir. `product` `update_filament`'teki gibidir: üreticiden doğrulanan A1 uyumlu eksik aralıklar doğrudan tamamlanır, diğer aralık değişiklikleri onaya sunulur, diğer alanlar makarayla yazılır. Eklenen makarayı `list_filaments` biçiminde döner.",
                 ["brand": string("Marka (ör. Porima)"), "material": string("Malzeme (ör. PETG)"), "color": string("Renk adı (ör. Beyaz)"),
                  "hex": string("Renk kodu RRGGBB; verilmezse üründeki aynı renkten"),
                  "colorStyle": ["type": "string", "enum": FilamentColorStyle.allCases.map(\.rawValue), "description": "Tek renk ya da çok renkli; varsayılan solid"] as [String: Any],
                  "profile": string("Studio filament kimliği (ör. GFL99); verilmezse ürünün profili"), "label": string("Makaranın isteğe bağlı adı"),
                  "product": productSchema],
                 required: ["brand", "material", "color"]),
            tool(updateFilament, "Makaranın Studio profilini ve ürününün üretici verisini Filamentlerim ekranının kurallarıyla kayıtlara yazar. Ürün verisi marka ve malzemesi aynı bütün makaralara geçer; `product`'ta verilmeyen alan korunur. Kullanılmış ya da gönderim bekleyen makaranın profili değişmez. Porima TPU Flex 98A için ürün sayfası sources içinde ve iki aralık üreticiden doğrulanmışsa A1 uyumlu eksik değerler tamamlanır. Diğer aralık değişiklikleri onaya sunulur, diğer alanlar yazılır. Güncel makaraları `list_filaments` biçiminde döner.",
                 ["filament": string("Makara kimliği"), "profile": string("Studio filament kimliği (ör. GFL96)"),
                  "product": productSchema],
                 required: ["filament"]),
            tool(prepareInspect, "Baskı hazırla ekranında 3MF'i inceler: plakaları, nesneleri (kimlik, ad, plakalar, nesneye verilmiş ayarlar), makara yuvalarını, uygun makaraları ve profilleri döner. `link` verilirse 3MF İndirilenler'de aranır, en yeni eşleşen dosya seçilir ve aynı modelin diğer dosyaları `otherDownloads`'ta döner; katmana eklenmiş duraklatma ve renk değişimi yükseklikleri `layerStops`'ta döner, dilimlenen dosyada bulunmayabilir; serbest katman G-code'u taşıyan dosya reddedilir; `file` de verilirse o dosya bağlantıdaki model numarasını taşımalıdır. Yalnız `file` verilirse bağlantısız yerel dosya incelenir.",
                 ["link": string("MakerWorld model bağlantısı"), "profileID": string("MakerWorld profil numarası; bağlantıda varsa gerekmez"),
                  "file": string("3MF'in mutlak yolu")]),
            tool(prepareRun, "İncelenen dosyayı atanan makaralarla dilimler ve dryRun=true dışında arşive yeni sürüm olarak yazar. Her plakanın süresini, gramını, katman yüksekliğini, nozul ve tabla sıcaklığını ve A1 model kimliğini döner. Proje için `project` ya da `newProjectTitle` verilir; aynı adda proje varsa yeni proje açılmaz, çağrı reddedilir ve o projenin kimliği `project` ile verilir. `plate` ya da `plateName` verilirse yalnız o plaka dilimlenir ve sürüm plakanın adını alır; `variant` sürüm adını belirler. Arşive yalnız dilimlenmiş dosya yazılır, kaynak model kopyalanmaz. Bağlantısız yerel dosyada `modelLink` verilirse MakerWorld model sayfası sürümün kaynağı olur.",
                 ["project": string("Var olan proje kimliği"), "newProjectTitle": string("Yeni projenin adı"),
                  "dryRun": ["type": "boolean", "description": "Aynı denetimlerle geçici dilimle. Sürüm oluşturmaz. Her denemede tüm ayarları yeniden ver."],
                  "supportSplitZ": ["type": "number", "description": "Denemede bu yüksekliğin (mm) altı ve üstü (sınır dahil) için destek arayüzü segment sayısı ve yol özeti. support_interface_spacing yükseklik aralığında uygulanamaz."],
                  "plate": ["type": "integer", "description": "Dilimlenecek plaka numarası (`prepare_inspect` `plates`)"] as [String: Any],
                  "plateName": string("Dilimlenecek plakanın Studio'daki adı"),
                  "variant": string("Sürüm adı (küçük harf, rakam, alt çizgi); varsayılan plaka adı ya da plaka_<n>"),
                  "modelLink": string("Yerel dosyanın MakerWorld model sayfası (isteğe bağlı)"),
                  "assignments": array("Her yuva için makara; profil verilmezse ilk uygun profil",
                                       items: object(["slot": type("integer"), "filament": string("Makara kimliği"), "profile": string("Studio profil adı")],
                                                     required: ["slot", "filament"])),
                  "settings": object(["layerHeight": type("number"), "wallLoops": type("integer"), "infillPercent": type("integer"), "support": type("boolean"),
                                      "brim": ["type": "string", "enum": SliceSettings.Brim.allCases.map(\.rawValue)] as [String: Any],
                                      "seamSlope": ["type": "string", "enum": SliceSettings.SeamSlope.allCases.map(\.rawValue), "description": "Dikiş eğimi (scarf)"] as [String: Any],
                                      "avoidCrossingWalls": ["type": "boolean", "description": "Hareketlerde duvarları geçmekten kaçın"] as [String: Any]],
                                     description: "Verilmeyen ayar dosyanın gömülü değerinde kalır"),
                  "overrides": object(["process": values("İşlem ayarları (ör. elefant_foot_compensation, support_top_z_distance, outer_wall_speed)"),
                                       "filament": array("Yuvanın filament profilindeki ayarlar (ör. textured_plate_temp, nozzle_temperature, filament_retraction_length)",
                                                         items: object(["slot": type("integer"), "values": values("Ayarlar")], required: ["slot", "values"])),
                                       "objects": array("Nesne ayarları; `object` nesne kimliği (`prepare_inspect` `objects`) ya da `plate` plakanın bütün nesneleri",
                                                        items: object(["object": type("integer"), "plate": type("integer"), "values": values("Ayarlar (ör. layer_height, brim_width)")],
                                                                      required: ["values"])),
                                       "heightRanges": array("Nesnenin yükseklik aralığı ayarları (mm); katman yüksekliği verilmezse nesneninki yazılır",
                                                             items: object(["object": type("integer"), "minZ": type("number"), "maxZ": type("number"), "values": values("Ayarlar")],
                                                                           required: ["object", "minZ", "maxZ", "values"]))],
                                      description: "Studio anahtar adlarıyla ayarlar; `settings`'in üstüne yazılır. Anahtar kaynağın ya da profilin ayarı olmalı ve doğru katmanda verilmeli; G-code, betik ve profil kimliği anahtarları reddedilir. Sıcaklıklar dilimden sonra üretici aralığına karşı denetlenir.")],
                 required: ["assignments"]),
            tool(importVersion, "Studio'da hazırlanmış model ve dilimlenmiş dosyayı arşive yeni sürüm olarak ekler. Proje için `project` ya da `newProjectTitle` verilir; aynı adda proje varsa çağrı reddedilir. `sameJob` iki dosyanın aynı baskıya ait olduğunu teyit eder. Dosyanın filament profili ve sıcaklıkları eldeki bir makaraya ve üretici aralığına uymazsa eklenmez.",
                 ["project": string("Var olan proje kimliği"), "newProjectTitle": string("Yeni projenin adı"), "variant": string("Varyant; varsayılan standart"),
                  "modelPath": string("Model 3MF'in mutlak yolu"), "slicedPath": string("Dilimlenmiş .gcode.3mf'in mutlak yolu"),
                  "source": string("Kaynak bağlantısı (MakerWorld model sayfası ise Baskı hazırla formunda görünür)"), "note": string("Not"), "sameJob": type("boolean")],
                 required: ["modelPath", "slicedPath", "sameJob"]),
            tool(previewPlates, "Sürümün dilimlenmiş dosyasındaki her plakanın Studio'nun dilimde çizdiği görüntüsü ile adı, süresi, gramı ve yuvaları (malzeme, renk, gram). Görüntü yalnız modeli gösterir; destek ve brim görünmez. Gönderimden önce basılacak plakaya bakmak için.",
                 ["version": string("Sürüm kimliği")], required: ["version"]),
            tool(previewToolpath, "Plakanın G-code'undaki yolları Atölyem'in katman önizlemesiyle çizip görüntü olarak döner: duvar, dolgu, destek, brim ve köprü ayrı renkte. Basılacak olanın kanıtıdır; plaka görüntüsünün göstermediği destek ve brimi de gösterir. `layer` verilirse o katmana kadar çizilir.",
                 ["version": string("Sürüm kimliği"), "plate": type("integer"),
                  "layer": ["type": "integer", "description": "Çizilecek en üst katman (1'den başlar); verilmezse bütün katmanlar"] as [String: Any]],
                 required: ["version", "plate"]),
            tool(requestPrint, "Sürüm için Yazdır sayfasını açar. Tabla ve makara teyidi ile gönderim kullanıcıdadır; ajan baskı başlatamaz. Sonucu `status` gösterir.",
                 ["version": string("Sürüm kimliği")], required: ["version"]),
            tool(closePrintDialog, "Gönderimi başlamamış Yazdır sayfasını kapatır. `status.printDialog.version` ile eşleşen sürümü verin.",
                 ["version": string("Açık Yazdır sayfasındaki sürüm kimliği")], required: ["version"]),
        ]
    }

    private static var productSchema: [String: Any] {
        object(["nozzle": range("Nozul aralığı °C, [en düşük, en yüksek]"), "bed": range("Tabla aralığı °C, [en düşük, en yüksek]"),
                "drying": string("Kurutma (sıcaklık ve süre)"), "maxVolumetricSpeed": type("number"),
                "sources": array("Değerlerin kaynak bağlantıları", items: type("string")), "notes": string("Not")],
               description: "Ürünün üretici verisi")
    }

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any] = [:], required: [String] = []) -> [String: Any] {
        ["name": name, "description": description, "inputSchema": object(properties, required: required)]
    }

    private static func object(_ properties: [String: Any], required: [String] = [], description: String? = nil) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        if let description { schema["description"] = description }
        return schema
    }

    private static func array(_ description: String, items: [String: Any]) -> [String: Any] {
        ["type": "array", "description": description, "items": items]
    }

    private static func range(_ description: String) -> [String: Any] {
        ["type": "array", "description": description, "items": type("integer"), "minItems": 2, "maxItems": 2]
    }

    private static func type(_ name: String) -> [String: Any] { ["type": name] }

    private static func values(_ description: String) -> [String: Any] {
        ["type": "object", "description": description, "additionalProperties": ["type": ["string", "number", "boolean"]]]
    }

    private static func string(_ description: String) -> [String: Any] { ["type": "string", "description": description] }
}

