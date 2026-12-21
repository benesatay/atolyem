import Foundation
import AtolyemKit

// İş kuralı: docs/memory-bank/filament-settings.md (FS-07).
struct PorimaTemperatures {
    static let source = "https://porima3d.com/products/porima-tpu-flex-esnek-98a-filament"

    private final class ProductDownload: NSObject, URLSessionDownloadDelegate {
        static let maximumBytes = 2_000_000

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            if totalBytesWritten > Self.maximumBytes { downloadTask.cancel() }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func fetch() async throws -> String {
        guard let url = URL(string: source) else { throw URLError(.badURL) }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 8
        let session = URLSession(configuration: config, delegate: ProductDownload(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.setValue("tr-TR,tr;q=0.9", forHTTPHeaderField: "Accept-Language")
        let (file, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: file) }
        guard response.url == url, (response as? HTTPURLResponse)?.statusCode == 200,
              response.mimeType == "text/html" else { throw URLError(.badServerResponse) }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: ProductDownload.maximumBytes + 1),
              data.count <= ProductDownload.maximumBytes else { throw URLError(.dataLengthExceedsMaximum) }
        return String(decoding: data, as: UTF8.self)
    }

    static func matches(_ limits: FilamentLimits, html: String) -> Bool {
        guard let nozzle = limits.nozzle, let bed = limits.bed,
              nozzle.upperBound <= FilamentLimits.a1NozzleCeiling, bed.upperBound <= 100,
              html.contains(">Porima TPU Flex 98A Filament</h1>") else { return false }
        func matchesField(_ title: String, _ range: ClosedRange<Int>) -> Bool {
            let parts = html.components(separatedBy: ">\(title)</h3>")
            guard parts.count == 2 else { return false }
            let field = parts[1].drop(while: { $0.isWhitespace }).prefix(200)
            guard field.hasPrefix("<p class=\"porima-fi-icon-value\""), let start = field.firstIndex(of: ">") else { return false }
            return field[start...].hasPrefix(">\(range.lowerBound)-\(range.upperBound) °C</p>")
        }
        return matchesField("Yazdırma Sıcaklığı", nozzle) && matchesField("Tabla Sıcaklığı", bed)
    }
}
