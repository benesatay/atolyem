import Foundation

/// Testlerin host uygulaması ya da `ATOLYEM_OFFLINE` ile açılan çalışma; yazıcıya bağlanmaz, kayıtları dinlemez.
enum TestHost {
    static var isActive: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["ATOLYEM_OFFLINE"] == "1"
        #else
        false
        #endif
    }
}
