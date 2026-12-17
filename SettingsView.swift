import UIKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var showDiag = false
    @State private var confirmWipe = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(spacing: 0) {
                    row(icon: "lock.shield.fill", title: "Локальный сервер установки", sub: store.serverInfo, tint: false) {}
                    row(icon: "checkmark.shield.fill", title: "Проверить сервер", sub: "Запустить HTTPS и открыть его самому", tint: false) {
                        Task { await store.checkServer() }
                    }
                    row(icon: "arrow.triangle.2.circlepath", title: "Обновить SSL-сертификат", sub: "Скачать свежий (как в Feather / ESign)", tint: false) {
                        Task { await store.refreshPack() }
                    }
                    row(icon: "stethoscope", title: "Диагностика установки", sub: "Журнал шагов для поиска проблем", tint: false) {
                        showDiag = true
                    }
                }
                .m3Card()

                VStack(spacing: 0) {
                    row(icon: "trash.fill", title: "Очистить все данные", sub: "Библиотека и сертификаты", tint: true) { confirmWipe = true }
                    row(icon: "info.circle.fill", title: "MDS Signer 1.0", sub: "Подпись и установка IPA прямо на iPhone", tint: false) {}
                }
                .m3Card()
            }
            .padding(.horizontal, 16).padding(.bottom, 120)
        }
        .sheet(isPresented: $showDiag) { DiagSheet().m3Sheet() }
        .confirmationDialog("Очистить всё?", isPresented: $confirmWipe, titleVisibility: .visible) {
            Button("Удалить всё", role: .destructive) { store.wipe() }
        } message: { Text("Будут удалены все IPA и сертификаты.") }
    }

    private func row(icon: String, title: String, sub: String, tint: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.tap(); action() }) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint ? M3.errorContainer : M3.primaryContainer)
                    Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundColor(tint ? M3.onErrorContainer : M3.onPrimaryContainer)
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(M3.onSurface)
                    Text(sub).font(.system(size: 13)).foregroundColor(M3.onSurfaceVariant).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct DiagSheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Диагностика").font(.system(size: 26, weight: .heavy)).foregroundColor(M3.onSurface)
            Text("Если установка не появляется — отправь этот текст.").font(.system(size: 15)).foregroundColor(M3.onSurfaceVariant)
            ScrollView {
                Text(store.diag.isEmpty ? "Пока пусто. Нажми «Проверить сервер»." : store.diag.joined(separator: "\n"))
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .foregroundColor(M3.onTertiaryContainer)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .background(M3.tertiaryContainer)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button { UIPasteboard.general.string = store.diag.joined(separator: "\n"); store.say("Журнал скопирован") } label: {
                Label("Скопировать", systemImage: "doc.on.doc").frame(maxWidth: .infinity)
            }
            .buttonStyle(.m3(.tonal, height: 50))
        }
        .padding(24)
    }
}
