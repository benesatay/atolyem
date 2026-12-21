import Foundation

/// Kayıt dosyasında `<collection>` altındaki kayıt. Alanları kodlanan özelliklerdir; dosyaya yalnız bunlar yazılır.
protocol StoredRecord: Codable, Equatable, Identifiable, Sendable {
    static var collection: String { get }
    var id: String { get }
}
