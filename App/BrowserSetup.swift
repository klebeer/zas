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
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") != nil else {
            notice = "Google Chrome is not installed."
            return
        }
        guard let source = Bundle.main.url(forResource: "ZasChrome", withExtension: nil) else {
            notice = "The Chrome extension is missing. Reinstall ¡Zas!."
            return
        }
        do {
            chromeFolder = try ChromePackage.prepare(source: source, support: .applicationSupportDirectory)
            notice = ""
            showChrome = true
        } catch {
            notice = "Could not prepare the Chrome extension. " + error.localizedDescription
        }
    }

    func copyAndLaunchChrome() {
        // Chrome internal pages cannot be opened through Launch Services.
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString("chrome://extensions", forType: .string),
              let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") else {
            notice = "Enter chrome://extensions in a new Chrome tab."
            return
        }
        let options = NSWorkspace.OpenConfiguration()
        options.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: chrome, configuration: options) { _, error in
            DispatchQueue.main.async {
                if error != nil { self.notice = "Open Chrome and paste the copied address in a new tab." }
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
