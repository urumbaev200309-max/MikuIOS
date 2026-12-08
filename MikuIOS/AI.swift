import Foundation
import Security

// MARK: - Keychain (ключи больше не лежат в UserDefaults)

enum Keychain {
    private static let service = "com.miku.companion"

    private static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func get(_ account: String) -> String {
        var q = base(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }

    static func set(_ value: String, account: String) {
        SecItemDelete(base(account) as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base(account)
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: - Провайдеры

struct AIProvider: Identifiable, Hashable {
    let id: String
    let name: String
    let endpoint: String      // для OpenAI-совместимых
    let defaultModel: String
    var isGemini: Bool { id == "gemini" }
    var isCustom: Bool { id == "custom" }

    static let all: [AIProvider] = [
        AIProvider(id: "gemini", name: "Google Gemini", endpoint: "", defaultModel: "gemini-3.5-flash-lite"),
        AIProvider(id: "openai", name: "OpenAI", endpoint: "https://api.openai.com/v1/chat/completions", defaultModel: "gpt-4o-mini"),
        AIProvider(id: "groq", name: "Groq", endpoint: "https://api.groq.com/openai/v1/chat/completions", defaultModel: "meta-llama/llama-4-scout-17b-16e-instruct"),
        AIProvider(id: "openrouter", name: "OpenRouter", endpoint: "https://openrouter.ai/api/v1/chat/completions", defaultModel: "openrouter/free"),
        AIProvider(id: "deepseek", name: "DeepSeek", endpoint: "https://api.deepseek.com/chat/completions", defaultModel: "deepseek-chat"),
        AIProvider(id: "custom", name: "Свой (OpenAI-compatible)", endpoint: "", defaultModel: "")
    ]
    static func byID(_ id: String) -> AIProvider { all.first { $0.id == id } ?? all[0] }
}

// MARK: - Сообщения и ошибки

struct ChatMessage: Identifiable, Codable, Hashable {
    enum Role: String, Codable { case user, miku }
    var id = UUID()
    var role: Role
    var text: String
    var date = Date()
}

struct AIReply { let text: String; let mood: MikuState }

enum AIError: LocalizedError {
    case noKey, badURL, empty, blocked, offline, timeout
    case network(String)
    case http(Int, String)

    var needsKey: Bool {
        if case .noKey = self { return true }
        if case .http(let c, _) = self { return c == 401 || c == 403 }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .noKey: return "Мне нужен API-ключ. Добавь его во вкладке «Настройки»."
        case .badURL: return "Некорректный адрес провайдера. Проверь настройки."
        case .empty: return "Нейросеть вернула пустой ответ. Попробуй ещё раз."
        case .blocked: return "Запрос заблокирован фильтром безопасности провайдера."
        case .offline: return "Нет подключения к интернету."
        case .timeout: return "Сервер слишком долго отвечает. Попробуй ещё раз."
        case .network(let m): return "Сетевая ошибка: \(m)"
        case .http(let code, let msg):
            switch code {
            case 400: return "Провайдер отклонил запрос (400). \(msg)"
            case 401, 403: return "Ключ не подошёл (\(code)). Проверь API-ключ и модель."
            case 404: return "Модель или адрес не найдены (404). Проверь название модели."
            case 429: return "Слишком много запросов или лимит ключа исчерпан (429)."
            default: return "Ошибка сервера \(code). \(msg)"
            }
        }
    }
}

// MARK: - Клиент

struct AIClient {
    var provider: AIProvider
    var model: String
    var apiKey: String
    var customURL: String = ""
    var personality: String
    var context: String = ""

    private var system: String {
        """
        \(personality)
        Правила: отвечай по-русски, тепло и коротко (1–4 предложения), без markdown и списков. \
        Каждый ответ начинай с эмоции в квадратных скобках: [happy] [love] [laugh] [shy] [sad] [angry] [surprised] [think] [wink] [neutral].
        Ты живёшь в приложении на iPhone. Сейчас: \(Date().formatted(date: .abbreviated, time: .shortened)).
        \(context)
        """
    }

    func reply(history: [ChatMessage]) async throws -> AIReply {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw AIError.noKey }
        let turns = Self.normalized(history)
        let raw: String
        if provider.isGemini { raw = try await callGemini(turns, key: key) }
        else { raw = try await callOpenAI(turns, key: key) }
        guard !raw.isEmpty else { throw AIError.empty }
        return Self.parse(raw)
    }

    /// Gemini требует чередование user/model и начало с user.
    static func normalized(_ h: [ChatMessage]) -> [ChatMessage] {
        var out: [ChatMessage] = []
        for m in h.suffix(16) {
            if out.isEmpty && m.role == .miku { continue }
            if var last = out.last, last.role == m.role {
                last.text += "\n" + m.text
                out[out.count - 1] = last
            } else { out.append(m) }
        }
        return out
    }

    static func parse(_ raw: String) -> AIReply {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("["), let close = t.firstIndex(of: "]"), t.distance(from: t.startIndex, to: close) <= 14 {
            let tag = String(t[t.index(after: t.startIndex)..<close])
            let rest = String(t[t.index(after: close)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return AIReply(text: rest.isEmpty ? t : rest, mood: MikuState(tag: tag))
        }
        return AIReply(text: t, mood: .idle)
    }

    // Gemini: ключ — в заголовке (а не в URL), системная инструкция — отдельным полем.
    private func callGemini(_ turns: [ChatMessage], key: String) async throws -> String {
        let m = model.isEmpty ? provider.defaultModel : model
        let enc = m.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? m
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(enc):generateContent") else { throw AIError.badURL }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        let contents: [[String: Any]] = turns.map { t in
            ["role": t.role == .user ? "user" : "model", "parts": [["text": t.text]]]
        }
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": contents,
            "generationConfig": ["temperature": 0.9, "maxOutputTokens": 512]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await perform(req)
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        if (json?["promptFeedback"] as? [String: Any])?["blockReason"] != nil { throw AIError.blocked }
        let cand = (json?["candidates"] as? [[String: Any]])?.first
        let parts = (cand?["content"] as? [String: Any])?["parts"] as? [[String: Any]]
        return (parts?.compactMap { $0["text"] as? String }.joined() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func callOpenAI(_ turns: [ChatMessage], key: String) async throws -> String {
        let endpoint = provider.isCustom ? customURL.trimmingCharacters(in: .whitespaces) : provider.endpoint
        guard let url = URL(string: endpoint), endpoint.hasPrefix("http") else { throw AIError.badURL }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        var messages: [[String: Any]] = [["role": "system", "content": system]]
        for t in turns { messages.append(["role": t.role == .user ? "user" : "assistant", "content": t.text]) }
        let body: [String: Any] = ["model": model.isEmpty ? provider.defaultModel : model, "messages": messages, "temperature": 0.9, "max_tokens": 512]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await perform(req)
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let msg = ((json?["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])
        return (msg?["content"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func perform(_ req: URLRequest) async throws -> Data {
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw AIError.empty }
            guard (200..<300).contains(http.statusCode) else { throw AIError.http(http.statusCode, Self.apiMessage(data)) }
            return data
        } catch let e as URLError {
            switch e.code {
            case .timedOut: throw AIError.timeout
            case .notConnectedToInternet, .networkConnectionLost: throw AIError.offline
            default: throw AIError.network(e.localizedDescription)
            }
        }
    }

    private static func apiMessage(_ data: Data) -> String {
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        if let e = j["error"] as? [String: Any], let m = e["message"] as? String { return String(m.prefix(160)) }
        if let e = j["error"] as? String { return String(e.prefix(160)) }
        return ""
    }
}
