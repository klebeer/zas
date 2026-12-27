import AppKit
import SafariServices

extension Panel {
    static let safariID = (Bundle.main.bundleIdentifier ?? "org.addblocker.local") + ".safari"

    func openSafari() {
        SFSafariApplication.showPreferencesForExtension(withIdentifier: Self.safariID) { error in
            DispatchQueue.main.async {
                if let error {
                    self.cancelSetup()
                    self.notice = "Safari · " + error.localizedDescription
                }
            }
        }
    }

    func openChrome() {
        let workspace = NSWorkspace.shared
        guard let chrome = workspace.urlForApplication(withBundleIdentifier: "com.google.Chrome"),
              let folder = Bundle.main.url(forResource: "ZasChrome", withExtension: nil),
              let settings = URL(string: "chrome://extensions/") else {
            notice = "Chrome or the bundled extension could not be found."
            return
        }
        // Leave the signed folder in place so unpacked installs keep a stable path.
        workspace.open([settings], withApplicationAt: chrome, configuration: .init()) { _, error in
            DispatchQueue.main.async {
                self.notice = error == nil
                    ? "Chrome · Enable Developer mode and drag ZasChrome onto the Extensions page."
                    : "Open chrome://extensions, enable Developer mode and drag the selected folder onto the page."
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            }
        }
    }

    func cancelSetup() {
        setupTask?.cancel()
        setupTask = nil
        pending = ""
    }

    func prepareBrowsers() {
        cancelSetup()
        pending = "Enable ¡Zas! in Safari to continue to Chrome"
        setupTask = Task { @MainActor in
            defer { if !Task.isCancelled { self.cancelSetup() } }
            for attempt in 0..<180 {
                let enabled = await withCheckedContinuation { continuation in
                    SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: Self.safariID) { state, _ in
                        continuation.resume(returning: state?.isEnabled == true)
                    }
                }
                guard !Task.isCancelled else { return }
                if enabled {
                    self.refreshSafari()
                    self.openChrome()
                    return
                }
                if attempt == 0 { self.openSafari() }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
            self.notice = "Safari is still pending. You can set up Chrome separately."
        }
    }
}
