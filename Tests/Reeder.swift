import Foundation
import Security

@main enum CheckReeder {
    static func main() throws {
        let list = try String(contentsOfFile: "Rules/domains.txt", encoding: .utf8)
        let policy = ReederPolicy(domains: try Rules.parse(list))
        let extended = ReederPolicy(domains: [], community: ["ads.example"])
        precondition(extended.blocks(outbound: true, hostname: "a.ads.example") { true })
        precondition(!extended.blocks(outbound: true, hostname: "badads.example") { true })
        precondition(!extended.blocks(outbound: true, hostname: "ads.example") { false })
        let target = "securepubads.g.doubleclick.net"
        precondition(policy.blocks(outbound: true, hostname: target) { true })
        precondition(policy.blocks(outbound: true, hostname: target.uppercased() + ".") { true })
        precondition(!policy.blocks(outbound: true, hostname: target) { false })
        precondition(!policy.blocks(outbound: true, hostname: target) { ReederIdentity.matches(token: nil) })
        precondition(!ReederIdentity.matches(token: Data([0])))
        for name in [nil, "", "www.lahora.com.ec", "a." + target, target + ".example",
                     target + "..", "192.0.2.1", "::1", " https://" + target] as [String?] {
            precondition(!policy.blocks(outbound: true, hostname: name) { fatalError("Unexpected identity check") })
        }
        precondition(!policy.blocks(outbound: false, hostname: target) { fatalError("Inbound identity check") })
        for ad in [target, "googleads.g.doubleclick.net", "pagead2.googlesyndication.com"] {
            precondition(policy.blocks(outbound: true, hostname: nil, webKitHost: { ad }) { true })
            precondition(!policy.blocks(outbound: true, hostname: "www.bbc.com", webKitHost: { ad }) { true })
        }
        precondition(!policy.blocks(outbound: true, hostname: nil, webKitHost: { nil }) { true })
        precondition(!policy.blocks(outbound: true, hostname: nil, webKitHost: { fatalError("Unrelated URL") }) { false })
        guard let requirement = ReederIdentity.requirement else { fatalError("Invalid code signing requirement") }
        var own: SecCode?
        precondition(SecCodeCopySelf([], &own) == errSecSuccess)
        precondition(SecCodeCheckValidity(own!, [], requirement) != errSecSuccess)
        if CommandLine.arguments.contains("--installed") {
            let url = URL(fileURLWithPath: "/Applications/Reeder.app")
            var code: SecStaticCode?
            precondition(SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess)
            precondition(SecStaticCodeCheckValidity(code!, [], requirement) == errSecSuccess)
            var info: CFDictionary?
            precondition(SecCodeCopySigningInformation(code!, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess)
            precondition((info as? [String:Any])?[kSecCodeInfoTeamIdentifier as String] as? String == ReederIdentity.teamID)
            print("Installed Reeder Classic matches the signing policy")
        }
        print("Reeder policy passed · exact hosts, application identity, unknown metadata and unrelated traffic")
    }
}
