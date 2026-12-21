import Foundation

/// Sistemin bu uygulamaya verdiği bildirim izni; Ayarlar ekranı satırını ve butonunu buna göre kurar.
enum NotificationPermission: Equatable, Sendable {
    case notDetermined
    case allowed
    case denied
}
