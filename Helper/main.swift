import Foundation

final class Daemon: NSObject, NSXPCListenerDelegate, HostControl {
    let queue = DispatchQueue(label: Service.label)
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // A system-wide change must not be available to standard accounts.
        var user = UUID().uuid
        var group = UUID().uuid
        var member: Int32 = 0
        guard mbr_uid_to_uuid(connection.effectiveUserIdentifier, &user) == 0,
              mbr_gid_to_uuid(80, &group) == 0,
              mbr_check_membership(&user, &group, &member) == 0, member == 1 else { return false }
        connection.exportedInterface = NSXPCInterface(with: HostControl.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }
    func update(_ list: String, reply: @escaping (String?) -> Void) {
        queue.async {
            do { try Store.apply(list); reply(nil) }
            catch { reply(error.localizedDescription) }
        }
    }
}

do {
    switch Array(CommandLine.arguments.dropFirst()) {
    case ["--remove"]: try Store.apply("")
    case ["--apply"]:
        var data = Data()
        while let chunk = try FileHandle.standardInput.read(upToCount: 65536), !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= Rules.maxSize else { throw Problem("Lista demasiado grande.") }
        }
        guard let list = String(data: data, encoding: .utf8), !list.isEmpty else { throw Problem("Lista inválida.") }
        try Store.apply(list)
    case []:
        let daemon = Daemon()
        let listener = NSXPCListener(machServiceName: Service.label)
        listener.setConnectionCodeSigningRequirement(try Service.requirement(for: "org.addblocker.local"))
        listener.delegate = daemon
        listener.resume()
        dispatchMain()
    default: throw Problem("Usa --apply < dominios.txt o --remove.")
    }
} catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
}
