import Foundation
import NaturalLanguage

struct DraftPlan {
    enum Part {
        case passage(String)
        case original(String)
    }

    let parts: [Part]

    static func input(_ source: String) -> Self {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = source
        var parts: [Part] = []

        func append(_ range: Range<String.Index>) {
            guard !range.isEmpty else { return }
            let text = source[range]
            guard let start = text.firstIndex(where: { !$0.isWhitespace }),
                  let end = text.lastIndex(where: { !$0.isWhitespace }) else {
                parts.append(.original(String(text)))
                return
            }
            if text.startIndex < start { parts.append(.original(String(text[..<start]))) }
            let body = String(text[start...end])
            parts.append(canTranslate(body) ? .passage(body) : .original(body))
            let tail = text.index(after: end)
            if tail < text.endIndex { parts.append(.original(String(text[tail...]))) }
        }

        var start = source.startIndex
        var end = start
        for range in tokenizer.tokens(for: source.startIndex..<source.endIndex) {
            let between = source[end..<range.lowerBound]
            let previous = source[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            if isAbbreviation(previous), !source[start..<range.lowerBound].contains(where: \.isNewline) {
                end = range.upperBound
            } else {
                append(start..<end)
                if !between.isEmpty { append(end..<range.lowerBound) }
                start = range.lowerBound
                end = range.upperBound
            }
        }
        append(start..<end)
        append(end..<source.endIndex)
        return Self(parts: parts)
    }

    private static func isAbbreviation(_ sentence: String) -> Bool {
        let abbreviations: Set<String> = ["mr.", "mrs.", "ms.", "dr.", "prof.", "jr.", "sr.", "vs.", "e.g.", "i.e."]
        guard let word = sentence.split(whereSeparator: \.isWhitespace).last else { return false }
        return abbreviations.contains(word.lowercased())
    }

    var passages: [String] {
        parts.compactMap { part in
            if case .passage(let text) = part { return text }
            return nil
        }
    }

    func render(_ translations: [Data: String], target: Language?) -> String {
        var output = ""
        var afterPassage = false
        for part in parts {
            switch part {
            case .original(let text):
                output += text
                afterPassage = false
            case .passage(let source):
                let text = translations[Data(source.utf8)] ?? "…"
                if afterPassage, let last = output.last, let first = text.first,
                   !last.isWhitespace, !first.isWhitespace,
                   target?.usesSentenceSpaces ?? (last.isASCII && first.isASCII) {
                    output += " "
                }
                output += text
                afterPassage = true
            }
        }
        return output
    }
}

@MainActor
final class TranslationSession {
    private struct CacheKey: Hashable {
        let source: Data
        let direction: TranslationDirection
    }

    private let credentials: Credentials
    private var cache: [CacheKey: String] = [:]
    private var order: [CacheKey] = []

    init(_ credentials: Credentials) {
        self.credentials = credentials
    }

    func translate(_ source: String, asDraft: Bool, update: (String) -> Void) async throws -> String {
        let direction = TranslationDirection.detect(source, using: credentials)
        let plan = asDraft ? DraftPlan.input(source) : DraftPlan(parts: [.passage(source)])
        let target = direction.target(in: credentials)
        var translations: [Data: String] = [:]
        var unseen = Set<Data>()
        var missing: [String] = []
        for passage in plan.passages {
            let source = Data(passage.utf8)
            if let cached = cache[CacheKey(source: source, direction: direction)] {
                translations[source] = cached
            } else if unseen.insert(source).inserted {
                missing.append(passage)
            }
        }
        if !translations.isEmpty { update(plan.render(translations, target: target)) }

        for start in stride(from: 0, to: missing.count, by: 32) {
            try Task.checkCancellation()
            let batch = Array(missing[start..<min(start + 32, missing.count)])
            if batch.count == 1, let passage = batch.first {
                let source = Data(passage.utf8)
                let output = try await TranslationClient.translate(passage, using: credentials, direction: direction) { partial in
                    guard !Task.isCancelled else { return }
                    translations[source] = partial
                    update(plan.render(translations, target: target))
                }
                try Task.checkCancellation()
                translations[source] = output
                store(output, for: CacheKey(source: source, direction: direction))
            } else {
                let payload = String(decoding: try JSONEncoder().encode(batch), as: UTF8.self)
                let response = try await TranslationClient.translate(payload, using: credentials, direction: direction, batch: true) { _ in }
                try Task.checkCancellation()
                let outputs = try Self.decodeBatch(response, count: batch.count)
                for (passage, output) in zip(batch, outputs) {
                    let source = Data(passage.utf8)
                    translations[source] = output
                    store(output, for: CacheKey(source: source, direction: direction))
                }
                update(plan.render(translations, target: target))
            }
        }
        return plan.render(translations, target: target)
    }

    nonisolated static func decodeBatch(_ response: String, count: Int) throws -> [String] {
        var json = response.trimmingCharacters(in: .whitespacesAndNewlines)
        if json.hasPrefix("```"), json.hasSuffix("```"), let newline = json.firstIndex(of: "\n") {
            json = String(json[json.index(after: newline)...].dropLast(3))
        }
        let values = try? JSONDecoder().decode([String].self, from: Data(json.utf8))
        guard let values, values.count == count else {
            throw SpokenFlowError("模型没有按顺序返回完整的逐句译文，请重试。")
        }
        let outputs = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard outputs.allSatisfy({ !$0.isEmpty }) else {
            throw SpokenFlowError("模型返回了空译文，请重试。")
        }
        return outputs
    }

    private func store(_ output: String, for key: CacheKey) {
        if cache.updateValue(output, forKey: key) == nil { order.append(key) }
        if order.count > 512 { cache.removeValue(forKey: order.removeFirst()) }
    }
}
