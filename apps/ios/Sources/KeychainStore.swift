import Foundation
import Security

enum Sub2APIProtocolMode: String, CaseIterable, Codable, Identifiable {
    case auto = "auto"
    case chat = "chat"
    case responses = "responses"
    case anthropic = "anthropic"
    case gemini = "gemini"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Авто (Chat + Responses + Claude + Gemini)"
        case .chat: return "OpenAI Chat (/v1/chat/completions)"
        case .responses: return "OpenAI Responses (/v1/responses)"
        case .anthropic: return "Anthropic Messages (/v1/messages)"
        case .gemini: return "Gemini Native (/v1beta)"
        }
    }

    var shortLabel: String {
        switch self {
        case .auto: return "Авто"
        case .chat: return "Chat"
        case .responses: return "Responses"
        case .anthropic: return "Claude"
        case .gemini: return "Gemini"
        }
    }
}

enum AetherProvider: String, CaseIterable {
    case sub2api
    case sub2api2
    case sub2api3
    case cloudcompute
    case openrouter
    case groq
    case mistral
    case github
    case gemini
    case cerebras
    case sambanova
    case huggingface
    case nvidia
    case custom
    case custom2

    var isSub2API: Bool {
        self == .sub2api || self == .sub2api2 || self == .sub2api3
    }

    var isCustomAPI: Bool {
        self == .custom || self == .custom2
    }

    var displayName: String {
        switch self {
        case .sub2api: return "sub2api"
        case .sub2api2: return "sub2api #2"
        case .sub2api3: return "sub2api #3"
        case .cloudcompute: return "CloudCompute"
        case .openrouter: return "OpenRouter"
        case .groq: return "Groq"
        case .mistral: return "Mistral"
        case .github: return "GitHub Models"
        case .gemini: return "Gemini"
        case .cerebras: return "Cerebras"
        case .sambanova: return "SambaNova"
        case .huggingface: return "HuggingFace"
        case .nvidia: return "NVIDIA NIM"
        case .custom: return "Custom API"
        case .custom2: return "Custom API #2"
        }
    }

    var keyHint: String {
        switch self {
        case .sub2api, .sub2api2, .sub2api3: return "sk-... (ключ sub2api)"
        case .cloudcompute: return "cc-..."
        case .openrouter: return "sk-or-v1-..."
        case .groq: return "gsk_..."
        case .mistral: return "Mistral key"
        case .github: return "github_pat_... / ghp_..."
        case .gemini: return "AIza..."
        case .cerebras: return "csk-..."
        case .sambanova: return "SambaNova key"
        case .huggingface: return "hf_..."
        case .nvidia: return "nvapi-..."
        case .custom, .custom2: return "Bearer key (опц.)"
        }
    }

    var signupURL: String {
        switch self {
        case .sub2api, .sub2api2, .sub2api3: return "https://github.com/Wei-Shaw/sub2api"
        case .cloudcompute: return "https://app.cloudcompute.ru"
        case .openrouter: return "https://openrouter.ai/settings/keys"
        case .groq: return "https://console.groq.com/keys"
        case .mistral: return "https://console.mistral.ai/api-keys"
        case .github: return "https://github.com/settings/personal-access-tokens"
        case .gemini: return "https://aistudio.google.com/apikey"
        case .cerebras: return "https://cloud.cerebras.ai/"
        case .sambanova: return "https://cloud.sambanova.ai/apis"
        case .huggingface: return "https://huggingface.co/settings/tokens"
        case .nvidia: return "https://build.nvidia.com/"
        case .custom, .custom2: return ""
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .sub2api, .sub2api2, .sub2api3: return ""
        case .cloudcompute: return "https://app.cloudcompute.ru/api/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .groq: return "https://api.groq.com/openai/v1"
        case .mistral: return "https://api.mistral.ai/v1"
        case .github: return "https://models.github.ai/inference"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .cerebras: return "https://api.cerebras.ai/v1"
        case .sambanova: return "https://api.sambanova.ai/v1"
        case .huggingface: return "https://router.huggingface.co/v1"
        case .nvidia: return "https://integrate.api.nvidia.com/v1"
        case .custom, .custom2: return ""
        }
    }

    var defaultModel: String {
        switch self {
        case .sub2api, .sub2api2, .sub2api3: return "gpt-4o-mini"
        case .cloudcompute: return "openai/gpt-4o-mini"
        case .openrouter: return "openrouter/free"
        case .groq: return "qwen/qwen3.8-27b"
        case .mistral: return "mistral-small-latest"
        case .github: return "openai/gpt-4o"
        case .gemini: return "gemini-3.8-flash"
        case .cerebras: return "gpt-oss-120b"
        case .sambanova: return "gemma-4-31B-it"
        case .huggingface: return "Qwen/Qwen2.5-VL-72B-Instruct:fastest"
        case .nvidia: return "meta/llama-3.2-90b-vision-instruct"
        case .custom, .custom2: return "gpt-4o-mini"
        }
    }

