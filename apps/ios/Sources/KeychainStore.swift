import Foundation
import Security

enum AetherProvider: String, CaseIterable {
    case openrouter
    case groq
    case mistral
    case cloudcompute
    case github
    case gemini
    case cerebras
    case sambanova
    case huggingface
    case nvidia
    case custom

    var displayName: String {
        switch self {
        case .openrouter: return "OpenRouter"
        case .groq: return "Groq"
        case .mistral: return "Mistral"
        case .cloudcompute: return "CloudCompute"
        case .github: return "GitHub Models"
        case .gemini: return "Gemini"
        case .cerebras: return "Cerebras"
        case .sambanova: return "SambaNova"
        case .huggingface: return "HuggingFace"
        case .nvidia: return "NVIDIA NIM"
        case .custom: return "Custom API"
        }
    }

    var keyHint: String {
        switch self {
        case .openrouter: return "sk-or-v1-..."
        case .groq: return "gsk_..."
        case .mistral: return "Mistral key"
        case .cloudcompute: return "cc-..."
        case .github: return "github_pat_... / ghp_..."
        case .gemini: return "AIza..."
        case .cerebras: return "csk-..."
        case .sambanova: return "SambaNova key"
        case .huggingface: return "hf_..."
        case .nvidia: return "nvapi-..."
        case .custom: return "Bearer key (опц.)"
        }
    }

    var signupURL: String {
        switch self {
        case .openrouter: return "https://openrouter.ai/settings/keys"
        case .groq: return "https://console.groq.com/keys"
        case .mistral: return "https://console.mistral.ai/api-keys"
        case .cloudcompute: return "https://app.cloudcompute.ru"
        case .github: return "https://github.com/settings/personal-access-tokens"
        case .gemini: return "https://aistudio.google.com/apikey"
        case .cerebras: return "https://cloud.cerebras.ai/"
        case .sambanova: return "https://cloud.sambanova.ai/apis"
        case .huggingface: return "https://huggingface.co/settings/tokens"
        case .nvidia: return "https://build.nvidia.com/"
        case .custom: return ""
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .groq: return "https://api.groq.com/openai/v1"
        case .mistral: return "https://api.mistral.ai/v1"
        case .cloudcompute: return "https://app.cloudcompute.ru/api/v1"
        case .github: return "https://models.github.ai/inference"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .cerebras: return "https://api.cerebras.ai/v1"
        case .sambanova: return "https://api.sambanova.ai/v1"
        case .huggingface: return "https://router.huggingface.co/v1"
        case .nvidia: return "https://integrate.api.nvidia.com/v1"
        case .custom: return ""
        }
    }

    var defaultModel: String {
        switch self {
        case .openrouter: return "openrouter/free"
        case .groq: return "qwen/qwen3.8-27b"
        case .mistral: return "mistral-small-latest"
        case .cloudcompute: return "openai/gpt-4o-mini"
        case .github: return "openai/gpt-4o"
        case .gemini: return "gemini-3.8-flash"
        case .cerebras: return "gpt-oss-120b"
        case .sambanova: return "gemma-4-31B-it"
        case .huggingface: return "Qwen/Qwen2.5-VL-72B-Instruct:fastest"
        case .nvidia: return "meta/llama-3.2-90b-vision-instruct"
        case .custom: return "gpt-4o-mini"
        }
    }

    var supportsLiveModelsFetch: Bool {
        switch self {
        case .openrouter, .groq, .mistral, .cloudcompute, .cerebras, .sambanova, .nvidia, .custom:
            return true
        case .github, .gemini, .huggingface:
            return false
        }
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
        readString(account: customBaseURLAccount)
    }

    var customDefaultModel: String {
        readString(account: customModelAccount)
    }

    func setCustomEndpoint(baseURL: String, defaultModel: String) {
        writeString(baseURL, account: customBaseURLAccount)
        writeString(defaultModel, account: customModelAccount)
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
        case .custom:
            return nil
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
