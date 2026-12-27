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
        MenuBarExtra("¡Zas!", systemImage: model.active || model.safari == "Activo" ? "bolt.shield.fill" : "bolt.shield") {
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
        Button("Abrir ¡Zas!") { open(id: "panel"); NSApp.activate(ignoringOtherApps: true) }
        Button("Salir (conservar reglas)") { NSApp.terminate(nil) }
    }
}

@MainActor final class Panel: ObservableObject {
    @Published var page = 0
    @Published var confirmRemoval = false
    @Published var status = "Sin comprobar"
    @Published var active = false
    @Published var notice = ""
    @Published var busy = false
    @Published var showManual = false
    @Published var base = ""
    @Published var source = "Incluida"
    @Published var pending = ""
    var setupTask: Task<Void, Never>?
    @Published var safari = "Sin comprobar"
    private var safariRequest: UUID?
    private var safariLoaded = false

    func reportSafari(_ value: String) {
        safari = value
        if CommandLine.arguments.contains("--comprobar-safari") {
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
            self.reportSafari("Sin respuesta")
            self.notice = "Safari no confirmó la carga. Pulsa Actualizar estado para reintentar."
        }
        SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: Self.safariID) { state, error in
            DispatchQueue.main.async {
                guard self.safariRequest == request else { return }
                guard let state else {
                    self.safariRequest = nil
                    self.safariLoaded = false
                    let code = (error as NSError?).map { "\($0.domain) \($0.code)" } ?? "sin datos"
                    self.reportSafari("Error · " + code)
                    self.notice = "Safari · " + (error?.localizedDescription ?? "Estado no disponible.")
                    return
                }
                guard state.isEnabled else {
                    self.safariRequest = nil
                    self.safariLoaded = false
                    self.reportSafari("Inactivo")
                    return
                }
                if self.safariLoaded {
                    self.safariRequest = nil
                    self.reportSafari("Activo")
                    return
                }
                self.reportSafari("Cargando reglas")
                SFContentBlockerManager.reloadContentBlocker(withIdentifier: Self.safariID) { error in
                    DispatchQueue.main.async {
                        guard self.safariRequest == request else { return }
                        self.safariRequest = nil
                        self.safariLoaded = error == nil
                        self.reportSafari(error == nil ? "Activo" : "Error de recarga")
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
        if CommandLine.arguments.contains("--configurar-extensiones") {
            prepareBrowsers()
        }
    }
    func load() {
        do {
            guard let resource = Bundle.main.url(forResource: "domains", withExtension: "txt") else {
                throw Problem("Falta la lista incluida.")
            }
            base = try String(contentsOf: resource, encoding: .utf8)
            source = "Incluida"
            if FileManager.default.fileExists(atPath: saved.path) {
                base = try verified(Data(contentsOf: saved))
                source = "Importada · Ed25519"
            }
        } catch { notice = error.localizedDescription }
    }
    func verified(_ data: Data) throws -> String {
        guard let url = Bundle.main.url(forResource: "public", withExtension: "txt"),
              let key = Data(base64Encoded: try String(contentsOf: url, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)), key.count == 32 else {
            throw Problem("No hay clave de confianza. Configúrala al compilar según el README.")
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
        notice = "Lista verificada. Aplica o exporta la lista."
    }
    func refresh() {
        do {
            let hosts = try String(contentsOfFile: "/private/etc/hosts", encoding: .utf8)
            let section = try Hosts.split(hosts).section
            active = !section.isEmpty
            status = active ? "Activo · \(section.split(separator: "\n").count / 2) dominios" : "Inactivo"
        } catch { status = "Estado desconocido"; active = false; notice = error.localizedDescription }
        refreshSafari()
    }
    func change(_ list: String, uninstall: Bool = false, completion: ((Bool) -> Void)? = nil) throws {
        let requirement = try Service.requirement(for: Service.label)
        if service.status == .notRegistered && !list.isEmpty { try service.register() }
        guard service.status == .enabled else {
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            throw Problem("Autoriza el servicio en Ajustes del Sistema y vuelve a intentarlo.")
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
                self.notice = message ?? "Cambios aplicados."
                if message == nil && uninstall {
                    do { try self.service.unregister(); self.notice = "Servicio retirado." }
                    catch { self.notice = error.localizedDescription }
                }
                self.refresh()
                completion?(message == nil)
            }
        }
        let proxy = link.remoteObjectProxyWithErrorHandler { finish($0.localizedDescription) } as? HostControl
        proxy?.update(list, reply: finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { finish("Sin respuesta. Comprueba el estado antes de repetir.") }
    }
}
