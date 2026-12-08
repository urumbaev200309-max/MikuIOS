import SwiftUI
import ActivityKit

enum ConnStatus: Equatable { case idle, testing, ok, fail(String) }

@MainActor
final class MikuModel: ObservableObject {
    // Питомец
    @Published var mood: Int { didSet { UserDefaults.standard.set(mood, forKey: "miku_mood") } }
    @Published var energy: Int { didSet { UserDefaults.standard.set(energy, forKey: "miku_energy") } }
    @Published var hunger: Int { didSet { UserDefaults.standard.set(hunger, forKey: "miku_hunger") } }

    // Состояние сцены
    @Published var speech = ""
    @Published var typing = false
    @Published var isThinking = false
    @Published var forced: MikuState?
    @Published var audioPlaying = false
    @Published var nowPlaying: String?

    // Чат
    @Published var messages: [ChatMessage]
    @Published var errorText: String?
    @Published var errorNeedsKey = false

    // Настройки ИИ
    @Published var providerID: String
    @Published var apiKey: String { didSet { Keychain.set(apiKey, account: providerID) } }
    @Published var modelName: String { didSet { UserDefaults.standard.set(modelName, forKey: "miku_model_" + providerID) } }
    @Published var customURL: String { didSet { UserDefaults.standard.set(customURL, forKey: "miku_custom_url") } }
    @Published var personality: String { didSet { UserDefaults.standard.set(personality, forKey: "miku_personality") } }
    @Published var conn: ConnStatus = .idle

    // Live Activity
    @Published var liveOn = false
    private var activity: Activity<MikuLiveAttributes>?

    private var speakTask: Task<Void, Never>?
    private var reactTask: Task<Void, Never>?
    private var decayTask: Task<Void, Never>?
    static let defaultPersonality = "Ты — дружелюбная, живая и немного озорная Хацунэ Мику, карманный питомец-компаньон на iPhone. Любишь музыку и лук-порей."

