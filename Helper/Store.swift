import Foundation
import Darwin

enum Store {
    static let hosts = URL(fileURLWithPath: "/private/etc/hosts")
    static func apply(_ list: String) throws {
        guard geteuid() == 0 else { throw Problem("Se requiere autorización de administrador.") }
        let names = try Rules.parse(list)
        guard list.isEmpty || !names.isEmpty else { throw Problem("Lista vacía.") }
        try replace(hosts, names: names)
    }

    // The daemon never accepts a path, command or target address from its client.
    static func replace(_ url: URL, names: Set<String>) throws {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw Problem("No se pudo abrir hosts.") }
        defer { close(fd) }
        var st = stat()
        guard flock(fd, LOCK_EX | LOCK_NB) == 0, fstat(fd, &st) == 0,
              st.st_mode & S_IFMT == S_IFREG, st.st_nlink == 1, st.st_uid == geteuid(),
              st.st_mode & 0o022 == 0, st.st_size < 16_000_000 else {
            throw Problem("Archivo ocupado, demasiado grande o con permisos inesperados.")
        }
        let before = try Data(contentsOf: url)
        guard let input = String(data: before, encoding: .utf8) else { throw Problem("hosts no es UTF-8.") }
        let after = Data(try Hosts.render(input, names: names).utf8)
        guard after.count < 16_000_000 else { throw Problem("Resultado demasiado grande.") }
        if before == after { return }
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        let tmp = dir.appendingPathComponent(".addblocker-" + UUID().uuidString)
        try fm.copyItem(at: url, to: tmp)
        defer { try? fm.removeItem(at: tmp) }
        let file = try FileHandle(forWritingTo: tmp)
        try file.truncate(atOffset: 0)
        try file.write(contentsOf: after)
        try file.synchronize()
        try file.close()
        var current = stat()
        guard lstat(url.path, &current) == 0, current.st_ino == st.st_ino,
              try Data(contentsOf: url) == before else { throw Problem("hosts cambió durante la operación.") }
        let backup = dir.appendingPathComponent(".addblocker.previous")
        let saved = tmp.appendingPathExtension("old")
        try fm.copyItem(at: url, to: saved)
        defer { try? fm.removeItem(at: saved) }
        guard rename(saved.path, backup.path) == 0,
              try Data(contentsOf: url) == before, rename(tmp.path, url.path) == 0 else {
            throw Problem("No se pudo reemplazar hosts.")
        }
    }
}
