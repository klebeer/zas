import SwiftUI
import UniformTypeIdentifiers

struct Dashboard: View {
    @ObservedObject var model: Panel
    #if REEDER_FILTER
    @StateObject private var reeder = ReederController()
    #endif
    @AppStorage("blocked") private var blocked = ""
    @AppStorage("allowed") private var allowed = ""
    @Environment(\.scenePhase) var phase

    func perform(_ action: () throws -> Void) {
        model.notice = ""
        do { try action() } catch { model.notice = error.localizedDescription }
    }
    func selection() throws -> String {
        let names = try Rules.effective(base: model.base, added: blocked, allowed: allowed)
        guard !names.isEmpty else { throw Problem("Empty selection. Use Disable to remove all rules.") }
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
                Label("Local filters · No telemetry", systemImage: "lock.fill")
                    .font(.callout).foregroundStyle(.white.opacity(0.85))
            }
            Spacer()
            Button {
                model.refresh()
                #if REEDER_FILTER
                reeder.refresh()
                #endif
            } label: {
                Image(systemName: "arrow.clockwise").font(.title3).frame(width: 30, height: 30)
            }.buttonStyle(.plain).help("Refresh").accessibilityLabel("Refresh")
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
                Text("Protection").font(.title2.bold())
                Spacer()
                Button("Set up browsers") { model.prepareBrowsers() }
                    .buttonStyle(.borderedProminent)
            }
            VStack(spacing: 0) {
                #if REEDER_FILTER
                row("newspaper", "Reeder Classic · Beta", reeder.status, enabled: reeder.configured) {
                    if reeder.busy { ProgressView().controlSize(.small) }
                    Button(reeder.configured ? "Disable" : "Enable…") {
                        if reeder.configured { reeder.disable() } else { reeder.confirm = true }
                    }.disabled(reeder.busy)
                }
                .onAppear {
                    reeder.refresh()
                }
                .alert(reeder.configured ? "Update the Reeder filter?" : "Enable the Reeder network filter?", isPresented: $reeder.confirm) {
                    Button("Continue") { reeder.enable() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("macOS provides connection metadata for web ports across apps. Only listed hosts attributed to Reeder Classic are blocked. No traffic logs, page inspection or DNS changes.")
                }
                .alert("Reeder filter", isPresented: Binding(get: { reeder.error != nil }, set: { if !$0 { reeder.error = nil } })) {
                    Button("OK") { reeder.error = nil }
                } message: { Text(reeder.error ?? "") }
                Divider().padding(.leading, 64)
                #endif
                row("desktopcomputer", "System-wide", model.status, enabled: model.active) {
                    if model.signed {
                        Button(model.active ? "Disable" : "Enable") {
                            perform { try model.change(model.active ? "" : selection()) }
                        }
                    } else {
                        Button("Manual setup…") { model.showManual = true }
                    }
                }
                Divider().padding(.leading, 64)
                row("safari", "Safari", model.safari == "On" ? "On · Rules loaded" : model.safari,
                    enabled: model.safari == "On") {
                    Button(model.safari == "Off" ? "Enable…" : "Settings…") { model.openSafari() }
                }
                Divider().padding(.leading, 64)
                row("globe", "Chrome", "Manage the extension in Chrome.") {
                    Button("Set up…") { model.openChrome() }
                }
            }.background(.background, in: RoundedRectangle(cornerRadius: 14))
            Label("System-wide filtering changes hosts for all users. Safari and Chrome have separate rules and require your approval.", systemImage: "info.circle")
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
        panel.nameFieldStringValue = "domains.txt"
        if panel.runModal() == .OK, let url = panel.url {
            try data.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("System rules").font(.title2.bold())
                Spacer()
                Text("List · " + model.source).foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                editor("Also block", $blocked)
                editor("Always allow", $allowed)
            }
            Text("One exact hostname per line. Allowed names take priority. Drafts are saved automatically.")
                .foregroundStyle(.secondary).font(.callout)
            HStack {
                Menu("Manage list") {
                    Button("Import signed list…") { perform { try model.importList() } }
                    Button("Restore built-in list") {
                        perform {
                            try FileManager.default.removeItem(at: model.saved)
                            model.load()
                            model.notice = "Built-in list selected. Apply or export your selection."
                        }
                    }.disabled(model.source == "Built-in")
                }.fixedSize()
                Button("Export…") { perform { try export() } }
                Spacer()
                if model.signed {
                    Button(model.active ? "Apply changes" : "Enable system-wide") {
                        perform { try model.change(selection()) }
                    }.buttonStyle(.borderedProminent)
                } else {
                    Button("Manual setup…") { model.showManual = true }
                }
            }
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Privacy and permissions").font(.title2.bold())
            VStack(spacing: 0) {
                row("lock.shield", "No browsing history", "Lists and exceptions stay on your Mac. Other users can see domains added to hosts.") { }
                Divider()
                row("network", "Keep your DNS provider", "No proxy or root certificate is installed. Allowed requests use your existing network settings.") { }
                Divider()
                row("person.badge.key", "System service", "Removing the service clears system rules. Manage browser extensions in each browser.") { }
            }.background(.background, in: RoundedRectangle(cornerRadius: 14))
            if model.signed {
                Button("Remove rules and service…", role: .destructive) { model.confirmRemoval = true }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 20) {
                Picker("Section", selection: $model.page) {
                    Text("Overview").tag(0)
                    Text("Rules").tag(1)
                    Text("Privacy").tag(2)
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
                Text(model.pending.isEmpty ? (model.notice.isEmpty ? "System rules affect all users on this Mac." : model.notice) : model.pending)
                    .font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if !model.pending.isEmpty {
                    Button("Cancel") { model.cancelSetup() }.disabled(model.busy)
                } else {
                    Text("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.frame(minHeight: 30).padding(.horizontal, 24).padding(.vertical, 8)
        }.frame(width: 584)
            .alert("Remove system-wide protection?", isPresented: $model.confirmRemoval) {
                Button("Remove", role: .destructive) { perform { try model.change("", uninstall: true) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the system rules and service. Safari and Chrome extensions will stay installed.")
            }
            .sheet(isPresented: $model.showChrome) {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Set up Chrome", systemImage: "puzzlepiece.extension")
                        .font(.title2.bold())
                    Text("1. Open a new tab in Chrome, paste this address and press Return.")
                    HStack {
                        Text("chrome://extensions").font(.body.monospaced()).textSelection(.enabled)
                        Spacer()
                        Button("Copy address and open Chrome") { model.copyAndLaunchChrome() }
                            .buttonStyle(.borderedProminent)
                    }
                    Divider()
                    Text("2. Turn on Developer mode. Drag the folder below onto the Extensions page, or select it using Load unpacked.")
                    if let folder = model.chromeFolder {
                        HStack {
                            Label("ZasChrome", systemImage: "folder.fill")
                                .padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                                .draggable(folder)
                            Spacer()
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                        }
                    }
                    Text("Already loaded from this folder? Click Reload on the ¡Zas! extension.")
                        .foregroundStyle(.secondary)
                    if !model.notice.isEmpty { Text(model.notice).foregroundStyle(.secondary) }
                    HStack {
                        Spacer()
                        Button("Done") { model.showChrome = false }.keyboardShortcut(.cancelAction)
                    }
                }.padding(24).frame(width: 490)
            }
            .sheet(isPresented: $model.showManual) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Manual setup").font(.title2.bold())
                    Text("This build has no signing team. Export the list to Downloads as domains.txt and review it before authorizing changes in Terminal.")
                    let tool = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/AddBlockerHelper").path
                    let escaped = "'" + tool.replacingOccurrences(of: "'", with: "'\\''") + "'"
                    Text("Apply system-wide").bold()
                    Text("sudo " + escaped + " --apply < ~/Downloads/domains.txt").font(.body.monospaced()).textSelection(.enabled)
                    Text("Remove rules").bold()
                    Text("sudo " + escaped + " --remove").font(.body.monospaced()).textSelection(.enabled)
                    Button("Close") { model.showManual = false }.keyboardShortcut(.defaultAction)
                }.padding(24).frame(width: 550)
            }
            .onChange(of: phase) { _, value in if value == .active { model.refresh() } }
    }
}
