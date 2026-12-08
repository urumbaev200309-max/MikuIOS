import SwiftUI
import CoreMotion
import UniformTypeIdentifiers

enum MikuTab: String, CaseIterable, Identifiable {
    case chat, player, settings
    var id: String { rawValue }
    var title: String {
        switch self { case .chat: return "Чат"; case .player: return "Плеер"; case .settings: return "Настройки" }
    }
    var symbol: String {
        switch self { case .chat: return "bubble.left.and.bubble.right.fill"; case .player: return "music.note.list"; case .settings: return "slider.horizontal.3" }
    }
}

struct ContentView: View {
    @StateObject private var model = MikuModel()
    @StateObject private var audio = MikuAudioManager()
    @State private var tab: MikuTab = .chat
    @State private var standby = false
    @State private var showImporter = false
    @State private var parallax: CGSize = .zero
    @State private var keyboardUp = false
    @State private var petCount = 0
    @State private var titleTaps = 0
    @State private var drag: CGSize = .zero
    @State private var forward = true
    @Namespace private var tabNS
    private let motion = CMMotionManager()

    var body: some View {
        ZStack {
            MikuBackground(dim: standby)
            if standby {
                StandbyView(state: model.displayState) { standby = false }
                    .transition(.opacity)
            } else {
                VStack(spacing: 10) {
                    header
                    stage
                    Group {
                        switch tab {
                        case .chat: ChatTab(model: model, openSettings: { go(.settings) })
                        case .player: PlayerTab(audio: audio, showImporter: $showImporter)
                        case .settings: SettingsTab(model: model)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity), removal: .opacity))
                    tabBar
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .animation(.smooth(duration: 0.3), value: tab)
        .animation(.smooth(duration: 0.35), value: standby)
        .animation(.smooth(duration: 0.25), value: keyboardUp)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { res in
            if case .success(let urls) = res {
                audio.importAudio(from: urls)
                model.speak("Трек добавлен в твой плеер!", mood: .happy)
            }
        }
        .onChange(of: audio.isPlaying) { _, v in
            model.audioPlaying = v
            model.nowPlaying = v ? audio.currentTitle : nil
            model.updateLiveActivity(track: audio.currentTitle, playing: v)
        }
        .onChange(of: audio.currentIndex) { _, _ in
            if audio.isPlaying { model.nowPlaying = audio.currentTitle; model.updateLiveActivity(track: audio.currentTitle, playing: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .onAppear { startGyro() }
        .onDisappear { motion.stopAccelerometerUpdates() }
    }

    // MARK: Шапка

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.title3.weight(.semibold))
                .foregroundStyle(MikuTheme.teal)
                .symbolEffect(.pulse, options: .repeating)
            Text("Miku").font(.system(.title2, design: .rounded).weight(.heavy)).foregroundStyle(.white)
                .onTapGesture { titleTaps += 1 }
                .overlay { BurstView(trigger: titleTaps, symbol: "sparkle", color: MikuTheme.teal, count: 8) }
                .sensoryFeedback(.success, trigger: titleTaps)
            Spacer()
            IconButton(symbol: standby ? "sun.max.fill" : "moon.stars.fill", fx: .tilt, action: { standby.toggle() })
            IconButton(symbol: model.liveOn ? "dot.radiowaves.left.and.right" : "capsule.portrait.fill",
                       tint: MikuTheme.pink, prominent: true, active: model.liveOn) {
                model.toggleLiveActivity(track: audio.currentTitle, playing: audio.isPlaying)
            }
        }
    }

    // MARK: Сцена

    private var stage: some View {
        let h: CGFloat = keyboardUp ? 0 : 228
        return ZStack(alignment: .bottom) {
            Circle()
                .fill(RadialGradient(colors: [MikuTheme.teal.opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: 120))
                .frame(width: 250, height: 250)
                .offset(y: -10)
            Ellipse().fill(.black.opacity(0.28)).frame(width: 110, height: 16).blur(radius: 5).offset(y: -44)
            VStack(spacing: 8) {
                MikuSprite(state: model.displayState, size: 150)
                    .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: petCount) { c, v in
                        c.scaleEffect(x: v.width, y: v.height, anchor: .bottom)
                    } keyframes: { _ in
                        KeyframeTrack(\.width) { CubicKeyframe(1.14, duration: 0.09); SpringKeyframe(1, duration: 0.5, spring: .bouncy) }
                        KeyframeTrack(\.height) { CubicKeyframe(0.84, duration: 0.09); SpringKeyframe(1, duration: 0.5, spring: .bouncy) }
                    }
                    .rotationEffect(.degrees(Double(drag.width) / 9), anchor: .bottom)
                    .offset(x: parallax.width + drag.width, y: parallax.height + drag.height)
                    .overlay { BurstView(trigger: petCount) }
                    .onTapGesture {
                        petCount += 1
                        if petCount % 7 == 0 { model.hug() } else { model.pet() }
                    }
                    .gesture(DragGesture(minimumDistance: 6)
                        .onChanged { v in drag = CGSize(width: max(-70, min(70, v.translation.width)), height: max(-40, min(30, v.translation.height))) }
                        .onEnded { _ in withAnimation(.spring(response: 0.55, dampingFraction: 0.4)) { drag = .zero } })
                    .sensoryFeedback(.impact(weight: .medium), trigger: petCount)
                    .sensoryFeedback(.impact(weight: .light), trigger: model.mood)
                HStack(spacing: 14) {
                    StatPill(symbol: "heart.fill", value: model.mood, tint: MikuTheme.pink)
                    StatPill(symbol: "bolt.fill", value: model.energy, tint: .yellow)
                    StatPill(symbol: "leaf.fill", value: model.hunger, tint: MikuTheme.teal)
                }
                .padding(.horizontal, 12).padding(.vertical, 8).glass(16)
            }
            if !model.speech.isEmpty {
                Text(model.speech)
                    .font(.footnote.weight(.medium)).foregroundStyle(.white)
                    .lineLimit(4).multilineTextAlignment(.leading)
                    .padding(.horizontal, 12).padding(.vertical, 8).glass(16)
                    .frame(maxWidth: 270)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.scale(scale: 0.8, anchor: .bottom).combined(with: .opacity))
            }
        }
        .frame(height: h)
        .opacity(keyboardUp ? 0 : 1)
        .clipped()
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.speech.isEmpty)
    }

