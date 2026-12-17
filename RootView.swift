import SwiftUI
import UniformTypeIdentifiers

extension View {
    @ViewBuilder func m3Sheet() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground(M3.surfaceLow)
        } else {
            self.presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        ZStack {
            M3.surface.ignoresSafeArea()
            VStack(spacing: 0) {
                Header(tab: store.tab)
                ZStack {
                    switch store.tab {
                    case .library: LibraryView()
                    case .sign: SignView()
                    case .certs: CertsView()
                    case .settings: SettingsView()
                    }
                }
                .id(store.tab)
                .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .bottom)), removal: .opacity))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if store.tab == .library || store.tab == .certs {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            if store.tab == .library { store.showImporter = true } else { store.showAddCert = true }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus").font(.system(size: 20, weight: .bold))
                                Text(store.tab == .library ? "Импорт IPA" : "Добавить").font(.system(size: 16, weight: .heavy))
                            }
                            .padding(.horizontal, 20).frame(height: 60)
                            .foregroundColor(M3.onPrimaryContainer)
                            .background(M3.primaryContainer)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .shadow(color: M3.primary.opacity(0.25), radius: 10, y: 5)
                        }
                        .buttonStyle(FabPressStyle())
                    }
                    .padding(16)
                }
                .transition(.scale.combined(with: .opacity))
            }

            if let b = store.busy { BusyOverlay(busy: b) }
        }
        .animation(M3.spring, value: store.tab)
        .safeAreaInset(edge: .bottom, spacing: 0) { M3NavBar(selection: $store.tab) }
        .overlay(alignment: .bottom) { ToastView().padding(.bottom, 100) }
        .fileImporter(isPresented: $store.showImporter, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let u = urls.first { Task { await store.importIPA(u) } }
        }
        .sheet(isPresented: $store.showAddCert) { AddCertSheet().m3Sheet() }
        .sheet(item: $store.result) { r in ResultSheet(record: r).m3Sheet() }
        .alert(store.errorSheet?.title ?? "", isPresented: Binding(
            get: { store.errorSheet != nil },
            set: { if !$0 { store.errorSheet = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorSheet?.text ?? "")
        }
    }
}

struct FabPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(M3.snappy, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { p in if p { Haptics.tap(.medium) } }
    }
}

struct Header: View {
    var tab: AppTab
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(tab.title)
                    .font(.system(size: 38, weight: .heavy))
                    .foregroundColor(M3.primary)
                    .minimumScaleFactor(0.7).lineLimit(1)
                Text(tab.subtitle).font(.system(size: 15)).foregroundColor(M3.onSurfaceVariant)
            }
            Spacer()
            ZStack {
                CookieShape(lobes: 12, amplitude: 0.045).fill(M3.primary)
                Image(systemName: "signature").font(.system(size: 22, weight: .bold)).foregroundColor(M3.onPrimary)
            }
            .frame(width: 54, height: 54)
        }
        .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 10)
    }
}

struct BusyOverlay: View {
    var busy: Busy
    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text(busy.title).font(.system(size: 22, weight: .heavy)).foregroundColor(M3.onSurface)
                WaveProgress(progress: busy.progress)
                Text(busy.text).font(.system(size: 14)).foregroundColor(M3.onSurfaceVariant).lineLimit(2)
            }
            .padding(24)
            .frame(maxWidth: 340)
            .background(M3.surfaceLow)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(24)
        }
        .transition(.opacity)
    }
}

struct ToastView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Group {
            if let t = store.toast {
                Text(t)
                    .font(.system(size: 14))
                    .foregroundColor(M3.inverseOnSurface)
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .background(M3.inverseSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(M3.spring, value: store.toast)
        .task(id: store.toast) {
            if store.toast != nil {
                try? await Task.sleep(nanoseconds: 3_400_000_000)
                store.toast = nil
            }
        }
    }
}
