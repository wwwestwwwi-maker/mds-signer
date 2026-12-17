import SwiftUI
import UniformTypeIdentifiers

struct CertsView: View {
    @EnvironmentObject var store: Store
    @State private var toDelete: CertRecord?

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text("Для подписи нужны .p12 (сертификат с ключом) и .mobileprovision (профиль) с твоим устройством.")
                    .font(.system(size: 14)).foregroundColor(M3.onTertiaryContainer)
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(M3.tertiaryContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                if store.certs.isEmpty {
                    EmptyState(icon: "checkmark.seal", title: "Сертификатов нет",
                               text: "Добавь .p12 и профиль .mobileprovision — приложение проверит их и сохранит.")
                    Button { store.showAddCert = true } label: { Label("Добавить", systemImage: "plus") }
                        .buttonStyle(.m3(.fill))
                }
                ForEach(store.certs) { c in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 14) {
                            ZStack {
                                CookieShape(lobes: 9, amplitude: 0.07).fill(M3.primaryContainer)
                                Image(systemName: "checkmark.seal.fill").font(.system(size: 26)).foregroundColor(M3.onPrimaryContainer)
                            }
                            .frame(width: 58, height: 58)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.name).font(.system(size: 17, weight: .bold)).foregroundColor(M3.onSurface).lineLimit(1)
                                Text("Team \(c.team.isEmpty ? "—" : c.team) · \(c.profileName)").font(.system(size: 13)).foregroundColor(M3.onSurfaceVariant).lineLimit(1)
                                HStack(spacing: 6) {
                                    Tag(text: c.status.text, kind: c.status.kind)
                                    Tag(text: "до \(c.validUntil.formatted(date: .abbreviated, time: .omitted))")
                                    if c.devices > 0 { Tag(text: "\(c.devices) устр.") }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        HStack(spacing: 8) {
                            Button { store.selCert = c.id; store.tab = .sign } label: { Label("Использовать", systemImage: "checkmark") }
                                .buttonStyle(.m3(.tonal))
                            Spacer()
                            Button { toDelete = c } label: { Image(systemName: "trash") }
                                .buttonStyle(.m3(.text))
                        }
                    }
                    .padding(14)
                    .background(M3.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 120)
            .animation(M3.spring, value: store.certs)
        }
        .confirmationDialog("Удалить сертификат?",
                            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { if let c = toDelete { store.delete(c) }; toDelete = nil }
        } message: { Text("Сертификат и профиль будут удалены из приложения.") }
    }
}

struct AddCertSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    private enum Target { case p12, profile }
    @State private var target: Target = .p12
    @State private var showPicker = false
    @State private var p12URL: URL?
    @State private var profileURL: URL?
    @State private var password = ""
    @State private var error: String?
    @State private var working = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Новый сертификат").font(.system(size: 26, weight: .heavy)).foregroundColor(M3.onSurface)
                Text("Выбери файлы и введи пароль от .p12").font(.system(size: 15)).foregroundColor(M3.onSurfaceVariant)

                Button { target = .p12; showPicker = true } label: {
                    Label(p12URL?.lastPathComponent ?? "Файл .p12", systemImage: "key.fill").frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.m3(.tonal, height: 52))
                Button { target = .profile; showPicker = true } label: {
                    Label(profileURL?.lastPathComponent ?? "Профиль .mobileprovision", systemImage: "doc.fill").frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.m3(.tonal, height: 52))
                M3Field(title: "Пароль от .p12", text: $password, secure: true)

                if let e = error {
                    Text(e).font(.system(size: 14)).foregroundColor(M3.onWarnContainer)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(M3.warnContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                Button {
                    Task { await save() }
                } label: {
                    Text(working ? "Проверяю…" : "Проверить и сохранить").frame(maxWidth: .infinity)
                }
                .buttonStyle(.m3(.fill, height: 56))
                .disabled(working)
            }
            .padding(24)
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let u = urls.first {
                if target == .p12 { p12URL = u } else { profileURL = u }
            }
        }
    }

    private func save() async {
        error = nil
        guard let p = p12URL else { error = "Выбери файл .p12"; return }
        guard let m = profileURL else { error = "Выбери файл .mobileprovision"; return }
        working = true
        do {
            try await store.addCertificate(p12: p, profile: m, password: password)
            working = false
            dismiss()
        } catch {
            working = false
            Haptics.error()
            self.error = error.localizedDescription
        }
    }
}
