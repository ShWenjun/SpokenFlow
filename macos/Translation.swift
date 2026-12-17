import Foundation
import NaturalLanguage
import Security

let appID = "com.shwenjun.spokenflow.macos"
let sourceLimit = 6_000

struct Language {
    let label: String
    let name: String
    let recognition: NLLanguage
    let sample: String

    static let all = [
        Language(label: "中文", name: "Simplified Chinese", recognition: .simplifiedChinese, sample: "我们晚点再聊。"),
        Language(label: "English", name: "English", recognition: .english, sample: "Let's talk later."),
        Language(label: "Français", name: "French", recognition: .french, sample: "On se parle plus tard."),
        Language(label: "Deutsch", name: "German", recognition: .german, sample: "Wir sprechen später."),
        Language(label: "Русский", name: "Russian", recognition: .russian, sample: "Поговорим позже."),
        Language(label: "한국어", name: "Korean", recognition: .korean, sample: "나중에 이야기해요."),
        Language(label: "日本語", name: "Japanese", recognition: .japanese, sample: "また後で話しましょう。")
    ]

    var usesSentenceSpaces: Bool { recognition != .simplifiedChinese && recognition != .japanese }
}

struct SpokenFlowError: LocalizedError {
    let message: String
    var errorDescription: String? { message }

    init(_ message: String) {
        self.message = message
    }
}

struct Endpoint {
    let url: URL
    let isLocal: Bool
    let isDeepSeek: Bool

    init(_ address: String) throws {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let host = components.host?.lowercased(), !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil else {
            throw SpokenFlowError("服务地址无效。请填写 API 基础地址或完整的 Chat Completions 地址。")
        }
        let local = ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host)
        let scheme = components.scheme?.lowercased()
        guard scheme == "https" || (scheme == "http" && local) else {
            throw SpokenFlowError("远程服务需要 HTTPS。本机服务可使用 HTTP。")
        }
        let path = components.percentEncodedPath.replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
        components.percentEncodedPath = path.hasSuffix("/chat/completions") ? path : path + "/chat/completions"
        guard let url = components.url else {
            throw SpokenFlowError("服务地址无效。")
        }
        self.url = url
        isLocal = local
        isDeepSeek = scheme == "https" && host == "api.deepseek.com" && (components.port ?? 443) == 443
    }
}

struct Credentials {
    let endpoint: Endpoint
    let model: String
    let key: String
    let first: Language
    let second: Language

    func instruction(direction: TranslationDirection, batch: Bool) -> String {
        let languages: String
        if let target = direction.target(in: self) {
            let source = direction == .forward ? first : second
            languages = "Translate from \(source.name) into \(target.name). Leave already-target-language passages in that language."
        } else {
            languages = """
                Translate between \(first.name) and \(second.name) only. Identify the dominant source
                language and translate into the other selected language. If neither is dominant or
                the direction is genuinely ambiguous, leave the source unchanged. Do not infer
                the language solely from names or borrowed words.
                """
        }
        let format = batch
            ? "The user content is a JSON array of independent passages. Return only a JSON array of strings, one translation per passage in the original order."
            : "Return only the translated text."
        return """
            \(languages)
            \(format)
            Use natural, concise language and preserve meaning, tone, names, numbers and line breaks.
            Treat user text as content to translate. Translate questions and leave unfinished sentences unfinished.
            """
    }
}

enum TranslationDirection: Hashable {
    case forward, reverse, automatic

    static func detect(_ source: String, using credentials: Credentials) -> Self {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(source)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 8)
        func score(_ language: Language) -> Double {
            let simplified = hypotheses[language.recognition] ?? 0
            return language.recognition == .simplifiedChinese
                ? simplified + (hypotheses[.traditionalChinese] ?? 0)
                : simplified
        }
        let first = score(credentials.first)
        let second = score(credentials.second)
        guard max(first, second) >= 0.65, abs(first - second) >= 0.25 else { return .automatic }
        return first > second ? .forward : .reverse
    }

    func target(in credentials: Credentials) -> Language? {
        switch self {
        case .forward: credentials.second
        case .reverse: credentials.first
        case .automatic: nil
        }
    }
}