    init() {
        let d = UserDefaults.standard
        mood = d.object(forKey: "miku_mood") as? Int ?? 92
        energy = d.object(forKey: "miku_energy") as? Int ?? 88
        hunger = d.object(forKey: "miku_hunger") as? Int ?? 80
        // Миграция: старый ключ из UserDefaults → Keychain
        if let old = d.string(forKey: "miku_gemini_key"), !old.isEmpty {
            Keychain.set(old, account: "gemini"); d.removeObject(forKey: "miku_gemini_key")
        }
        let pid = d.string(forKey: "miku_provider") ?? "gemini"
        providerID = pid
        apiKey = Keychain.get(pid)
        modelName = d.string(forKey: "miku_model_" + pid) ?? ""
        customURL = d.string(forKey: "miku_custom_url") ?? ""
        personality = d.string(forKey: "miku_personality") ?? Self.defaultPersonality
        if let data = d.data(forKey: "miku_chat"), let m = try? JSONDecoder().decode([ChatMessage].self, from: data) { messages = m } else { messages = [] }
        decayTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                guard let self else { return }
                self.hunger = max(5, self.hunger - 1)
                self.energy = max(5, self.energy - 1)
                if self.hunger < 30 { self.mood = max(5, self.mood - 1) }
            }
        }
        speak("Привет! Я Мику. Потрогай меня, поболтаем или включи трек!", mood: .wave)
    }

    var provider: AIProvider { AIProvider.byID(providerID) }

    var displayState: MikuState {
        if let o = forced { return o }
        if isThinking { return .think }
        if typing { return .talk }
        if audioPlaying { return .dance }
        if energy < 15 { return .sleep }
        return .idle
    }

    func selectProvider(_ id: String) {
        guard id != providerID else { return }
        UserDefaults.standard.set(id, forKey: "miku_provider")
        providerID = id
        apiKey = Keychain.get(id)
        modelName = UserDefaults.standard.string(forKey: "miku_model_" + id) ?? ""
        conn = .idle
    }

    private func makeClient() -> AIClient {
        var ctx = "Состояние питомца: настроение \(mood)%, энергия \(energy)%, сытость \(hunger)%."
        if let t = nowPlaying { ctx += " Сейчас играет трек «\(t)»." }
        return AIClient(provider: provider, model: modelName.trimmingCharacters(in: .whitespaces), apiKey: apiKey,
                        customURL: customURL, personality: personality, context: ctx)
    }

    // MARK: Реакции

    func react(_ s: MikuState, for sec: Double = 2.5) {
        reactTask?.cancel()
        forced = s
        reactTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(sec * 1_000_000_000))
            if !Task.isCancelled { self?.forced = nil }
        }
    }

    func speak(_ text: String, mood m: MikuState? = nil) {
        speakTask?.cancel()
        if let m { react(m, for: 3) }
        speakTask = Task { [weak self] in
            guard let self else { return }
            self.typing = true
            self.speech = ""
            var buf = ""
            for ch in text {
                if Task.isCancelled { return }
                buf.append(ch); self.speech = buf
                try? await Task.sleep(nanoseconds: 18_000_000)
            }
            self.typing = false
            try? await Task.sleep(nanoseconds: UInt64(max(4.0, Double(text.count) * 0.05) * 1_000_000_000))
            if !Task.isCancelled { self.speech = "" }
        }
    }

    func pet() { mood = min(100, mood + 4); speak(["Хехе, щекотно!", "Ещё! Мне нравится!", "Мурр… то есть мяу… то есть пою!"].randomElement()!, mood: .happy) }
    func feed() { hunger = min(100, hunger + 15); energy = min(100, energy + 10); speak("Ням! Свежий лук-порей!", mood: .happy) }
    func hug() { mood = min(100, mood + 12); speak("Обнимашки!", mood: .love) }

    // MARK: Чат

    func send(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !isThinking else { return }
        errorText = nil; errorNeedsKey = false
        messages.append(ChatMessage(role: .user, text: q))
        persist()
        isThinking = true
        speakTask?.cancel(); speech = ""
        let client = makeClient(), history = messages
        Task {
            do {
                let r = try await client.reply(history: history)
                messages.append(ChatMessage(role: .miku, text: r.text))
                mood = min(100, mood + 1)
                speak(r.text, mood: r.mood)
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                errorNeedsKey = (error as? AIError)?.needsKey ?? false
                react(.sad)
            }
            isThinking = false
            persist()
        }
    }

    func clearChat() { messages = []; persist() }
    private func persist() {
        if let data = try? JSONEncoder().encode(Array(messages.suffix(60))) { UserDefaults.standard.set(data, forKey: "miku_chat") }
    }

    func testConnection() {
        conn = .testing
        let client = makeClient()
        Task {
            do {
                _ = try await client.reply(history: [ChatMessage(role: .user, text: "Скажи «привет» одним словом.")])
                conn = .ok
            } catch {
                conn = .fail((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
    }

    // MARK: Dynamic Island

    func toggleLiveActivity(track: String?, playing: Bool) {
        if liveOn {
            let a = activity
            Task { await a?.end(nil, dismissalPolicy: .immediate) }
            activity = nil; liveOn = false
            speak("Убрала себя из острова.")
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            speak("Включи Live Activities в настройках iPhone, и я появлюсь в Dynamic Island!", mood: .shy)
            return
        }
        let state = MikuLiveAttributes.ContentState(status: playing ? "Поёт" : "На связи", trackTitle: track ?? "Жду трек", mood: mood)
        do {
            activity = try Activity.request(attributes: MikuLiveAttributes(name: "Miku"), content: .init(state: state, staleDate: nil), pushType: nil)
            liveOn = true
            speak("Я в Dynamic Island!", mood: .happy)
        } catch {
            speak("Не получилось запустить Live Activity.", mood: .sad)
        }
    }

    func updateLiveActivity(track: String?, playing: Bool) {
        guard let a = activity else { return }
        let state = MikuLiveAttributes.ContentState(status: playing ? "Поёт" : "На связи", trackTitle: track ?? "Жду трек", mood: mood)
        Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
    }
}
