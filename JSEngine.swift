import Foundation
import JavaScriptCore
import CommonCrypto
import Compression
import Security

/// Runs the signing logic (bundled JS: forge + signer) inside JavaScriptCore.
/// Heavy primitives (hashing, inflate, CRC, RSA signature) are native.
final class JSEngine {
    struct IPAInfo { var name = ""; var bundleId = ""; var version = ""; var iconBase64 = "" }
    struct CertInfo { var name = ""; var team = ""; var notAfter = Date(); var leafDer = Data(); var chain: [Data] = []; var keyDer = Data() }
    struct ProfileInfo { var name = ""; var team = ""; var expiry: Date?; var devices = 0; var certsBase64: [String] = [] }
    struct SignResult { var ipa: Data; var bundleId: String; var name: String; var version: String }

    private let queue = DispatchQueue(label: "mds.js", qos: .userInitiated)
    private var ctx: JSContext!
    private var key: SecKey?
    private var progressHandler: ((Double, String) -> Void)?
    private(set) var lastError: String?

    init() { queue.sync { self.setup() } }

    // MARK: setup

    private func setup() {
        let c = JSContext()!
        ctx = c
        c.exceptionHandler = { [weak self] context, ex in
            self?.lastError = ex?.toString()
            context?.exception = ex
            NSLog("JS exception: %@", ex?.toString() ?? "?")
        }
        installNatives(c)
        guard let url = Bundle.main.url(forResource: "signer.bundle", withExtension: "js"),
              let src = try? String(contentsOf: url, encoding: .utf8) else {
            lastError = "signer.bundle.js не найден в приложении"
            return
        }
        c.evaluateScript(src, withSourceURL: url)
    }

    private func installNatives(_ c: JSContext) {
        let hash: @convention(block) (Int32, JSValue) -> JSValue = { kind, v in
            let cx = JSContext.current()!
            guard let (ptr, n) = typedBytes(v) else { return JSValue(undefinedIn: cx) }
            var out = [UInt8](repeating: 0, count: kind == 1 ? Int(CC_SHA1_DIGEST_LENGTH) : Int(CC_SHA256_DIGEST_LENGTH))
            if kind == 1 { _ = CC_SHA1(ptr, CC_LONG(n), &out) } else { _ = CC_SHA256(ptr, CC_LONG(n), &out) }
            return makeU8(cx, Data(out))
        }
        c.setObject(hash, forKeyedSubscript: "__hash" as NSString)

        let rsa: @convention(block) (JSValue) -> JSValue = { [weak self] v in
            let cx = JSContext.current()!
            guard let key = self?.key else { return JSValue(undefinedIn: cx) }
            let data = dataOf(v)
            var err: Unmanaged<CFError>?
            guard let sig = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, data as CFData, &err) as Data? else {
                NSLog("RSA sign failed: %@", String(describing: err?.takeRetainedValue()))
                return JSValue(undefinedIn: cx)
            }
            return makeU8(cx, sig)
        }
        c.setObject(rsa, forKeyedSubscript: "__rsaSign" as NSString)

        let inflate: @convention(block) (JSValue, Double) -> JSValue = { v, size in
            let cx = JSContext.current()!
            guard let (sp, sn) = typedBytes(v) else { return JSValue(undefinedIn: cx) }
            let cap = Int(size)
            let g = cx.jsGlobalContextRef!
            var exc: JSValueRef? = nil
            guard let arr = JSObjectMakeTypedArray(g, kJSTypedArrayTypeUint8Array, cap, &exc) else { return JSValue(undefinedIn: cx) }
            if cap == 0 { return JSValue(jsValueRef: arr, in: cx) }
            guard let dp = JSObjectGetTypedArrayBytesPtr(g, arr, &exc) else { return JSValue(undefinedIn: cx) }
            let out = compression_decode_buffer(dp.assumingMemoryBound(to: UInt8.self), cap,
                                                sp.assumingMemoryBound(to: UInt8.self), sn, nil, COMPRESSION_ZLIB)
            if out != cap { return JSValue(undefinedIn: cx) }
            return JSValue(jsValueRef: arr, in: cx)
        }
        c.setObject(inflate, forKeyedSubscript: "__inflate" as NSString)

