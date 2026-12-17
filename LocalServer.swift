import Foundation
import Network
import Security

/// Tiny HTTPS file server bound to 127.0.0.1 (used for itms-services installs).
final class LocalServer {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "mds.server")
    private(set) var port: UInt16 = 0
    private(set) var isRunning = false
    var directory: URL = FileManager.default.temporaryDirectory

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    func start(p12: Data, password: String) async throws -> UInt16 {
        stop()
        var items: CFArray?
        let st = SecPKCS12Import(p12 as CFData, [kSecImportExportPassphrase as String: password] as CFDictionary, &items)
        guard st == errSecSuccess,
              let arr = items as? [[String: Any]],
              let first = arr.first,
              let idRef = first[kSecImportItemIdentity as String] else {
            throw AppError("Не удалось загрузить сертификат сервера (код \(st))")
        }
        let identity = idRef as! SecIdentity
        var extra: [SecCertificate] = []
        if let chain = first[kSecImportItemCertChain as String] as? [SecCertificate] { extra = Array(chain.dropFirst()) }
        let secId: sec_identity_t?
        if extra.isEmpty { secId = sec_identity_create(identity) }
        else { secId = sec_identity_create_with_certificates(identity, extra as CFArray) }
        guard let sid = secId else { throw AppError("Не удалось создать TLS-идентификатор") }

        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, sid)
        let params = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        let l = try NWListener(using: params)

        let p: UInt16 = try await withCheckedThrowingContinuation { cont in
            var finished = false
            l.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if !finished { finished = true; cont.resume(returning: l.port?.rawValue ?? 0) }
                case .failed(let e):
                    if !finished { finished = true; cont.resume(throwing: e) }
                case .cancelled:
                    if !finished { finished = true; cont.resume(throwing: AppError("Сервер остановлен")) }
                default: break
                }
            }
            l.newConnectionHandler = { [weak self] c in self?.handle(c) }
            l.start(queue: queue)
        }
        listener = l
        port = p
        isRunning = true
        return p
    }

    // MARK: requests

    private func handle(_ c: NWConnection) {
        c.start(queue: queue)
        c.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, _, error in
            guard let self = self, let data = data, error == nil,
                  let req = String(data: data, encoding: .utf8) else { c.cancel(); return }
            self.respond(c, request: req)
        }
    }

    private func mime(_ name: String) -> String {
        let n = name.lowercased()
        if n.hasSuffix(".plist") || n.hasSuffix(".xml") { return "text/xml" }
        if n.hasSuffix(".png") { return "image/png" }
        return "application/octet-stream"
    }

    private func respond(_ c: NWConnection, request: String) {
        let lines = request.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ")
        guard parts.count >= 2 else { c.cancel(); return }
        let method = String(parts[0])
        var path = String(parts[1])
        if let q = path.firstIndex(of: "?") { path = String(path[..<q]) }
        let name = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let fileURL = directory.appendingPathComponent(name)

        guard !name.isEmpty, !name.contains("/"), !name.contains(".."), method == "GET" || method == "HEAD",
              let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let total = (attrs[.size] as? NSNumber)?.int64Value,
              let fh = try? FileHandle(forReadingFrom: fileURL) else {
            let h = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            c.send(content: h.data(using: .utf8), contentContext: .finalMessage, isComplete: true,
                   completion: .contentProcessed { _ in c.cancel() })
            return
        }

        var start: Int64 = 0
        var end: Int64 = total - 1
        var partial = false
        if let rl = lines.first(where: { $0.lowercased().hasPrefix("range:") }),
           case let low = rl.lowercased(),
           let r = low.range(of: "bytes=") {
            let spec = String(low[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            let bits = spec.split(separator: "-", omittingEmptySubsequences: false)
            if bits.count == 2 {
                if bits[0].isEmpty, let n = Int64(bits[1]), n > 0 { start = max(0, total - n); partial = true }
                else if let a = Int64(bits[0]), a < total {
                    start = a
                    if let b = Int64(bits[1]), b >= a { end = min(b, total - 1) }
                    partial = true
                }
            }
        }
        let length = end - start + 1
        var header = partial ? "HTTP/1.1 206 Partial Content\r\n" : "HTTP/1.1 200 OK\r\n"
        header += "Content-Type: \(mime(name))\r\nContent-Length: \(length)\r\nAccept-Ranges: bytes\r\n"
        if partial { header += "Content-Range: bytes \(start)-\(end)/\(total)\r\n" }
        header += "Connection: close\r\n\r\n"

        if method == "HEAD" {
            try? fh.close()
            c.send(content: header.data(using: .utf8), contentContext: .finalMessage, isComplete: true,
                   completion: .contentProcessed { _ in c.cancel() })
            return
        }
        try? fh.seek(toOffset: UInt64(start))
        c.send(content: header.data(using: .utf8), completion: .contentProcessed { [weak self] err in
            if err != nil { try? fh.close(); c.cancel(); return }
            self?.stream(c, fh, remaining: length)
        })
    }

    private func stream(_ c: NWConnection, _ fh: FileHandle, remaining: Int64) {
        if remaining <= 0 {
            try? fh.close()
            c.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in c.cancel() })
            return
        }
        let n = Int(min(remaining, 262_144))
        let chunk = fh.readData(ofLength: n)
        if chunk.isEmpty { try? fh.close(); c.cancel(); return }
        c.send(content: chunk, completion: .contentProcessed { [weak self] err in
            if err != nil { try? fh.close(); c.cancel(); return }
            self?.stream(c, fh, remaining: remaining - Int64(chunk.count))
        })
    }
}
