import SwiftUI
import ServiceManagement
import SafariServices
import UniformTypeIdentifiers

@main
struct Zas: App {
    @StateObject private var model = Panel()
    var body: some Scene {
        Window("¡Zas!", id: "panel") {
            Dashboard(model: model)
        }.windowResizability(.contentSize)
        MenuBarExtra("¡Zas!", systemImage: model.active || model.safari == "On" ? "bolt.shield.fill" : "bolt.shield") {
            Tray(model: model)
        }
    }
}

struct Tray: View {
    @Environment(\.openWindow) var open
    @ObservedObject var model: Panel
    var body: some View {
        Text("Mac · \(model.status)")
        Text("Safari · \(model.safari)")
        Divider()
        Button("Open ¡Zas!") { open(id: "panel"); NSApp.activate(ignoringOtherApps: true) }
        Button("Quit and keep rules") { NSApp.terminate(nil) }
    }
}

@MainActor final class Panel: ObservableObject {
    @Published var page = 0
    @Published var confirmRemoval = false
    @Published var status = "Not checked"
    @Published var active = false
    @Published var notice = ""
    @Published var busy = false
    @Published var showChrome = false
    @Published var chromeFolder: URL?
    @Published var showManual = false
    @Published var base = ""
    @Published var source = "Built-in"
    @Published var pending = ""
    var setupTask: Task<Void, Never>?
    @Published var safari = "Not checked"
    private var safariRequest: UUID?
    private var safariLoaded = false

    func reportSafari(_ value: String) {
        safari = value
        if CommandLine.arguments.contains("--check-safari") {
            FileHandle.standardOutput.write(Data(("Safari · " + value + "\n").utf8))
        }
    }

    func refreshSafari() {
        guard safariRequest == nil else { return }
        let request = UUID()
        safariRequest = request
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            guard self.safariRequest == request else { return }
            self.safariRequest = nil
            self.reportSafari("No response")
            self.notice = "Safari did not confirm the reload. Select Refresh to try again."
        }
        SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: Self.safariID) { state, error in
            DispatchQueue.main.async {
                guard self.safariRequest == request else { return }
                guard let state else {
                    self.safariRequest = nil
                    self.safariLoaded = false
                    let code = (error as NSError?).map { "\($0.domain) \($0.code)" } ?? "no details"
                    self.reportSafari("Error · " + code)
                    self.notice = "Safari · " + (error?.localizedDescription ?? "Status unavailable.")
                    return
                }
                guard state.isEnabled else {
                    self.safariRequest = nil
                    self.safariLoaded = false
                    self.reportSafari("Off")
                    return
                }
                if self.safariLoaded {
                    self.safariRequest = nil
                    self.reportSafari("On")
                    return
                }
                self.reportSafari("Loading rules")
                SFContentBlockerManager.reloadContentBlocker(withIdentifier: Self.safariID) { error in
                    DispatchQueue.main.async {
                        guard self.safariRequest == request else { return }
                        self.safariRequest = nil
                        self.safariLoaded = error == nil
                        self.reportSafari(error == nil ? "On" : "Reload failed")
                        if let error { self.notice = "Safari · " + error.localizedDescription }
                    }
                }
            }
        }
    }
    let signed = (try? Service.requirement(for: Service.label)) != nil
    let service = SMAppService.daemon(plistName: Service.label + ".plist")
    let saved = URL.applicationSupportDirectory.appendingPathComponent("org.addblocker.local/local.abl")
    var connection: NSXPCConnection?

    init() {
        load()
        refresh()
        if CommandLine.arguments.contains("--setup-chrome") {
            openChrome()
        } else if CommandLine.arguments.contains("--setup-browsers") {
            prepareBrowsers()
        }
    }
    func load() {
        do {
            guard let resource = Bundle.main.url(forResource: "domains", withExtension: "txt") else {
                throw Problem("The bundled list is missing.")
            }
            base = try String(contentsOf: resource, encoding: .utf8)
            source = "Built-in"
            if FileManager.default.fileExists(atPath: saved.path) {
                base = try verified(Data(contentsOf: saved))
                source = "Imported · Ed25519"
            }
        } catch { notice = error.localizedDescription }
    }
    func verified(_ data: Data) throws -> String {
        guard let url = Bundle.main.url(forResource: "public", withExtension: "txt"),
              let key = Data(base64Encoded: try String(contentsOf: url, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)), key.count == 32 else {
            throw Problem("No trusted key. Set a public key before building as described in the development guide.")
        }
        return try Rules.verify(data, key: key)
    }
    func importList() throws {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "abl") ?? .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: Rules.maxSize + 65) ?? Data()
        _ = try verified(data)
        try FileManager.default.createDirectory(at: saved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: saved, options: .atomic)
        load()
        notice = "List verified. Apply or export your selection."
    }
    func refresh() {
        do {
            let hosts = try String(contentsOfFile: "/private/etc/hosts", encoding: .utf8)
            let section = try Hosts.split(hosts).section
            active = !section.isEmpty
            status = active ? "On · \(section.split(separator: "\n").count / 2) domains" : "Off"
        } catch { status = "Unknown status"; active = false; notice = error.localizedDescription }
        refreshSafari()
    }
    func change(_ list: String, uninstall: Bool = false) throws {
        let requirement = try Service.requirement(for: Service.label)
        if service.status == .notRegistered && !list.isEmpty { try service.register() }
        guard service.status == .enabled else {
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            throw Problem("System-wide only · Approve the background service in System Settings.")
        }
        busy = true
        let link = NSXPCConnection(machServiceName: Service.label, options: .privileged)
        connection = link
        link.setCodeSigningRequirement(requirement)
        link.remoteObjectInterface = NSXPCInterface(with: HostControl.self)
        link.resume()
        let finish: (String?) -> Void = { message in
            DispatchQueue.main.async {
                guard self.connection === link else { return }
                self.connection = nil
                link.invalidate()
                self.busy = false
                self.notice = message ?? "Changes applied."
                if message == nil && uninstall {
                    do { try self.service.unregister(); self.notice = "Service removed." }
                    catch { self.notice = error.localizedDescription }
                }
                self.refresh()
            }
        }
        let proxy = link.remoteObjectProxyWithErrorHandler { finish($0.localizedDescription) } as? HostControl
        proxy?.update(list, reply: finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { finish("No response. Refresh the status before retrying.") }
    }
}
