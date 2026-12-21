import Foundation
import AtolyemKit

/// `add_filament` ve `update_filament`: makaralar Filamentlerim ekranının yazım yolundan (`RecordData.save`) gider.
@MainActor struct AgentFilaments {
    let app: AppModel
    let filaments: FilamentsViewModel
    let coordinator: (any Coordinator<AppRoute>)?

    var manufacturerPage: () async throws -> String = PorimaTemperatures.fetch

    // İş kuralı: docs/memory-bank/filament-products.md (FG-03), docs/memory-bank/filament-settings.md (FS-07).
    func completeMissingLimits(_ arguments: [String: Any], active: () -> Bool) async -> AgentReply? {
        guard app.booted, let id = arguments["filament"] as? String,
              let spool = app.filaments.first(where: { $0.id == id }),
              spool.brand.lowercased() == "porima", spool.material.lowercased() == "tpu flex 98a",
              let values = arguments["product"] as? [String: Any] else { return nil }
        let current = product(brand: spool.brand, material: spool.material)
        guard current.sources?.contains(PorimaTemperatures.source) == true,
              current.limits.nozzle == nil || current.limits.bed == nil else { return nil }
        do {
            let requested = try edited(current, with: values)
            guard current.limits.nozzle == nil || current.limits.nozzle == requested.limits.nozzle,
                  current.limits.bed == nil || current.limits.bed == requested.limits.bed else { return nil }
            let change = try await productChange(current, values)
            guard let verified = change.write, change.pending == nil, verified.limits != current.limits,
                  active(), app.booted, app.filaments.first(where: { $0.id == id }) == spool else {
                return .failure("Eksik sıcaklıklar doğrulanamadı. Kayıt değiştirilmedi.")
            }
            try await app.data.save([], product: verified)
            return try updatedSpools(for: spool)
        } catch {
            return .failure(ArchiveError.describe(error))
        }
    }

    func update(_ arguments: [String: Any]) async throws -> AgentReply {
        guard let id = arguments["filament"] as? String, let spool = app.filaments.first(where: { $0.id == id }) else {
            throw ArchiveError("Makara bulunamadı.")
        }
        let profile = arguments["profile"] as? String, values = arguments["product"] as? [String: Any]
        guard profile != nil || values != nil else { throw ArchiveError("Değişecek alan yok; `profile` ya da `product` verilir.") }
        let spools = profile.map {
            [Filament(id: spool.id, brand: spool.brand, material: spool.material, color: spool.color, hex: spool.hex, profile: $0, created: spool.created,
                      status: spool.status, label: spool.label, colorStyle: spool.color_style, limits: spool.limits,
                      remaining: spool.remaining, remainingApprox: spool.remainingApprox)]
        } ?? []
        let current = product(brand: spool.brand, material: spool.material)
        let change = try await productChange(current, values)
        guard app.filaments.first(where: { $0.id == id }) == spool else {
            throw ArchiveError("Doğrulama sırasında makara değişti. Güncel kaydı kontrol edin.")
        }
        if !spools.isEmpty || change.write != nil { try await app.data.save(spools, product: change.write) }
        if let pending = change.pending {
            propose(pending, replacing: current)
            return try AgentReply.json(AgentResult.Notice(message: Self.pendingRange + " Diğer alanlar yazıldı."))
        }
        return try updatedSpools(for: spool)
    }

    private func updatedSpools(for spool: Filament) throws -> AgentReply {
        let productID = FilamentProduct.id(brand: spool.brand, material: spool.material)
        return try AgentReply.json(app.filaments.filter { FilamentProduct.id(brand: $0.brand, material: $0.material) == productID }
            .map { AgentResult.Filament($0, products: app.filamentProducts) })
    }