    var supportsLiveModelsFetch: Bool {
        true
    }
}

final class KeychainStore {
    private let service = "com.local.aether.keystore"
    private let lock = NSLock()

    // Optional build-time CI secret placeholders (each literal appears once)
    private let ciOpenRouter = "OPENROUTER_API_KEY_PLACEHOLDER"
    private let ciGroq = "GROQ_API_KEY_PLACEHOLDER"
    private let ciMistral = "MISTRAL_API_KEY_PLACEHOLDER"
    private let ciCloudCompute = "CLOUDCOMPUTE_API_KEY_PLACEHOLDER"
    private let ciGitHub = "GITHUB_MODELS_TOKEN_PLACEHOLDER"
    private let ciGemini = "GEMINI_API_KEY_PLACEHOLDER"
    private let ciCerebras = "CEREBRAS_API_KEY_PLACEHOLDER"
    private let ciSambaNova = "SAMBANOVA_API_KEY_PLACEHOLDER"
    private let ciHuggingFace = "HF_TOKEN_PLACEHOLDER"
    private let ciNvidia = "NVIDIA_API_KEY_PLACEHOLDER"

    private let customBaseURLAccount = "custom.baseURL"
    private let customModelAccount = "custom.defaultModel"
    private let sub2apiBaseURLAccount = "sub2api.baseURL"
    private let sub2apiModelAccount = "sub2api.defaultModel"
    private let sub2apiProtocolAccount = "sub2api.protocolMode"
    private let sub2apiGroupAccount = "sub2api.group"
    private let sub2apiCompatHeadersAccount = "sub2api.compatHeaders"
    private let sub2apiWebSearchAccount = "sub2api.webSearch"
    private let sub2apiSubscriptionAccount = "sub2api.isSubscription"
    private let pinAccount = "gateway.pin"

    func readString(account: String) -> String {
        lock.lock()
        defer { lock.unlock() }
        return readKeychainLocked(account: account) ?? ""
    }