    // MARK: Нижняя панель

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(MikuTab.allCases) { t in
                Button { go(t) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .symbolEffect(.bounce, value: tab == t)
                            .scaleEffect(tab == t ? 1.12 : 1)
                            .offset(y: tab == t ? -1 : 0)
                        Text(t.title).font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(tab == t ? Color.black.opacity(0.85) : .white.opacity(0.7))
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background {
                        if tab == t {
                            Capsule().fill(LinearGradient(colors: [MikuTheme.teal, MikuTheme.teal.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                                .matchedGeometryEffect(id: "tab", in: tabNS)
                                .shadow(color: MikuTheme.teal.opacity(0.4), radius: 10)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5).glass(34)
        .gesture(DragGesture(minimumDistance: 20).onEnded { swipeTabs($0.translation.width) })
        .sensoryFeedback(.selection, trigger: tab)
    }

    private func go(_ t: MikuTab) {
        let all = MikuTab.allCases
        forward = (all.firstIndex(of: t) ?? 0) >= (all.firstIndex(of: tab) ?? 0)
        withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { tab = t }
    }

    private func swipeTabs(_ dx: CGFloat) {
        let all = MikuTab.allCases
        guard let i = all.firstIndex(of: tab), abs(dx) > 40 else { return }
        let j = dx < 0 ? min(all.count - 1, i + 1) : max(0, i - 1)
        if j != i { go(all[j]) }
    }

    private func startGyro() {
        guard motion.isAccelerometerAvailable else { return }
        motion.accelerometerUpdateInterval = 1.0 / 30
        motion.startAccelerometerUpdates(to: .main) { data, _ in
            guard let a = data?.acceleration else { return }
            withAnimation(.interactiveSpring(response: 0.3, dampingFraction: 0.8)) {
                parallax = CGSize(width: CGFloat(a.x) * 40, height: CGFloat(-a.y) * 14)
            }
        }
    }
}

// MARK: - StandBy

struct StandbyView: View {
    let state: MikuState
    let exit: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack(alignment: .topTrailing) {
                MikuSprite(state: .sleep, size: 140)
                FloatingZ().offset(x: 30, y: -30)
            }
            Text(Date.now, style: .time)
                .font(.system(size: 72, weight: .heavy, design: .rounded)).foregroundStyle(MikuTheme.teal)
                .phaseAnimator([false, true]) { v, p in v.shadow(color: MikuTheme.teal.opacity(p ? 0.8 : 0.25), radius: p ? 22 : 8).scaleEffect(p ? 1.03 : 1) } animation: { _ in .easeInOut(duration: 2.2) }
            Label("Мику охраняет твой сон", systemImage: "moon.zzz.fill")
                .symbolEffect(.variableColor.iterative.reversing, options: .repeating)
                .foregroundStyle(.white.opacity(0.75))
            Spacer()
            Text("Нажми, чтобы вернуться").font(.caption).foregroundStyle(.white.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(perform: exit)
    }
}

// MARK: - Чат

struct ChatTab: View {
    @ObservedObject var model: MikuModel
    let openSettings: () -> Void
    @State private var input = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if model.messages.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "text.bubble.fill").font(.largeTitle).foregroundStyle(MikuTheme.teal.opacity(0.7)).symbolEffect(.pulse, options: .repeating)
                                    .phaseAnimator([0.0, -8.0]) { v, y in v.offset(y: y) } animation: { _ in .easeInOut(duration: 1.4) }
                                Text("Напиши Мику что-нибудь").font(.subheadline).foregroundStyle(.white.opacity(0.6))
                            }.padding(.top, 30)
                        }
                        ForEach(model.messages.suffix(40)) { m in ChatBubble(msg: m).id(m.id) }
                        if model.isThinking {
                            HStack { TypingDots(); Spacer() }
                                .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                                .id("thinking")
                        }
                        if let e = model.errorText {
                            VStack(alignment: .leading, spacing: 8) {
                                Label(e, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(MikuTheme.pink)
                                if model.errorNeedsKey { IconButton(symbol: "key.fill", title: "Открыть настройки", tint: MikuTheme.pink, fx: .tilt, action: openSettings) }
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glass(16).id("error")
                        }
                    }
                    .padding(.vertical, 4)
                    .animation(.spring(response: 0.4, dampingFraction: 0.72), value: model.messages.count)
                    .animation(.spring(response: 0.4, dampingFraction: 0.72), value: model.isThinking)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.messages.count) { _, _ in withAnimation { proxy.scrollTo(model.messages.last?.id, anchor: .bottom) } }
                .onChange(of: model.isThinking) { _, v in if v { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } } }
                .onChange(of: model.errorText) { _, v in if v != nil { withAnimation { proxy.scrollTo("error", anchor: .bottom) } } }
            }

