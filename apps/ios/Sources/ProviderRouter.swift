import Foundation

enum AetherReasoningEffort: String, CaseIterable, Codable, Identifiable {
    case auto = "auto"
    case low = "low"
    case medium = "medium"
    case high = "high"
    case xhigh = "xhigh"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .auto: return "Выкл"
        case .low: return "Low"
        case .medium: return "Med"
        case .high: return "High"
        case .xhigh: return "Extra"
        }
    }

    var badgeLabel: String? {
        switch self {
        case .auto: return nil
        case .low: return "Low"
        case .medium: return "Med"
        case .high: return "High"
        case .xhigh: return "Extra"
        }
    }

    var sliderIndex: Double {
        switch self {
        case .auto: return 0
        case .low: return 1
        case .medium: return 2
        case .high: return 3
        case .xhigh: return 4
        }
    }

    static func fromSliderIndex(_ idx: Double) -> AetherReasoningEffort {
        switch Int(idx.rounded()) {
        case 1: return .low
        case 2: return .medium
        case 3: return .high
        case 4: return .xhigh
        default: return .auto
        }
    }
}

struct AetherModelInfo: Codable {
    let id: String
    let name: String
    let supportsVision: Bool
    let contextLength: Int?
    let promptPricePerMillion: Double?
    let completionPricePerMillion: Double?
    let imagePriceUsd: Double?
    let supportsReasoning: Bool?

    init(
        id: String,
        name: String,
        supportsVision: Bool,
        contextLength: Int?,
        promptPricePerMillion: Double? = nil,
        completionPricePerMillion: Double? = nil,
        imagePriceUsd: Double? = nil,
        supportsReasoning: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.supportsVision = supportsVision
        self.contextLength = contextLength
        self.promptPricePerMillion = promptPricePerMillion
        self.completionPricePerMillion = completionPricePerMillion
        self.imagePriceUsd = imagePriceUsd
        self.supportsReasoning = supportsReasoning
    }

    var isReasoningCapable: Bool {
        if let explicit = supportsReasoning { return explicit }
        return Self.detectReasoning(id: id, name: name)
    }

    static func detectReasoning(id: String, name: String) -> Bool {
        let s = (id + " " + name).lowercased()
        let markers = [
            "reasoning", "thinking", "think", "r1", "r2", "qwq", "o1", "o3", "o4",
            "gpt-5", "gpt 5", "claude-3.7", "claude 3.7", "claude-4", "claude 4",
            "sonnet-4", "sonnet 4", "opus-4", "opus 4", "fable",
            "gemini-2.5", "gemini 2.5", "gemini-3", "gemini 3", "gemini-4", "gemini 4", "gemini: 4",
            "neon", "carbon", "argon", "helium", "hydrogen",
            "grok-3", "grok 3", "grok-4", "grok 4",
            "magistral", "deepseek-v3.2", "deepseek-v4", "nemotron", "gpt-oss"
        ]
        return markers.contains(where: { s.contains($0) })
    }

    var isImageGeneration: Bool {
        Self.isImageGenerationModel(id: id, name: name)
    }

    static func isImageGenerationModel(id: String, name: String = "") -> Bool {
        let s = (id + " " + name).lowercased()
        let markers = [
            "nano-banana", "nano banana", "nanobanana",
            "-image", "/image", "image-preview", "image-generation", "image-gen",
            "imagen", "gpt-image", "dall-e", "dalle",
            "flux", "sdxl", "stable-diffusion", "seedream", "ideogram",
            "recraft", "midjourney", "kandinsky", "kolors", "qwen-image", "hidream"
        ]
        return markers.contains(where: { s.contains($0) })
    }

    static func detectBrand(id: String, provider: AetherProvider) -> String {
        let low = id.lowercased()
        if low.hasPrefix("anthropic/") || low.contains("claude") || low.contains("fable") { return "Anthropic" }
        if low.hasPrefix("openai/") || low.hasPrefix("gpt-") || low.hasPrefix("o1") || low.hasPrefix("o3") || low.hasPrefix("o4") || low.contains("/gpt-") || low.contains("/o1") || low.contains("/o3") || low.contains("/o4") || low.contains("chatgpt") || low.contains("dall-e") { return "OpenAI" }
        if low.hasPrefix("google/") || low.contains("gemini") || low.contains("gemma") || low.contains("neon") || low.contains("carbon") || low.contains("argon") || low.contains("helium") || low.contains("hydrogen") || low.contains("nano-banana") || low.contains("nanobanana") || low.contains("imagen") { return "Google" }
        if low.hasPrefix("deepseek") || low.contains("deepseek") { return "DeepSeek" }
        if low.hasPrefix("x-ai/") || low.contains("grok") { return "xAI" }
        if low.hasPrefix("meta") || low.contains("llama") { return "Meta" }
        if low.hasPrefix("qwen") || low.contains("qwen") || low.contains("qwq") { return "Qwen" }
        if low.hasPrefix("mistral") || low.contains("mistral") || low.contains("codestral") || low.contains("pixtral") || low.contains("magistral") { return "Mistral" }
        if low.hasPrefix("nvidia/") || low.contains("nemotron") { return "NVIDIA" }
        if low.hasPrefix("cohere/") || low.contains("command-") { return "Cohere" }
        if low.hasPrefix("perplexity/") || low.contains("sonar") { return "Perplexity" }
        if provider == .gemini { return "Google" }
        if provider == .mistral { return "Mistral" }
        if provider == .nvidia { return "NVIDIA" }
        return "Другие"
    }

    static let brandOrder: [String] = [
        "Anthropic", "OpenAI", "Google", "DeepSeek", "xAI", "Meta", "Qwen", "Mistral", "NVIDIA", "Perplexity", "Cohere", "Другие"
    ]

    static func effectiveRatesPerMillion(
        providerRaw: String,
        modelId: String,
        info: AetherModelInfo?,
        sub2apiSubscription: Bool = true
    ) -> (input: Double, output: Double) {
        let p = providerRaw.lowercased()
        if p.hasPrefix("sub2api") && sub2apiSubscription {
            return (0, 0)
        }
        if let inp = info?.promptPricePerMillion, let out = info?.completionPricePerMillion, inp >= 0, out >= 0 {
            return (inp, out)
        }
        let m = modelId.lowercased()
        let freeProviders: Set<String> = ["groq", "github", "cerebras", "sambanova", "huggingface", "nvidia"]
        if m.contains(":free") || m == "openrouter/free" || freeProviders.contains(p) {
            return (0, 0)
        }
        if m.contains("opus") { return (15.0, 75.0) }
        if m.contains("sonnet") || m.contains("fable") { return (3.0, 15.0) }
        if m.contains("haiku") { return (0.80, 4.0) }
        if isImageGenerationModel(id: modelId) {
            if m.contains("pro") || m.contains("gpt-image") || m.contains("dall-e-3") {
                return (1.25, 60.0)
            }
            // Gemini Flash Image / Nano Banana / Imagen: ~$30/1M image output tokens (~$0.04 / ~3.70 ₽ per image)
            return (0.30, 30.0)
        }
        if m.contains("gpt-5") && m.contains("mini") { return (0.35, 1.40) }
        if m.contains("gpt-5") { return (2.0, 10.0) }
        if m.contains("gpt-4o-mini") { return (0.15, 0.60) }
        if m.contains("gpt-4.1-mini") || m.contains("o4-mini") { return (0.40, 1.60) }
        if m.contains("o3-mini") { return (1.10, 4.40) }
        if m.contains("o3") || m.contains("o1") { return (2.0, 8.0) }
        if m.contains("gpt-4.1") { return (2.0, 8.0) }
        if m.contains("gpt-4o") { return (2.50, 10.0) }
        if m.contains("gemini") && (m.contains("pro") || m.contains("carbon")) { return (1.25, 10.0) }
        if m.contains("gemini") && m.contains("lite") { return (0.08, 0.30) }
        if m.contains("gemini") || m.contains("neon") || m.contains("argon") || m.contains("helium") || m.contains("hydrogen") { return (0.15, 0.60) }
        if m.contains("deepseek") && m.contains("r1") { return (0.55, 2.19) }
        if m.contains("deepseek") { return (0.27, 1.10) }
        if m.contains("grok-4") || m.contains("grok-3") { return (3.0, 15.0) }
        if m.contains("grok") { return (0.30, 0.50) }
        if m.contains("mistral-large") || m.contains("pixtral-large") { return (2.0, 6.0) }
        if m.contains("mistral") || m.contains("codestral") || m.contains("magistral") { return (0.20, 0.60) }
        if m.contains("qwen") || m.contains("llama") { return (0.20, 0.60) }
        if p == "custom" { return (0, 0) }
        return (0.50, 1.50)
    }

    static func effectiveImagePriceUsd(
        providerRaw: String,
        modelId: String,
        info: AetherModelInfo?,
        sub2apiSubscription: Bool = true
    ) -> Double {
        let p = providerRaw.lowercased()
        if p.hasPrefix("sub2api") && sub2apiSubscription {
            return 0
        }
        if let explicit = info?.imagePriceUsd, explicit > 0 {
            return explicit
        }
        let m = modelId.lowercased()
        let freeProviders: Set<String> = ["groq", "github", "cerebras", "sambanova", "huggingface", "nvidia"]
        if m.contains(":free") || m == "openrouter/free" || freeProviders.contains(p) {
            return 0
        }
        if m.contains("pro") || m.contains("gpt-image") || m.contains("dall-e-3") || m.contains("4k") {
            return 0.08
        }
        // Standard Nano Banana / Gemini Flash Image / Flux / Imagen (~$0.04 = ~3.70 ₽ per image)
        return 0.04
    }

    static func formatRubPrice(_ rub: Double) -> String {
        if rub <= 0.00001 { return "0 ₽" }
        if rub < 0.01 { return String(format: "%.3f ₽", rub) }
        if rub < 10.0 { return String(format: "%.2f ₽", rub) }
        if rub < 100.0 { return String(format: "%.1f ₽", rub) }
        return String(format: "%.0f ₽", rub)
    }

