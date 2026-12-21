import Foundation
import Network
import AtolyemKit

/// Diagnostic only: opens and closes TCP, sends no application data or credentials.
private final class ProbeCompletion: @unchecked Sendable {
    private let lock=NSLock()
    private var finished=false
    let connection:NWConnection
    let continuation:CheckedContinuation<Void,Error>
    init(_ connection:NWConnection,_ continuation:CheckedContinuation<Void,Error>) {self.connection=connection;self.continuation=continuation}
    func finish(_ error:Error?) {
        lock.lock();guard !finished else{lock.unlock();return};finished=true;lock.unlock()
        connection.stateUpdateHandler=nil;connection.cancel()
        if let error{continuation.resume(throwing:error)}else{continuation.resume()}
    }
}
enum PrinterNetworkProbe {
    static func check(_ ip:String) async throws {
        let octets=ip.split(separator:".").compactMap{Int($0)}
        guard octets.count==4,octets.map(String.init).joined(separator:".")==ip,octets.allSatisfy({0...255 ~= $0}),octets[0]==10 || (octets[0]==172 && 16...31 ~= octets[1]) || (octets[0]==192 && octets[1]==168) else {
            throw AppFailure(message:"A1’in özel yerel IPv4 adresini girin.")
        }
        try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
            let queue=DispatchQueue(label:"atolyem.network-probe")
            let connection=NWConnection(host:NWEndpoint.Host(ip),port:8883,using:.tcp)
            let completion=ProbeCompletion(connection,continuation)
            connection.stateUpdateHandler={state in
                switch state {
                case .ready:completion.finish(nil)
                case .waiting:
                    if #available(macOS 15.0,*),connection.currentPath?.unsatisfiedReason == .localNetworkDenied {
                        completion.finish(AppFailure(message:"macOS, Atölyem’in yerel ağa erişimini engelliyor. Yerel Ağ ayarında Atölyem’i aç.",settings:ExternalLinks.localNetworkSettings))
                    }
                case .failed:completion.finish(AppFailure(message:"A1’in 8883 portuna TCP bağlantısı kurulamadı. IP, yerel ağ erişimi ve yazıcının erişim modu kontrol edilmeli."))
                default:break
                }
            }
            connection.start(queue:queue)
            queue.asyncAfter(deadline:.now()+7){completion.finish(AppFailure(message:"A1’in 8883 portuna erişim zaman aşımına uğradı. Bu aşamada erişim kodu gönderilmedi."))}
        }
    }
}