            HStack(spacing: 8) {
                IconButton(symbol: "leaf.fill", title: "Покормить", fx: .lift, burst: "leaf.fill", action: model.feed)
                IconButton(symbol: "heart.fill", title: "Обнять", tint: MikuTheme.pink, fx: .beat, burst: "heart.fill", action: model.hug)
                IconButton(symbol: "wand.and.stars", title: "Удиви", tint: .yellow, fx: .tilt, burst: "sparkle") { model.send("Расскажи что-нибудь неожиданное и интересное!") }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                TextField("Напиши Мику…", text: $input, axis: .vertical)
                    .lineLimit(1...4).focused($focused).fieldStyle()
                    .submitLabel(.send).onSubmit(send)
                Button(action: send) {
                    Image(systemName: model.isThinking ? "hourglass" : "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: model.messages.count)
                        .foregroundStyle(.black.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(LinearGradient(colors: [MikuTheme.teal, MikuTheme.teal.opacity(0.7)], startPoint: .top, endPoint: .bottom)))
                        .shadow(color: MikuTheme.teal.opacity(0.4), radius: 8)
                }
                .buttonStyle(.plain)
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || model.isThinking)
                .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                .overlay {
                    if !input.trimmingCharacters(in: .whitespaces).isEmpty && !model.isThinking {
                        Circle().stroke(MikuTheme.teal.opacity(0.6), lineWidth: 2)
                            .phaseAnimator([false, true]) { v, p in v.scaleEffect(p ? 1.5 : 1).opacity(p ? 0 : 0.7) } animation: { _ in .easeOut(duration: 1.3) }
                            .allowsHitTesting(false)
                    }
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: input.isEmpty)
                .sensoryFeedback(.impact(weight: .medium), trigger: model.messages.count)
            }
        }
    }

    private func send() {
        let t = input
        guard !t.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        input = ""
        model.send(t)
    }
}

