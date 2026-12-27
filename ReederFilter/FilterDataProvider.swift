import NetworkExtension
import Network

final class FilterDataProvider: NEFilterDataProvider {
    private let policy: ReederPolicy = {
        guard let url = Bundle.main.url(forResource: "domains", withExtension: "txt"),
              let source = try? String(contentsOf: url, encoding: .utf8),
              let domains = try? Rules.parse(source) else { return ReederPolicy(domains: []) }
        return ReederPolicy(domains: domains)
    }()

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        guard ReederIdentity.requirement != nil, !policy.domains.isEmpty, policy.domains.count <= 500 else {
            completionHandler(Problem("The bundled Reeder policy could not be loaded."))
            return
        }
        // Only ask for candidate HTTP(S) flows. The kernel's domain match
        // may include subdomains, so check exact names again before dropping.
        let rules = policy.domains.sorted().flatMap { name in
            [80, 443].map { port in
                let destination = NWEndpoint.hostPort(host: NWEndpoint.Host(name), port: NWEndpoint.Port(rawValue: UInt16(port))!)
                let network = NENetworkRule(destinationHostEndpoint: destination, protocol: .any)
                return NEFilterRule(networkRule: network, action: .filterData)
            }
        }
        apply(NEFilterSettings(rules: rules, defaultAction: .allow), completionHandler: completionHandler)
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard let socket = flow as? NEFilterSocketFlow else { return .allow() }
        let blocked = policy.blocks(outbound: socket.direction == .outbound, hostname: socket.remoteHostname) {
            ReederIdentity.matches(token: socket.sourceAppAuditToken)
        }
        return blocked ? .drop() : .allow()
    }
}
