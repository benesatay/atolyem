import Foundation
import Security

enum AgentPeer {
    static func verified(_ descriptor: Int32) -> Bool {
        var uid = uid_t(), gid = gid_t()
        var token = audit_token_t()
        var length = socklen_t(MemoryLayout.size(ofValue: token))
        guard getpeereid(descriptor, &uid, &gid) == 0, uid == getuid(),
              getsockopt(descriptor, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &length) == 0,
              length == MemoryLayout.size(ofValue: token) else { return false }
        let attributes = [kSecGuestAttributeAudit as String: Data(bytes: &token, count: Int(length))]
        var peer: SecCode?, own: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributes as CFDictionary, [], &peer) == errSecSuccess,
              SecCodeCopySelf([], &own) == errSecSuccess,
              let peer, let own, let expected = digest(own) else { return false }
        return digest(peer) == expected
    }

    private static func digest(_ code: SecCode) -> Data? {
        var binary: SecStaticCode?, info: CFDictionary?
        guard SecCodeCheckValidity(code, [], nil) == errSecSuccess,
              SecCodeCopyStaticCode(code, [], &binary) == errSecSuccess, let binary,
              SecCodeCopySigningInformation(binary, [], &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data
    }
}
