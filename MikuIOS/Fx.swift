import SwiftUI

// MARK: - Фоновые искорки

/// Медленно поднимающиеся мерцающие частицы (рисуются одним Canvas, почти не греют телефон).
struct Sparkles: View {
    var color: Color = .white
    var count = 26
    private func fr(_ x: Double) -> Double { x - floor(x) }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                for i in 0..<count {
                    let s = Double(i) * 12.9898
                    let speed = 0.012 + fr(sin(s) * 43758.5) * 0.03
                    let y = size.height * (1 - fr(fr(sin(s * 1.3) * 9631.2) + t * speed))
                    let x = size.width * fr(sin(s * 2.1) * 7919.7) + sin(t * 0.6 + s) * 14
                    let r = 1.2 + fr(sin(s * 3.7) * 1234.5) * 2.4
                    let tw = 0.25 + 0.75 * abs(sin(t * 1.3 + s))
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(color.opacity(0.35 * tw)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Всплеск частиц (сердечки, звёздочки…)

struct BurstView: View {
    let trigger: Int
    var symbol = "heart.fill"
    var color: Color = MikuTheme.pink
    var count = 9
    @State private var items: [Item] = []
    struct Item: Identifiable { let id = UUID(); let dx: CGFloat; let dy: CGFloat; let size: CGFloat; let rot: Double }

    var body: some View {
        ZStack { ForEach(items) { BurstParticle(item: $0, symbol: symbol, color: color) } }
            .allowsHitTesting(false)
            .onChange(of: trigger) { _, _ in
                let new = (0..<count).map { _ in
                    Item(dx: .random(in: -90...90), dy: .random(in: -170 ... -50), size: .random(in: 11...24), rot: .random(in: -50...50))
                }
                items += new
                let ids = Set(new.map(\.id))
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { items.removeAll { ids.contains($0.id) } }
            }
    }
}

struct BurstParticle: View {
    let item: BurstView.Item
    let symbol: String
    let color: Color
    @State private var go = false
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: item.size)).foregroundStyle(color)
            .shadow(color: color.opacity(0.6), radius: 6)
            .offset(x: go ? item.dx : 0, y: go ? item.dy : 0)
            .rotationEffect(.degrees(go ? item.rot : 0))
            .scaleEffect(go ? 1 : 0.3)
            .opacity(go ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 1.2)) { go = true } }
    }
}

// MARK: - Индивидуальные анимации иконок кнопок

/// Куда «дёргается» иконка при нажатии: поворот, масштаб, сдвиг. У каждой кнопки свой пресет.
struct IconFx {
    var rot = 0.0, scale = 1.25, dx = 0.0, dy = 0.0
    static let pop = IconFx()
    static let lift = IconFx(scale: 1.3, dy: -7)
    static let beat = IconFx(scale: 1.5)
    static let tilt = IconFx(rot: 28, scale: 1.2)
    static let spin = IconFx(rot: -200, scale: 1.1)
    static let nudge = IconFx(scale: 1.15, dx: 6)
    static let shake = IconFx(rot: -16, scale: 1.1, dx: -3)
}

private struct FxVals { var rot = 0.0, scale = 1.0, dx = 0.0, dy = 0.0 }

extension View {
    /// Анимация иконки по пресету при каждом изменении trigger.
    func iconFx(_ fx: IconFx, trigger: Int) -> some View {
        keyframeAnimator(initialValue: FxVals(), trigger: trigger) { c, v in
            c.rotationEffect(.degrees(v.rot)).scaleEffect(v.scale).offset(x: v.dx, y: v.dy)
        } keyframes: { _ in
            KeyframeTrack(\.rot) { CubicKeyframe(fx.rot, duration: 0.16); SpringKeyframe(0, duration: 0.55, spring: .bouncy) }
            KeyframeTrack(\.scale) { CubicKeyframe(fx.scale, duration: 0.14); SpringKeyframe(1, duration: 0.55, spring: .bouncy) }
            KeyframeTrack(\.dx) { CubicKeyframe(fx.dx, duration: 0.16); SpringKeyframe(0, duration: 0.5, spring: .bouncy) }
            KeyframeTrack(\.dy) { CubicKeyframe(fx.dy, duration: 0.16); SpringKeyframe(0, duration: 0.5, spring: .bouncy) }
        }
    }
}

