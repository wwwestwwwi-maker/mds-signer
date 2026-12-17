import SwiftUI

enum AppTab: Int, CaseIterable, Hashable {
    case library, sign, certs, settings

    var title: String {
        switch self {
        case .library: return "Библиотека"
        case .sign: return "Подпись"
        case .certs: return "Сертификаты"
        case .settings: return "Настройки"
        }
    }
    var icon: String {
        switch self {
        case .library: return "books.vertical.fill"
        case .sign: return "signature"
        case .certs: return "checkmark.seal.fill"
        case .settings: return "gearshape.fill"
        }
    }
    var subtitle: String {
        switch self {
        case .library: return "Твои IPA и подписанные копии"
        case .sign: return "Выбери приложение и сертификат"
        case .certs: return "Профили для подписи"
        case .settings: return "Сервер установки и данные"
        }
    }
}

// MARK: Buttons

struct M3ButtonStyle: ButtonStyle {
    enum Kind { case fill, tonal, text, danger }
    var kind: Kind = .tonal
    var height: CGFloat = 44

    private var background: Color {
        switch kind {
        case .fill: return M3.primary
        case .tonal: return M3.secondaryContainer
        case .text: return Color.clear
        case .danger: return M3.errorContainer
        }
    }
    private var foreground: Color {
        switch kind {
        case .fill: return M3.onPrimary
        case .tonal: return M3.onSecondaryContainer
        case .text: return M3.primary
        case .danger: return M3.onErrorContainer
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(foreground)
            .padding(.horizontal, 18)
            .frame(minHeight: height)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: configuration.isPressed ? 14 : height / 2, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(M3.snappy, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { pressed in
                if pressed { Haptics.tap(kind == .fill ? .medium : .light) }
            }
    }
}

extension ButtonStyle where Self == M3ButtonStyle {
    static func m3(_ kind: M3ButtonStyle.Kind = .tonal, height: CGFloat = 44) -> M3ButtonStyle {
        M3ButtonStyle(kind: kind, height: height)
    }
}

// MARK: Surfaces

struct M3Card: ViewModifier {
    var color: Color = M3.surfaceContainer
    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

extension View {
    func m3Card(_ color: Color = M3.surfaceContainer) -> some View { modifier(M3Card(color: color)) }
}

struct Tag: View {
    enum Kind { case plain, ok, err, warn, primary }
    var text: String
    var kind: Kind = .plain
    private var colors: (Color, Color) {
        switch kind {
        case .plain: return (M3.secondaryContainer, M3.onSecondaryContainer)
        case .ok: return (M3.okContainer, M3.onOkContainer)
        case .err: return (M3.errorContainer, M3.onErrorContainer)
        case .warn: return (M3.warnContainer, M3.onWarnContainer)
        case .primary: return (M3.primaryContainer, M3.onPrimaryContainer)
        }
    }
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(colors.0)
            .foregroundColor(colors.1)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct CookieBadge: View {
    var number: Int
    var lobes: Int = 9
    var body: some View {
        ZStack {
            CookieShape(lobes: lobes, amplitude: 0.07).fill(M3.primaryContainer)
            Text("\(number)").font(.system(size: 16, weight: .heavy)).foregroundColor(M3.onPrimaryContainer)
        }
        .frame(width: 38, height: 38)
    }
}

struct SectionHeader: View {
    var number: Int
    var title: String
    var lobes: Int = 9
    var body: some View {
        HStack(spacing: 12) {
            CookieBadge(number: number, lobes: lobes)
            Text(title).font(.system(size: 19, weight: .bold)).foregroundColor(M3.onSurface)
            Spacer()
        }
    }
}

struct EmptyState: View {
    var icon: String
    var title: String
    var text: String
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                CookieShape(lobes: 9, amplitude: 0.07).fill(M3.primaryContainer)
                Image(systemName: icon).font(.system(size: 44, weight: .semibold)).foregroundColor(M3.onPrimaryContainer)
            }
            .frame(width: 120, height: 120)
            Text(title).font(.system(size: 21, weight: .bold)).foregroundColor(M3.onSurface)
            Text(text).font(.system(size: 15)).foregroundColor(M3.onSurfaceVariant).multilineTextAlignment(.center)
        }
        .padding(.vertical, 36).padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
    }
}

// MARK: Inputs

struct M3Field: View {
    var title: String
    @Binding var text: String
    var secure = false
    @FocusState private var focused: Bool

