import Foundation

@main enum CheckChromePackage {
    static func main() throws {
        let files = FileManager.default
        let source = URL(fileURLWithPath: "dist/chrome", isDirectory: true)
        let support = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: support) }
        let folder = try ChromePackage.prepare(source: source, support: support)
        let metadata = folder.appendingPathComponent("_metadata")
        try files.createDirectory(at: metadata, withIntermediateDirectories: false)
        try Data().write(to: metadata.appendingPathComponent("index"))
        let updated = try ChromePackage.prepare(source: source, support: support)
        precondition(folder == updated && !files.fileExists(atPath: metadata.path))
        for item in try files.contentsOfDirectory(atPath: source.path) {
            precondition(files.contentsEqual(atPath: source.appendingPathComponent(item).path,
                                             andPath: updated.appendingPathComponent(item).path))
        }
        do {
            _ = try ChromePackage.prepare(source: support.appendingPathComponent("missing"), support: support)
            fatalError("Missing input accepted")
        } catch {
            precondition(files.fileExists(atPath: folder.appendingPathComponent("manifest.json").path))
        }
        print("Chrome package passed · stable directory, fresh rules and missing source")
    }
}
