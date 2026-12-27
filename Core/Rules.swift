import Foundation
import CryptoKit

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum Rules {
    static let maxSize = 2_000_000
    static func domain(_ raw: String) throws -> String {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard s.utf8.count <= 253, parts.count >= 2, let last = parts.last,
              !["localhost", "local", "internal", "arpa"].contains(String(last)),
              last.contains(where: { $0.isLetter }),
              parts.allSatisfy({ part in
                  (1...63).contains(part.utf8.count) && part.first != "-" && part.last != "-" &&
                  part.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
              }) else { throw Problem("Invalid hostname. Enter one exact ASCII DNS name per line.") }
        return s
    }

    static func parse(_ text: String) throws -> Set<String> {
        guard text.utf8.count <= maxSize else { throw Problem("List too large.") }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let names = try Set(lines.filter { !$0.isEmpty && !$0.hasPrefix("#") }.map(domain))
        guard names.count <= 50000 else { throw Problem("Limit of 50,000 names.") }
        return names
    }

    static func effective(base: String, added: String, allowed: String) throws -> Set<String> {
        try parse(base).union(parse(added)).subtracting(parse(allowed))
    }

    static func verify(_ data: Data, key: Data) throws -> String {
        guard data.count <= maxSize + 64, data.count > 64,
              try Curve25519.Signing.PublicKey(rawRepresentation: key)
                .isValidSignature(data.prefix(64), for: data.dropFirst(64)),
              let text = String(data: data.dropFirst(64), encoding: .utf8),
              try !parse(text).isEmpty else { throw Problem("Invalid signature or list.") }
        return text
    }
}

enum Hosts {
    static let start = "# >>> AddBlocker v1 "
    static let end = "# <<< AddBlocker v1\n"
    static func digest(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // Preserve the original final newline, including its absence.
    static func split(_ text: String) throws -> (original: String, section: String) {
        let halves = text.components(separatedBy: start)
        let tails = text.components(separatedBy: "# <<< AddBlocker")
        if halves.count == 1 && tails.count == 1 { return (text, "") }
        let error = Problem("The ¡Zas! section is incomplete or changed. Inspect hosts manually.")
        guard halves.count == 2, tails.count == 2, let cut = halves[1].firstIndex(of: "\n") else { throw error }
        let fields = halves[1][..<cut].split(separator: " ")
        let pieces = halves[1][halves[1].index(after: cut)...].components(separatedBy: end)
        guard fields.count == 2, ["0","1"].contains(fields[0]), pieces.count == 2,
              digest(pieces[0]) == fields[1], halves[0].isEmpty || halves[0].hasSuffix("\n") else { throw error }
        var prefix = halves[0]
        if fields[0] == "1" {
            guard prefix.last == "\n" else { throw error }
            if pieces[1].isEmpty { prefix.removeLast() }
        }
        return (prefix + pieces[1], pieces[0])
    }

    static func render(_ input: String, names: Set<String>) throws -> String {
        let original = try split(input).original
        if names.isEmpty { return original }
        guard names.count <= 50000 else { throw Problem("Too many rules.") }
        let other = Set(original.split(whereSeparator: \.isNewline).flatMap { line in
            line.prefix { $0 != "#" }.split(whereSeparator: \.isWhitespace).dropFirst().map { $0.lowercased() }
        })
        guard other.isDisjoint(with: names) else { throw Problem("Some names already exist outside the managed section. Add them to Always allow.") }
        let body = try names.sorted().map { name -> String in
            guard try Rules.domain(name) == name else { throw Problem("Invalid name.") }
            return "0.0.0.0 \(name)\n:: \(name)\n"
        }.joined()
        let pad = !original.isEmpty && !original.hasSuffix("\n")
        return original + (pad ? "\n" : "") + start + (pad ? "1 " : "0 ") + digest(body) + "\n" + body + end
    }
}
