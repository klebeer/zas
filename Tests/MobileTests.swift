import XCTest
import WebKit
import SafariServices

final class MobileTests: XCTestCase {
    @MainActor
    func testSharedArticle() async throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let reader = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("MobileReader.appex")))
        let direct = try XCTUnwrap(Bundle.main.url(forResource: "blockerList", withExtension: "json"))
        let shared = try XCTUnwrap(reader.url(forResource: "blockerList", withExtension: "json"))
        XCTAssertEqual(try Data(contentsOf: direct), try Data(contentsOf: shared))
        let config = try await ReaderRules.configuration(bundle: reader)
        XCTAssertFalse(config.websiteDataStore.isPersistent)
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 402, height: 800), configuration: config)
        let html = """
        <style>.layout-rev--square { min-height: 250px }</style>
        <figcaption>Photo</figcaption><div class="layout-rev layout-rev--square d-md-none">
        <ned-ad ad-name="ad-slot-single-content-mpu">Ad</ned-ad></div><strong>Author</strong><p>Article</p>
        """
        for host in ["www.elcomercio.com", "elcomercio.com", "other.example"] {
            let delegate = PageLoad()
            view.navigationDelegate = delegate
            view.loadHTMLString(html, baseURL: URL(string: "https://\(host)/"))
            await fulfillment(of: [delegate.ready], timeout: 10)
            let result = try await view.evaluateJavaScript("Array.from(document.body.children, e => e.offsetHeight > 0)")
            XCTAssertEqual(result as? [Bool], [true, host == "other.example", true, true])
        }
    }

    @MainActor
    func testEmbeddedBlocker() async throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let plugin = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("MobileBlocker.appex")))
        let identifier = try XCTUnwrap(plugin.bundleIdentifier)
        XCTAssertEqual(identifier, (Bundle.main.bundleIdentifier ?? "") + ".safari")
        let file = try XCTUnwrap(plugin.url(forResource: "blockerList", withExtension: "json"))
        let rules = try String(contentsOf: file, encoding: .utf8)
        let store = try XCTUnwrap(WKContentRuleListStore.default())
        let list = try await store.compileContentRuleList(forIdentifier: "mobile-test", encodedContentRuleList: rules)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(try XCTUnwrap(list))
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800), configuration: config)
        let html = "<main>Article</main><div class='ad-banner'>Ad</div><div class='banner-context'>Slot</div>"
        for host in ["www.lahora.com.ec", "other.example"] {
            let delegate = PageLoad()
            view.navigationDelegate = delegate
            view.loadHTMLString(html, baseURL: URL(string: "https://\(host)/"))
            await fulfillment(of: [delegate.ready], timeout: 10)
            let result = try await view.evaluateJavaScript("Array.from(document.body.children, e => e.offsetHeight > 0)")
            XCTAssertEqual(result as? [Bool], [true, false, host == "other.example"])
        }
    }
}

private final class PageLoad: NSObject, WKNavigationDelegate {
    let ready = XCTestExpectation(description: "Local fixture loaded")
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready.fulfill()
    }
}
