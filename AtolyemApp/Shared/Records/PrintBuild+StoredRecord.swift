import AtolyemKit

/// İş kaydı kayıt dosyasının `builds` koleksiyonundadır; tablaların parça adları Mac'te kalır, kayda yalnız özetleri girer.
extension PrintBuild: StoredRecord {
    static let collection = "builds"
}
