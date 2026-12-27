import Foundation
import Security

let url = URL(fileURLWithPath: CommandLine.arguments[1])
var code: SecStaticCode?
var info: CFDictionary?
guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let signed = code,
      SecCodeCopySigningInformation(signed, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
      let metadata = info as? [String: Any],
      let entitlements = metadata[kSecCodeInfoEntitlementsDict as String] as? [String: Any],
      let groups = entitlements["com.apple.security.application-groups"] as? [String],
      let network = Bundle(url: url)?.infoDictionary?["NetworkExtension"] as? [String: Any],
      let name = network["NEMachServiceName"] as? String,
      groups.contains(where: { !$0.isEmpty && name.hasPrefix($0 + ".") }) else {
    print("The Reeder Mach service must start with a signed App Group identifier.")
    exit(1)
}
print("Reeder Mach service matches a signed App Group.")
