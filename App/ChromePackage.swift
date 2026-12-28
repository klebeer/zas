import Foundation

enum ChromePackage {
    // Chrome may write _metadata when indexing unpacked network rules.
    // Keep that work outside the signed application, at a stable path.
    static func prepare(source: URL, support: URL) throws -> URL {
        let files = FileManager.default
        let target = support.appendingPathComponent("ZasChrome", isDirectory: true)
        let manifest = source.appendingPathComponent("manifest.json")
        guard files.isReadableFile(atPath: manifest.path),
              files.isReadableFile(atPath: source.appendingPathComponent("rules.json").path) else {
            throw CocoaError(.fileNoSuchFile)
        }
        try files.createDirectory(at: support, withIntermediateDirectories: true)
        let staging = support.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? files.removeItem(at: staging) }
        try files.copyItem(at: source, to: staging)
        if files.fileExists(atPath: target.path) {
            _ = try files.replaceItemAt(target, withItemAt: staging, options: .usingNewMetadataOnly)
        } else {
            try files.moveItem(at: staging, to: target)
        }
        return target
    }
}
