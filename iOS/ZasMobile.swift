import SwiftUI
import SafariServices

@main
struct ZasMobile: App {
    var body: some Scene {
        WindowGroup { ProtectionView() }
    }
}

@MainActor
private struct ProtectionView: View {
    @Environment(\.scenePhase) private var phase
    @State private var enabled: Bool?
    @State private var busy = false
    @State private var message: String?
    @State private var article: Article?
    @State private var invalidLink = false
    @State private var search = ""
    private let identifier = (Bundle.main.bundleIdentifier ?? "") + ".safari"
    private let mint = Color(red: 0.27, green: 1, blue: 0.79)
    private static let domains: [String] = {
        let names = ["domains", "easylist"].flatMap { resource -> [String] in
            guard let url = Bundle.main.url(forResource: resource, withExtension: "txt"),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
            return text.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.hasPrefix("#") }
        }
        return Set(names).sorted()
    }()

    private func check() {
        guard !busy else { return }
        busy = true
        message = nil
        SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: identifier) { state, error in
            DispatchQueue.main.async {
                enabled = state?.isEnabled
                busy = false
                if state == nil { message = error?.localizedDescription ?? "Safari status unavailable." }
            }
        }
    }

    private func reload() {
        busy = true
        SFContentBlockerManager.reloadContentBlocker(withIdentifier: identifier) { error in
            DispatchQueue.main.async {
                busy = false
                message = error?.localizedDescription ?? "Rules reloaded. Refresh open tabs in Safari."
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: "bolt.shield.fill").font(.largeTitle).foregroundStyle(mint)
                            Text("¡Zas!").font(.system(.largeTitle, design: .rounded, weight: .bold))
                            Spacer()
                            Button(action: check) { Image(systemName: "arrow.clockwise").frame(width: 44, height: 44) }
                                .accessibilityLabel("Check Safari status").disabled(busy)
                        }
                        Text(enabled == true ? "Safari protection is on" : enabled == false ? "Safari protection is off" : busy ? "Checking Safari…" : "Check Safari settings")
                            .font(.title2.bold())
                        Text(enabled == true ? "Safari uses local rules to block ad requests and hide ad spaces." : "In Settings, go to Apps → Safari → Extensions and turn on ¡Zas! for Safari.")
                            .foregroundStyle(.white.opacity(0.86))
                        if enabled == true {
                            Button("Reload rules", action: reload).buttonStyle(ActionStyle(color: mint)).disabled(busy)
                        } else if #available(iOS 26.2, *) {
                            Button("Open Safari settings") {
                                SFSafariSettings.openExtensionsSettings(forIdentifiers: [identifier]) { error in
                                    if error != nil { message = "Open Settings manually and follow the steps above." }
                                }
                            }.buttonStyle(ActionStyle(color: mint))
                        } else {
                            Button("Check again", action: check).buttonStyle(ActionStyle(color: mint)).disabled(busy)
                        }
                    }
                    .padding(24).foregroundStyle(.white)
                    .background(LinearGradient(colors: [Color(red: 0.24, green: 0.1, blue: 0.55), Color(red: 0.08, green: 0.04, blue: 0.23)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 28))
                    if let message { Text(message).font(.callout).foregroundStyle(.secondary) }
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Open a filtered article", systemImage: "doc.text").font(.headline)
                        Text("Copy the article link from X or Reeder, then paste it here to open it with local filters.").font(.callout)
                        PasteButton(payloadType: URL.self) { urls in
                            guard let url = urls.first, url.scheme?.lowercased() == "https",
                                  url.host?.isEmpty == false, url.user == nil, url.password == nil else {
                                invalidLink = true
                                return
                            }
                            article = Article(url: url)
                        }.labelStyle(.titleAndIcon)
                    }.padding().frame(maxWidth: .infinity, alignment: .leading)
                        .background(.background, in: RoundedRectangle(cornerRadius: 16))
                    Text("On this device").font(.title2.bold())
                    NavigationLink {
                        List(Self.domains.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { Text($0) }
                            .searchable(text: $search, prompt: "Find a domain")
                            .navigationTitle("Blocked domains")
                    } label: {
                        HStack {
                            Label("\(Self.domains.count) bundled domains", systemImage: "list.bullet")
                            Spacer()
                            Image(systemName: "chevron.right")
                        }.font(.headline).padding().background(.background, in: RoundedRectangle(cornerRadius: 16))
                    }
                    Text("EasyList ad servers · The EasyList authors · CC BY-SA 3.0. Community rules cover third-party requests and subdomains.").font(.footnote).foregroundStyle(.secondary)
                    Label("Private by design", systemImage: "lock.fill").font(.headline)
                    Text("Safari applies the rules locally. ¡Zas! has no access to your browsing history and sends no telemetry. Your DNS settings stay unchanged.")
                    Label("Read with ¡Zas!", systemImage: "square.and.arrow.up").font(.headline)
                    Text("From X or Reeder, share the article link and choose Read with ¡Zas! under More. The page opens in a temporary session with local filters. The original app may still show ads.")
                }.frame(maxWidth: 560).padding(20).frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .sheet(item: $article) { item in
                ArticleView(url: item.url) { article = nil }
            }
            .alert("Copy an HTTPS article link first.", isPresented: $invalidLink) {
                Button("OK") {}
            }
            .onAppear(perform: check)
            .onChange(of: phase) { _, value in if value == .active { check() } }
        }
    }
}

private struct ActionStyle: ButtonStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.black)
            .padding(14).frame(maxWidth: .infinity).background(color, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct Article: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ArticleView: UIViewControllerRepresentable {
    let url: URL
    let onDone: () -> Void

    func makeUIViewController(context: Context) -> ReaderController {
        let controller = ReaderController()
        controller.articleURL = url
        controller.onDone = onDone
        return controller
    }

    func updateUIViewController(_ controller: ReaderController, context: Context) {}
}