    private var floating: Bool { focused || !text.isEmpty }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                if secure { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .focused($focused)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .font(.system(size: 16))
            .foregroundColor(M3.onSurface)
            .padding(.top, 24).padding(.bottom, 9).padding(.horizontal, 16)

            Text(title)
                .font(.system(size: floating ? 12 : 16))
                .foregroundColor(focused ? M3.primary : M3.onSurfaceVariant)
                .padding(.horizontal, 16)
                .padding(.top, floating ? 7 : 17)
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.18), value: floating)
        }
        .background(focused ? M3.surfaceHigh.opacity(0.8) : M3.surfaceHigh)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(Rectangle().fill(focused ? M3.primary : M3.outline).frame(height: 2), alignment: .bottom)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct M3Switch: View {
    @Binding var isOn: Bool
    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().fill(isOn ? M3.primary : M3.surfaceHigh)
            Capsule().stroke(isOn ? M3.primary : M3.outline, lineWidth: 2)
            Circle()
                .fill(isOn ? M3.onPrimary : M3.outline)
                .frame(width: isOn ? 24 : 16, height: isOn ? 24 : 16)
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(M3.primary)
                        .opacity(isOn ? 1 : 0)
                )
                .padding(.horizontal, isOn ? 4 : 8)
        }
        .frame(width: 56, height: 34)
        .animation(M3.spring, value: isOn)
        .contentShape(Capsule())
        .onTapGesture { isOn.toggle(); Haptics.select() }
    }
}

struct M3Chip: View {
    var title: String
    var selected: Bool
    var action: () -> Void
    var body: some View {
        Button(action: { Haptics.select(); action() }) {
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                Text(title).font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 14).frame(height: 36)
            .foregroundColor(selected ? M3.onSecondaryContainer : M3.onSurfaceVariant)
            .background(selected ? M3.secondaryContainer : Color.clear)
            .overlay(RoundedRectangle(cornerRadius: selected ? 18 : 12, style: .continuous).stroke(selected ? Color.clear : M3.outline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: selected ? 18 : 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(M3.spring, value: selected)
    }
}

struct WaveProgress: View {
    var progress: Double?
    var body: some View {
        ZStack {
            WaveLine().stroke(M3.primaryContainer, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            WaveLine()
                .trim(from: 0, to: CGFloat(max(0.02, min(1, progress ?? 0.2))))
                .stroke(M3.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .animation(.easeOut(duration: 0.3), value: progress)
        }
        .frame(height: 14)
    }
}

// MARK: Navigation bar

struct M3NavBar: View {
    @Binding var selection: AppTab
    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    if selection != tab {
                        Haptics.select()
                        withAnimation(M3.spring) { selection = tab }
                    }
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            Capsule()
                                .fill(M3.primaryContainer)
                                .frame(width: selection == tab ? 64 : 24, height: 32)
                                .opacity(selection == tab ? 1 : 0)
                            Image(systemName: tab.icon)
                                .font(.system(size: 20, weight: .semibold))
                                .scaleEffect(selection == tab ? 1.1 : 1)
                                .foregroundColor(selection == tab ? M3.onPrimaryContainer : M3.onSurfaceVariant)
                        }
                        .frame(width: 64, height: 32)
                        Text(tab.title)
                            .font(.system(size: 12, weight: selection == tab ? .heavy : .semibold))
                            .foregroundColor(selection == tab ? M3.onSurface : M3.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 12).padding(.bottom, 10)
        .background(M3.surfaceLow.ignoresSafeArea(edges: .bottom))
    }
}