struct ChatBubble: View {
    let msg: ChatMessage
    var body: some View {
        let mine = msg.role == .user
        HStack {
            if mine { Spacer(minLength: 44) }
            Text(msg.text)
                .font(.callout)
                .foregroundStyle(mine ? Color.black.opacity(0.85) : .white)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(mine ? AnyShapeStyle(LinearGradient(colors: [MikuTheme.teal, MikuTheme.teal.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.09)))
                }
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(mine ? 0 : 0.14), lineWidth: 1))
                .textSelection(.enabled)
                .contextMenu { Button { UIPasteboard.general.string = msg.text } label: { Label("Копировать", systemImage: "doc.on.doc") } }
            if !mine { Spacer(minLength: 44) }
        }
        .transition(.asymmetric(insertion: .scale(scale: 0.6, anchor: mine ? .bottomTrailing : .bottomLeading).combined(with: .opacity), removal: .opacity))
    }
}

// MARK: - Плеер

struct PlayerTab: View {
    @ObservedObject var audio: MikuAudioManager
    @Binding var showImporter: Bool

    private func fmt(_ t: TimeInterval) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    VinylDisc(playing: audio.isPlaying)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(audio.currentTitle ?? "Добавь MP3 / M4A с iPhone")
                            .font(.headline).foregroundStyle(.white).lineLimit(2)
                            .contentTransition(.opacity).animation(.easeInOut, value: audio.currentTitle)
                        EqBars(active: audio.isPlaying)
                    }
                    Spacer(minLength: 0)
                    IconButton(symbol: "plus", title: "Трек", tint: MikuTheme.pink, prominent: true, fx: .tilt, burst: "music.note") { showImporter = true }
                }
                Slider(value: Binding(get: { audio.currentTime }, set: { audio.seek($0) }), in: 0...max(1, audio.duration))
                    .tint(MikuTheme.teal).disabled(audio.tracks.isEmpty)
                HStack {
                    Text(fmt(audio.currentTime)); Spacer(); Text(fmt(audio.duration))
                }.font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.55))
                HStack(spacing: 26) {
                    transport("backward.fill", 20) { audio.prev() }
                    Button { audio.toggle() } label: {
                        Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 26, weight: .bold)).foregroundStyle(.black.opacity(0.85))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 66, height: 66)
                            .background(Circle().fill(LinearGradient(colors: [MikuTheme.teal, MikuTheme.teal.opacity(0.7)], startPoint: .top, endPoint: .bottom)))
                            .shadow(color: MikuTheme.teal.opacity(audio.isPlaying ? 0.6 : 0.3), radius: audio.isPlaying ? 16 : 8)
                    }
                    .buttonStyle(.plain).disabled(audio.tracks.isEmpty)
                    .overlay {
                        if audio.isPlaying {
                            Circle().stroke(MikuTheme.teal.opacity(0.6), lineWidth: 2)
                                .phaseAnimator([false, true]) { v, p in v.scaleEffect(p ? 1.45 : 1).opacity(p ? 0 : 0.8) } animation: { _ in .easeOut(duration: 1.4) }
                                .allowsHitTesting(false)
                        }
                    }
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: audio.isPlaying)
                    .sensoryFeedback(.impact(weight: .medium), trigger: audio.isPlaying)
                    transport("forward.fill", 20) { audio.next() }
                }
            }
            .padding(14).glass()

            if audio.tracks.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.list").font(.system(size: 38)).foregroundStyle(MikuTheme.teal.opacity(0.7)).symbolEffect(.pulse, options: .repeating)
                    Text("Пока пусто").font(.subheadline).foregroundStyle(.white.opacity(0.6))
                }.frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(audio.tracks.enumerated()), id: \.element.id) { i, tr in
                            let current = i == audio.currentIndex
                            Button { audio.select(i) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: current ? "waveform" : "music.note")
                                        .foregroundStyle(current ? MikuTheme.pink : .white.opacity(0.6)).frame(width: 24)
                                        .symbolEffect(.variableColor.iterative.reversing, isActive: current && audio.isPlaying)
                                    Text(tr.title).lineLimit(1).foregroundStyle(current ? .white : .white.opacity(0.85))
                                    Spacer()
                                }
                                .padding(.horizontal, 14).padding(.vertical, 12)
                                .background(current ? MikuTheme.teal.opacity(0.16) : Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .contextMenu { Button(role: .destructive) { audio.remove(at: i) } label: { Label("Удалить", systemImage: "trash") } }
                        }
                    }
                }
            }
        }
    }

    private func transport(_ symbol: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        TransportButton(symbol: symbol, size: size, action: action)
    }
}