    /// Ad, profil, aralık ve renk kodunu Filamentlerim ekranının makara formu gibi var olan ürün ve renkten doldurur.
    // İş kuralı: docs/memory-bank/filament-products.md (FG-02), docs/memory-bank/filament-settings.md (FS-07).
    func add(_ arguments: [String: Any]) async throws -> AgentReply {
        func text(_ key: String) -> String { (arguments[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let brand = text("brand"), material = text("material"), color = text("color")
        guard !brand.isEmpty, !material.isEmpty, !color.isEmpty else { throw ArchiveError("`brand`, `material` ve `color` gerekli.") }
        var style = FilamentColorStyle.solid
        if let value = arguments["colorStyle"] as? String {
            guard let parsed = FilamentColorStyle(rawValue: value) else { throw ArchiveError("Geçersiz renk biçimi: " + value) }
            style = parsed
        }
        let groups = FilamentProductGroup.group(app.filaments)
        let form = SpoolFormModel(draft: FilamentDraft(), products: groups)
        form.draft.brand = brand; form.draft.material = material
        form.updateProducts(groups)
        if let product = form.product { form.selectProduct(product.id) }
        form.draft.color = color; form.draft.colorStyle = style
        form.updateProducts(groups)
        if !form.colorID.isEmpty { form.selectColor(form.colorID) }
        if !text("hex").isEmpty { form.draft.hex = text("hex") }
        if !text("profile").isEmpty { form.draft.profile = text("profile") }
        form.draft.label = text("label")
        let draft = form.draft
        guard !draft.profile.isEmpty else {
            throw ArchiveError("Studio profili (`profile`) gerekli: bu marka ve malzemenin makaralarında tek bir profil kayıtlı değil.")
        }
        let current = product(brand: draft.brand, material: draft.material)
        let change = try await productChange(current, arguments["product"] as? [String: Any])
        let spool = Filament(id: Filament.newID(), brand: draft.brand, material: draft.material, color: draft.color, hex: draft.hex, profile: draft.profile,
                             created: "", status: .available, label: draft.label, colorStyle: draft.colorStyle, limits: current.limits,
                             remaining: Filament.netGrams)
        try await app.data.save([spool], product: change.write)
        if let pending = change.pending { propose(pending, replacing: current) }
        let saved = app.filaments.first { $0.id == spool.id } ?? spool
        return try AgentReply.json(AgentResult.AddedFilament(filament: AgentResult.Filament(saved, products: app.filamentProducts),
                                                    notice: change.pending.map { _ in Self.pendingRange + " Makara eklendi." }))
    }

    private static let pendingRange = "Sıcaklık aralığı değişikliği kullanıcı onayı bekliyor; Filamentlerim ekranında onaylanınca yazılır."

    private func propose(_ product: FilamentProduct, replacing current: FilamentProduct) {
        filaments.propose(product, replacing: current)
        coordinator?.show(.tab(.filaments))
    }

    private func product(brand: String, material: String) -> FilamentProduct {
        let id = FilamentProduct.id(brand: brand, material: material)
        return app.filamentProducts.first { $0.id == id } ?? FilamentProduct(brand: brand, material: material, limits: FilamentLimits())
    }

    /// İstenen ürün verisinin hemen yazılacak kısmı ve onaya sunulacak aralık değişikliği; değişmeyen ürün yazılmaz.
    private func productChange(_ current: FilamentProduct, _ values: [String: Any]?) async throws -> (write: FilamentProduct?, pending: FilamentProduct?) {
        guard let values else { return (nil, nil) }
        let requested = try edited(current, with: values)
        guard requested.limits != current.limits else { return (requested == current ? nil : requested, nil) }
        if current.brand.lowercased() == "porima", current.material.lowercased() == "tpu flex 98a",
           requested.sources?.contains(PorimaTemperatures.source) == true,
           current.limits.nozzle == nil || current.limits.nozzle == requested.limits.nozzle,
           current.limits.bed == nil || current.limits.bed == requested.limits.bed {
            let html = try? await manufacturerPage()
            try Task.checkCancellation()
            guard product(brand: current.brand, material: current.material) == current else {
                throw ArchiveError("Doğrulama sırasında ürün değişti. Güncel kaydı kontrol edin.")
            }
            if let html, PorimaTemperatures.matches(requested.limits, html: html) { return (requested, nil) }
        }
        var rest = values
        rest["nozzle"] = nil; rest["bed"] = nil
        let other = try edited(current, with: rest)
        return (other == current ? nil : other, requested)
    }

    private func edited(_ product: FilamentProduct, with values: [String: Any]) throws -> FilamentProduct {
        var product = product
        if let nozzle = try range(values["nozzle"], "nozzle") { product.limits.nozzleMin = nozzle.0; product.limits.nozzleMax = nozzle.1 }
        if let bed = try range(values["bed"], "bed") { product.limits.bedMin = bed.0; product.limits.bedMax = bed.1 }
        try product.limits.validate()
        if let drying = values["drying"] as? String { product.drying = drying.isEmpty ? nil : drying }
        if let speed = values["maxVolumetricSpeed"] as? Double {
            guard speed > 0, speed <= 60 else { throw ArchiveError("Max hacimsel hız 0–60 mm³/s arasında olmalı.") }
            product.maxVolumetricSpeed = speed
        }
        if let sources = values["sources"] as? [String] {
            guard sources.allSatisfy({ URL(string: $0)?.scheme == "https" }) else { throw ArchiveError("Kaynaklar https bağlantısı olmalı.") }
            product.sources = sources.isEmpty ? nil : sources
        }
        if let notes = values["notes"] as? String { product.notes = notes.isEmpty ? nil : notes }
        return product
    }

    private func range(_ value: Any?, _ name: String) throws -> (Int, Int)? {
        guard let value else { return nil }
        guard let pair = value as? [Int], pair.count == 2 else { throw ArchiveError("`\(name)` iki tamsayı olmalı: [en düşük, en yüksek].") }
        return (pair[0], pair[1])
    }
}