// MARK: - Блик на главных кнопках

struct ShineSweep: View {
    @State private var x: CGFloat = -0.7
    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [.clear, .white.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: g.size.width * 0.5)
                .offset(x: g.size.width * x)
                .onAppear { withAnimation(.linear(duration: 2.6).delay(0.8).repeatForever(autoreverses: false)) { x = 1.2 } }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Точки «печатает…»

struct TypingDots: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(MikuTheme.teal).frame(width: 8, height: 8)
                        .offset(y: -5 * max(0, sin(t * 6 - Double(i) * 0.7)))
                        .opacity(0.5 + 0.5 * max(0, sin(t * 6 - Double(i) * 0.7)))
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).glass(18)
    }
}

// MARK: - Винил и эквалайзер

struct VinylDisc: View {
    let playing: Bool
    var size: CGFloat = 78
    @State private var base = 0.0
    @State private var started: Date? = nil

    var body: some View {
        TimelineView(.animation(paused: !playing)) { tl in
            let extra = started.map { tl.date.timeIntervalSince($0) * 70 } ?? 0
            disc.rotationEffect(.degrees(base + extra))
        }
        .shadow(color: MikuTheme.pink.opacity(playing ? 0.5 : 0.15), radius: playing ? 14 : 5)
        .animation(.easeInOut(duration: 0.4), value: playing)
        .onChange(of: playing) { _, p in
            if p { started = Date() }
            else if let s = started { base = (base + Date().timeIntervalSince(s) * 70).truncatingRemainder(dividingBy: 360); started = nil }
        }
        .onAppear { if playing { started = Date() } }
    }

    private var disc: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [.black, Color(white: 0.28), .black, Color(white: 0.22), .black], center: .center))
            ForEach([0.82, 0.66, 0.5], id: \.self) { k in Circle().strokeBorder(.white.opacity(0.07), lineWidth: 1).scaleEffect(k) }
            Circle().fill(LinearGradient(colors: [MikuTheme.pink, MikuTheme.teal], startPoint: .topLeading, endPoint: .bottomTrailing)).scaleEffect(0.38)
            Circle().fill(.black).scaleEffect(0.08)
        }
        .frame(width: size, height: size)
    }
}

struct EqBars: View {
    let active: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !active)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<6, id: \.self) { i in
                    let h = active ? 0.2 + 0.8 * abs(sin(t * (2.2 + Double(i) * 0.45) + Double(i))) : 0.15
                    Capsule().fill(LinearGradient(colors: [MikuTheme.teal, MikuTheme.pink], startPoint: .bottom, endPoint: .top))
                        .frame(width: 4, height: 6 + 20 * h)
                }
            }
            .frame(height: 28, alignment: .bottom)
        }
    }
}

// MARK: - Сворачиваемая секция настроек

struct CollapsibleSection<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: () -> Content
    @State private var open = true
    @State private var n = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                n += 1
                withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) { open.toggle() }
            } label: {
                HStack {
                    Label(title, systemImage: symbol)
                        .font(.subheadline.weight(.bold)).foregroundStyle(MikuTheme.teal)
                        .symbolEffect(.bounce, value: n)
                    Spacer()
                    Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.6))
                        .rotationEffect(.degrees(open ? 0 : -90))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: n)
            if open { content().transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glass()
    }
}

// MARK: - Z-z-z для режима сна

struct FloatingZ: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let p = (t * 0.35 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    Text("z").font(.system(size: 16 + 14 * p, weight: .heavy, design: .rounded))
                        .foregroundStyle(MikuTheme.teal.opacity(1 - p))
                        .offset(x: 26 * p + sin(t * 2 + Double(i)) * 5, y: -70 * p)
                }
            }
        }
        .frame(width: 70, height: 80)
    }
}