    static func formatRatesBadgeRub(
        providerRaw: String,
        modelId: String,
        info: AetherModelInfo?,
        rubPerUsd: Double,
        sub2apiSubscription: Bool = true
    ) -> (badge: String, isFree: Bool) {
        if providerRaw.lowercased().hasPrefix("sub2api") && sub2apiSubscription {
            return ("Подписка", true)
        }
        if isImageGenerationModel(id: modelId, name: info?.name ?? "") {
            let imgUsd = effectiveImagePriceUsd(providerRaw: providerRaw, modelId: modelId, info: info, sub2apiSubscription: sub2apiSubscription)
            if imgUsd <= 0 {
                return ("Бесплатно", true)
            }
            return ("~\(formatRubPrice(imgUsd * rubPerUsd))/карт.", false)
        }
        let rates = effectiveRatesPerMillion(providerRaw: providerRaw, modelId: modelId, info: info, sub2apiSubscription: sub2apiSubscription)
        if rates.input == 0 && rates.output == 0 {
            return ("Бесплатно", true)
        }
        let inRub = rates.input * rubPerUsd
        let outRub = rates.output * rubPerUsd
        let inStr = inRub < 10 ? String(format: "%.1f", inRub) : String(format: "%.0f", inRub)
        let outStr = outRub < 10 ? String(format: "%.1f", outRub) : String(format: "%.0f", outRub)
        return ("\(inStr)/\(outStr) ₽/1M", false)
    }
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
        case image(base64: String, mimeType: String)
        case usage(promptTokens: Int, completionTokens: Int, exactUsdCost: Double?)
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
            return "Не задан ни один API-ключ. Откройте «API-ключи» в приложении или на сайте."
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

struct ModelProbeResult: Codable, Identifiable {
    let provider: String
    let modelId: String
    let ok: Bool
    let isUnavailable: Bool
    let latencyMs: Int?
    let httpStatus: Int?
    let workingProtocol: String?
    let detail: String
    let checkedAt: Date

    var id: String { "\(provider)::\(modelId)" }

    var shortBadge: String {
        if ok {
            if let ms = latencyMs { return "\(ms) мс" }
            return detail
        }
        return detail
    }
}

final class ProviderRouter {
    let keyStore: KeychainStore
    private let protocolCacheLock = NSLock()
    private let protocolCacheDefaultsKey = "aether_working_protocols_v1"
    private var protocolCache: [String: String] = [:]

    private let streamSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 180
        cfg.timeoutIntervalForResource = 600
        cfg.waitsForConnectivity = true
        cfg.shouldUseExtendedBackgroundIdleMode = true
        cfg.allowsExpensiveNetworkAccess = true
        cfg.allowsConstrainedNetworkAccess = true
        cfg.networkServiceType = .responsiveData
        return URLSession(configuration: cfg)
    }()

