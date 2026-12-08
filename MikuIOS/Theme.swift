import SwiftUI

typealias MikuTheme = MikuPalette

struct MikuBackground: View {
    var dim = false
    @State private var phase = false
    var body: some View {
        ZStack {
            LinearGradient(colors: dim ? [.black, MikuTheme.bg0] : [MikuTheme.bg0, MikuTheme.bg1], startPoint: .top, endPoint: .bottom)
            Circle().fill(MikuTheme.teal.opacity(0.22)).frame(width: 320, height: 320).blur(radius: 70).offset(x: phase ? -90 : 90, y: -240)
            Circle().fill(MikuTheme.pink.opacity(0.16)).frame(width: 280, height: 280).blur(radius: 70).offset(x: phase ? 110 : -80, y: 260)
            Sparkles(color: .white)
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { phase = true } }
    }
}

extension View {
    /// Стеклянная карточка с тонкой светящейся рамкой.
    func glass(_ radius: CGFloat = 22) -> some View {
        self
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
    }

    func fieldStyle() -> some View {
        self.padding(.horizontal, 14).padding(.vertical, 11)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .foregroundStyle(.white)
    }
}

struct MikuPressStyle: ButtonStyle {
    var tint: Color = MikuTheme.teal
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 16).padding(.vertical, 11)
            .foregroundStyle(prominent ? Color.black.opacity(0.85) : tint)
            .background(prominent ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(tint.opacity(0.14)), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(prominent ? 0 : 0.5), lineWidth: 1))
            .overlay { if prominent { ShineSweep().clipShape(Capsule()) } }
            .shadow(color: tint.opacity(configuration.isPressed ? 0.6 : 0.22), radius: configuration.isPressed ? 14 : 8, y: 2)
            .brightness(configuration.isPressed ? 0.12 : 0)
            .rotation3DEffect(.degrees(configuration.isPressed ? 8 : 0), axis: (x: 1, y: 0, z: 0))
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Кнопка с анимированной SF Symbol-иконкой (вместо смайликов): подпрыгивает при нажатии, даёт haptic.
struct IconButton: View {
    let symbol: String
    var title: String? = nil
    var tint: Color = MikuTheme.teal
    var prominent = false
    var active = false          // постоянная анимация, пока true
    var fx: IconFx = .pop       // своя анимация иконки при нажатии
    var burst: String? = nil    // символ для всплеска частиц
    let action: () -> Void
    @State private var n = 0

    var body: some View {
        Button {
            n += 1
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: n)
                    .symbolEffect(.variableColor.iterative.reversing, isActive: active)
                    .iconFx(fx, trigger: n)
                if let t = title { Text(t).font(.subheadline.weight(.semibold)) }
            }
        }
        .buttonStyle(MikuPressStyle(tint: tint, prominent: prominent))
        .overlay { if let b = burst { BurstView(trigger: n, symbol: b, color: tint, count: 7) } }
        .sensoryFeedback(.impact(weight: .light), trigger: n)
    }
}

struct StatPill: View {
    let symbol: String
    let value: Int
    let tint: Color
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(tint).symbolEffect(.bounce, value: value)
                .symbolEffect(.pulse, options: .repeating, isActive: value < 25).font(.caption.weight(.bold))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(tint.gradient).frame(width: max(6, g.size.width * CGFloat(value) / 100))
                }
            }
            .frame(height: 7)
            Text("\(value)").font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.8)).frame(width: 24, alignment: .trailing)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: value)
    }
}
