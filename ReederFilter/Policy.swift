import Foundation
import Security

struct ReederPolicy {
    let domains: Set<String>

    // Evaluate the caller's identity only for exact candidate hostnames.
    func blocks(outbound: Bool, hostname: String?, isReeder: () -> Bool) -> Bool {
        guard outbound, let hostname, !hostname.isEmpty, hostname.utf8.count <= 254 else { return false }
        let name = hostname.hasSuffix(".") ? String(hostname.dropLast()) : hostname
        guard domains.contains(name.lowercased()) else { return false }
        return isReeder()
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
