import Foundation

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct IPARecord: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var bundleId: String
    var version: String
    var size: Int64
    var date: Date
    var signed: Bool
    var certName: String?
}

struct CertRecord: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var team: String
    var notAfter: Date
    var profileName: String
    var profileExpiry: Date?
    var devices: Int
    var leafDer: Data
    var chainDer: [Data]
    var keyDer: Data

    var status: (kind: Tag.Kind, text: String) {
        let now = Date()
        if notAfter < now { return (.err, "Сертификат истёк") }
        if let pe = profileExpiry, pe < now { return (.err, "Профиль истёк") }
        let soon = min(notAfter, profileExpiry ?? .distantFuture)
        if soon.timeIntervalSince(now) < 7 * 86400 { return (.warn, "Скоро истечёт") }
        return (.ok, "Действителен")
    }
    var validUntil: Date { min(notAfter, profileExpiry ?? .distantFuture) }
}

struct Busy: Equatable {
    var title: String
    var text: String
    var progress: Double?
}

struct SignOptions {
    var name = ""
    var bundleId = ""
    var version = ""
    var removeExtensions = false
}
