#if REEDER_FILTER
import SwiftUI
import NetworkExtension
import SystemExtensions

@MainActor
final class ReederController: NSObject, ObservableObject, @preconcurrency OSSystemExtensionRequestDelegate {
    @Published private(set) var configured = false
    @Published private(set) var busy = false
    @Published private(set) var status = "Checking configuration"
    @Published var confirm = false
    @Published var error: String?
    private let manager = NEFilterManager.shared()
    private let filterID = (Bundle.main.bundleIdentifier ?? "org.addblocker.local") + ".reeder"
    private var promptOnLaunch = CommandLine.arguments.contains("--setup-reeder")
    private var activation: OSSystemExtensionRequest?

    private func load() async throws {
        try await manager.loadFromPreferences()
        if let config = manager.providerConfiguration,
           config.filterDataProviderBundleIdentifier != filterID {
            throw Problem("Another provider owns this configuration. No changes made.")
        }
        configured = manager.isEnabled && manager.providerConfiguration?.filterDataProviderBundleIdentifier == filterID
    }

    private func finish(_ message: String) {
        busy = false
        status = message
    }

    private func fail(_ cause: Error) {
        let detail = cause as NSError
        let context = detail.domain == OSSystemExtensionErrorDomain
            ? "macOS could not activate the Reeder extension. System-wide protection can stay off."
            : "Could not configure the Reeder filter."
        error = "\(context)\n\n\(detail.localizedDescription) (\(detail.domain) \(detail.code))"
        finish("Check filter settings")
    }

    func refresh() {
        guard !busy else { return }
        busy = true
        Task {
            do {
                try await load()
                if promptOnLaunch {
                    promptOnLaunch = false
                    confirm = !configured
                }
                finish(configured ? "Enabled · Coverage depends on WebKit" : "Off · Reeder Classic only")
            } catch { fail(error) }
        }
    }

    func enable() {
        guard !busy else { return }
        guard Bundle.main.bundleURL.deletingLastPathComponent().path == "/Applications" else {
            error = "Move ¡Zas! to Applications before enabling the filter."
            return
        }
        busy = true
        status = "Requesting system extension"
        let request = OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier: filterID, queue: .main)
        activation = request
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func disable() {
        guard !busy else { return }
        busy = true
        Task {
            do {
                try await load()
                if manager.providerConfiguration != nil { try await manager.removeFromPreferences() }
                try await load()
                guard !configured else { throw Problem("macOS still reports the filter as enabled.") }
                finish("Off · Reeder Classic only")
            } catch { fail(error) }
        }
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        status = "Approve the extension in System Settings"
    }

    func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension old: OSSystemExtensionProperties,
                 withExtension new: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        guard old.bundleIdentifier == filterID, new.bundleIdentifier == filterID,
              old.bundleVersion.compare(new.bundleVersion, options: .numeric) != .orderedDescending else { return .cancel }
        return .replace
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError cause: Error) {
        activation = nil
        fail(cause)
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        activation = nil
        guard result == .completed else {
            finish("Restart macOS, then enable the filter again")
            return
        }
        status = "Waiting for network filter approval"
        Task {
            do {
                try await load()
                let config = NEFilterProviderConfiguration()
                config.filterSockets = true
                config.filterPackets = false
                config.filterDataProviderBundleIdentifier = filterID
                manager.providerConfiguration = config
                manager.localizedDescription = "¡Zas! for Reeder Classic"
                manager.grade = .firewall
                manager.isEnabled = true
                try await manager.saveToPreferences()
                try await load()
                guard configured else { throw Problem("macOS did not enable the filter.") }
                finish("Enabled · Coverage depends on WebKit")
            } catch { fail(error) }
        }
    }
}
#endif
