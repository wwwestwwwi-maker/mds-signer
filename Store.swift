import Foundation
import SwiftUI
import UIKit

@MainActor
final class Store: ObservableObject {
    @Published var ipas: [IPARecord] = []
    @Published var certs: [CertRecord] = []
    @Published var tab: AppTab = .library
    @Published var selIPA: UUID?
    @Published var selCert: UUID?
    @Published var busy: Busy?
    @Published var toast: String?
    @Published var result: IPARecord?
    @Published var removeExt = false
    @Published var diag: [String] = []
    @Published var serverInfo = "Не запущен"
    @Published var errorSheet: (title: String, text: String)?
    @Published var showImporter = false
    @Published var showAddCert = false

    let js = JSEngine()
    let server = LocalServer()
    private let fm = FileManager.default
    private var host = ""
    private var packStamp = Date.distantPast
    private var bgTask: UIBackgroundTaskIdentifier = .invalid

    private lazy var root: URL = {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MDS", isDirectory: true)
        try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()
    private var ipaDir: URL { sub("ipas") }
    private var serveDir: URL { sub("serve") }
    private func sub(_ n: String) -> URL {
        let u = root.appendingPathComponent(n, isDirectory: true)
        try? fm.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    func ipaURL(_ id: UUID) -> URL { ipaDir.appendingPathComponent("\(id.uuidString).ipa") }
    func iconURL(_ id: UUID) -> URL { ipaDir.appendingPathComponent("\(id.uuidString).png") }
    private func profileURL(_ id: UUID) -> URL { sub("certs").appendingPathComponent("\(id.uuidString).mobileprovision") }
    private var ipaIndex: URL { root.appendingPathComponent("library.json") }
    private var certIndex: URL { root.appendingPathComponent("certs.json") }

    init() { load() }

    // MARK: persistence

    private func encoder() -> JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
    private func decoder() -> JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }

    private func load() {
        if let d = try? Data(contentsOf: ipaIndex), let v = try? decoder().decode([IPARecord].self, from: d) { ipas = v }
        if let d = try? Data(contentsOf: certIndex), let v = try? decoder().decode([CertRecord].self, from: d) { certs = v }
        selIPA = ipas.first(where: { !$0.signed })?.id
        selCert = certs.first?.id
    }
    private func persist() {
        try? encoder().encode(ipas).write(to: ipaIndex, options: .atomic)
        try? encoder().encode(certs).write(to: certIndex, options: .atomic)
    }

    func say(_ s: String) { toast = s }
    private func log(_ s: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        diag.append("\(f.string(from: Date())) \(s)")
        if diag.count > 80 { diag.removeFirst() }
    }

    func icon(for r: IPARecord) -> UIImage? { UIImage(contentsOfFile: iconURL(r.id).path) }

    // MARK: IPA import / delete

    func importIPA(_ src: URL) async {
        let access = src.startAccessingSecurityScopedResource()
        defer { if access { src.stopAccessingSecurityScopedResource() } }
        busy = Busy(title: "Импорт IPA", text: src.lastPathComponent, progress: 0.15)
        do {
            let id = UUID()
            let dest = ipaURL(id)
            try? fm.removeItem(at: dest)
            try fm.copyItem(at: src, to: dest)
            busy?.progress = 0.45
            let data = try Data(contentsOf: dest, options: .mappedIfSafe)
            let info = try await js.readInfo(data)
            if let png = Data(base64Encoded: info.iconBase64), !png.isEmpty { try? png.write(to: iconURL(id)) }
            let size = (try fm.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value ?? Int64(data.count)
            let rec = IPARecord(id: id, name: info.name, bundleId: info.bundleId, version: info.version,
                                size: size, date: Date(), signed: false, certName: nil)
            ipas.append(rec)
            selIPA = id
            persist()
            busy = nil
            Haptics.success()
            say("«\(info.name)» добавлено в библиотеку")
        } catch {
            busy = nil
            Haptics.error()
            say("Не удалось прочитать IPA: \(error.localizedDescription)")
        }
    }

    func delete(_ r: IPARecord) {
        try? fm.removeItem(at: ipaURL(r.id))
        try? fm.removeItem(at: iconURL(r.id))
        ipas.removeAll { $0.id == r.id }
        persist()
    }

    func wipe() {
        for r in ipas { try? fm.removeItem(at: ipaURL(r.id)); try? fm.removeItem(at: iconURL(r.id)) }
        for c in certs { try? fm.removeItem(at: profileURL(c.id)) }
        ipas = []; certs = []; selIPA = nil; selCert = nil
        persist()
        say("Данные очищены")
    }

    // MARK: certificates

    func addCertificate(p12: URL, profile: URL, password: String) async throws {
        let a1 = p12.startAccessingSecurityScopedResource(); defer { if a1 { p12.stopAccessingSecurityScopedResource() } }
        let a2 = profile.startAccessingSecurityScopedResource(); defer { if a2 { profile.stopAccessingSecurityScopedResource() } }
        let p12Data = try Data(contentsOf: p12)
        let profData = try Data(contentsOf: profile)
        let info = try await js.parseP12(p12Data, password: password)
        let prof = try await js.parseProfile(profData)
        if !prof.certsBase64.isEmpty {
            let leaf64 = info.leafDer.base64EncodedString()
            if !prof.certsBase64.contains(leaf64) { throw AppError("Этот сертификат не входит в выбранный профиль") }
        }
        let rec = CertRecord(name: info.name, team: prof.team.isEmpty ? info.team : prof.team, notAfter: info.notAfter,
                             profileName: prof.name, profileExpiry: prof.expiry, devices: prof.devices,
                             leafDer: info.leafDer, chainDer: info.chain, keyDer: info.keyDer)
        try profData.write(to: profileURL(rec.id), options: .atomic)
        certs.append(rec)
        selCert = rec.id
        persist()
        Haptics.success()
        say("Сертификат «\(info.name)» сохранён")
    }

    func delete(_ c: CertRecord) {
        try? fm.removeItem(at: profileURL(c.id))
        certs.removeAll { $0.id == c.id }
        if selCert == c.id { selCert = certs.first?.id }
        persist()
    }

    // MARK: signing

    func sign(options: SignOptions) async {
        guard let ipa = ipas.first(where: { $0.id == selIPA }), let cert = certs.first(where: { $0.id == selCert }) else {
            say("Выбери приложение и сертификат"); return
        }
        if cert.status.kind == .err { say("\(cert.status.text) — подпись невозможна"); Haptics.error(); return }
        busy = Busy(title: "Подпись…", text: ipa.name, progress: 0.02)
        do {
            let data = try Data(contentsOf: ipaURL(ipa.id), options: .mappedIfSafe)
            let profile = try Data(contentsOf: profileURL(cert.id))
            let res = try await js.sign(ipa: data, profile: profile, cert: cert, options: options) { [weak self] p, t in
                DispatchQueue.main.async { self?.busy = Busy(title: "Подпись…", text: t, progress: p) }
            }
            let id = UUID()
            try res.ipa.write(to: ipaURL(id), options: .atomic)
            if let png = try? Data(contentsOf: iconURL(ipa.id)) { try? png.write(to: iconURL(id)) }
            let rec = IPARecord(id: id, name: res.name, bundleId: res.bundleId, version: res.version,
                                size: Int64(res.ipa.count), date: Date(), signed: true, certName: cert.name)
            ipas.append(rec)
            persist()
            busy = nil
            Haptics.success()
            result = rec
        } catch {
            busy = nil
            Haptics.error()
            errorSheet = ("Ошибка подписи", error.localizedDescription)
        }
    }

    // MARK: export

    func exportCopy(_ r: IPARecord) throws -> URL {
        let safe = r.name.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>| ")).joined(separator: "_")
        let dst = fm.temporaryDirectory.appendingPathComponent("\(safe)\(r.signed ? "_signed" : "").ipa")
        try? fm.removeItem(at: dst)
        try fm.copyItem(at: ipaURL(r.id), to: dst)
        return dst
    }
    func save(_ r: IPARecord) { do { Presenter.saveToFiles(try exportCopy(r)) } catch { say("Не удалось подготовить файл") } }
    func share(_ r: IPARecord) { do { Presenter.share(try exportCopy(r)) } catch { say("Не удалось подготовить файл") } }

    // MARK: install (local HTTPS server + itms-services)

    private func fetchPack(force: Bool) async throws {
        let p12File = root.appendingPathComponent("pack.p12")
        let meta = root.appendingPathComponent("pack.meta")
        if !force, let m = try? String(contentsOf: meta, encoding: .utf8) {
            let f = m.components(separatedBy: "|")
            if f.count == 3, let exp = Double(f[1]), let fetched = Double(f[2]),
               Date(timeIntervalSince1970: exp) > Date().addingTimeInterval(86400),
               Date(timeIntervalSince1970: fetched) > Date().addingTimeInterval(-7 * 86400),
               fm.fileExists(atPath: p12File.path) {
                host = f[0]; log("SSL: из кэша, \(host)"); return
            }
        }
        log("SSL: загружаю backloop.dev/pack.json")
        var req = URLRequest(url: URL(string: "https://backloop.dev/pack.json")!)
        req.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let json = String(data: data, encoding: .utf8) else {
            throw AppError("Не удалось загрузить SSL-сертификат (ответ сервера)")
        }
        let r = try await js.p12FromPack(json)
        try r.p12.write(to: p12File, options: .atomic)
        host = r.host
        try "\(r.host)|\(r.exp.timeIntervalSince1970)|\(Date().timeIntervalSince1970)".write(to: meta, atomically: true, encoding: .utf8)
        log("SSL: получен, домен \(host), до \(r.exp)")
    }

    private func ensureServer(force: Bool = false) async throws -> UInt16 {
        if server.isRunning && !force { return server.port }
        do { try await fetchPack(force: force) }
        catch {
            log("SSL: ошибка — \(error.localizedDescription)")
            if !fm.fileExists(atPath: root.appendingPathComponent("pack.p12").path) { throw error }
            if let m = try? String(contentsOf: root.appendingPathComponent("pack.meta"), encoding: .utf8) { host = m.components(separatedBy: "|").first ?? "" }
        }
        server.directory = serveDir
        let p12 = try Data(contentsOf: root.appendingPathComponent("pack.p12"))
        let port = try await server.start(p12: p12, password: "mds")
        log("Сервер: \(host):\(port)")
        serverInfo = "Работает · \(host):\(port)"
        return port
    }

    func checkServer() async {
        busy = Busy(title: "Проверка сервера", text: "Запускаю HTTPS-сервер…", progress: nil)
        do {
            let port = try await ensureServer(force: true)
            try Data("<plist/>".utf8).write(to: serveDir.appendingPathComponent("ping.plist"))
            let url = URL(string: "https://\(host):\(port)/ping.plist")!
            let (_, resp) = try await URLSession.shared.data(from: url)
            busy = nil
            if (resp as? HTTPURLResponse)?.statusCode == 200 { log("Проверка OK"); say("Сервер работает: \(host)") }
            else { log("Проверка: код ответа"); say("Сервер ответил с ошибкой") }
        } catch {
            busy = nil
            log("Проверка: ОШИБКА — \(error.localizedDescription)")
            errorSheet = ("Сервер недоступен", error.localizedDescription)
        }
    }

    func install(_ r: IPARecord) async {
        busy = Busy(title: "Готовлю установку…", text: r.name, progress: 0.1)
        do {
            let port = try await ensureServer()
            busy?.progress = 0.3
            let appIPA = serveDir.appendingPathComponent("app.ipa")
            try? fm.removeItem(at: appIPA)
            do { try fm.linkItem(at: ipaURL(r.id), to: appIPA) } catch { try fm.copyItem(at: ipaURL(r.id), to: appIPA) }
            busy?.progress = 0.7
            let base = "https://\(host):\(port)"
            let manifest: [String: Any] = ["items": [[
                "assets": [["kind": "software-package", "url": "\(base)/app.ipa"]],
                "metadata": ["bundle-identifier": r.bundleId, "bundle-version": r.version.isEmpty ? "1.0" : r.version,
                             "kind": "software", "title": r.name]
            ]]]
            let mdata = try PropertyListSerialization.data(fromPropertyList: manifest, format: .xml, options: 0)
            try mdata.write(to: serveDir.appendingPathComponent("manifest.plist"), options: .atomic)
            // self-test the exact URL that the system installer will use
            let (_, resp) = try await URLSession.shared.data(from: URL(string: "\(base)/manifest.plist")!)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw AppError("Сервер ответил с ошибкой") }
            log("Проверка manifest: OK")
            busy = nil
            let allowed = CharacterSet.alphanumerics
            let enc = "\(base)/manifest.plist".addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            guard let itms = URL(string: "itms-services://?action=download-manifest&url=\(enc)") else { throw AppError("Некорректная ссылка") }
            bgTask = UIApplication.shared.beginBackgroundTask(withName: "mds-install") { [weak self] in
                if let t = self?.bgTask { UIApplication.shared.endBackgroundTask(t) }
            }
            Haptics.success()
            Presenter.open(itms)
            say("Подтверди установку в системном окне. Не закрывай приложение, пока значок не появится")
        } catch {
            busy = nil
            Haptics.error()
            log("Установка: ОШИБКА — \(error.localizedDescription)")
            errorSheet = ("Не удалось начать установку", "\(error.localizedDescription)\n\nНужен интернет (DNS домена и сертификат). Журнал: Настройки → Диагностика.")
        }
    }

    func refreshPack() async {
        server.stop()
        _ = try? await ensureServer(force: true)
        say(server.isRunning ? "SSL-сертификат обновлён" : "Не удалось обновить сертификат")
    }
}
