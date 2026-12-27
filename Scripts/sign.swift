import Foundation
import CryptoKit
import Darwin

let args = CommandLine.arguments
if args.count == 3 && args[1] == "generate" {
    let key = Curve25519.Signing.PrivateKey()
    umask(0o077)
    try key.rawRepresentation.write(to: URL(fileURLWithPath: args[2]), options: .withoutOverwriting)
    print(key.publicKey.rawRepresentation.base64EncodedString())
} else if args.count == 5 && args[1] == "sign" {
    let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(contentsOf: URL(fileURLWithPath: args[2])))
    let data = try Data(contentsOf: URL(fileURLWithPath: args[3]))
    try (key.signature(for: data) + data).write(to: URL(fileURLWithPath: args[4]), options: .withoutOverwriting)
} else {
    print("generate private.key   |   sign private.key domains.txt update.abl")
    exit(2)
}
