import WebKit

@MainActor
enum ReaderRules {
    static func configuration(bundle: Bundle) async throws -> WKWebViewConfiguration {
        guard let file = bundle.url(forResource: "blockerList", withExtension: "json"),
              let store = WKContentRuleListStore.default() else { throw CocoaError(.fileNoSuchFile) }
        let source = try String(contentsOf: file, encoding: .utf8)
        let compiled: WKContentRuleList? = try await store.compileContentRuleList(
            forIdentifier: "zas-reader", encodedContentRuleList: source)
        guard let compiled else { throw CocoaError(.fileReadCorruptFile) }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(compiled)
        return config
    }
}
