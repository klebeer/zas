import Foundation
import CryptoKit

func check(_ value: Bool, _ message: String = #function) {
    if !value { fatalError(message) }
}
func rejects<T>(_ action: () throws -> T) {
    do { _ = try action(); fatalError("Accepted invalid input") } catch {}
}

let base = try String(contentsOfFile: "Rules/domains.txt", encoding: .utf8)
let names = try Rules.parse(base)
check(names.count > 50)
check(try Rules.effective(base: "# test\nAds.Example\r\n", added: "news.example\nads.example",
                          allowed: "ADS.example") == ["news.example"])
for bad in ["localhost", "example.local", "0.0.0.0", "127.0.0.1 example.com", "*.com",
            "evil..example", "bad-.example", "https://example.com", "site.example/path",
            "x.example\n::1 y.example", "é.example", "a.example\0", String(repeating:"a",count:64)+".com"] {
    rejects { try Rules.parse(bad) }
}
let blocked: Set<String> = ["ads.example"]
for original in ["", "127.0.0.1 localhost", "# original\r\n", "::1 localhost\n# abc\n"] {
    let changed = try Hosts.render(original, names: blocked)
    check(changed.contains("0.0.0.0 ads.example\n:: ads.example\n"))
    check(try Hosts.render(changed, names: blocked) == changed)
    check(try Hosts.render(changed, names: []) == original)
    rejects { try Hosts.render(changed + changed, names: []) }
    rejects { try Hosts.render(changed.replacingOccurrences(of: "ads.example", with: "other.example"), names: []) }
    rejects { try Hosts.render(changed.replacingOccurrences(of: Hosts.end, with: ""), names: []) }
}
rejects { try Hosts.render("127.0.0.1 foo ADS.example # local", names: blocked) }
rejects { try Hosts.render("", names: ["ok.example\n127.0.0.1 fake.example"]) }
let key = Curve25519.Signing.PrivateKey()
let data = Data(base.utf8)
let signed = try key.signature(for: data) + data
check(try Rules.verify(signed, key: key.publicKey.rawRepresentation) == base)
rejects { try Rules.verify(signed, key: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation) }
rejects { try Rules.verify(signed.dropLast(), key: key.publicKey.rawRepresentation) }
let bad = Data("127.0.0.1 fake.example".utf8)
rejects { try Rules.verify(key.signature(for: bad) + bad, key: key.publicKey.rawRepresentation) }

let fm = FileManager.default
let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: tmp, withIntermediateDirectories: false)
defer { try? fm.removeItem(at: tmp) }
let file = tmp.appendingPathComponent("hosts")
let original = Data("127.0.0.1 localhost\n".utf8)
try original.write(to: file)
try Store.replace(file, names: names)
check(try Data(contentsOf: tmp.appendingPathComponent(".addblocker.previous")) == original)
let extra = "# edit by another tool\n"
try (String(contentsOf: file, encoding: .utf8) + extra).write(to: file, atomically: true, encoding: .utf8)
try Store.replace(file, names: [])
check(try Data(contentsOf: file) == original + Data(extra.utf8))
let symlink = tmp.appendingPathComponent("link")
try fm.createSymbolicLink(at: symlink, withDestinationURL: file)
rejects { try Store.replace(symlink, names: names) }
let start = Date()
let large = Set((0..<50000).map { "ads\($0).example" })
let text = try Hosts.render("", names: large)
check(try Hosts.render(text, names: []).isEmpty)
print("OK · rules, signatures, temporary hosts and recovery. 50,000 domains in", -start.timeIntervalSinceNow, "s")
