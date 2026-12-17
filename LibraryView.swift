import SwiftUI

struct IPAIcon: View {
    @EnvironmentObject var store: Store
    var record: IPARecord
    var size: CGFloat = 56
    var body: some View {
        ZStack {
            if let img = store.icon(for: record) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                M3.secondaryContainer
                Text(String(record.name.prefix(1)).uppercased())
                    .font(.system(size: size * 0.4, weight: .heavy)).foregroundColor(M3.onSecondaryContainer)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

struct LibraryView: View {
    @EnvironmentObject var store: Store
    @State private var filter = 0
    @State private var toDelete: IPARecord?

    private var list: [IPARecord] {
        store.ipas.filter { filter == 0 || (filter == 2 ? $0.signed : !$0.signed) }.sorted { $0.date > $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    M3Chip(title: "Все", selected: filter == 0) { filter = 0 }
                    M3Chip(title: "Оригиналы", selected: filter == 1) { filter = 1 }
                    M3Chip(title: "Подписанные", selected: filter == 2) { filter = 2 }
                    Spacer()
                }
                .padding(.bottom, 4)

                if list.isEmpty {
                    EmptyState(icon: "doc.zipper", title: "Здесь пока пусто",
                               text: "Импортируй IPA, чтобы подписать его своим сертификатом.")
                    Button { store.showImporter = true } label: {
                        Label("Импорт IPA", systemImage: "plus")
                    }
                    .buttonStyle(.m3(.fill))
                }
                ForEach(list) { r in
                    IPACard(record: r) { toDelete = r }
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 120)
            .animation(M3.spring, value: list)
        }
        .confirmationDialog("Удалить «\(toDelete?.name ?? "")»?",
                            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { if let r = toDelete { store.delete(r) }; toDelete = nil }
        }
    }
}

struct IPACard: View {
    @EnvironmentObject var store: Store
    var record: IPARecord
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                IPAIcon(record: record)
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.name).font(.system(size: 17, weight: .bold)).foregroundColor(M3.onSurface).lineLimit(1)
                    Text("\(record.bundleId) · \(record.version.isEmpty ? "—" : record.version) · \(ByteCountFormatter.string(fromByteCount: record.size, countStyle: .file))")
                        .font(.system(size: 13)).foregroundColor(M3.onSurfaceVariant).lineLimit(1)
                    HStack(spacing: 6) {
                        Tag(text: record.signed ? "Подписан" : "Оригинал", kind: record.signed ? .ok : .plain)
                        if let c = record.certName { Tag(text: c, kind: .primary).lineLimit(1) }
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if record.signed {
                    Button { Task { await store.install(record) } } label: { Label("Установить", systemImage: "arrow.down.app.fill") }
                        .buttonStyle(.m3(.fill))
                    Button { store.save(record) } label: { Image(systemName: "square.and.arrow.down") }
                        .buttonStyle(.m3(.tonal))
                    Button { store.share(record) } label: { Image(systemName: "square.and.arrow.up") }
                        .buttonStyle(.m3(.tonal))
                } else {
                    Button { store.selIPA = record.id; store.tab = .sign } label: { Label("Подписать", systemImage: "signature") }
                        .buttonStyle(.m3(.fill))
                    Button { store.save(record) } label: { Image(systemName: "square.and.arrow.down") }
                        .buttonStyle(.m3(.tonal))
                }
                Spacer(minLength: 0)
                Button(action: onDelete) { Image(systemName: "trash") }
                    .buttonStyle(.m3(.text))
            }
        }
        .padding(14)
        .background(M3.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

struct ResultSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var record: IPARecord

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Готово!").font(.system(size: 26, weight: .heavy)).foregroundColor(M3.onSurface)
            HStack(spacing: 14) {
                IPAIcon(record: record, size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.name).font(.system(size: 18, weight: .bold)).foregroundColor(M3.onSurface)
                    Text("Подписан · \(ByteCountFormatter.string(fromByteCount: record.size, countStyle: .file))")
                        .font(.system(size: 14)).foregroundColor(M3.onSurfaceVariant)
                }
            }
            Button {
                dismiss()
                Task { await store.install(record) }
            } label: { Label("Установить", systemImage: "arrow.down.app.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.m3(.fill, height: 56))
            HStack(spacing: 8) {
                Button { store.save(record) } label: { Label("Сохранить", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                    .buttonStyle(.m3(.tonal))
                Button { store.share(record) } label: { Label("Поделиться", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .buttonStyle(.m3(.tonal))
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
