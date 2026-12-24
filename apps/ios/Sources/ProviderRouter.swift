import Foundation

struct AetherModelInfo: Codable {
    let id: String
    let name: String
    let supportsVision: Bool
    let contextLength: Int?
}

struct WireImageInput: Codable {
    let base64: String
    let mimeType: String?
}

struct WireChatMessage: Codable {
    let role: String
    let content: String
    let images: [WireImageInput]?
}

struct ModelsFetchResult: Encodable {
    let provider: String
    let source: String
    let models: [AetherModelInfo]
    let warning: String?
}

struct StreamChunkEvent {
    enum Kind {
        case meta(provider: String, model: String)
        case reasoning(String)
        case token(String)
    }
    let kind: Kind
}

struct CompletionSummary {
    let provider: AetherProvider
    let model: String
    let content: String
    let reasoning: String
}

enum RouterError: LocalizedError {
    case noProviders
    case missingKey(AetherProvider)
    case invalidEndpoint(AetherProvider)
    case emptyRequest
    case httpStatus(Int, String)
    case allFailed(String)

    var errorDescription: String? {
        switch self {
        case .noProviders:
            return "Не задан ни один API-ключ. Откройте «Ключи API» в приложении или на сайте."
        case .missingKey(let p):
            return "Не задан API-ключ для \(p.displayName)."
        case .invalidEndpoint(let p):
            return "Некорректный Base URL для \(p.displayName)."
        case .emptyRequest:
            return "Пустой запрос."
        case .httpStatus(let code, let detail):
            return "HTTP \(code): \(detail)"
        case .allFailed(let summary):
            return "Все провайдеры вернули ошибку:\n• \(summary)"
        }
    }
}

final class ProviderRouter {
    let keyStore: KeychainStore