        let crc: @convention(block) (JSValue) -> JSValue = { v in
            let cx = JSContext.current()!
            guard let (p, n) = typedBytes(v) else { return JSValue(double: 0, in: cx) }
            let bytes = p.assumingMemoryBound(to: UInt8.self)
            var cval: UInt32 = 0xFFFFFFFF
            for i in 0..<n { cval = crcTable[Int((cval ^ UInt32(bytes[i])) & 0xFF)] ^ (cval >> 8) }
            return JSValue(double: Double(cval ^ 0xFFFFFFFF), in: cx)
        }
        c.setObject(crc, forKeyedSubscript: "__crc32" as NSString)

        let progress: @convention(block) (Double, String) -> Void = { [weak self] p, t in
            self?.progressHandler?(p / 100.0, t)
        }
        c.setObject(progress, forKeyedSubscript: "__progress" as NSString)

        let log: @convention(block) (String) -> Void = { NSLog("JS: %@", $0) }
        c.setObject(log, forKeyedSubscript: "__log" as NSString)
    }

    // MARK: helpers

    private func run<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                do { cont.resume(returning: try work()) } catch { cont.resume(throwing: error) }
            }
        }
    }

    private func call(_ method: String, _ args: [Any]) throws -> JSValue {
        let c: JSContext = ctx
        c.exception = nil
        lastError = nil
        guard let mdsn = c.objectForKeyedSubscript("MDSN"), !mdsn.isUndefined else {
            throw AppError(lastError ?? "Модуль подписи не загрузился")
        }
        let r = mdsn.invokeMethod(method, withArguments: args)
        if let ex = c.exception {
            c.exception = nil
            throw AppError(ex.toString() ?? lastError ?? "Ошибка JavaScript")
        }
        guard let res = r else { throw AppError(lastError ?? "Пустой ответ JS") }
        return res
    }

    // MARK: API

    func readInfo(_ data: Data) async throws -> IPAInfo {
        try await run {
            let r = try self.call("readInfo", [makeU8(self.ctx, data)])
            return IPAInfo(name: r.forProperty("name").toString() ?? "App",
                           bundleId: r.forProperty("bundleId").toString() ?? "",
                           version: r.forProperty("version").toString() ?? "",
                           iconBase64: r.forProperty("icon").toString() ?? "")
        }
    }

    func parseP12(_ data: Data, password: String) async throws -> CertInfo {
        try await run {
            let r = try self.call("parseP12", [makeU8(self.ctx, data), password])
            var info = CertInfo()
            info.name = r.forProperty("name").toString() ?? "Certificate"
            info.team = r.forProperty("ou").toString() ?? ""
            info.notAfter = Date(timeIntervalSince1970: (r.forProperty("notAfter").toDouble()) / 1000)
            info.leafDer = dataOf(r.forProperty("leafDer"))
            info.keyDer = dataOf(r.forProperty("keyDer"))
            let chain = r.forProperty("chain")
            let count = Int(chain?.forProperty("length")?.toInt32() ?? 0)
            for i in 0..<count { info.chain.append(dataOf(chain!.atIndex(i))) }
            return info
        }
    }

    func parseProfile(_ data: Data) async throws -> ProfileInfo {
        try await run {
            let r = try self.call("parseProfile", [makeU8(self.ctx, data)])
            var p = ProfileInfo()
            p.name = r.forProperty("name").toString() ?? ""
            p.team = r.forProperty("team").toString() ?? ""
            let exp = r.forProperty("expiry").toDouble()
            p.expiry = exp > 0 ? Date(timeIntervalSince1970: exp / 1000) : nil
            p.devices = Int(r.forProperty("devices").toInt32())
            let certs = r.forProperty("certs")
            let count = Int(certs?.forProperty("length")?.toInt32() ?? 0)
            for i in 0..<count { p.certsBase64.append(certs!.atIndex(i).toString() ?? "") }
            return p
        }
    }

    func p12FromPack(_ json: String) async throws -> (p12: Data, host: String, exp: Date) {
        try await run {
            let r = try self.call("p12FromPack", [json])
            return (dataOf(r.forProperty("p12")), r.forProperty("host").toString() ?? "",
                    Date(timeIntervalSince1970: r.forProperty("exp").toDouble() / 1000))
        }
    }

    func sign(ipa: Data, profile: Data, cert: CertRecord, options: SignOptions,
              progress: @escaping (Double, String) -> Void) async throws -> SignResult {
        let attrs: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                                    kSecAttrKeyClass as String: kSecAttrKeyClassPrivate]
        var cferr: Unmanaged<CFError>?
        guard let secKey = SecKeyCreateWithData(cert.keyDer as CFData, attrs as CFDictionary, &cferr) else {
            throw AppError("Не удалось загрузить приватный ключ сертификата")
        }
        return try await withCheckedThrowingContinuation { cont in
            queue.async {
                self.key = secKey
                self.progressHandler = progress
                self.lastError = nil
                let c: JSContext = self.ctx
                c.exception = nil
                var resumed = false
                let finish: (Result<SignResult, Error>) -> Void = { r in
                    if resumed { return }
                    resumed = true
                    cont.resume(with: r)
                }
                let done: @convention(block) (JSValue, String, String, String) -> Void = { arr, bid, name, ver in
                    finish(.success(SignResult(ipa: dataOf(arr), bundleId: bid, name: name, version: ver)))
                }
                let fail: @convention(block) (String) -> Void = { msg in finish(.failure(AppError(msg))) }

                let chainArr = JSValue(newArrayIn: c)!
                for (i, d) in cert.chainDer.enumerated() { chainArr.setObject(makeU8(c, d), atIndexedSubscript: i) }
                let o = JSValue(newObjectIn: c)!
                o.setObject(options.name, forKeyedSubscript: "name" as NSString)
                o.setObject(options.bundleId, forKeyedSubscript: "bundleId" as NSString)
                o.setObject(options.version, forKeyedSubscript: "version" as NSString)
                o.setObject(options.removeExtensions, forKeyedSubscript: "removeExt" as NSString)

                let args: [Any] = [makeU8(c, ipa), makeU8(c, profile), makeU8(c, cert.leafDer), chainArr, o,
                                   unsafeBitCast(done, to: AnyObject.self), unsafeBitCast(fail, to: AnyObject.self)]
                if let mdsn = c.objectForKeyedSubscript("MDSN"), !mdsn.isUndefined {
                    mdsn.invokeMethod("signAsync", withArguments: args)
                    if !resumed { c.evaluateScript("0") } // flush pending promise jobs
                }
                if let ex = c.exception { c.exception = nil; finish(.failure(AppError(ex.toString() ?? "Ошибка JavaScript"))) }
                finish(.failure(AppError(self.lastError ?? "Подпись не завершилась")))
                self.key = nil
                self.progressHandler = nil
            }
        }
    }
}

