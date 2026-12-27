import WebKit

// A synthetic document with no scripts, images or network loads.
let fixture = """
<style>.layout-rev,.layout-ad,ned-ad{display:flex;min-height:120px}
body > .layout-rev.layout-rev--leaderboard:not(.layout-rev--ensured){position:sticky;top:0}
ned-ad[ad-name="ad-slot-top-viewport"]{min-height:130px !important;display:flex}</style>
<div class="layout-rev layout-rev--leaderboard"><ned-ad ad-name="ad-slot-top-viewport">Banner superior</ned-ad></div>
<header>News</header>
<div class="banner-container banner-context"><div class="bannersaas" style="min-height:250px">Publicidad</div></div>
<section><p>First</p><div class="banner-context"><div class="bannersaas">Publicidad</div></div><p>Next</p></section>
<section><div class="sidebar banner-context"><div class="bannersaas">Publicidad</div></div><aside>Más leídas</aside></section>
<div class="layout-rev layout-rev--skyscraper"><ned-ad></ned-ad></div>
<div class="layout-ad layout-ad--leaderboard"></div>
<ned-ad ad-name="ad-slot-fixed-bottom"></ned-ad>
<section><h2>Pulso del día</h2><article>Noticia</article></section>
"""
final class Check: NSObject, WKNavigationDelegate {
    let view: WKWebView
    var cases = [("www.elcomercio.com", 3), ("elcomercio.com", 3), ("www.lahora.com.ec", 4), ("lahora.com.ec", 4), ("other.example", 7)]
    init(list: WKContentRuleList) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(list)
        view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1200, height: 800), configuration: config)
        super.init()
        view.navigationDelegate = self
    }
    func next() {
        guard let (host, _) = cases.first else { print("WebKit · El Comercio, La Hora and unrelated domain passed"); exit(0) }
        view.loadHTMLString(fixture, baseURL: URL(string: "https://" + host + "/"))
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        view.evaluateJavaScript("""
        [...document.querySelectorAll("body > *,section > .banner-context")].filter(e => e.offsetHeight > 0 && !e.matches("header, section")).length
        + ([...document.querySelectorAll("header,article,aside,p")].every(e => e.offsetHeight > 0) ? 0 : 100)
        """) { value, error in
            let (host, count) = self.cases.removeFirst()
            guard value as? Int == count else {
                print(host, "esperaba", count, "obtuve", value ?? "nil", error as Any); exit(1)
            }
            self.next()
        }
    }
}
_ = NSApplication.shared
var check: Check?
let data = try String(contentsOfFile: "dist/blockerList.json", encoding: .utf8)
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
let store = WKContentRuleListStore(url: dir)!
store.compileContentRuleList(forIdentifier: "test", encodedContentRuleList: data) { list, error in
    try? FileManager.default.removeItem(at: dir)
    guard let list else { print(error as Any); exit(1) }
    check = Check(list: list)
    check?.next()
}
DispatchQueue.main.asyncAfter(deadline: .now() + 15) { exit(2) }
RunLoop.main.run()