    private let quickSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 40
        cfg.waitsForConnectivity = true
        cfg.shouldUseExtendedBackgroundIdleMode = true
        cfg.allowsExpensiveNetworkAccess = true
        cfg.allowsConstrainedNetworkAccess = true
        return URLSession(configuration: cfg)
    }()

    init(keyStore: KeychainStore) {
        self.keyStore = keyStore
        if let saved = UserDefaults.standard.dictionary(forKey: protocolCacheDefaultsKey) as? [String: String] {
            self.protocolCache = saved
        }
    }

    func cachedProtocol(provider: AetherProvider, model: String) -> String? {
        protocolCacheLock.lock()
        defer { protocolCacheLock.unlock() }
        return protocolCache["\(provider.rawValue)::\(model)"]
    }

    func rememberProtocol(_ proto: String, provider: AetherProvider, model: String) {
        protocolCacheLock.lock()
        let key = "\(provider.rawValue)::\(model)"
        let changed = protocolCache[key] != proto
        protocolCache[key] = proto
        let snapshot = protocolCache
        protocolCacheLock.unlock()
        if changed {
            UserDefaults.standard.set(snapshot, forKey: protocolCacheDefaultsKey)
        }
    }

    func isReady(_ provider: AetherProvider) -> Bool {
        if provider.isSub2API {
            return !normalizedBaseURL(for: provider).isEmpty && !keyStore.effectiveKeys(for: provider).isEmpty
        }
        if provider.isCustomAPI {
            return !normalizedBaseURL(for: provider).isEmpty
        }
        return !keyStore.effectiveKeys(for: provider).isEmpty
    }

    func normalizedBaseURL(for provider: AetherProvider) -> String {
        let raw: String
        if provider.isSub2API {
            raw = keyStore.sub2apiBaseURL(for: provider)
        } else if provider.isCustomAPI {
            raw = keyStore.customBaseURL(for: provider)
        } else {
            raw = provider.defaultBaseURL
        }
        var out = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while out.hasSuffix("/") { out.removeLast() }
        if provider.isSub2API && !out.isEmpty {
            // Strip endpoint suffixes if user pasted full chat/responses/messages URL
            let suffixes = ["/chat/completions", "/responses", "/messages"]
            for sfx in suffixes {
                if out.lowercased().hasSuffix(sfx) {
                    out = String(out.dropLast(sfx.count))
                    while out.hasSuffix("/") { out.removeLast() }
                }
            }
            // Auto-append /v1 when user pasted bare host like https://sub2api.example.com
            if !out.lowercased().hasSuffix("/v1") && !out.lowercased().contains("/v1/") && !out.lowercased().hasSuffix("/v1beta") {
                out += "/v1"
            }
        }
        return out
    }

    /// Returns origin URL without `/api/v1` or `/v1` suffix (used for Anthropic `/v1/messages` and Gemini `/v1beta/models/...`).
    func originURL(for provider: AetherProvider) -> String {
        var base = normalizedBaseURL(for: provider)
        let trimSuffixes = ["/chat/completions", "/api/v1", "/v1beta/openai", "/openai/v1", "/v1"]
        for sfx in trimSuffixes {
            if base.lowercased().hasSuffix(sfx) {
                base = String(base.dropLast(sfx.count))
                while base.hasSuffix("/") { base.removeLast() }
                break
            }
        }
        return base
    }

    func modelsEndpointURL(for provider: AetherProvider) -> String {
        let base = normalizedBaseURL(for: provider)
        if base.hasSuffix("/chat/completions") {
            return String(base.dropLast("/chat/completions".count)) + "/models"
        }
        return base + "/models"
    }

    func defaultModel(for provider: AetherProvider) -> String {
        if provider.isSub2API {
            let m = keyStore.sub2apiDefaultModel(for: provider).trimmingCharacters(in: .whitespacesAndNewlines)
            return m.isEmpty ? provider.defaultModel : m
        }
        if provider.isCustomAPI {
            let custom = keyStore.customDefaultModel(for: provider).trimmingCharacters(in: .whitespacesAndNewlines)
            return custom.isEmpty ? provider.defaultModel : custom
        }
        return provider.defaultModel
    }

    func fallbackModels(for provider: AetherProvider) -> [AetherModelInfo] {
        switch provider {
        case .sub2api, .sub2api2, .sub2api3:
            let m = defaultModel(for: provider)
            return [AetherModelInfo(id: m, name: "\(m) (\(provider.displayName))", supportsVision: true, contextLength: 200_000, supportsReasoning: true)]
        case .openrouter:
            return [
                AetherModelInfo(id: "openrouter/free", name: "Auto Free Router (Vision + Text)", supportsVision: true, contextLength: nil, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "nvidia/nemotron-3.5-super-vl:free", name: "NVIDIA Nemotron 3.5 Super VL (Free)", supportsVision: true, contextLength: 1_000_000, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "google/gemma-4-31b-it:free", name: "Google Gemma 4 31B IT (Free)", supportsVision: true, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "google/gemma-4-26b-a4b-it:free", name: "Google Gemma 4 26B A4B IT (Free)", supportsVision: true, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free", name: "NVIDIA Nemotron 3 Nano Omni 30B (Free)", supportsVision: true, contextLength: 262_144, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "nvidia/nemotron-3-ultra-550b-a55b:free", name: "NVIDIA Nemotron 3 Ultra 550B (Free)", supportsVision: false, contextLength: 1_000_000, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "nvidia/nemotron-3.5-lightning:free", name: "NVIDIA Nemotron 3.5 Lightning (Free)", supportsVision: false, contextLength: 1_000_000, promptPricePerMillion: 0, completionPricePerMillion: 0)
            ]
        case .groq:
            return [
                AetherModelInfo(id: "qwen/qwen3.8-27b", name: "Qwen 3.8 27B (Vision + Reasoning)", supportsVision: true, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "meta-llama/llama-4-scout-17b-16e-instruct", name: "Llama 4 Scout 17B Vision", supportsVision: true, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "openai/gpt-oss-120b", name: "OpenAI GPT-OSS 120B (Reasoning)", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "openai/gpt-oss-20b", name: "OpenAI GPT-OSS 20B (Fast)", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "llama-3.1-8b-instant", name: "Llama 3.1 8B Instant", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0)
            ]
        case .mistral:
            return [
                AetherModelInfo(id: "mistral-small-latest", name: "Mistral Small Latest (Vision)", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 0.10, completionPricePerMillion: 0.30),
                AetherModelInfo(id: "mistral-large-latest", name: "Mistral Large Latest (Vision)", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 2.0, completionPricePerMillion: 6.0),
                AetherModelInfo(id: "mistral-medium-latest", name: "Mistral Medium Latest (Vision)", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 0.40, completionPricePerMillion: 2.0),
                AetherModelInfo(id: "pixtral-large-latest", name: "Pixtral Large Latest (Vision)", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 2.0, completionPricePerMillion: 6.0),
                AetherModelInfo(id: "codestral-latest", name: "Codestral Latest (Code)", supportsVision: false, contextLength: 256_000, promptPricePerMillion: 0.30, completionPricePerMillion: 0.90),
                AetherModelInfo(id: "magistral-small-latest", name: "Magistral Small Latest (Reasoning)", supportsVision: false, contextLength: 128_000, promptPricePerMillion: 0.50, completionPricePerMillion: 1.50, supportsReasoning: true)
            ]
        case .cloudcompute:
            return [
                AetherModelInfo(id: "openai/gpt-4o-mini", name: "OpenAI GPT-4o Mini", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 0.15, completionPricePerMillion: 0.60),
                AetherModelInfo(id: "openai/gpt-4o", name: "OpenAI GPT-4o", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 2.50, completionPricePerMillion: 10.0),
                AetherModelInfo(id: "anthropic/claude-sonnet-4.6", name: "Claude Sonnet 4.6", supportsVision: true, contextLength: 200_000, promptPricePerMillion: 3.0, completionPricePerMillion: 15.0, supportsReasoning: true),
                AetherModelInfo(id: "anthropic/claude-opus-4.6", name: "Claude Opus 4.6", supportsVision: true, contextLength: 200_000, promptPricePerMillion: 15.0, completionPricePerMillion: 75.0, supportsReasoning: true),
                AetherModelInfo(id: "anthropic/claude-haiku-4.5", name: "Claude Haiku 4.5", supportsVision: true, contextLength: 200_000, promptPricePerMillion: 0.80, completionPricePerMillion: 4.0, supportsReasoning: true)
            ]
        case .github:
            return [
                AetherModelInfo(id: "openai/gpt-4o", name: "OpenAI GPT-4o (Free GitHub)", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "openai/gpt-4.1", name: "OpenAI GPT-4.1 (Vision)", supportsVision: true, contextLength: 1_000_000, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "openai/gpt-4.1-mini", name: "OpenAI GPT-4.1 Mini (Vision)", supportsVision: true, contextLength: 1_000_000, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "openai/o4-mini", name: "OpenAI o4-mini (Reasoning)", supportsVision: true, contextLength: 200_000, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "deepseek/deepseek-r1", name: "DeepSeek R1 (Reasoning)", supportsVision: false, contextLength: 128_000, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true)
            ]
        case .gemini:
            return [
                AetherModelInfo(id: "gemini-3.8-flash", name: "Gemini 3.8 Flash", supportsVision: true, contextLength: 1_048_576, promptPricePerMillion: 0.15, completionPricePerMillion: 0.60, supportsReasoning: true),
                AetherModelInfo(id: "gemini-2.5-flash", name: "Gemini 2.5 Flash", supportsVision: true, contextLength: 1_048_576, promptPricePerMillion: 0.15, completionPricePerMillion: 0.60, supportsReasoning: true),
                AetherModelInfo(id: "gemini-2.5-flash-lite", name: "Gemini 2.5 Flash-Lite", supportsVision: true, contextLength: 1_048_576, promptPricePerMillion: 0.08, completionPricePerMillion: 0.30)
            ]
        case .cerebras:
            return [
                AetherModelInfo(id: "gpt-oss-120b", name: "OpenAI GPT-OSS 120B (Ultra-fast)", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "qwen-3.8-27b", name: "Qwen 3.8 27B", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "llama3.1-8b", name: "Llama 3.1 8B Instant", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0)
            ]
        case .sambanova:
            return [
                AetherModelInfo(id: "gemma-4-31B-it", name: "Google Gemma 4 31B IT (Vision)", supportsVision: true, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "gpt-oss-120b", name: "OpenAI GPT-OSS 120B", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "DeepSeek-V3.2", name: "DeepSeek V3.2", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true)
            ]
        case .huggingface:
            return [
                AetherModelInfo(id: "Qwen/Qwen2.5-VL-72B-Instruct:fastest", name: "Qwen 2.5 VL 72B (Vision)", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "deepseek-ai/DeepSeek-R1:fastest", name: "DeepSeek R1", supportsVision: false, contextLength: 128_000, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "openai/gpt-oss-120b:fastest", name: "OpenAI GPT-OSS 120B", supportsVision: false, contextLength: 131_072, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true)
            ]
        case .nvidia:
            return [
                AetherModelInfo(id: "meta/llama-3.2-90b-vision-instruct", name: "Llama 3.2 90B Vision", supportsVision: true, contextLength: 128_000, promptPricePerMillion: 0, completionPricePerMillion: 0),
                AetherModelInfo(id: "nvidia/llama-3.3-nemotron-super-49b-v1", name: "Nemotron Super 49B", supportsVision: false, contextLength: 128_000, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true),
                AetherModelInfo(id: "deepseek-ai/deepseek-r1", name: "DeepSeek R1 (NIM)", supportsVision: false, contextLength: 128_000, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true)
            ]
        case .custom, .custom2:
            let m = defaultModel(for: provider)
            return [AetherModelInfo(id: m, name: "\(m) (\(provider.displayName))", supportsVision: true, contextLength: nil)]
        }
    }

    func fetchModels(for provider: AetherProvider) async -> ModelsFetchResult {
        let fallback = fallbackModels(for: provider)
        guard provider.supportsLiveModelsFetch else {
            return ModelsFetchResult(provider: provider.rawValue, source: "curated", models: fallback, warning: nil)
        }

        let keys = keyStore.effectiveKeys(for: provider)
        if provider != .openrouter && !provider.isCustomAPI && keys.isEmpty {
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
        if let first = keys.first, provider != .gemini {
            req.setValue("Bearer \(first)", forHTTPHeaderField: "Authorization")
            if provider.isSub2API && keyStore.sub2apiCompatHeaders(for: provider) {
                req.setValue(first, forHTTPHeaderField: "x-api-key")
                req.setValue(first, forHTTPHeaderField: "x-goog-api-key")
            }
        }
        if provider.isSub2API {
            let grp = keyStore.sub2apiGroup(for: provider)
            if !grp.isEmpty { req.setValue(grp, forHTTPHeaderField: "X-Group") }
        }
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
        reasoningEffort: String? = nil,
        enableWebSearch: Bool = false,
        maxTokens: Int? = nil,
        autoCandidates: [(AetherProvider, String)]? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let hasImages = messages.contains { !($0.images ?? []).isEmpty }

        if providerRaw.lowercased() == "auto" {
            var candidates: [(AetherProvider, String)] = autoCandidates ?? []
            if candidates.isEmpty {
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
            }
            guard !candidates.isEmpty else { throw RouterError.noProviders }

            var failures: [String] = []
            for (p, m) in candidates {
                do {
                    return try await dispatchProvider(
                        provider: p,
                        model: m,
                        systemPrompt: systemPrompt,
                        messages: messages,
                        temperature: temperature,
                        reasoningEffort: reasoningEffort,
                        enableWebSearch: enableWebSearch,
                        maxTokens: maxTokens,
                        onEvent: onEvent
                    )
                } catch {
                    failures.append("\(p.displayName) (\(m)): \(error.localizedDescription)")
                }
            }
            throw RouterError.allFailed(failures.joined(separator: "\n• "))
        }

        let provider = AetherProvider(rawValue: providerRaw.lowercased()) ?? .openrouter
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetModel = cleanModel.isEmpty ? defaultModel(for: provider) : cleanModel
        return try await dispatchProvider(
            provider: provider,
            model: targetModel,
            systemPrompt: systemPrompt,
            messages: messages,
            temperature: temperature,
            reasoningEffort: reasoningEffort,
            enableWebSearch: enableWebSearch,
            maxTokens: maxTokens,
            onEvent: onEvent
        )
    }

    /// Routes to the best protocol for `sub2api`, `CloudCompute`, `Custom`, and standard providers,
    /// using cached working protocols first and falling back automatically on 404 without changing models.
    private func dispatchProvider(
        provider: AetherProvider,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        temperature: Double? = nil,
        reasoningEffort: String? = nil,
        enableWebSearch: Bool = false,
        maxTokens: Int? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let effectiveSearch = enableWebSearch || (provider.isSub2API && keyStore.sub2apiNativeSearch(for: provider))

        // 0. Check cached winning protocol for this exact (provider, model) first (0ms overhead!)
        if let cached = cachedProtocol(provider: provider, model: model) {
            switch cached {
            case "responses":
                if let res = try? await streamOpenAIResponses(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, reasoningEffort: reasoningEffort,
                    enableWebSearch: effectiveSearch, maxTokens: maxTokens, onEvent: onEvent
                ) { return res }
            case "anthropic":
                if let res = try? await streamAnthropicMessages(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, temperature: temperature,
                    reasoningEffort: reasoningEffort, maxTokens: maxTokens, onEvent: onEvent
                ) { return res }
            case "gemini":
                if let res = try? await streamGeminiNative(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, temperature: temperature,
                    reasoningEffort: reasoningEffort, enableWebSearch: effectiveSearch, maxTokens: maxTokens, onEvent: onEvent
                ) { return res }
            case "stripped":
                if let slashIdx = model.firstIndex(of: "/") {
                    let stripped = String(model[model.index(after: slashIdx)...])
                    if !stripped.isEmpty, let res = try? await streamSingleProvider(
                        provider: provider, model: stripped, systemPrompt: systemPrompt,
                        messages: messages, temperature: temperature,
                        reasoningEffort: reasoningEffort, enableWebSearch: effectiveSearch,
                        maxTokens: maxTokens, onEvent: onEvent
                    ) { return res }
                }
            default:
                break
            }
        }

        // 1. Respect explicit sub2api protocol selection if set
        if provider.isSub2API {
            switch keyStore.sub2apiProtocolMode(for: provider) {
            case .responses:
                if let res = try? await streamOpenAIResponses(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, reasoningEffort: reasoningEffort,
                    enableWebSearch: effectiveSearch, maxTokens: maxTokens, onEvent: onEvent
                ) {
                    rememberProtocol("responses", provider: provider, model: model)
                    return res
                }
            case .anthropic:
                if let res = try? await streamAnthropicMessages(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, temperature: temperature,
                    reasoningEffort: reasoningEffort, maxTokens: maxTokens, onEvent: onEvent
                ) {
                    rememberProtocol("anthropic", provider: provider, model: model)
                    return res
                }
            case .gemini:
                if let res = try? await streamGeminiNative(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, temperature: temperature,
                    reasoningEffort: reasoningEffort, enableWebSearch: effectiveSearch,
                    maxTokens: maxTokens, onEvent: onEvent
                ) {
                    rememberProtocol("gemini", provider: provider, model: model)
                    return res
                }
            case .auto, .chat:
                break
            }
        }

        // 2. Default primary path: OpenAI Chat Completions (handles 95% of models + vision + streaming)
        do {
            let res = try await streamSingleProvider(
                provider: provider,
                model: model,
                systemPrompt: systemPrompt,
                messages: messages,
                temperature: temperature,
                reasoningEffort: reasoningEffort,
                enableWebSearch: effectiveSearch,
                maxTokens: maxTokens,
                onEvent: onEvent
            )
            rememberProtocol("chat", provider: provider, model: model)
            return res
        } catch let err as RouterError {
            // Smart 404 / endpoint-mismatch recovery for the EXACT selected model (never switches models!)
            guard case .httpStatus(let code, let detail) = err,
                  [400, 404, 405, 422, 501].contains(code) else {
                throw err
            }
            let lowDetail = detail.lowercased()
            let looksLikeEndpointOrModelNotFound =
                code == 404 || code == 405 || code == 501 ||
                lowDetail.contains("not found") ||
                lowDetail.contains("responses") ||
                lowDetail.contains("unsupported") ||
                lowDetail.contains("invalid_request") ||
                lowDetail.contains("does not exist") ||
                lowDetail.contains("not a chat model")

            guard looksLikeEndpointOrModelNotFound else { throw err }

            // 1. If model has "brand/" prefix (e.g. "google/gemini-4-argon"), retry /chat/completions without prefix
            if let slashIdx = model.firstIndex(of: "/") {
                let stripped = String(model[model.index(after: slashIdx)...])
                if !stripped.isEmpty && stripped != model {
                    if let res = try? await streamSingleProvider(
                        provider: provider, model: stripped, systemPrompt: systemPrompt,
                        messages: messages, temperature: temperature,
                        reasoningEffort: reasoningEffort, enableWebSearch: effectiveSearch,
                        maxTokens: maxTokens, onEvent: onEvent
                    ) {
                        rememberProtocol("stripped", provider: provider, model: model)
                        return res
                    }
                }
            }

            let lowModel = model.lowercased()

            // 2. Try OpenAI Responses API (/responses — Codex / GPT-5 / CloudCompute / sub2api)
            if let res = try? await streamOpenAIResponses(
                provider: provider, model: model, systemPrompt: systemPrompt,
                messages: messages, reasoningEffort: reasoningEffort,
                enableWebSearch: effectiveSearch, maxTokens: maxTokens, onEvent: onEvent
            ) {
                rememberProtocol("responses", provider: provider, model: model)
                return res
            }

            // 3. If Anthropic/Claude/Fable model -> try Anthropic Messages API (/v1/messages)
            if lowModel.contains("claude") || lowModel.contains("fable") || lowModel.contains("anthropic") {
                if let res = try? await streamAnthropicMessages(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, temperature: temperature,
                    reasoningEffort: reasoningEffort, maxTokens: maxTokens, onEvent: onEvent
                ) {
                    rememberProtocol("anthropic", provider: provider, model: model)
                    return res
                }
            }

            // 4. If Google/Gemini/Argon/Neon/Nano Banana -> try Gemini Native API (/v1beta & /api/v1beta)
            if lowModel.contains("gemini") || lowModel.contains("argon") || lowModel.contains("neon") ||
                lowModel.contains("carbon") || lowModel.contains("helium") || lowModel.contains("nano-banana") ||
                lowModel.contains("nanobanana") || lowModel.contains("google/") || provider == .gemini {
                if let res = try? await streamGeminiNative(
                    provider: provider, model: model, systemPrompt: systemPrompt,
                    messages: messages, temperature: temperature,
                    reasoningEffort: reasoningEffort, enableWebSearch: effectiveSearch,
                    maxTokens: maxTokens, onEvent: onEvent
                ) {
                    rememberProtocol("gemini", provider: provider, model: model)
                    return res
                }
            }

            throw err
        }
    }

    // MARK: - Ultra-Cheap Model Health Micro-Ping (~1-3 tokens, 0 RUB for image models)

    func probeModelMicroPing(provider: AetherProvider, model: String) async -> ModelProbeResult {
        // Never spend money generating an image during a health check — verify via catalog (0 RUB)!
        if AetherModelInfo.isImageGenerationModel(id: model) {
            return ModelProbeResult(
                provider: provider.rawValue,
                modelId: model,
                ok: true,
                isUnavailable: false,
                latencyMs: nil,
                httpStatus: 200,
                workingProtocol: "catalog",
                detail: "🎨 Каталог (0 ₽)",
                checkedAt: Date()
            )
        }

        let start = CFAbsoluteTimeGetCurrent()
        let probeMsgs = [WireChatMessage(role: "user", content: "1", images: nil)]

        do {
            _ = try await dispatchProvider(
                provider: provider,
                model: model,
                systemPrompt: nil,
                messages: probeMsgs,
                temperature: nil,
                reasoningEffort: nil,
                enableWebSearch: false,
                maxTokens: 1
            ) { _ in }
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            let proto = cachedProtocol(provider: provider, model: model) ?? "chat"
            return ModelProbeResult(
                provider: provider.rawValue,
                modelId: model,
                ok: true,
                isUnavailable: false,
                latencyMs: ms,
                httpStatus: 200,
                workingProtocol: proto,
                detail: "OK",
                checkedAt: Date()
            )
        } catch let err as RouterError {
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            if case .httpStatus(let code, let detail) = err {
                let low = detail.lowercased()
                // If provider specifically complains max_tokens=1 is too small, the model IS alive!
                if code == 400 && (low.contains("max_tokens") || low.contains("max_completion_tokens") || low.contains("min") || low.contains("greater than")) {
                    return ModelProbeResult(
                        provider: provider.rawValue,
                        modelId: model,
                        ok: true,
                        isUnavailable: false,
                        latencyMs: ms,
                        httpStatus: 200,
                        workingProtocol: cachedProtocol(provider: provider, model: model) ?? "chat",
                        detail: "OK",
                        checkedAt: Date()
                    )
                }
                if code == 429 {
                    return ModelProbeResult(
                        provider: provider.rawValue,
                        modelId: model,
                        ok: false,
                        isUnavailable: false,
                        latencyMs: ms,
                        httpStatus: 429,
                        workingProtocol: nil,
                        detail: "429 Лимит",
                        checkedAt: Date()
                    )
                }
                if code == 402 {
                    return ModelProbeResult(
                        provider: provider.rawValue,
                        modelId: model,
                        ok: false,
                        isUnavailable: false,
                        latencyMs: ms,
                        httpStatus: 402,
                        workingProtocol: nil,
                        detail: "402 Баланс",
                        checkedAt: Date()
                    )
                }
                let dead = [403, 404, 405, 410, 500, 501, 502, 503, 504].contains(code)
                    || low.contains("not found")
                    || low.contains("does not exist")
                    || low.contains("unavailable")
                    || low.contains("deprecated")
                    || low.contains("no available")
                    || low.contains("unsupported")
                return ModelProbeResult(
                    provider: provider.rawValue,
                    modelId: model,
                    ok: false,
                    isUnavailable: dead,
                    latencyMs: ms,
                    httpStatus: code,
                    workingProtocol: nil,
                    detail: "HTTP \(code)",
                    checkedAt: Date()
                )
            }
            return ModelProbeResult(
                provider: provider.rawValue,
                modelId: model,
                ok: false,
                isUnavailable: true,
                latencyMs: ms,
                httpStatus: nil,
                workingProtocol: nil,
                detail: "Не отвечает",
                checkedAt: Date()
            )
        } catch let urlErr as URLError {
            let timedOutOrUnreachable = (urlErr.code == .timedOut || urlErr.code == .cannotConnectToHost || urlErr.code == .badServerResponse)
            return ModelProbeResult(
                provider: provider.rawValue,
                modelId: model,
                ok: false,
                isUnavailable: timedOutOrUnreachable,
                latencyMs: nil,
                httpStatus: nil,
                workingProtocol: nil,
                detail: urlErr.code == .timedOut ? "Таймаут" : "Нет ответа",
                checkedAt: Date()
            )
        } catch {
            return ModelProbeResult(
                provider: provider.rawValue,
                modelId: model,
                ok: false,
                isUnavailable: true,
                latencyMs: nil,
                httpStatus: nil,
                workingProtocol: nil,
                detail: "Не отвечает",
                checkedAt: Date()
            )
        }
    }

    private func applyCommonHeaders(to req: inout URLRequest, provider: AetherProvider, key: String?) {
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key = key, !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            if provider.isSub2API && keyStore.sub2apiCompatHeaders(for: provider) {
                req.setValue(key, forHTTPHeaderField: "x-api-key")
                req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            }
        }
        if provider.isSub2API {
            let grp = keyStore.sub2apiGroup(for: provider)
            if !grp.isEmpty {
                req.setValue(grp, forHTTPHeaderField: "X-Group")
            }
        }
        if provider == .openrouter {
            req.setValue("https://aether.local", forHTTPHeaderField: "HTTP-Referer")
            req.setValue("Aether", forHTTPHeaderField: "X-Title")
        }
    }

    private func streamSingleProvider(
        provider: AetherProvider,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        temperature: Double? = nil,
        reasoningEffort: String? = nil,
        includeUsage: Bool = true,
        includeModalities: Bool = true,
        enableWebSearch: Bool = false,
        maxTokens: Int? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let keys = keyStore.effectiveKeys(for: provider)
        if !provider.isCustomAPI && keys.isEmpty {
            throw RouterError.missingKey(provider)
        }

        let base = normalizedBaseURL(for: provider)
        let endpoint = base.hasSuffix("/chat/completions") ? base : (base + "/chat/completions")
        guard !base.isEmpty, let url = URL(string: endpoint) else {
            throw RouterError.invalidEndpoint(provider)
        }

        let isImageGen = AetherModelInfo.isImageGenerationModel(id: model)
        let isMicroProbe = (maxTokens == 1)
        let shouldStream = !isImageGen && !isMicroProbe

        let payloadData = try buildChatBody(
            provider: provider,
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            stream: shouldStream,
            temperature: (isImageGen || isMicroProbe) ? nil : temperature,
            reasoningEffort: (isImageGen || isMicroProbe) ? nil : reasoningEffort,
            includeUsage: includeUsage && shouldStream,
            includeModalities: isImageGen && includeModalities,
            maxTokens: maxTokens
        )
        let candidates: [String?] = keys.isEmpty ? [nil] : keys.map { Optional($0) }
        var lastError: Error = RouterError.emptyRequest

        for (index, key) in candidates.enumerated() {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            applyCommonHeaders(to: &req, provider: provider, key: key)
            req.httpBody = payloadData

            var bytes: URLSession.AsyncBytes?
            var response: URLResponse?
            var netAttempt = 0
            while true {
                do {
                    let result = try await streamSession.bytes(for: req)
                    if let httpCheck = result.1 as? HTTPURLResponse,
                       !isMicroProbe,
                       [502, 503, 504, 520, 522, 524].contains(httpCheck.statusCode),
                       netAttempt < 1 {
                        netAttempt += 1
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        continue
                    }
                    bytes = result.0
                    response = result.1
                    break
                } catch let urlErr as URLError {
                    let transientCodes: Set<URLError.Code> = [
                        .networkConnectionLost,
                        .notConnectedToInternet,
                        .timedOut,
                        .cannotConnectToHost,
                        .cannotFindHost,
                        .dnsLookupFailed,
                        .dataNotAllowed
                    ]
                    if transientCodes.contains(urlErr.code) && netAttempt < 2 {
                        netAttempt += 1
                        try? await Task.sleep(nanoseconds: UInt64(netAttempt) * 1_200_000_000)
                        continue
                    }
                    throw urlErr
                }
            }
            guard let bytes = bytes, let http = response as? HTTPURLResponse else {
                throw RouterError.httpStatus(0, "Некорректный HTTP-ответ")
            }

            if !(200...299).contains(http.statusCode) {
                var errData = Data()
                for try await b in bytes {
                    errData.append(b)
                    if errData.count >= 4096 { break }
                }
                let rawMsg = extractErrorMessage(from: errData, statusCode: http.statusCode, host: url.host)
                let lowErr = rawMsg.lowercased()

                // Auto-fallback if provider rejects modalities on image-gen models
                if http.statusCode == 400 && isImageGen && includeModalities &&
                    (lowErr.contains("modalit") || lowErr.contains("unknown") || lowErr.contains("unsupported") || lowErr.contains("invalid")) {
                    return try await streamSingleProvider(
                        provider: provider,
                        model: model,
                        systemPrompt: systemPrompt,
                        messages: messages,
                        temperature: temperature,
                        reasoningEffort: reasoningEffort,
                        includeUsage: includeUsage,
                        includeModalities: false,
                        onEvent: onEvent
                    )
                }

                // Auto-fallback to /images/generations for dedicated image models (DALL-E / Flux / GPT-Image / Imagen)
                if isImageGen && [400, 404, 405, 422].contains(http.statusCode) {
                    if let imgSummary = try? await generateImageViaImagesEndpoint(
                        provider: provider,
                        base: base,
                        key: key,
                        model: model,
                        messages: messages,
                        onEvent: onEvent
                    ) {
                        return imgSummary
                    }
                }

                // Auto-fallback if provider rejects temperature (common on o1/o3/o4/gpt-5 models)
                if http.statusCode == 400 && temperature != nil && lowErr.contains("temperature") {
                    return try await streamSingleProvider(
                        provider: provider,
                        model: model,
                        systemPrompt: systemPrompt,
                        messages: messages,
                        temperature: nil,
                        reasoningEffort: reasoningEffort,
                        includeUsage: includeUsage,
                        includeModalities: includeModalities,
                        enableWebSearch: enableWebSearch,
                        maxTokens: maxTokens,
                        onEvent: onEvent
                    )
                }

                // Auto-fallback if provider rejects reasoning_effort or stream_options on a model
                if http.statusCode == 400 && (reasoningEffort != nil && reasoningEffort != "auto") &&
                    (lowErr.contains("reasoning") || lowErr.contains("effort") || lowErr.contains("unsupported") || lowErr.contains("unknown parameter")) {
                    return try await streamSingleProvider(
                        provider: provider,
                        model: model,
                        systemPrompt: systemPrompt,
                        messages: messages,
                        temperature: temperature,
                        reasoningEffort: nil,
                        includeUsage: includeUsage,
                        includeModalities: includeModalities,
                        enableWebSearch: enableWebSearch,
                        maxTokens: maxTokens,
                        onEvent: onEvent
                    )
                }
                if http.statusCode == 400 && includeUsage && lowErr.contains("stream_options") {
                    return try await streamSingleProvider(
                        provider: provider,
                        model: model,
                        systemPrompt: systemPrompt,
                        messages: messages,
                        temperature: temperature,
                        reasoningEffort: reasoningEffort,
                        includeUsage: false,
                        includeModalities: includeModalities,
                        enableWebSearch: enableWebSearch,
                        maxTokens: maxTokens,
                        onEvent: onEvent
                    )
                }

                lastError = RouterError.httpStatus(http.statusCode, rawMsg)
                let shouldRotate = [401, 402, 403, 429].contains(http.statusCode) && (index + 1) < candidates.count
                if shouldRotate { continue }
                throw lastError
            }

            var accContent = ""
            var accReasoning = ""
            var emittedImages = 0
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

                    // Parse real usage block (OpenAI / OpenRouter / CloudCompute / Groq / Gemini-compat)
                    if let usage = obj["usage"] as? [String: Any] {
                        let pTok = Self.parseInt(usage["prompt_tokens"]) ?? Self.parseInt(usage["input_tokens"]) ?? 0
                        let cTok = Self.parseInt(usage["completion_tokens"]) ?? Self.parseInt(usage["output_tokens"]) ?? 0
                        let exactCost = Self.parseDouble(usage["cost"]) ?? Self.parseDouble(usage["total_cost"])
                        if pTok > 0 || cTok > 0 || exactCost != nil {
                            onEvent(StreamChunkEvent(kind: .usage(promptTokens: pTok, completionTokens: cTok, exactUsdCost: exactCost)))
                        }
                    }

                    if let choices = obj["choices"] as? [[String: Any]], let firstChoice = choices.first {
                        let container = (firstChoice["delta"] as? [String: Any]) ?? (firstChoice["message"] as? [String: Any]) ?? [:]
                        if let r = (container["reasoning"] as? String) ?? (container["reasoning_content"] as? String), !r.isEmpty {
                            accReasoning += r
                            onEvent(StreamChunkEvent(kind: .reasoning(r)))
                        }
                        let extracted = await extractTextAndImages(fromContainer: container)
                        for img in extracted.images {
                            emittedImages += 1
                            onEvent(StreamChunkEvent(kind: .image(base64: img.base64, mimeType: img.mimeType)))
                        }
                        if !extracted.text.isEmpty {
                            accContent += extracted.text
                            onEvent(StreamChunkEvent(kind: .token(extracted.text)))
                        }
                    }
                }
            } else {
                var fullData = Data()
                for try await b in bytes { fullData.append(b) }
                if let obj = try? JSONSerialization.jsonObject(with: fullData) as? [String: Any] {
                    if let m = obj["model"] as? String, !m.isEmpty { usedModel = m }
                    onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: usedModel)))
                    if let usage = obj["usage"] as? [String: Any] {
                        let pTok = Self.parseInt(usage["prompt_tokens"]) ?? Self.parseInt(usage["input_tokens"]) ?? 0
                        let cTok = Self.parseInt(usage["completion_tokens"]) ?? Self.parseInt(usage["output_tokens"]) ?? 0
                        let exactCost = Self.parseDouble(usage["cost"]) ?? Self.parseDouble(usage["total_cost"])
                        if pTok > 0 || cTok > 0 || exactCost != nil {
                            onEvent(StreamChunkEvent(kind: .usage(promptTokens: pTok, completionTokens: cTok, exactUsdCost: exactCost)))
                        }
                    }
                    if let choices = obj["choices"] as? [[String: Any]],
                       let msg = choices.first?["message"] as? [String: Any] {
                        if let r = (msg["reasoning"] as? String) ?? (msg["reasoning_content"] as? String), !r.isEmpty {
                            accReasoning = r
                            onEvent(StreamChunkEvent(kind: .reasoning(r)))
                        }
                        let extracted = await extractTextAndImages(fromContainer: msg)
                        for img in extracted.images {
                            emittedImages += 1
                            onEvent(StreamChunkEvent(kind: .image(base64: img.base64, mimeType: img.mimeType)))
                        }
                        if !extracted.text.isEmpty {
                            accContent = extracted.text
                            onEvent(StreamChunkEvent(kind: .token(extracted.text)))
                        }
                    }
                    // Also handle raw Gemini `candidates` format or OpenAI `data` image format
                    let extraRoot = await extractRootImages(from: obj)
                    for img in extraRoot {
                        emittedImages += 1
                        onEvent(StreamChunkEvent(kind: .image(base64: img.base64, mimeType: img.mimeType)))
                    }
                }
            }

            // If SSE streamed markdown data-URI image(s) in chunks, extract them cleanly now
            if emittedImages == 0 && (accContent.contains("data:image/") || accContent.contains("![")) {
                let mdExtracted = await extractMarkdownImages(from: accContent)
                if !mdExtracted.images.isEmpty {
                    for img in mdExtracted.images {
                        emittedImages += 1
                        onEvent(StreamChunkEvent(kind: .image(base64: img.base64, mimeType: img.mimeType)))
                    }
                    accContent = mdExtracted.cleanedText
                }
            }

            if accContent.isEmpty && emittedImages == 0 && !accReasoning.isEmpty {
                accContent = accReasoning
                onEvent(StreamChunkEvent(kind: .token(accReasoning)))
            }

            return CompletionSummary(provider: provider, model: usedModel, content: accContent, reasoning: accReasoning)
        }

        throw lastError
    }

    private func generateImageViaImagesEndpoint(
        provider: AetherProvider,
        base: String,
        key: String?,
        model: String,
        messages: [WireChatMessage],
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let prompt = messages.last(where: { $0.role == "user" })?.content.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !prompt.isEmpty else { throw RouterError.emptyRequest }
        let rootBase = base.replacingOccurrences(of: "/chat/completions", with: "")
        guard let url = URL(string: rootBase + "/images/generations") else {
            throw RouterError.invalidEndpoint(provider)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key = key, !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "model": model,
            "prompt": prompt,
            "n": 1
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await streamSession.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RouterError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? 0, extractErrorMessage(from: data))
        }
        onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: model)))
        let imgs = await extractRootImages(from: obj)
        guard !imgs.isEmpty else {
            throw RouterError.httpStatus(200, "Изображение не найдено в ответе /images/generations")
        }
        for img in imgs {
            onEvent(StreamChunkEvent(kind: .image(base64: img.base64, mimeType: img.mimeType)))
        }
        return CompletionSummary(provider: provider, model: model, content: "", reasoning: "")
    }

    // MARK: - Protocol 2: OpenAI Responses API (/v1/responses — CloudCompute, sub2api, Codex, GPT-5)

    private func streamOpenAIResponses(
        provider: AetherProvider,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        reasoningEffort: String?,
        enableWebSearch: Bool,
        maxTokens: Int? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let base = normalizedBaseURL(for: provider)
        let rootBase = base.replacingOccurrences(of: "/chat/completions", with: "")
        guard !rootBase.isEmpty, let url = URL(string: rootBase + "/responses") else {
            throw RouterError.invalidEndpoint(provider)
        }
        let keys = keyStore.effectiveKeys(for: provider)
        let candidates: [String?] = keys.isEmpty ? [nil] : keys.map { Optional($0) }

        var inputArr: [[String: Any]] = []
        for msg in messages {
            let imgs = (msg.images ?? []).filter { !$0.base64.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if msg.role == "user" && !imgs.isEmpty {
                var contentParts: [[String: Any]] = []
                if !msg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    contentParts.append(["type": "input_text", "text": msg.content])
                }
                for img in imgs {
                    let (clean, mime) = sanitizeBase64(img.base64, fallbackMime: img.mimeType)
                    contentParts.append(["type": "input_image", "image_url": "data:\(mime);base64,\(clean)"])
                }
                inputArr.append(["role": "user", "content": contentParts])
            } else if !msg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                inputArr.append(["role": msg.role, "content": msg.content])
            }
        }
        guard !inputArr.isEmpty else { throw RouterError.emptyRequest }

        var body: [String: Any] = [
            "model": model,
            "input": inputArr,
            "stream": maxTokens != 1
        ]
        if let maxTok = maxTokens, maxTok > 0 {
            body["max_output_tokens"] = max(16, maxTok)
        }
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            body["instructions"] = sys
        }
        if let eff = reasoningEffort?.lowercased(), eff != "auto", !eff.isEmpty {
            body["reasoning"] = ["effort": eff == "xhigh" ? "high" : eff]
        }
        if enableWebSearch {
            body["tools"] = [["type": "web_search_preview"]]
        }
        let payload = try JSONSerialization.data(withJSONObject: body)

        var lastErr: Error = RouterError.emptyRequest
        for (idx, key) in candidates.enumerated() {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            applyCommonHeaders(to: &req, provider: provider, key: key)
            req.httpBody = payload

            let (bytes, resp) = try await streamSession.bytes(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw RouterError.httpStatus(0, "Некорректный HTTP-ответ (/responses)")
            }
            if !(200...299).contains(http.statusCode) {
                var errData = Data()
                for try await b in bytes { errData.append(b); if errData.count >= 4096 { break } }
                let errMsg = extractErrorMessage(from: errData)
                if http.statusCode == 400 && reasoningEffort != nil && errMsg.lowercased().contains("reasoning") {
                    return try await streamOpenAIResponses(
                        provider: provider, model: model, systemPrompt: systemPrompt,
                        messages: messages, reasoningEffort: nil,
                        enableWebSearch: enableWebSearch, maxTokens: maxTokens, onEvent: onEvent
                    )
                }
                lastErr = RouterError.httpStatus(http.statusCode, errMsg)
                if [401, 402, 403, 429].contains(http.statusCode) && (idx + 1) < candidates.count { continue }
                throw lastErr
            }

            var accContent = ""
            var accReasoning = ""
            var usedModel = model
            var metaSent = false
            let ctype = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""

            if ctype.contains("text/event-stream") {
                for try await rawLine in bytes.lines {
                    let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard line.hasPrefix("data:") else { continue }
                    let jsonStr = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    if jsonStr == "[DONE]" || jsonStr.isEmpty { continue }
                    guard let data = jsonStr.data(using: .utf8),
                          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

                    let evType = (obj["type"] as? String) ?? ""
                    if !metaSent {
                        if let respObj = obj["response"] as? [String: Any], let m = respObj["model"] as? String, !m.isEmpty {
                            usedModel = m
                        }
                        metaSent = true
                        onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: usedModel)))
                    }

                    if evType == "response.output_text.delta", let delta = obj["delta"] as? String, !delta.isEmpty {
                        accContent += delta
                        onEvent(StreamChunkEvent(kind: .token(delta)))
                    } else if (evType == "response.reasoning_summary_text.delta" || evType == "response.reasoning.delta"),
                              let delta = obj["delta"] as? String, !delta.isEmpty {
                        accReasoning += delta
                        onEvent(StreamChunkEvent(kind: .reasoning(delta)))
                    } else if evType == "response.completed",
                              let respObj = obj["response"] as? [String: Any],
                              let usage = respObj["usage"] as? [String: Any] {
                        let pTok = Self.parseInt(usage["input_tokens"]) ?? Self.parseInt(usage["prompt_tokens"]) ?? 0
                        let cTok = Self.parseInt(usage["output_tokens"]) ?? Self.parseInt(usage["completion_tokens"]) ?? 0
                        if pTok > 0 || cTok > 0 {
                            onEvent(StreamChunkEvent(kind: .usage(promptTokens: pTok, completionTokens: cTok, exactUsdCost: nil)))
                        }
                    }
                }
            } else {
                var fullData = Data()
                for try await b in bytes { fullData.append(b) }
                if let obj = try? JSONSerialization.jsonObject(with: fullData) as? [String: Any] {
                    if let m = obj["model"] as? String, !m.isEmpty { usedModel = m }
                    onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: usedModel)))
                    if let outTxt = obj["output_text"] as? String, !outTxt.isEmpty {
                        accContent = outTxt
                        onEvent(StreamChunkEvent(kind: .token(outTxt)))
                    } else if let outputs = obj["output"] as? [[String: Any]] {
                        for item in outputs {
                            if let parts = item["content"] as? [[String: Any]] {
                                for part in parts {
                                    if let txt = part["text"] as? String, !txt.isEmpty {
                                        accContent += txt
                                        onEvent(StreamChunkEvent(kind: .token(txt)))
                                    }
                                    if let img = await resolveImageEntry(part) {
                                        onEvent(StreamChunkEvent(kind: .image(base64: img.base64, mimeType: img.mimeType)))
                                    }
                                }
                            }
                        }
                    }
                    if let usage = obj["usage"] as? [String: Any] {
                        let pTok = Self.parseInt(usage["input_tokens"]) ?? 0
                        let cTok = Self.parseInt(usage["output_tokens"]) ?? 0
                        if pTok > 0 || cTok > 0 {
                            onEvent(StreamChunkEvent(kind: .usage(promptTokens: pTok, completionTokens: cTok, exactUsdCost: nil)))
                        }
                    }
                }
            }

            return CompletionSummary(provider: provider, model: usedModel, content: accContent, reasoning: accReasoning)
        }
        throw lastErr
    }

    // MARK: - Protocol 3: Anthropic Messages API (/v1/messages — Claude / Fable on CloudCompute & sub2api)

    private func streamAnthropicMessages(
        provider: AetherProvider,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        temperature: Double?,
        reasoningEffort: String?,
        maxTokens: Int? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let origin = originURL(for: provider)
        guard !origin.isEmpty, let url = URL(string: origin + "/v1/messages") else {
            throw RouterError.invalidEndpoint(provider)
        }
        let keys = keyStore.effectiveKeys(for: provider)
        let candidates: [String?] = keys.isEmpty ? [nil] : keys.map { Optional($0) }

        var anthMsgs: [[String: Any]] = []
        for msg in messages {
            let role = msg.role == "assistant" ? "assistant" : "user"
            let imgs = (msg.images ?? []).filter { !$0.base64.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if role == "user" && !imgs.isEmpty {
                var blocks: [[String: Any]] = []
                for img in imgs {
                    let (clean, mime) = sanitizeBase64(img.base64, fallbackMime: img.mimeType)
                    blocks.append([
                        "type": "image",
                        "source": [
                            "type": "base64",
                            "media_type": mime,
                            "data": clean
                        ]
                    ])
                }
                let text = msg.content.trimmingCharacters(in: .whitespacesAndNewlines)
                blocks.append(["type": "text", "text": text.isEmpty ? "Опиши изображение." : text])
                anthMsgs.append(["role": "user", "content": blocks])
            } else if !msg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                anthMsgs.append(["role": role, "content": msg.content])
            }
        }
        guard !anthMsgs.isEmpty else { throw RouterError.emptyRequest }

        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens ?? 8192,
            "messages": anthMsgs,
            "stream": maxTokens != 1
        ]
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            body["system"] = sys
        }
        if let eff = reasoningEffort?.lowercased(), eff != "auto", !eff.isEmpty {
            let budget: Int
            switch eff {
            case "low": budget = 2048
            case "medium": budget = 6144
            case "high": budget = 12288
            case "xhigh": budget = 24576
            default: budget = 4096
            }
            body["thinking"] = ["type": "enabled", "budget_tokens": budget]
            body["max_tokens"] = max(8192, budget + 4096)
        } else if let temp = temperature {
            body["temperature"] = min(1.0, max(0.0, temp))
        }

        let payload = try JSONSerialization.data(withJSONObject: body)
        var lastErr: Error = RouterError.emptyRequest

        for (idx, key) in candidates.enumerated() {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            applyCommonHeaders(to: &req, provider: provider, key: key)
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            if let key = key, !key.isEmpty {
                req.setValue(key, forHTTPHeaderField: "x-api-key")
            }
            req.httpBody = payload

            let (bytes, resp) = try await streamSession.bytes(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw RouterError.httpStatus(0, "Некорректный HTTP-ответ (/v1/messages)")
            }
            if !(200...299).contains(http.statusCode) {
                var errData = Data()
                for try await b in bytes { errData.append(b); if errData.count >= 4096 { break } }
                let errMsg = extractErrorMessage(from: errData)
                if http.statusCode == 400 && reasoningEffort != nil && errMsg.lowercased().contains("thinking") {
                    return try await streamAnthropicMessages(
                        provider: provider, model: model, systemPrompt: systemPrompt,
                        messages: messages, temperature: temperature, reasoningEffort: nil,
                        maxTokens: maxTokens, onEvent: onEvent
                    )
                }
                lastErr = RouterError.httpStatus(http.statusCode, errMsg)
                if [401, 402, 403, 429].contains(http.statusCode) && (idx + 1) < candidates.count { continue }
                throw lastErr
            }

            var accContent = ""
            var accReasoning = ""
            var usedModel = model
            var pTokTotal = 0
            var cTokTotal = 0
            onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: usedModel)))

            for try await rawLine in bytes.lines {
                let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                guard line.hasPrefix("data:") else { continue }
                let jsonStr = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if jsonStr == "[DONE]" || jsonStr.isEmpty { continue }
                guard let data = jsonStr.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

                let evType = (obj["type"] as? String) ?? ""
                if evType == "message_start", let msgObj = obj["message"] as? [String: Any] {
                    if let m = msgObj["model"] as? String, !m.isEmpty {
                        usedModel = m
                        onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: usedModel)))
                    }
                    if let usage = msgObj["usage"] as? [String: Any] {
                        pTokTotal = Self.parseInt(usage["input_tokens"]) ?? pTokTotal
                    }
                } else if evType == "content_block_delta", let delta = obj["delta"] as? [String: Any] {
                    let dType = (delta["type"] as? String) ?? ""
                    if dType == "thinking_delta", let t = delta["thinking"] as? String, !t.isEmpty {
                        accReasoning += t
                        onEvent(StreamChunkEvent(kind: .reasoning(t)))
                    } else if dType == "text_delta", let t = delta["text"] as? String, !t.isEmpty {
                        accContent += t
                        onEvent(StreamChunkEvent(kind: .token(t)))
                    }
                } else if evType == "message_delta", let usage = obj["usage"] as? [String: Any] {
                    cTokTotal = Self.parseInt(usage["output_tokens"]) ?? cTokTotal
                    if pTokTotal > 0 || cTokTotal > 0 {
                        onEvent(StreamChunkEvent(kind: .usage(promptTokens: pTokTotal, completionTokens: cTokTotal, exactUsdCost: nil)))
                    }
                }
            }
            return CompletionSummary(provider: provider, model: usedModel, content: accContent, reasoning: accReasoning)
        }
        throw lastErr
    }

    // MARK: - Protocol 4: Gemini Native API (/v1beta/models/{model}:generateContent — Argon 4, Neon, Nano Banana)

    private func streamGeminiNative(
        provider: AetherProvider,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        temperature: Double?,
        reasoningEffort: String?,
        enableWebSearch: Bool,
        maxTokens: Int? = nil,
        onEvent: @escaping (StreamChunkEvent) -> Void
    ) async throws -> CompletionSummary {
        let origin = provider == .gemini ? "https://generativelanguage.googleapis.com" : originURL(for: provider)
        guard !origin.isEmpty else { throw RouterError.invalidEndpoint(provider) }

        let cleanModelId: String = {
            if let slash = model.firstIndex(of: "/") {
                let s = String(model[model.index(after: slash)...])
                return s.isEmpty ? model : s
            }
            return model
        }()
        let encodedModel = cleanModelId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanModelId
        let keys = keyStore.effectiveKeys(for: provider)
        let candidates: [String?] = keys.isEmpty ? [nil] : keys.map { Optional($0) }
        let isImageGen = AetherModelInfo.isImageGenerationModel(id: model)

        var contents: [[String: Any]] = []
        for msg in messages {
            let role = msg.role == "assistant" ? "model" : "user"
            var parts: [[String: Any]] = []
            if !msg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parts.append(["text": msg.content])
            }
            for img in (msg.images ?? []) where !img.base64.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let (clean, mime) = sanitizeBase64(img.base64, fallbackMime: img.mimeType)
                parts.append(["inlineData": ["mimeType": mime, "data": clean]])
            }
            if !parts.isEmpty {
                contents.append(["role": role, "parts": parts])
            }
        }
        guard !contents.isEmpty else { throw RouterError.emptyRequest }

        var body: [String: Any] = ["contents": contents]
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty, !isImageGen {
            body["systemInstruction"] = ["parts": [["text": sys]]]
        }
        var genCfg: [String: Any] = [:]
        if isImageGen {
            genCfg["responseModalities"] = ["TEXT", "IMAGE"]
        } else {
            if let temp = temperature { genCfg["temperature"] = temp }
            if let maxTok = maxTokens, maxTok > 0 { genCfg["maxOutputTokens"] = maxTok }
        }
        if let eff = reasoningEffort?.lowercased(), eff != "auto", !eff.isEmpty, !isImageGen {
            let budget: Int
            switch eff {
            case "low": budget = 1024
            case "medium": budget = 4096
            case "high": budget = 8192
            case "xhigh": budget = 16384
            default: budget = 2048
            }
            genCfg["thinkingConfig"] = ["thinkingBudget": budget]
        }
        if !genCfg.isEmpty {
            body["generationConfig"] = genCfg
        }
        if enableWebSearch && !isImageGen {
            body["tools"] = [["google_search": [:]]]
        }
        let payload = try JSONSerialization.data(withJSONObject: body)

        var lastErr: Error = RouterError.emptyRequest
        for (idx, key) in candidates.enumerated() {
            let pathPrefixes = provider == .gemini ? ["/v1beta/models/"] : ["/v1beta/models/", "/api/v1beta/models/"]
            var successData: Data? = nil
            var lastStatus = 0
            var lastDetail = ""

            for prefix in pathPrefixes {
                var urlStr = "\(origin)\(prefix)\(encodedModel):generateContent"
                if provider == .gemini, let k = key, !k.isEmpty {
                    let encK = k.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? k
                    urlStr += "?key=\(encK)"
                }
                guard let url = URL(string: urlStr) else { continue }

                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                applyCommonHeaders(to: &req, provider: provider, key: key)
                if let k = key, !k.isEmpty {
                    req.setValue(k, forHTTPHeaderField: "x-goog-api-key")
                }
                req.httpBody = payload

                let (data, resp) = try await streamSession.data(for: req)
                guard let http = resp as? HTTPURLResponse else { continue }
                if (200...299).contains(http.statusCode) {
                    successData = data
                    break
                }
                lastStatus = http.statusCode
                lastDetail = extractErrorMessage(from: data)
                if http.statusCode != 404 { break }
            }

            guard let data = successData else {
                lastErr = RouterError.httpStatus(lastStatus, lastDetail.isEmpty ? "Gemini Native HTTP \(lastStatus)" : lastDetail)
                if [401, 402, 403, 429].contains(lastStatus) && (idx + 1) < candidates.count { continue }
                throw lastErr
            }

            onEvent(StreamChunkEvent(kind: .meta(provider: provider.displayName, model: cleanModelId)))
            var accContent = ""
            var accReasoning = ""
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let usage = obj["usageMetadata"] as? [String: Any] {
                    let pTok = Self.parseInt(usage["promptTokenCount"]) ?? 0
                    let cTok = Self.parseInt(usage["candidatesTokenCount"]) ?? 0
                    if pTok > 0 || cTok > 0 {
                        onEvent(StreamChunkEvent(kind: .usage(promptTokens: pTok, completionTokens: cTok, exactUsdCost: nil)))
                    }
                }
                if let cands = obj["candidates"] as? [[String: Any]] {
                    for cand in cands {
                        if let content = cand["content"] as? [String: Any],
                           let parts = content["parts"] as? [[String: Any]] {
                            for part in parts {
                                let isThought = (part["thought"] as? Bool) == true
                                if let txt = part["text"] as? String, !txt.isEmpty {
                                    if isThought {
                                        accReasoning += txt
                                        onEvent(StreamChunkEvent(kind: .reasoning(txt)))
                                    } else {
                                        accContent += txt
                                        onEvent(StreamChunkEvent(kind: .token(txt)))
                                    }
                                }
                                if let img = await resolveImageEntry(part) {
                                    onEvent(StreamChunkEvent(kind: .image(base64: img.base64, mimeType: img.mimeType)))
                                }
                            }
                        }
                    }
                }
            }
            return CompletionSummary(provider: provider, model: cleanModelId, content: accContent, reasoning: accReasoning)
        }
        throw lastErr
    }

    private func extractTextAndImages(fromContainer container: [String: Any]) async -> (text: String, images: [(base64: String, mimeType: String)]) {
        var textOut = ""
        var imagesOut: [(base64: String, mimeType: String)] = []

        // 1. OpenRouter / CloudCompute / Gemini Image `images: [...]` array
        if let imgs = container["images"] as? [Any] {
            for item in imgs {
                if let resolved = await resolveImageEntry(item) {
                    imagesOut.append(resolved)
                }
            }
        }

        // 2. `content` as String OR Array of multimodal parts
        if let str = container["content"] as? String, !str.isEmpty {
            if str.contains("data:image/") || str.contains("![") {
                let parsed = await extractMarkdownImages(from: str)
                textOut += parsed.cleanedText
                imagesOut.append(contentsOf: parsed.images)
            } else {
                textOut += str
            }
        } else if let parts = container["content"] as? [[String: Any]] {
            for part in parts {
                if let txt = part["text"] as? String, !txt.isEmpty {
                    textOut += txt
                }
                if let resolved = await resolveImageEntry(part) {
                    imagesOut.append(resolved)
                }
            }
        }

        // 3. Direct `b64_json` / `image_url` / `inline_data` on container itself
        if let resolved = await resolveImageEntry(container) {
            imagesOut.append(resolved)
        }

        return (textOut, imagesOut)
    }

    private func extractRootImages(from obj: [String: Any]) async -> [(base64: String, mimeType: String)] {
        var out: [(base64: String, mimeType: String)] = []
        if let dataArr = obj["data"] as? [Any] {
            for item in dataArr {
                if let resolved = await resolveImageEntry(item) {
                    out.append(resolved)
                }
            }
        }
        if let candidates = obj["candidates"] as? [[String: Any]] {
            for cand in candidates {
                if let content = cand["content"] as? [String: Any],
                   let parts = content["parts"] as? [[String: Any]] {
                    for part in parts {
                        if let resolved = await resolveImageEntry(part) {
                            out.append(resolved)
                        }
                    }
                }
            }
        }
        return out
    }

    private func resolveImageEntry(_ raw: Any) async -> (base64: String, mimeType: String)? {
        if let str = raw as? String {
            return await resolveImageURLOrDataURI(str)
        }
        guard let dict = raw as? [String: Any] else { return nil }

        if let b64 = (dict["b64_json"] as? String) ?? (dict["base64"] as? String), !b64.isEmpty {
            let (clean, mime) = sanitizeBase64(b64, fallbackMime: dict["mime_type"] as? String)
            return (clean, mime)
        }
        if let imgUrlObj = dict["image_url"] as? [String: Any], let urlStr = imgUrlObj["url"] as? String {
            return await resolveImageURLOrDataURI(urlStr)
        }
        if let imgUrlStr = dict["image_url"] as? String {
            return await resolveImageURLOrDataURI(imgUrlStr)
        }
        if let inline = (dict["inline_data"] as? [String: Any]) ?? (dict["inlineData"] as? [String: Any]),
           let dataStr = inline["data"] as? String, !dataStr.isEmpty {
            let mime = (inline["mime_type"] as? String) ?? (inline["mimeType"] as? String) ?? "image/png"
            let (clean, finalMime) = sanitizeBase64(dataStr, fallbackMime: mime)
            return (clean, finalMime)
        }
        if let source = dict["source"] as? [String: Any],
           let dataStr = source["data"] as? String, !dataStr.isEmpty {
            let mime = (source["media_type"] as? String) ?? "image/png"
            let (clean, finalMime) = sanitizeBase64(dataStr, fallbackMime: mime)
            return (clean, finalMime)
        }
        if let urlStr = dict["url"] as? String, (urlStr.hasPrefix("data:image/") || urlStr.hasPrefix("http://") || urlStr.hasPrefix("https://")) {
            return await resolveImageURLOrDataURI(urlStr)
        }
        return nil
    }

    private func resolveImageURLOrDataURI(_ raw: String) async -> (base64: String, mimeType: String)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("data:image/") && trimmed.contains("base64,") {
            let (clean, mime) = sanitizeBase64(trimmed, fallbackMime: "image/png")
            return clean.isEmpty ? nil : (clean, mime)
        }
        if (trimmed.hasPrefix("https://") || trimmed.hasPrefix("http://")), let url = URL(string: trimmed) {
            if let (data, resp) = try? await quickSession.data(from: url),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               !data.isEmpty {
                let mime = http.mimeType ?? "image/png"
                return (data.base64EncodedString(), mime)
            }
        }
        return nil
    }

    private func extractMarkdownImages(from raw: String) async -> (cleanedText: String, images: [(base64: String, mimeType: String)]) {
        var cleaned = raw
        var out: [(base64: String, mimeType: String)] = []

        // Match Markdown images: ![alt](data:image/...;base64,...) or ![alt](https://...)
        if let regex = try? NSRegularExpression(pattern: "!\\[[^\\]]*\\]\\((data:image/[^)]+|https?://[^\\s)]+)\\)", options: []) {
            let ns = cleaned as NSString
            let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                if m.numberOfRanges >= 2 {
                    let target = ns.substring(with: m.range(at: 1))
                    if let resolved = await resolveImageURLOrDataURI(target) {
                        out.insert(resolved, at: 0)
                        if let swiftRange = Range(m.range, in: cleaned) {
                            cleaned.removeSubrange(swiftRange)
                        }
                    }
                }
            }
        }

        // Also catch raw data:image/...;base64,... not wrapped in markdown
        if cleaned.contains("data:image/") {
            if let regex = try? NSRegularExpression(pattern: "data:image/[a-zA-Z0-9.+-]+;base64,[A-Za-z0-9+/=\\r\\n]+", options: []) {
                let ns = cleaned as NSString
                let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
                for m in matches.reversed() {
                    let target = ns.substring(with: m.range)
                    if let resolved = await resolveImageURLOrDataURI(target) {
                        out.insert(resolved, at: 0)
                        if let swiftRange = Range(m.range, in: cleaned) {
                            cleaned.removeSubrange(swiftRange)
                        }
                    }
                }
            }
        }

        return (cleaned.trimmingCharacters(in: .whitespacesAndNewlines), out)
    }

    private func buildChatBody(
        provider: AetherProvider,
        model: String,
        systemPrompt: String?,
        messages: [WireChatMessage],
        stream: Bool,
        temperature: Double? = nil,
        reasoningEffort: String? = nil,
        includeUsage: Bool = true,
        includeModalities: Bool = false,
        maxTokens: Int? = nil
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
        let lowModel = model.lowercased()
        let isOpenAIReasoningNoTemp = lowModel.hasPrefix("o1") || lowModel.hasPrefix("o3") || lowModel.hasPrefix("o4")
            || lowModel.contains("/o1") || lowModel.contains("/o3") || lowModel.contains("/o4")
            || lowModel.contains("gpt-5")

        var body: [String: Any] = [
            "model": model,
            "messages": jsonMessages,
            "stream": stream
        ]
        if includeModalities {
            body["modalities"] = ["image", "text"]
        }
        if let temp = temperature, !isOpenAIReasoningNoTemp {
            body["temperature"] = temp
        }
        if let maxTok = maxTokens, maxTok > 0 {
            if isOpenAIReasoningNoTemp {
                body["max_completion_tokens"] = maxTok
            } else {
                body["max_tokens"] = maxTok
            }
        }
        if stream && includeUsage && provider != .mistral && provider != .gemini {
            body["stream_options"] = ["include_usage": true]
        }
        if let rawEffort = reasoningEffort?.lowercased(), rawEffort != "auto", !rawEffort.isEmpty {
            if provider == .openrouter {
                body["reasoning"] = ["effort": rawEffort]
            } else {
                body["reasoning_effort"] = rawEffort == "xhigh" ? "high" : rawEffort
            }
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

    private func extractErrorMessage(from data: Data, statusCode: Int = 0, host: String? = nil) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any],
               let msg = err["message"] as? String, !msg.isEmpty {
                return msg
            }
            if let errStr = obj["error"] as? String, !errStr.isEmpty {
                return errStr
            }
            if let msg = obj["message"] as? String, !msg.isEmpty {
                return msg
            }
            if let detail = obj["detail"] as? String, !detail.isEmpty {
                return detail
            }
        }

        let raw = (String(data: data.prefix(2048), encoding: .utf8) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let low = raw.lowercased()

        // Detect Cloudflare / Nginx / reverse-proxy HTML error pages and convert into clean concise message
        if low.hasPrefix("<!doctype") || low.hasPrefix("<html") || low.contains("<head>") || low.contains("</html>") {
            var titleText = ""
            if let rx = try? NSRegularExpression(pattern: "(?is)<title[^>]*>(.*?)</title>", options: []),
               let match = rx.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
               match.numberOfRanges >= 2,
               let r = Range(match.range(at: 1), in: raw) {
                titleText = String(raw[r])
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let hostLabel = (host?.isEmpty == false) ? host! : "сервер"
            if [502, 503, 504, 520, 521, 522, 523, 524].contains(statusCode) ||
                titleText.lowercased().contains("bad gateway") ||
                titleText.lowercased().contains("502") ||
                titleText.lowercased().contains("503") ||
                titleText.lowercased().contains("504") {
                let extra = titleText.isEmpty ? "" : " (\(titleText))"
                return "Сервер \(hostLabel) временно недоступен\(extra). Повторите запрос через пару секунд."
            }
            if statusCode == 401 || statusCode == 403 {
                return "Доступ запрещён на \(hostLabel). Проверьте API-ключ или VPN."
            }
            if statusCode == 429 {
                return "Слишком много запросов к \(hostLabel). Подождите немного."
            }
            if !titleText.isEmpty {
                return "\(titleText) — сервер вернул HTML вместо JSON."
            }
            return "Сервер \(hostLabel) вернул HTML-страницу ошибки вместо JSON."
        }

        if raw.isEmpty {
            return "Пустой ответ ошибки от API"
        }
        return String(raw.prefix(400))
    }

    private static func parseDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func parseInt(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let n = value as? NSNumber { return n.intValue }
        if let s = value as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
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
            var list = [AetherModelInfo(id: "openrouter/free", name: "Auto Free Router (Vision + Text)", supportsVision: true, contextLength: nil, promptPricePerMillion: 0, completionPricePerMillion: 0, supportsReasoning: true)]
            var seen: Set<String> = ["openrouter/free"]
            var free: [AetherModelInfo] = []
            var paid: [AetherModelInfo] = []
            for item in items {
                guard let id = item["id"] as? String, !seen.contains(id) else { continue }
                seen.insert(id)
                let pricing = item["pricing"] as? [String: Any]
                let promptPerTok = Self.parseDouble(pricing?["prompt"])
                let compPerTok = Self.parseDouble(pricing?["completion"])
                let imgPrice = Self.parseDouble(pricing?["image"])
                let promptPerM = promptPerTok.map { $0 >= 0 ? $0 * 1_000_000.0 : 0 }
                let compPerM = compPerTok.map { $0 >= 0 ? $0 * 1_000_000.0 : 0 }
                let isZero = (promptPerTok == 0 && compPerTok == 0 && (imgPrice ?? 0) == 0)
                let isFree = id.hasSuffix(":free") || isZero

                let arch = item["architecture"] as? [String: Any]
                let mods = (arch?["input_modalities"] as? [String])?.map { $0.lowercased() } ?? []
                let supportedParams = (item["supported_parameters"] as? [String])?.map { $0.lowercased() } ?? []
                let low = id.lowercased()
                let isVision = mods.contains("image") || low.contains("-vl") || low.contains("vision") || low.contains("omni") || low.contains("gemini") || low.contains("claude-") || low.contains("gpt-4o") || low.contains("gpt-4.1") || low.contains("gpt-5")
                let name = (item["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id
                let isReasoning = supportedParams.contains("reasoning") || supportedParams.contains("include_reasoning") || AetherModelInfo.detectReasoning(id: id, name: name)
                let entry = AetherModelInfo(
                    id: id,
                    name: name,
                    supportsVision: isVision,
                    contextLength: item["context_length"] as? Int,
                    promptPricePerMillion: isFree ? 0 : promptPerM,
                    completionPricePerMillion: isFree ? 0 : compPerM,
                    imagePriceUsd: isFree ? 0 : imgPrice,
                    supportsReasoning: isReasoning
                )
                if isFree { free.append(entry) } else { paid.append(entry) }
            }
            free.sort { ($0.supportsVision != $1.supportsVision) ? $0.supportsVision : ($0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending) }
            paid.sort { ($0.supportsVision != $1.supportsVision) ? $0.supportsVision : ($0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending) }
            list.append(contentsOf: free)
            list.append(contentsOf: paid)
            return list
        }

        let skip = ["whisper", "tts", "playai", "orpheus", "guard", "safeguard", "moderation", "embed", "rerank", "ocr", "voxtral", "transcribe", "veo-", "lyria", "aqa"]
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
                (low.contains("vision") || low.contains("llama-4") || low.contains("qwen3.8") || low.contains("gemma-4") || low.contains("-vl") || low.contains("pixtral") || low.contains("gpt-4o") || low.contains("gpt-4.1") || low.contains("gpt-5") || low.contains("claude-") || low.contains("gemini") || low.contains("fable"))
            let ctx = (item["context_length"] as? Int) ?? (item["context_window"] as? Int) ?? (item["max_context_length"] as? Int) ?? (item["inputTokenLimit"] as? Int) ?? known?.contextLength

            // Parse optional pricing from CloudCompute / custom OpenAI catalogs (either per-token or per-1M + per-image)
            var pPerM: Double? = known?.promptPricePerMillion
            var cPerM: Double? = known?.completionPricePerMillion
            var imgUsd: Double? = known?.imagePriceUsd
            if let pricing = item["pricing"] as? [String: Any] {
                if let pRaw = Self.parseDouble(pricing["prompt"] ?? pricing["input"]) {
                    pPerM = pRaw < 0.01 ? pRaw * 1_000_000.0 : pRaw
                }
                if let cRaw = Self.parseDouble(pricing["completion"] ?? pricing["output"]) {
                    cPerM = cRaw < 0.01 ? cRaw * 1_000_000.0 : cRaw
                }
                if let iRaw = Self.parseDouble(pricing["image"] ?? pricing["per_image"]), iRaw > 0 {
                    imgUsd = iRaw
                }
            }
            let isReasoning = (caps?["reasoning"] as? Bool) ?? known?.supportsReasoning ?? AetherModelInfo.detectReasoning(id: id, name: displayName)

            out.append(
                AetherModelInfo(
                    id: id,
                    name: known?.name ?? displayName,
                    supportsVision: isVision,
                    contextLength: ctx,
                    promptPricePerMillion: pPerM,
                    completionPricePerMillion: cPerM,
                    imagePriceUsd: imgUsd,
                    supportsReasoning: isReasoning
                )
            )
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
