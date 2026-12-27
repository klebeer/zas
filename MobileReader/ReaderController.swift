import UIKit
import UniformTypeIdentifiers
import WebKit

final class ReaderController: UIViewController, WKNavigationDelegate {
    var articleURL: URL?
    var onDone: (() -> Void)?
    private let status = UILabel()
    private let progress = UIActivityIndicatorView(style: .medium)
    private var browser: WKWebView?
    private var task: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        status.font = .preferredFont(forTextStyle: .headline)
        status.text = "Preparing local filters…"
        status.lineBreakMode = .byTruncatingMiddle
        let done = UIButton(type: .system)
        done.setTitle("Done", for: .normal)
        done.setContentCompressionResistancePriority(.required, for: .horizontal)
        done.addTarget(self, action: #selector(closeReader), for: .touchUpInside)
        let shield = UIImageView(image: UIImage(systemName: "bolt.shield.fill"))
        shield.tintColor = .systemIndigo
        shield.contentMode = .scaleAspectFit
        let bar = UIStackView(arrangedSubviews: [shield, status, progress, done])
        bar.spacing = 12
        bar.alignment = .center
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            bar.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            bar.topAnchor.constraint(equalTo: safe.topAnchor),
            bar.heightAnchor.constraint(greaterThanOrEqualToConstant: 54),
            shield.widthAnchor.constraint(equalToConstant: 24)
        ])
        progress.startAnimating()
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let links = items.flatMap { $0.attachments ?? [] }.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        }
        let direct = articleURL
        let provider = links.count == 1 ? links.first : nil
        task = Task { [weak self] in
            do {
                let url: URL
                if let direct {
                    url = direct
                } else if let provider {
                    let value = try await provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil)
                    guard let shared = value as? URL else {
                        self?.fail("Share an HTTPS article link.")
                        return
                    }
                    url = shared
                } else {
                    self?.fail("Share one HTTPS article link.")
                    return
                }
                guard Self.allowed(url) else {
                    self?.fail("Use an HTTPS article link.")
                    return
                }
                guard !Task.isCancelled else { return }
                let config = try await ReaderRules.configuration(bundle: .main)
                guard !Task.isCancelled, let self else { return }
                let web = WKWebView(frame: .zero, configuration: config)
                browser = web
                web.navigationDelegate = self
                web.translatesAutoresizingMaskIntoConstraints = false
                view.addSubview(web)
                NSLayoutConstraint.activate([
                    web.topAnchor.constraint(equalTo: bar.bottomAnchor),
                    web.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
                    web.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
                    web.trailingAnchor.constraint(equalTo: safe.trailingAnchor)
                ])
                status.text = url.host
                web.load(URLRequest(url: url))
            } catch { self?.fail("Could not open with filters.") }
        }
    }

    private static func allowed(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.isEmpty == false && url.user == nil && url.password == nil
    }

    private func fail(_ text: String) {
        progress.stopAnimating()
        status.numberOfLines = 0
        status.text = text
    }

    @objc private func closeReader() {
        task?.cancel()
        browser?.stopLoading()
        onDone?()
        extensionContext?.completeRequest(returningItems: nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let frame = action.targetFrame, let url = action.request.url,
              Self.allowed(url) || (!frame.isMainFrame && url.absoluteString == "about:blank") else {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        status.text = webView.url?.host
        progress.stopAnimating()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { fail("Could not load this page.") }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        fail("Reopen this link to try again.")
    }
}
