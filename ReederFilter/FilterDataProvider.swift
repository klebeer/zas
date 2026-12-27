import NetworkExtension
import Network

final class FilterDataProvider: NEFilterDataProvider {
    private let policy: ReederPolicy = {
        guard let url = Bundle.main.url(forResource: "domains", withExtension: "txt"),
              let source = try? String(contentsOf: url, encoding: .utf8),
              let domains = try? Rules.parse(source) else { return ReederPolicy(domains: []) }
        guard let file = Bundle.main.url(forResource: "easylist", withExtension: "txt"),
              let data = try? String(contentsOf: file, encoding: .utf8) else { return ReederPolicy(domains: []) }
        let names = data.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") }
        return ReederPolicy(domains: domains, community: Set(names.map(String.init)))
    }()

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        guard ReederIdentity.requirement != nil, !policy.domains.isEmpty else {
            completionHandler(Problem("The bundled Reeder policy could not be loaded."))
            return
        }
        // WebKit may provide the host only after the kernel evaluates its rules.
        // Restrict candidates to web ports and decide using exact names below.
        let addresses: [Network.NWEndpoint.Host] = [.ipv4(.any), .ipv6(.any)]
        let rules = addresses.flatMap { host in
            [Network.NWEndpoint.Port.http, .https].map { port in
                let endpoint = Network.NWEndpoint.hostPort(host: host, port: port)
                let network = NENetworkRule(destinationNetworkEndpoint: endpoint, prefix: 0, protocol: .any)
                return NEFilterRule(networkRule: network, action: .filterData)
            }
        }
        apply(NEFilterSettings(rules: rules, defaultAction: .allow), completionHandler: completionHandler)
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard let socket = flow as? NEFilterSocketFlow else { return .allow() }
        let blocked = policy.blocks(outbound: socket.direction == .outbound,
                                    hostname: socket.remoteHostname,
                                    webKitHost: { socket.url?.host }) {
            ReederIdentity.matches(token: socket.sourceAppAuditToken ?? socket.sourceProcessAuditToken)
        }
        return blocked ? .drop() : .allow()
    }
}