    private let streamSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 180
        cfg.timeoutIntervalForResource = 300
        return URLSession(configuration: cfg)
    }()

    private let quickSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 25
        return URLSession(configuration: cfg)
    }()

    init(keyStore: KeychainStore) {
        self.keyStore = keyStore
    }

    func isReady(_ provider: AetherProvider) -> Bool {
        if provider == .custom {
            return !normalizedBaseURL(for: .custom).isEmpty
        }
        return !keyStore.effectiveKeys(for: provider).isEmpty
    }

    func normalizedBaseURL(for provider: AetherProvider) -> String {
        let raw = provider == .custom ? keyStore.customBaseURL : provider.defaultBaseURL
        var out = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while out.hasSuffix("/") { out.removeLast() }
        return out
    }

    func defaultModel(for provider: AetherProvider) -> String {
        if provider == .custom {
            let custom = keyStore.customDefaultModel.trimmingCharacters(in: .whitespacesAndNewlines)
            return custom.isEmpty ? provider.defaultModel : custom
        }
        return provider.defaultModel
    }

    func fallbackModels(for provider: AetherProvider) -> [AetherModelInfo] {
        switch provider {
        case .openrouter:
            return [
                AetherModelInfo(id: "openrouter/free", name: "Auto Free Router (Vision + Text)", supportsVision: true, contextLength: nil),
                AetherModelInfo(id: "nvidia/nemotron-3.5-super-vl:free", name: "NVIDIA Nemotron 3.5 Super VL (Free)", supportsVision: true, contextLength: 1_000_000),
                AetherModelInfo(id: "google/gemma-4-31b-it:free", name: "Google Gemma 4 31B IT (Free)", supportsVision: true, contextLength: 131_072),
                AetherModelInfo(id: "google/gemma-4-26b-a4b-it:free", name: "Google Gemma 4 26B A4B IT (Free)", supportsVision: true, contextLength: 131_072),
                AetherModelInfo(id: "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free", name: "NVIDIA Nemotron 3 Nano Omni 30B (Free)", supportsVision: true, contextLength: 262_144),
                AetherModelInfo(id: "nvidia/nemotron-3-ultra-550b-a55b:free", name: "NVIDIA Nemotron 3 Ultra 550B (Free)", supportsVision: false, contextLength: 1_000_000),
                AetherModelInfo(id: "nvidia/nemotron-3.5-lightning:free", name: "NVIDIA Nemotron 3.5 Lightning (Free)", supportsVision: false, contextLength: 1_000_000)
            ]
        case .groq:
            return [
                AetherModelInfo(id: "qwen/qwen3.8-27b", name: "Qwen 3.8 27B (Vision + Reasoning)", supportsVision: true, contextLength: 131_072),
                AetherModelInfo(id: "meta-llama/llama-4-scout-17b-16e-instruct", name: "Llama 4 Scout 17B Vision", supportsVision: true, contextLength: 131_072),
                AetherModelInfo(id: "openai/gpt-oss-120b", name: "OpenAI GPT-OSS 120B (Reasoning)", supportsVision: false, contextLength: 131_072),
                AetherModelInfo(id: "openai/gpt-oss-20b", name: "OpenAI GPT-OSS 20B (Fast)", supportsVision: false, contextLength: 131_072),
                AetherModelInfo(id: "llama-3.1-8b-instant", name: "Llama 3.1 8B Instant", supportsVision: false, contextLength: 131_072)
            ]
        case .mistral:
            return [
                AetherModelInfo(id: "mistral-small-latest", name: "Mistral Small Latest (Vision)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "mistral-large-latest", name: "Mistral Large Latest (Vision)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "mistral-medium-latest", name: "Mistral Medium Latest (Vision)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "pixtral-large-latest", name: "Pixtral Large Latest (Vision)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "codestral-latest", name: "Codestral Latest (Code)", supportsVision: false, contextLength: 256_000),
                AetherModelInfo(id: "magistral-small-latest", name: "Magistral Small Latest (Reasoning)", supportsVision: false, contextLength: 128_000)
            ]
        case .cloudcompute:
            return [
                AetherModelInfo(id: "openai/gpt-4o-mini", name: "OpenAI GPT-4o Mini (Vision)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "openai/gpt-4o", name: "OpenAI GPT-4o (Vision)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "anthropic/claude-sonnet-4.6", name: "Claude Sonnet 4.6 (Vision)", supportsVision: true, contextLength: 200_000),
                AetherModelInfo(id: "anthropic/claude-opus-4.6", name: "Claude Opus 4.6 (Vision)", supportsVision: true, contextLength: 200_000),
                AetherModelInfo(id: "anthropic/claude-haiku-4.5", name: "Claude Haiku 4.5 (Fast Vision)", supportsVision: true, contextLength: 200_000)
            ]
        case .github:
            return [
                AetherModelInfo(id: "openai/gpt-4o", name: "OpenAI GPT-4o (Free GitHub)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "openai/gpt-4.1", name: "OpenAI GPT-4.1 (Vision)", supportsVision: true, contextLength: 1_000_000),
                AetherModelInfo(id: "openai/gpt-4.1-mini", name: "OpenAI GPT-4.1 Mini (Vision)", supportsVision: true, contextLength: 1_000_000),
                AetherModelInfo(id: "openai/o4-mini", name: "OpenAI o4-mini (Reasoning)", supportsVision: true, contextLength: 200_000),
                AetherModelInfo(id: "deepseek/deepseek-r1", name: "DeepSeek R1 (Reasoning)", supportsVision: false, contextLength: 128_000)
            ]
        case .gemini:
            return [
                AetherModelInfo(id: "gemini-3.8-flash", name: "Gemini 3.8 Flash (Vision)", supportsVision: true, contextLength: 1_048_576),
                AetherModelInfo(id: "gemini-2.5-flash", name: "Gemini 2.5 Flash (Vision)", supportsVision: true, contextLength: 1_048_576),
                AetherModelInfo(id: "gemini-2.5-flash-lite", name: "Gemini 2.5 Flash-Lite", supportsVision: true, contextLength: 1_048_576)
            ]
        case .cerebras:
            return [
                AetherModelInfo(id: "gpt-oss-120b", name: "OpenAI GPT-OSS 120B (Ultra-fast)", supportsVision: false, contextLength: 131_072),
                AetherModelInfo(id: "qwen-3.8-27b", name: "Qwen 3.8 27B", supportsVision: false, contextLength: 131_072),
                AetherModelInfo(id: "llama3.1-8b", name: "Llama 3.1 8B Instant", supportsVision: false, contextLength: 131_072)
            ]
        case .sambanova:
            return [
                AetherModelInfo(id: "gemma-4-31B-it", name: "Google Gemma 4 31B IT (Vision)", supportsVision: true, contextLength: 131_072),
                AetherModelInfo(id: "gpt-oss-120b", name: "OpenAI GPT-OSS 120B", supportsVision: false, contextLength: 131_072),
                AetherModelInfo(id: "DeepSeek-V3.2", name: "DeepSeek V3.2", supportsVision: false, contextLength: 131_072)
            ]
        case .huggingface:
            return [
                AetherModelInfo(id: "Qwen/Qwen2.5-VL-72B-Instruct:fastest", name: "Qwen 2.5 VL 72B (Vision)", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "deepseek-ai/DeepSeek-R1:fastest", name: "DeepSeek R1", supportsVision: false, contextLength: 128_000),
                AetherModelInfo(id: "openai/gpt-oss-120b:fastest", name: "OpenAI GPT-OSS 120B", supportsVision: false, contextLength: 131_072)
            ]
        case .nvidia:
            return [
                AetherModelInfo(id: "meta/llama-3.2-90b-vision-instruct", name: "Llama 3.2 90B Vision", supportsVision: true, contextLength: 128_000),
                AetherModelInfo(id: "nvidia/llama-3.3-nemotron-super-49b-v1", name: "Nemotron Super 49B", supportsVision: false, contextLength: 128_000),
                AetherModelInfo(id: "deepseek-ai/deepseek-r1", name: "DeepSeek R1 (NIM)", supportsVision: false, contextLength: 128_000)
            ]
        case .custom:
            let m = defaultModel(for: .custom)
            return [AetherModelInfo(id: m, name: "\(m) (Custom)", supportsVision: true, contextLength: nil)]
        }
    }

    func fetchModels(for provider: AetherProvider) async -> ModelsFetchResult {
        let fallback = fallbackModels(for: provider)
        guard provider.supportsLiveModelsFetch else {
            return ModelsFetchResult(provider: provider.rawValue, source: "curated", models: fallback, warning: nil)
        }

        let keys = keyStore.effectiveKeys(for: provider)
        if provider != .openrouter && provider != .custom && keys.isEmpty {
            return ModelsFetchResult(provider: provider.rawValue, source: "fallback", models: fallback, warning: "Ключ \(provider.displayName) не задан.")
        }

        let base = normalizedBaseURL(for: provider)
        let urlStr: String
        if provider == .github {
            urlStr = "https://models.github.ai/catalog/models"
        } else if provider == .gemini, let first = keys.first {
            let encoded = first.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? first
            urlStr = "https://generativelanguage.googleapis.com/v1beta/models?key=\(encoded)&pageSize=200"
        } else {
            urlStr = base.hasSuffix("/chat/completions")
                ? String(base.dropLast("/chat/completions".count)) + "/models"
                : base + "/models"
        }
        guard !urlStr.isEmpty, let url = URL(string: urlStr) else {
            return ModelsFetchResult(provider: provider.rawValue, source: "fallback", models: fallback, warning: "Некорректный URL.")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let first = keys.first, provider != .gemini { req.setValue("Bearer \(first)", forHTTPHeaderField: "Authorization") }
        if provider == .openrouter {
            req.setValue("https://aether.local", forHTTPHeaderField: "HTTP-Referer")
            req.setValue("Aether", forHTTPHeaderField: "X-Title")
        }

        do {
            let (data, resp) = try await quickSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return ModelsFetchResult(provider: provider.rawValue, source: "fallback", models: fallback, warning: "Не удалось загрузить каталог.")
            }
            let parsed = parseModelsData(data, provider: provider, fallback: fallback)
            if parsed.isEmpty {
                return ModelsFetchResult(provider: provider.rawValue, source: "fallback", models: fallback, warning: nil)
            }
            return ModelsFetchResult(provider: provider.rawValue, source: "live", models: parsed, warning: nil)
        } catch {
            return ModelsFetchResult(provider: provider.rawValue, source: "fallback", models: fallback, warning: error.localizedDescription)
        }
    }

    func streamCompletion(
        providerRaw: String,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        temperature: Double? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let hasImages = messages.contains { !($0.images ?? []).isEmpty }

        if providerRaw.lowercased() == "auto" {
            var candidates: [(AetherProvider, String)] = []
            for p in AetherProvider.allCases where isReady(p) {
                let models = fallbackModels(for: p)
                if hasImages {
                    if let v = models.first(where: { $0.supportsVision }) {
                        candidates.append((p, v.id))
                    }
                } else {
                    candidates.append((p, defaultModel(for: p)))
                }
            }
            guard !candidates.isEmpty else { throw RouterError.noProviders }

            var failures: [String] = []
            for (p, m) in candidates {
                do {
                    return try await streamSingleProvider(provider: p, model: m, systemPrompt: systemPrompt, messages: messages, temperature: temperature, onEvent: onEvent)
                } catch {
                    failures.append("\(p.displayName) (\(m)): \(error.localizedDescription)")
                }
            }
            throw RouterError.allFailed(failures.joined(separator: "\n• "))
        }

        let provider = AetherProvider(rawValue: providerRaw.lowercased()) ?? .openrouter
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetModel = cleanModel.isEmpty ? defaultModel(for: provider) : cleanModel
        return try await streamSingleProvider(provider: provider, model: targetModel, systemPrompt: systemPrompt, messages: messages, temperature: temperature, onEvent: onEvent)
    }

    private func streamSingleProvider(
        provider: AetherProvider,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        temperature: Double? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let keys = keyStore.effectiveKeys(for: provider)
        if provider != .custom && keys.isEmpty {
            throw RouterError.missingKey(provider)
        }

        let base = normalizedBaseURL(for: provider)
        let endpoint = base.hasSuffix("/chat/completions") ? base : (base + "/chat/completions")
        guard !base.isEmpty, let url = URL(string: endpoint) else {
            throw RouterError.invalidEndpoint(provider)
        }

        let payloadData = try buildChatBody(model: model, systemPrompt: systemPrompt, messages: messages, stream: true, temperature: temperature)
        let candidates: [String?] = keys.isEmpty ? [nil] : keys.map { Optional($0) }
        var lastError: Error = RouterError.emptyRequest

        for (index, key) in candidates.enumerated() {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let key = key, !key.isEmpty {
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            }
            if provider == .openrouter {
                req.setValue("https://aether.local", forHTTPHeaderField: "HTTP-Referer")
                req.setValue("Aether", forHTTPHeaderField: "X-Title")
            }
            req.httpBody = payloadData

            let (bytes, response) = try await streamSession.bytes(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw RouterError.httpStatus(0, "Некорректный HTTP-ответ")
            }

            if !(200...299).contains(http.statusCode) {
                var errData = Data()
                for try await b in bytes {
                    errData.append(b)
                    if errData.count >= 4096 { break }
                }
                let rawMsg = extractErrorMessage(from: errData)
                lastError = RouterError.httpStatus(http.statusCode, rawMsg)
                let shouldRotate = [401, 402, 403, 429].contains(http.statusCode) && (index + 1) < candidates.count
                if shouldRotate { continue }
                throw lastError
            }

            var accContent = ""
            var accReasoning = ""
            var usedModel = model
            var metaEmitted = false
            let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""

            if contentType.contains("text/event-stream") {
                for try await rawLine in bytes.lines {
                    let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard line.hasPrefix("data:") else { continue }
                    let jsonStr = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    if jsonStr == "[DONE]" || jsonStr.isEmpty { continue }

                    guard let data = jsonStr.data(using: .utf8),
                          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        continue
                    }

                    if let m = obj["model"] as? String, !m.isEmpty { usedModel = m }
                    if !metaEmitted {
                        metaEmitted = true
                        onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: usedModel)))
                    }

                    guard let choices = obj["choices"] as? [[String: Any]],
                          let delta = choices.first?["delta"] as? [String: Any] else {
                        continue
                    }

                    if let r = (delta["reasoning"] as? String) ?? (delta["reasoning_content"] as? String), !r.isEmpty {
                        accReasoning += r
                        onEvent(StreamChunkEvent(kind: .reasoning(r)))
                    }
                    if let c = delta["content"] as? String, !c.isEmpty {
                        accContent += c
                        onEvent(StreamChunkEvent(kind: .token(c)))
                    }
                }
            } else {
                var fullData = Data()
                for try await b in bytes { fullData.append(b) }
                if let obj = try? JSONSerialization.jsonObject(with: fullData) as? [String: Any] {
                    if let m = obj["model"] as? String, !m.isEmpty { usedModel = m }
                    onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: usedModel)))
                    if let choices = obj["choices"] as? [[String: Any]],
                       let msg = choices.first?["message"] as? [String: Any] {
                        if let r = (msg["reasoning"] as? String) ?? (msg["reasoning_content"] as? String), !r.isEmpty {
                            accReasoning = r
                            onEvent(StreamChunkEvent(kind: .reasoning(r)))
                        }
                        if let c = msg["content"] as? String, !c.isEmpty {
                            accContent = c
                            onEvent(StreamChunkEvent(kind: .token(c)))
                        }
                    }
                }
            }

            if accContent.isEmpty && !accReasoning.isEmpty {
                accContent = accReasoning
                onEvent(StreamChunkEvent(kind: .token(accReasoning)))
            }

            return CompletionSummary(provider: provider, model: usedModel, content: accContent, reasoning: accReasoning)
        }

        throw lastError
    }

    private func buildChatBody(
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        stream: Bool,
        temperature: Double? = nil
    ) throws -> Data {
        var jsonMessages: [[String: Any]] = []
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            jsonMessages.append(["role": "system", "content": sys])
        }

        for msg in messages {
            let imgs = (msg.images ?? []).filter { !$0.base64.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if msg.role == "user" && !imgs.isEmpty {
                var parts: [[String: Any]] = []
                let text = msg.content.trimmingCharacters(in: .whitespacesAndNewlines)
                parts.append(["type": "text", "text": text.isEmpty ? "Реши задачу на изображении. Дай понятный ответ." : text])
                for img in imgs {
                    let (clean, mime) = sanitizeBase64(img.base64, fallbackMime: img.mimeType)
                    parts.append([
                        "type": "image_url",
                        "image_url": ["url": "data:\(mime);base64,\(clean)"]
                    ])
                }
                jsonMessages.append(["role": "user", "content": parts])
            } else if !msg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                jsonMessages.append(["role": msg.role, "content": msg.content])
            }
        }

        guard !jsonMessages.isEmpty else { throw RouterError.emptyRequest }
        var body: [String: Any] = [
            "model": model,
            "messages": jsonMessages,
            "stream": stream
        ]
        if let temp = temperature {
            body["temperature"] = temp
        }
        return try JSONSerialization.data(withJSONObject: body)
    }

    private func sanitizeBase64(_ input: String, fallbackMime: String?) -> (String, String) {
        var mime = (fallbackMime?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "image/png"
        var raw = input
        if let range = input.range(of: "base64,") {
            let prefix = String(input[..<range.lowerBound])
            if prefix.hasPrefix("data:"), let semi = prefix.firstIndex(of: ";") {
                let detected = String(prefix[prefix.index(prefix.startIndex, offsetBy: 5)..<semi])
                if !detected.isEmpty { mime = detected }
            }
            raw = String(input[range.upperBound...])
        }
        return (raw.components(separatedBy: .whitespacesAndNewlines).joined(), mime)
    }

    private func extractErrorMessage(from data: Data) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = obj["error"] as? [String: Any],
           let msg = err["message"] as? String, !msg.isEmpty {
            return msg
        }
        return String(data: data.prefix(400), encoding: .utf8) ?? "Ошибка API"
    }

    private func parseModelsData(_ data: Data, provider: AetherProvider, fallback: [AetherModelInfo]) -> [AetherModelInfo] {
        var items: [[String: Any]] = []
        if let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            items = arr
        } else if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let d = root["data"] as? [[String: Any]] {
                items = d
            } else if let m = root["models"] as? [[String: Any]] {
                items = m
            }
        }
        guard !items.isEmpty else { return [] }

        if provider == .openrouter {
            var list = [AetherModelInfo(id: "openrouter/free", name: "Auto Free Router (Vision + Text)", supportsVision: true, contextLength: nil)]
            var seen: Set<String> = ["openrouter/free"]
            var free: [AetherModelInfo] = []
            var paid: [AetherModelInfo] = []
            for item in items {
                guard let id = item["id"] as? String, !seen.contains(id) else { continue }
                seen.insert(id)
                let pricing = item["pricing"] as? [String: Any]
                let isZero = (pricing?["prompt"] as? String).flatMap(Double.init) == 0 &&
                    (pricing?["completion"] as? String).flatMap(Double.init) == 0
                let isFree = id.hasSuffix(":free") || isZero

                let arch = item["architecture"] as? [String: Any]
                let mods = (arch?["input_modalities"] as? [String])?.map { $0.lowercased() } ?? []
                let low = id.lowercased()
                let isVision = mods.contains("image") || low.contains("-vl") || low.contains("vision") || low.contains("omni") || low.contains("gemini") || low.contains("claude-") || low.contains("gpt-4o") || low.contains("gpt-4.1")
                let name = (item["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id
                let entry = AetherModelInfo(id: id, name: name, supportsVision: isVision, contextLength: item["context_length"] as? Int)
                if isFree { free.append(entry) } else { paid.append(entry) }
            }
            free.sort { ($0.supportsVision != $1.supportsVision) ? $0.supportsVision : ($0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending) }
            paid.sort { ($0.supportsVision != $1.supportsVision) ? $0.supportsVision : ($0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending) }
            list.append(contentsOf: free)
            list.append(contentsOf: paid)
            return list
        }

        let skip = ["whisper", "tts", "playai", "orpheus", "guard", "safeguard", "moderation", "embed", "rerank", "ocr", "voxtral", "transcribe", "imagen", "veo-", "lyria", "aqa"]
        let fbMap = Dictionary(uniqueKeysWithValues: fallback.map { ($0.id, $0) })
        var seen = Set<String>()
        var out: [AetherModelInfo] = []

        for item in items {
            var id = (item["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (item["name"] as? String) ?? ""
            if provider == .gemini && id.hasPrefix("models/") {
                id = String(id.dropFirst("models/".count))
            }
            guard !id.isEmpty, !seen.contains(id) else { continue }
            if (item["active"] as? Bool) == false { continue }
            if provider == .mistral && item["deprecation"] is String { continue }
            if provider == .gemini, let methods = item["supportedGenerationMethods"] as? [String], !methods.contains("generateContent") {
                continue
            }
            let caps = item["capabilities"] as? [String: Any]
            if (caps?["completion_chat"] as? Bool) == false { continue }
            let low = id.lowercased()
            if skip.contains(where: { low.contains($0) }) { continue }
            seen.insert(id)

            let known = fbMap[id]
            let displayName = (item["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? ((item["name"] as? String).flatMap { !$0.isEmpty && !$0.hasPrefix("models/") ? $0 : nil })
                ?? id
            let isVision = (caps?["vision"] as? Bool) ?? known?.supportsVision ??
                (low.contains("vision") || low.contains("llama-4") || low.contains("qwen3.8") || low.contains("gemma-4") || low.contains("-vl") || low.contains("pixtral") || low.contains("gpt-4o") || low.contains("gpt-4.1") || low.contains("gpt-5") || low.contains("claude-") || low.contains("gemini"))
            let ctx = (item["context_length"] as? Int) ?? (item["context_window"] as? Int) ?? (item["max_context_length"] as? Int) ?? (item["inputTokenLimit"] as? Int) ?? known?.contextLength
            out.append(AetherModelInfo(id: id, name: known?.name ?? displayName, supportsVision: isVision, contextLength: ctx))
        }

        return out.sorted { lhs, rhs in
            if provider == .mistral {
                let lLat = lhs.id.hasSuffix("-latest")
                let rLat = rhs.id.hasSuffix("-latest")
                if lLat != rLat { return lLat }
            }
            if lhs.supportsVision != rhs.supportsVision { return lhs.supportsVision }
            return lhs.id.localizedCaseInsensitiveCompare(rhs.id) == .orderedAscending
        }
    }
}
