import SwiftUI
import UniformTypeIdentifiers

struct Dashboard: View {
    @ObservedObject var model: Panel
    @AppStorage("blocked") private var blocked = ""
    @AppStorage("allowed") private var allowed = ""
    @Environment(\.scenePhase) var phase

    func perform(_ action: () throws -> Void) {
        model.notice = ""
        do { try action() } catch { model.notice = error.localizedDescription }
    }
    func selection() throws -> String {
        let names = try Rules.effective(base: model.base, added: blocked, allowed: allowed)
        guard !names.isEmpty else { throw Problem("Lista vacía. Usa Desactivar.") }
        let list = names.sorted().joined(separator: "\n")
        _ = try Rules.parse(list)
        return list
    }

    private var locked: Bool { !model.pending.isEmpty || model.busy }

    private static let artwork: NSImage = {
        guard let url = Bundle.main.url(forResource: "Zas", withExtension: "icns"),
              let icon = NSImage(contentsOf: url) else { return NSApp.applicationIconImage }
        return icon
    }()

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: Self.artwork)
                .resizable().frame(width: 74, height: 74).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("¡Zas!").font(.system(size: 28, weight: .bold, design: .rounded))
                Label("Filtros locales · Sin telemetría", systemImage: "lock.fill")
                    .font(.callout).foregroundStyle(.white.opacity(0.85))
            }
            Spacer()
            Button { model.refresh() } label: {
                Image(systemName: "arrow.clockwise").font(.title3).frame(width: 30, height: 30)
            }.buttonStyle(.plain).help("Actualizar estado").accessibilityLabel("Actualizar estado")
        }
        .foregroundStyle(.white).padding(.horizontal, 22).padding(.vertical, 14)
        .background(LinearGradient(colors: [Color(red: 0.13, green: 0.05, blue: 0.34),
                                            Color(red: 0.11, green: 0.14, blue: 0.32)],
                                   startPoint: .leading, endPoint: .trailing))
    }

    private func row<Actions: View>(_ icon: String, _ name: String, _ detail: String,
                                    enabled: Bool = false, @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title2)
                .foregroundStyle(enabled ? Color.teal : Color.secondary)
                .frame(width: 36, height: 36)
                .background((enabled ? Color.teal : Color.secondary).opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            actions()
        }.padding(.horizontal, 16).padding(.vertical, 12)
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Protección").font(.title2.bold())
                Spacer()
                if model.signed {
                    Button("Activar todo") { perform { try model.activateAll(selection()) } }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }
            }
            VStack(spacing: 0) {
                row("desktopcomputer", "Mac y Reeder", model.status, enabled: model.active) {
                    if model.signed {
                        Button(model.active ? "Desactivar" : "Activar") {
                            perform { try model.change(model.active ? "" : selection()) }
                        }
                    } else {
                        Button("Modo manual…") { model.showManual = true }
                    }
                }
                Divider().padding(.leading, 64)
                row("safari", "Safari", model.safari == "Activo" ? "Activo · Reglas cargadas" : model.safari,
                    enabled: model.safari == "Activo") {
                    Button(model.safari == "Inactivo" ? "Activar…" : "Ajustes…") { model.openSafari() }
                }
                Divider().padding(.leading, 64)
                row("globe", "Chrome", "La extensión se gestiona en Chrome.") {
                    Button("Configurar…") { model.openChrome() }
                }
            }.background(.background, in: RoundedRectangle(cornerRadius: 14))
            Label("El filtro del Mac modifica hosts para todos los usuarios. Safari y Chrome usan sus propias reglas y requieren tu confirmación.", systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func editor(_ title: String, _ names: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            TextEditor(text: names).font(.body.monospaced()).autocorrectionDisabled()
                .scrollContentBackground(.hidden).accessibilityLabel(title)
                .frame(height: 126).padding(8).background(.background, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func export() throws {
        let data = try selection()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "dominios.txt"
        if panel.runModal() == .OK, let url = panel.url {
            try data.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Reglas del Mac").font(.title2.bold())
                Spacer()
                Text("Lista · " + model.source).foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                editor("Bloquear además", $blocked)
                editor("Permitir siempre", $allowed)
            }
            Text("Un dominio exacto por línea. Los permitidos tienen prioridad. El borrador se guarda automáticamente.")
                .foregroundStyle(.secondary).font(.callout)
            HStack {
                Menu("Gestionar lista") {
                    Button("Importar lista firmada…") { perform { try model.importList() } }
                    Button("Volver a la lista incluida") {
                        perform {
                            try FileManager.default.removeItem(at: model.saved)
                            model.load()
                            model.notice = "Lista incluida seleccionada. Aplica o exporta la lista."
                        }
                    }.disabled(model.source == "Incluida")
                }.fixedSize()
                Button("Exportar…") { perform { try export() } }
                Spacer()
                if model.signed {
                    Button(model.active ? "Aplicar cambios" : "Activar en el Mac") {
                        perform { try model.change(selection()) }
                    }.buttonStyle(.borderedProminent)
                } else {
                    Button("Modo manual…") { model.showManual = true }
                }
            }
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Privacidad y permisos").font(.title2.bold())
            VStack(spacing: 0) {
                row("lock.shield", "Sin historial de navegación", "Las listas y excepciones se guardan en el Mac. Los dominios añadidos a hosts son visibles para otros usuarios.") { }
                Divider()
                row("network", "Tu DNS se conserva", "No instalamos un proxy ni certificados. Las consultas permitidas siguen la configuración de red del sistema.") { }
                Divider()
                row("person.badge.key", "Servicio del sistema", "Quitar el servicio retira las reglas globales. Las extensiones se administran en cada navegador.") { }
            }.background(.background, in: RoundedRectangle(cornerRadius: 14))
            if model.signed {
                Button("Retirar reglas y servicio…", role: .destructive) { model.confirmRemoval = true }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 20) {
                Picker("Sección", selection: $model.page) {
                    Text("Resumen").tag(0)
                    Text("Reglas").tag(1)
                    Text("Privacidad").tag(2)
                }.pickerStyle(.segmented).labelsHidden()
                Group {
                    switch model.page {
                    case 1: rules
                    case 2: privacy
                    default: overview
                    }
                }.frame(maxWidth: .infinity, minHeight: 306, alignment: .topLeading)
            }.padding(.horizontal, 24).padding(.top, 18).disabled(locked)
            Divider()
            HStack(spacing: 10) {
                if locked { ProgressView().controlSize(.small) }
                Text(model.pending.isEmpty ? (model.notice.isEmpty ? "Los cambios del Mac se aplican a todos los usuarios." : model.notice) : model.pending)
                    .font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if !model.pending.isEmpty {
                    Button("Cancelar") { model.cancelSetup() }.disabled(model.busy)
                } else {
                    Text("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.frame(minHeight: 30).padding(.horizontal, 24).padding(.vertical, 8)
        }.frame(width: 584)
            .alert("¿Retirar la protección del Mac?", isPresented: $model.confirmRemoval) {
                Button("Retirar", role: .destructive) { perform { try model.change("", uninstall: true) } }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se quitarán las reglas globales y el servicio. Safari y Chrome conservarán sus extensiones.")
            }
            .sheet(isPresented: $model.showManual) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Activación manual").font(.title2.bold())
                    Text("Esta compilación local no tiene firma de equipo. Exporta la lista a Descargas como dominios.txt. Verifica el contenido antes de autorizar cambios en Terminal.")
                    let tool = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/AddBlockerHelper").path
                    let escaped = "'" + tool.replacingOccurrences(of: "'", with: "'\\''") + "'"
                    Text("Aplicar al Mac").bold()
                    Text("sudo " + escaped + " --apply < ~/Downloads/dominios.txt").font(.body.monospaced()).textSelection(.enabled)
                    Text("Retirar las reglas").bold()
                    Text("sudo " + escaped + " --remove").font(.body.monospaced()).textSelection(.enabled)
                    Button("Cerrar") { model.showManual = false }.keyboardShortcut(.defaultAction)
                }.padding(24).frame(width: 550)
            }
            .onChange(of: phase) { _, value in if value == .active { model.refresh() } }
    }
}
