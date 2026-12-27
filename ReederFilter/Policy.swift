import Foundation
import Security

struct ReederPolicy {
    let domains: Set<String>
    let community: Set<String>

    init(domains: Set<String>, community: Set<String> = []) {
        self.domains = domains
        self.community = community
    }

    private func listed(_ hostname: String) -> Bool {
        guard !hostname.isEmpty, hostname.utf8.count <= 254 else { return false }
        let name = hostname.hasSuffix(".") ? String(hostname.dropLast()) : hostname
        let lower = name.lowercased()
        if domains.contains(lower) { return true }
        guard !community.isEmpty, !lower.contains(".."), !lower.hasPrefix(".") else { return false }
        var suffix = lower[...]
        while let dot = suffix.firstIndex(of: ".") {
            if community.contains(String(suffix)) { return true }
            suffix = suffix[suffix.index(after: dot)...]
        }
        return false
    }

    func blocks(outbound: Bool, hostname: String?, webKitHost: (() -> String?)? = nil,
                isReeder: () -> Bool) -> Bool {
        guard outbound else { return false }
        if let hostname, !hostname.isEmpty { return listed(hostname) && isReeder() }
        // Never consult WebKit URL metadata for an unverified source.
        guard let webKitHost, isReeder(), let fallback = webKitHost() else { return false }
        return listed(fallback)
    }
}

enum ReederIdentity {
    // Reeder Classic's designated requirement allows the App Store and
    // Developer ID variants. Also check the signing team in both cases.
    static let bundleID = "com.reederapp.5.macOS"
    static let teamID = "66JC38RDUD"
    static let requirement: SecRequirement? = {
        let rule = """
        anchor apple generic and identifier "\(bundleID)" and
        (certificate leaf[field.1.2.840.113635.100.6.1.9] exists or
        (certificate 1[field.1.2.840.113635.100.6.2.6] exists and
        certificate leaf[field.1.2.840.113635.100.6.1.13] exists and
        certificate leaf[subject.OU] = "\(teamID)"))
        """
        var result: SecRequirement?
        guard SecRequirementCreateWithString(rule as CFString, [], &result) == errSecSuccess else { return nil }
        return result
    }()

    static func matches(token: Data?) -> Bool {
        guard let token, token.count == MemoryLayout<audit_token_t>.size, let requirement else { return false }
        // Use the OS-provided responsible application's audit token, not a PID
        // or the identity of a possibly shared WebKit networking process.
        let attributes = [kSecGuestAttributeAudit as String: token] as CFDictionary
        var code: SecCode?
        var signed: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code,
              SecCodeCheckValidity(code, [], requirement) == errSecSuccess,
              SecCodeCopyStaticCode(code, [], &signed) == errSecSuccess, let signed,
              SecCodeCopySigningInformation(signed, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let metadata = info as? [String: Any] else { return false }
        return metadata[kSecCodeInfoTeamIdentifier as String] as? String == teamID
    }
}