    func writeString(_ value: String, account: String) {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteKeychainLocked(account: account)
        } else {
            upsertKeychainLocked(value: trimmed, account: account)
        }
    }

    var gatewayPin: String {
        readString(account: pinAccount)
    }

    func setGatewayPin(_ pin: String) {
        writeString(pin, account: pinAccount)
    }

    var customBaseURL: String {
        customBaseURL(for: .custom)
    }

    var customDefaultModel: String {
        customDefaultModel(for: .custom)
    }

    func customBaseURL(for provider: AetherProvider) -> String {
        let prefix = provider == .custom ? "custom" : provider.rawValue
        return readString(account: "\(prefix).baseURL")
    }

    func customDefaultModel(for provider: AetherProvider) -> String {
        let prefix = provider == .custom ? "custom" : provider.rawValue
        return readString(account: "\(prefix).defaultModel")
    }

    func setCustomEndpoint(for provider: AetherProvider = .custom, baseURL: String, defaultModel: String) {
        let prefix = provider == .custom ? "custom" : provider.rawValue
        writeString(baseURL, account: "\(prefix).baseURL")
        writeString(defaultModel, account: "\(prefix).defaultModel")
    }

    // MARK: - sub2api Full Configuration (supports sub2api, sub2api2, sub2api3)

    private func sub2Prefix(_ provider: AetherProvider) -> String {
        provider == .sub2api ? "sub2api" : provider.rawValue
    }

    var sub2apiBaseURL: String { sub2apiBaseURL(for: .sub2api) }
    var sub2apiDefaultModel: String { sub2apiDefaultModel(for: .sub2api) }
    var sub2apiProtocolMode: Sub2APIProtocolMode { sub2apiProtocolMode(for: .sub2api) }
    var sub2apiGroup: String { sub2apiGroup(for: .sub2api) }
    var sub2apiCompatHeaders: Bool { sub2apiCompatHeaders(for: .sub2api) }
    var sub2apiNativeSearch: Bool { sub2apiNativeSearch(for: .sub2api) }
    var sub2apiIsSubscription: Bool { sub2apiIsSubscription(for: .sub2api) }

    func sub2apiBaseURL(for provider: AetherProvider) -> String {
        readString(account: "\(sub2Prefix(provider)).baseURL")
    }

    func sub2apiDefaultModel(for provider: AetherProvider) -> String {
        readString(account: "\(sub2Prefix(provider)).defaultModel")
    }

    func sub2apiProtocolMode(for provider: AetherProvider) -> Sub2APIProtocolMode {
        Sub2APIProtocolMode(rawValue: readString(account: "\(sub2Prefix(provider)).protocolMode")) ?? .auto
    }

    func sub2apiGroup(for provider: AetherProvider) -> String {
        readString(account: "\(sub2Prefix(provider)).group")
    }

    func sub2apiCompatHeaders(for provider: AetherProvider) -> Bool {
        let v = readString(account: "\(sub2Prefix(provider)).compatHeaders")
        return v.isEmpty ? true : (v == "1" || v.lowercased() == "true")
    }

    func sub2apiNativeSearch(for provider: AetherProvider) -> Bool {
        let v = readString(account: "\(sub2Prefix(provider)).webSearch")
        return v == "1" || v.lowercased() == "true"
    }

    func sub2apiIsSubscription(for provider: AetherProvider) -> Bool {
        let v = readString(account: "\(sub2Prefix(provider)).isSubscription")
        return v.isEmpty ? true : (v == "1" || v.lowercased() == "true")
    }

    func setSub2APIConfig(
        for provider: AetherProvider = .sub2api,
        baseURL: String,
        defaultModel: String,
        protocolMode: Sub2APIProtocolMode,
        group: String,
        compatHeaders: Bool,
        nativeSearch: Bool,
        isSubscription: Bool = true
    ) {
        let p = sub2Prefix(provider)
        writeString(baseURL, account: "\(p).baseURL")
        writeString(defaultModel, account: "\(p).defaultModel")
        writeString(protocolMode.rawValue, account: "\(p).protocolMode")
        writeString(group, account: "\(p).group")
        writeString(compatHeaders ? "1" : "0", account: "\(p).compatHeaders")
        writeString(nativeSearch ? "1" : "0", account: "\(p).webSearch")
        writeString(isSubscription ? "1" : "0", account: "\(p).isSubscription")
    }

    func runtimeRawKeys(for provider: AetherProvider) -> String {
        readString(account: "key.\(provider.rawValue)")
    }

    func setRuntimeRawKeys(_ raw: String, for provider: AetherProvider) {
        writeString(raw, account: "key.\(provider.rawValue)")
    }

    func effectiveKeys(for provider: AetherProvider) -> [String] {
        var combined = Self.splitKeys(runtimeRawKeys(for: provider))
        if let builtIn = builtInKey(for: provider) {
            for k in Self.splitKeys(builtIn) where !combined.contains(k) {
                combined.append(k)
            }
        }
        return combined
    }

    func exportAllRuntimeKeys() -> [String: String] {
        var map: [String: String] = [:]
        for p in AetherProvider.allCases {
            let keys = effectiveKeys(for: p)
            if !keys.isEmpty {
                map[p.rawValue] = keys.joined(separator: "\n")
            }
        }
        return map
    }

    private func builtInKey(for provider: AetherProvider) -> String? {
        let candidate: String
        let parts: [String]
        switch provider {
        case .sub2api, .sub2api2, .sub2api3, .custom, .custom2:
            return nil
        case .openrouter:
            candidate = ciOpenRouter
            parts = ["OPENROUTER", "API", "KEY", "PLACEHOLDER"]
        case .groq:
            candidate = ciGroq
            parts = ["GROQ", "API", "KEY", "PLACEHOLDER"]
        case .mistral:
            candidate = ciMistral
            parts = ["MISTRAL", "API", "KEY", "PLACEHOLDER"]
        case .cloudcompute:
            candidate = ciCloudCompute
            parts = ["CLOUDCOMPUTE", "API", "KEY", "PLACEHOLDER"]
        case .github:
            candidate = ciGitHub
            parts = ["GITHUB", "MODELS", "TOKEN", "PLACEHOLDER"]
        case .gemini:
            candidate = ciGemini
            parts = ["GEMINI", "API", "KEY", "PLACEHOLDER"]
        case .cerebras:
            candidate = ciCerebras
            parts = ["CEREBRAS", "API", "KEY", "PLACEHOLDER"]
        case .sambanova:
            candidate = ciSambaNova
            parts = ["SAMBANOVA", "API", "KEY", "PLACEHOLDER"]
        case .huggingface:
            candidate = ciHuggingFace
            parts = ["HF", "TOKEN", "PLACEHOLDER"]
        case .nvidia:
            candidate = ciNvidia
            parts = ["NVIDIA", "API", "KEY", "PLACEHOLDER"]
        }

        let sentinel = parts.joined(separator: "_")
        let clean = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean != sentinel else { return nil }
        return clean
    }

    private static func splitKeys(_ raw: String) -> [String] {
        raw.components(separatedBy: CharacterSet(charactersIn: "\n\r,;"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func readKeychainLocked(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func upsertKeychainLocked(value: String, account: String) {
        let encoded = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: encoded,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = encoded
            newItem[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(newItem as CFDictionary, nil)
        }
    }

    private func deleteKeychainLocked(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