// MARK: - typed array bridging (JavaScriptCore C API)

private let crcTable: [UInt32] = (0..<256).map { n -> UInt32 in
    var c = UInt32(n)
    for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
    return c
}

private let emptyBuffer = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)

/// Pointer to the bytes of a Uint8Array view (already offset) and its length.
func typedBytes(_ v: JSValue) -> (UnsafeMutableRawPointer, Int)? {
    guard let cx = v.context else { return nil }
    let g = cx.jsGlobalContextRef!
    var exc: JSValueRef? = nil
    guard let obj = JSValueToObject(g, v.jsValueRef, &exc) else { return nil }
    let n = JSObjectGetTypedArrayLength(g, obj, &exc)
    if n == 0 { return (emptyBuffer, 0) }
    guard let ptr = JSObjectGetTypedArrayBytesPtr(g, obj, &exc) else { return nil }
    return (ptr, n)
}

func makeU8(_ cx: JSContext, _ d: Data) -> JSValue {
    let g = cx.jsGlobalContextRef!
    var exc: JSValueRef? = nil
    let arr = JSObjectMakeTypedArray(g, kJSTypedArrayTypeUint8Array, d.count, &exc)!
    if d.count > 0, let p = JSObjectGetTypedArrayBytesPtr(g, arr, &exc) {
        d.withUnsafeBytes { raw in
            if let base = raw.baseAddress { memcpy(p, base, d.count) }
        }
    }
    return JSValue(jsValueRef: arr, in: cx)
}

func dataOf(_ v: JSValue?) -> Data {
    guard let v = v, let (p, n) = typedBytes(v) else { return Data() }
    return Data(bytes: p, count: n)
}
