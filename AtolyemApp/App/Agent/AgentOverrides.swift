import Foundation
import AtolyemKit

/// `prepare_run` `overrides` argümanını kit `StudioOverrides`'a çevirir; anahtarların katmanı hazırlıkta Studio profillerine karşı denetlenir.
enum AgentOverrides {
    /// `objects` öğesi `object` (nesne kimliği) ya da `plate` (plakanın bütün nesneleri) alır; aynı nesneye düşen değerler birleşir,
    /// `object` ile verilen `plate`'ten gelenin üstüne yazılır.
    static func parse(_ value: Any, objects: [SourceObject]) throws -> StudioOverrides {
        guard let value = value as? [String: Any] else { throw ArchiveError("`overrides` bir nesne olmalı.") }
        let supported: Set<String> = ["process", "filament", "objects", "heightRanges"]
        if let unknown = Set(value.keys).subtracting(supported).sorted().first {
            throw ArchiveError("`overrides.\(unknown)` desteklenmiyor.")
        }
        var result = StudioOverrides()
        if let process = value["process"] { result.process = try values(process, "overrides.process") }
        for entry in try list(value["filament"], "overrides.filament") {
            guard let slot = entry["slot"] as? Int else { throw ArchiveError("`overrides.filament` öğesinde `slot` yok.") }
            result.filaments.append(.init(slot: slot, values: try values(entry["values"], "overrides.filament")))
        }
        var byObject: [Int: [String: String]] = [:], explicit: [Int: [String: String]] = [:]
        for entry in try list(value["objects"], "overrides.objects") {
            let values = try values(entry["values"], "overrides.objects")
            switch (entry["object"] as? Int, entry["plate"] as? Int) {
            case (let id?, nil): explicit[id, default: [:]].merge(values) { $1 }
            case (nil, let plate?):
                let targets = objects.filter { $0.plates.contains(plate) }
                guard !targets.isEmpty else { throw ArchiveError("Plaka \(plate)'te nesne yok.") }
                for object in targets { byObject[object.id, default: [:]].merge(values) { $1 } }
            default: throw ArchiveError("`overrides.objects` öğesi `object` ya da `plate`'ten yalnız birini alır.")
            }
        }
        byObject.merge(explicit) { plate, object in plate.merging(object) { $1 } }
        result.objects = byObject.sorted { $0.key < $1.key }.map { .init(object: $0.key, values: $0.value) }
        for entry in try list(value["heightRanges"], "overrides.heightRanges") {
            guard let object = entry["object"] as? Int, let minZ = (entry["minZ"] as? NSNumber)?.doubleValue, let maxZ = (entry["maxZ"] as? NSNumber)?.doubleValue else {
                throw ArchiveError("`overrides.heightRanges` öğesi `object`, `minZ` ve `maxZ` ister.")
            }
            result.heightRanges.append(.init(object: object, minZ: minZ, maxZ: maxZ, values: try values(entry["values"], "overrides.heightRanges")))
        }
        try result.validateForPreparation()
        return result
    }

    static func sliceSettings(_ values: [String: Any], base: SliceSettings) throws -> SliceSettings {
        var settings = base
        if let value = values["layerHeight"] as? Double { settings.layerHeight = value }
        if let value = values["wallLoops"] as? Int { settings.wallLoops = value }
        if let value = values["infillPercent"] as? Int { settings.infillPercent = value }
        if let value = values["support"] as? Bool { settings.support = value }
        if let value = values["brim"] as? String {
            guard let brim = SliceSettings.Brim(rawValue: value) else { throw ArchiveError("Geçersiz kenar (brim) değeri: " + value) }
            settings.brim = brim
        }
        if let value = values["seamSlope"] as? String {
            guard let slope = SliceSettings.SeamSlope(rawValue: value) else { throw ArchiveError("Geçersiz dikiş eğimi değeri: " + value) }
            settings.seamSlope = slope
        }
        if let value = values["avoidCrossingWalls"] as? Bool { settings.avoidCrossingWalls = value }
        try settings.validate()
        return settings
    }

    private static func list(_ value: Any?, _ name: String) throws -> [[String: Any]] {
        guard let value else { return [] }
        guard let list = value as? [[String: Any]] else { throw ArchiveError("`\(name)` bir dizi olmalı.") }
        return list
    }

    /// Studio değerleri metindir; sayı ve mantıksal değer Studio'nun biçimine çevrilir.
    private static func values(_ value: Any?, _ name: String) throws -> [String: String] {
        guard let dictionary = value as? [String: Any], !dictionary.isEmpty else { throw ArchiveError("`\(name)` değerleri anahtar → değer nesnesi olmalı.") }
        return try dictionary.mapValues { item in
            if let text = item as? String { return text }
            if let number = item as? NSNumber {
                return CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "1" : "0") : number.stringValue
            }
            throw ArchiveError("`\(name)` değeri metin, sayı ya da mantıksal olmalı.")
        }
    }
}
