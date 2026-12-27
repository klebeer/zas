import WebKit

let rules = try String(contentsOfFile: "dist/blockerList.json", encoding: .utf8)
let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: path, withIntermediateDirectories: false)
let store = WKContentRuleListStore(url: path)!
store.compileContentRuleList(forIdentifier: "local", encodedContentRuleList: rules) { result, error in
    try? FileManager.default.removeItem(at: path)
    if let error { print(error.localizedDescription); exit(1) }
    print("WebKit · reglas compiladas")
    exit(result == nil ? 1 : 0)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 15) { exit(2) }
RunLoop.main.run()
