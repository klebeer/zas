import Foundation
import Security

@objc protocol HostControl {
    func update(_ list: String, reply: @escaping (String?) -> Void)
}

enum Service {
    static let label = "org.addblocker.local.helper"
    static func requirement(for identifier: String) throws -> String {
        var code: SecCode?
        var signed: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &signed) == errSecSuccess, let signed,
              SecCodeCopySigningInformation(signed, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String,
              team.range(of: "^[A-Z0-9]{10}$", options: .regularExpression) != nil else {
            throw Problem("Apple team signing is required. Use Export and follow the manual setup instructions.")
        }
        return "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\""
    }
}