struct TransportButton: View {
    let symbol: String; let size: CGFloat; let action: () -> Void
    @State private var n = 0
    var body: some View {
        Button { n += 1; action() } label: {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(.white)
                .symbolEffect(.bounce, value: n)
                .iconFx(symbol.hasPrefix("back") ? IconFx(scale: 1.15, dx: -8) : IconFx(scale: 1.15, dx: 8), trigger: n)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain).sensoryFeedback(.impact(weight: .light), trigger: n)
    }
}

// MARK: - Настройки

struct SettingsTab: View {
    @ObservedObject var model: MikuModel
    @State private var confirmClear = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                section("Нейросеть", "brain.head.profile") {
                    Menu {
                        ForEach(AIProvider.all) { p in Button(p.name) { model.selectProvider(p.id) } }
                    } label: {
                        HStack { Text(model.provider.name); Spacer(); Image(systemName: "chevron.up.chevron.down").font(.caption) }.fieldStyle()
                    }
                    SecureField("API-ключ", text: $model.apiKey).textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
                    TextField("Модель (по умолчанию: \(model.provider.defaultModel.isEmpty ? "—" : model.provider.defaultModel))", text: $model.modelName)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
                    if model.provider.isCustom {
                        TextField("https://…/v1/chat/completions", text: $model.customURL)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).fieldStyle()
                    }
                    HStack(spacing: 10) {
                        IconButton(symbol: "bolt.horizontal.fill", title: "Проверить связь", prominent: true, fx: .beat) { model.testConnection() }
                        switch model.conn {
                        case .idle: EmptyView()
                        case .testing: ProgressView().tint(MikuTheme.teal)
                        case .ok: Label("Работает", systemImage: "checkmark.circle.fill").foregroundStyle(MikuTheme.teal).symbolEffect(.bounce, value: model.conn)
                        case .fail: Image(systemName: "xmark.octagon.fill").foregroundStyle(MikuTheme.pink).symbolEffect(.bounce, value: model.conn)
                        }
                        Spacer()
                    }
                    if case .fail(let msg) = model.conn { Text(msg).font(.footnote).foregroundStyle(MikuTheme.pink) }
                    Text("Ключ хранится в связке ключей iOS (Keychain) и отправляется только провайдеру.")
                        .font(.caption).foregroundStyle(.white.opacity(0.5))
                }
                section("Характер", "theatermasks.fill") {
                    TextEditor(text: $model.personality)
                        .scrollContentBackground(.hidden).frame(height: 96).fieldStyle()
                    IconButton(symbol: "arrow.counterclockwise", title: "По умолчанию", tint: .white.opacity(0.8), fx: .spin) { model.personality = MikuModel.defaultPersonality }
                }
                section("Данные", "tray.full.fill") {
                    IconButton(symbol: "trash.fill", title: "Очистить чат", tint: MikuTheme.pink, fx: .shake) { confirmClear = true }
                }
            }
            .padding(.bottom, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .confirmationDialog("Удалить всю переписку?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { model.clearChat() }
        }
    }

    private func section<C: View>(_ title: String, _ symbol: String, @ViewBuilder content: @escaping () -> C) -> some View {
        CollapsibleSection(title: title, symbol: symbol, content: content)
    }
}
