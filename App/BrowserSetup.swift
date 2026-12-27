import AppKit
import SafariServices
import ServiceManagement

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
            notice = "No se encontró Chrome o su extensión local."
            return
        }
        // Leave the signed folder in place so unpacked installs keep a stable path.
        workspace.open([settings], withApplicationAt: chrome, configuration: .init()) { _, error in
            DispatchQueue.main.async {
                self.notice = error == nil
                    ? "Chrome · En modo de desarrollador, arrastra ZasChrome a Extensiones."
                    : "Abre chrome://extensions en Chrome y arrastra la carpeta seleccionada en modo de desarrollador."
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            }
        }
    }

    func cancelSetup() {
        setupTask?.cancel()
        setupTask = nil
        pending = ""
    }

    func activateAll(_ list: String) throws {
        guard setupTask == nil, !busy else { return }
        _ = try Service.requirement(for: Service.label)
        if service.status == .notRegistered { try service.register() }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        pending = "Esperando autorización de macOS"
        setupTask = Task { @MainActor in
            do {
                for _ in 0..<180 {
                    try Task.checkCancellation()
                    if self.service.status == .enabled { break }
                    try await Task.sleep(for: .seconds(1))
                }
                try Task.checkCancellation()
                guard self.service.status == .enabled else { throw Problem("Autorización pendiente en macOS.") }
                self.pending = "Aplicando protección global"
                try self.change(list) { success in
                    guard success, !self.pending.isEmpty else { self.cancelSetup(); return }
                    self.prepareBrowsers()
                }
                // The XPC callback takes ownership of the next step.
                self.setupTask = nil
                return
            } catch is CancellationError { return }
            catch { self.notice = error.localizedDescription; self.cancelSetup() }
        }
    }

    func prepareBrowsers() {
        pending = "Confirma ¡Zas! en Safari para continuar con Chrome"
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
            self.notice = "Safari sigue pendiente. Puedes abrir Chrome por separado."
        }
    }
}
