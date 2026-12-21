import Foundation
import AtolyemKit

@MainActor final class FilamentFormViewModel: ScreenModel {
    let fields: SpoolFormModel
    let profiles: [(id: String, name: String)]
    private let catalog: FilamentCatalog
    private weak var editor: (any FilamentEditor)?
    var isEditing: Bool { fields.isEditing }
    var brand: String { get { fields.draft.brand } set { fields.draft.brand = newValue } }
    var material: String { get { fields.draft.material } set { fields.draft.material = newValue } }
    var colorName: String { get { fields.draft.color } set { fields.draft.color = newValue } }
    var hex: String { get { fields.draft.hex } set { fields.draft.hex = newValue } }
    var status: FilamentStatus { get { fields.draft.status } set { fields.draft.status = newValue } }
    var profile: String {
        get { fields.draft.profile }
        set {
            fields.draft.profile = newValue
            guard brand.isEmpty, material.isEmpty, let name = catalog.names[newValue] else { return }
            let words = name.split(separator: " ", maxSplits: 1)
            if words.count == 2 { brand = String(words[0]); material = String(words[1]) }
        }
    }
    init(app: AppModel, editor: any FilamentEditor, filament: Filament? = nil, template: Filament? = nil, catalog: FilamentCatalog = .studio) {
        self.editor = editor; self.catalog = catalog; profiles = catalog.profiles
        var draft = FilamentDraft(filament: filament ?? template)
        if filament == nil { draft.id = ""; draft.label = ""; draft.status = .available }
        fields = SpoolFormModel(draft: draft)
        super.init(app: app)
        forward(fields.objectWillChange)
    }
    var canSave: Bool { !isBusy && fields.canSave }
    func loadProducts() async {
        fields.updateProducts(FilamentProductGroup.group(app.filaments))
    }
    func save() async -> Bool {
        guard let editor, canSave else { return false }
        let d = fields.draft
        if !d.id.isEmpty {
            return await editor.update(d.id, brand: d.brand, material: d.material, color: d.color, hex: d.hex, profile: d.profile, status: d.status, label: d.label, colorStyle: d.colorStyle, limits: d.limits,
                                     remaining: d.remaining, remainingApprox: d.remainingApprox)
        }
        return await editor.add(brand: d.brand, material: d.material, color: d.color, hex: d.hex, profile: d.profile, status: d.status, label: d.label, colorStyle: d.colorStyle, limits: d.limits,
                                     remaining: d.remaining, remainingApprox: d.remainingApprox)
    }
}
