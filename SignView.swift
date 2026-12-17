import UIKit
import SwiftUI

struct SignView: View {
    @EnvironmentObject var store: Store
    @State private var name = ""
    @State private var bundleId = ""
    @State private var version = ""

    private var originals: [IPARecord] { store.ipas.filter { !$0.signed }.sorted { $0.date > $1.date } }
    private var canSign: Bool { store.selIPA != nil && store.selCert != nil }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(number: 1, title: "Приложение", lobes: 9)
                        if originals.isEmpty {
                            Text("Нет приложений. Импортируй IPA во вкладке «Библиотека».")
                                .font(.system(size: 14)).foregroundColor(M3.onSurfaceVariant)
                            Button { store.showImporter = true } label: { Label("Импорт IPA", systemImage: "plus") }
                                .buttonStyle(.m3(.tonal))
                        }
                        ForEach(originals.prefix(8)) { r in
                            pickRow(selected: store.selIPA == r.id) {
                                HStack(spacing: 12) {
                                    IPAIcon(record: r, size: 46)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.name).font(.system(size: 16, weight: .bold)).lineLimit(1)
                                        Text("\(r.bundleId) · \(r.version.isEmpty ? "—" : r.version)").font(.system(size: 13)).opacity(0.75).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                            } action: { store.selIPA = r.id }
                        }
                    }
                    .m3Card()

                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(number: 2, title: "Сертификат", lobes: 6)
                        if store.certs.isEmpty {
                            Text("Нет сертификатов. Добавь .p12 и .mobileprovision.")
                                .font(.system(size: 14)).foregroundColor(M3.onSurfaceVariant)
                            Button { store.tab = .certs; store.showAddCert = true } label: { Label("Добавить сертификат", systemImage: "key.fill") }
                                .buttonStyle(.m3(.tonal))
                        }
                        ForEach(store.certs) { c in
                            pickRow(selected: store.selCert == c.id) {
                                HStack(spacing: 12) {
                                    Image(systemName: "checkmark.seal.fill").font(.system(size: 26)).frame(width: 46, height: 46)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.name).font(.system(size: 16, weight: .bold)).lineLimit(1)
                                        Text("\(c.team) · \(c.status.text)").font(.system(size: 13)).opacity(0.75).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                            } action: { store.selCert = c.id }
                        }
                    }
                    .m3Card()

                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(number: 3, title: "Параметры", lobes: 8)
                        M3Field(title: "Название (необязательно)", text: $name)
                        M3Field(title: "Bundle ID (необязательно)", text: $bundleId)
                        M3Field(title: "Версия (необязательно)", text: $version)
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Удалить расширения").font(.system(size: 16, weight: .semibold)).foregroundColor(M3.onSurface)
                                Text("PlugIns и Watch — часто мешают установке").font(.system(size: 13)).foregroundColor(M3.onSurfaceVariant)
                            }
                            Spacer()
                            M3Switch(isOn: $store.removeExt)
                        }
                        .padding(.top, 4)
                    }
                    .m3Card()
                }
                .padding(.horizontal, 16).padding(.bottom, 110)
            }

            Button {
                var o = SignOptions()
                o.name = name.trimmingCharacters(in: .whitespaces)
                o.bundleId = bundleId.trimmingCharacters(in: .whitespaces)
                o.version = version.trimmingCharacters(in: .whitespaces)
                o.removeExtensions = store.removeExt
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                Task { await store.sign(options: o) }
            } label: {
                Label("Подписать", systemImage: "signature").frame(maxWidth: .infinity)
            }
            .buttonStyle(.m3(.fill, height: 60))
            .disabled(!canSign)
            .opacity(canSign ? 1 : 0.45)
            .padding(.horizontal, 16).padding(.bottom, 12)
        }
    }

    private func pickRow<Content: View>(selected: Bool, @ViewBuilder content: () -> Content, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.select(); withAnimation(M3.spring) { action() } }) {
            HStack {
                content()
                if selected { Image(systemName: "checkmark.circle.fill").font(.system(size: 22)) }
            }
            .padding(12)
            .foregroundColor(selected ? M3.onPrimaryContainer : M3.onSurface)
            .background(selected ? M3.primaryContainer : M3.surfaceHigh)
            .clipShape(RoundedRectangle(cornerRadius: selected ? 24 : 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
