import Foundation

enum AppInfo {
    /// `swift run` ile paket dışından çalışırken Info.plist yoktur.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "geliştirme"
    }
}