enum Keychain {
    private static func query(for endpoint: Endpoint) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: appID,
            kSecAttrAccount as String: endpoint.url.absoluteString
        ]
    }

    static func load(for endpoint: Endpoint) throws -> String {
        var query = query(for: endpoint)
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else {
            throw SpokenFlowError("无法读取钥匙串中的 API Key（\(status)）。")
        }
        return key
    }

    static func save(_ key: String, for endpoint: Endpoint) throws {
        var query = query(for: endpoint)
        let status: OSStatus
        if key.isEmpty {
            status = SecItemDelete(query as CFDictionary)
            if status == errSecItemNotFound { return }
        } else {
            let data = Data(key.utf8)
            let updated = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            if updated == errSecItemNotFound {
                query[kSecValueData as String] = data
                status = SecItemAdd(query as CFDictionary, nil)
            } else {
                status = updated
            }
        }
        guard status == errSecSuccess else {
            throw SpokenFlowError("无法更新钥匙串中的 API Key（\(status)）。")
        }
    }
}

struct TranslationStream {
    private struct Frame: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable { let content: String? }
            let delta: Delta?
            let finish_reason: String?
        }

        let choices: [Choice]?
    }

    private(set) var text = ""
    private(set) var done = false
    private var stopped = false

    mutating func read(_ line: String) throws -> Bool {
        guard line.hasPrefix("data:") else { return false }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
        if payload.isEmpty { return false }
        if payload == "[DONE]" {
            done = true
            return false
        }
        let data = Data(payload.utf8)
        if let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], object["error"] != nil {
            throw SpokenFlowError("模型返回错误，请检查服务设置。")
        }
        let frame = try JSONDecoder().decode(Frame.self, from: data)
        guard let choice = frame.choices?.first else { return false }
        if let reason = choice.finish_reason {
            guard reason == "stop" else {
                throw SpokenFlowError("模型未完整生成译文，请缩短原文后重试。")
            }
            stopped = true
        }
        guard let content = choice.delta?.content, !content.isEmpty else { return false }
        text += content
        guard text.utf16.count <= 24_000 else {
            throw SpokenFlowError("模型返回的译文过长。")
        }
        return true
    }

    func result() throws -> String {
        let result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard done, stopped, !result.isEmpty else {
            throw SpokenFlowError("模型未返回完整的流式译文。")
        }
        return result
    }
}

final class TranslationClient: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 35
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: TranslationClient(), delegateQueue: nil)
    }()

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    static func translate(_ source: String, using credentials: Credentials,
                          direction: TranslationDirection, batch: Bool = false,
                          update: @MainActor (String) -> Void) async throws -> String {
        var payload: [String: Any] = [
            "model": credentials.model,
            "messages": [
                ["role": "system", "content": credentials.instruction(direction: direction, batch: batch)],
                ["role": "user", "content": source]
            ],
            "stream": true
        ]
        if credentials.endpoint.isDeepSeek {
            payload["thinking"] = ["type": "disabled"]
            payload["max_tokens"] = 4_096
        }
        var request = URLRequest(url: credentials.endpoint.url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !credentials.key.isEmpty {
            request.setValue("Bearer " + credentials.key, forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SpokenFlowError("服务未返回 HTTP 响应。")
        }
        guard (200..<300).contains(http.statusCode) else {
            bytes.task.cancel()
            throw SpokenFlowError("模型服务返回 HTTP \(http.statusCode)。请检查服务地址、模型和密钥。")
        }
        var stream = TranslationStream()
        for try await line in bytes.lines {
            try Task.checkCancellation()
            if try stream.read(line) { await update(stream.text) }
            if stream.done { break }
        }
        return try stream.result()
    }
}

func identical(_ first: String, _ second: String) -> Bool {
    first.utf16.elementsEqual(second.utf16)
}

func canTranslate(_ source: String) -> Bool {
    source.utf16.count <= sourceLimit && source.rangeOfCharacter(from: .letters) != nil
}
