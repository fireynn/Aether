import Foundation
import PDFKit
import UIKit

struct MobileDocumentAttachment {
    let fileName: String
    let mimeType: String
    let base64: String
}

struct MobilePersona: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let icon: String
    let systemPrompt: String

    static let all: [MobilePersona] = [
        MobilePersona(
            id: "universal",
            name: "Универсальный",
            subtitle: "Сам выбирает: текст, график, поиск, расчёт или код",
            icon: "sparkles",
            systemPrompt: "Ты — Aether, умный универсальный ассистент. Всегда выбирай самый быстрый и точный способ решения задачи. Отвечай ясно, структурированно и без воды на языке пользователя."
        ),
        MobilePersona(
            id: "chat",
            name: "Чат",
            subtitle: "Быстрый чистый диалог без запуска инструментов",
            icon: "bubble.left.and.bubble.right",
            systemPrompt: "Ты — Aether. Отвечай быстро, понятно, по делу и на языке пользователя."
        ),
        MobilePersona(
            id: "code",
            name: "Код",
            subtitle: "Разработка, Python, SSH и работа с файлами",
            icon: "chevron.left.forwardslash.chevron.right",
            systemPrompt: "Ты — Aether Engineering Agent. Пиши чистый продакшн-код, проверяй решения запуском и используй инструменты разработки, Python и SSH."
        )
    ]

    static func find(_ id: String) -> MobilePersona {
        if let exact = all.first(where: { $0.id == id }) { return exact }
        if id == "hardcore" { return all[2] }
        if id == "concise" { return all[1] }
        return all[0]
    }
}

struct MobileChatFolder: Identifiable {
    let id: String
    let name: String
    let icon: String

    static let all: [MobileChatFolder] = [
        MobileChatFolder(id: "study", name: "Учёба", icon: "book.closed"),
        MobileChatFolder(id: "code", name: "Код", icon: "chevron.left.forwardslash.chevron.right"),
        MobileChatFolder(id: "images", name: "Картинки", icon: "photo"),
        MobileChatFolder(id: "personal", name: "Личное", icon: "person")
    ]

    static func find(_ id: String) -> MobileChatFolder? {
        all.first(where: { $0.id == id })
    }
}

struct ModelSpendStat: Codable, Identifiable {
    let provider: String
    let model: String
    var requests: Int
    var tokens: Int
    var costRub: Double
    var isSubscription: Bool

    var id: String { "\(provider)::\(model)" }
}

struct MobileChatPreferences: Codable {
    var temperature: Double = 0.4
    var defaultPersonaId: String = "universal"
    var customSystemPrompt: String = ""
    var hapticsEnabled: Bool = true
    var autoScroll: Bool = true
    var favoriteModels: [String] = []
    var oledTheme: Bool = false
    var fontSize: String = "md"
    var autoSpeak: Bool = false
    var rubPerUsd: Double = 92.0
    var totalSpendRub: Double = 0.0
    var todaySpendRub: Double = 0.0
    var todayDateKey: String = ""
    var totalTokensSpent: Int = 0
    var totalRequestsCount: Int = 0
    var keepAliveInBackground: Bool = true
    var smartModelGrouping: Bool = true
    var groupModelsByCompany: Bool = true
    var memoryEnabled: Bool = true
    var userMemoryFacts: [String] = []
    var strictTokenSaver: Bool = false
    var autoPingOnLaunch: Bool = true
    var modelSpendStats: [String: ModelSpendStat] = [:]
    var autoRouter: AutoRouterConfig = AutoRouterConfig()

    init() {}

    enum CodingKeys: String, CodingKey {
        case temperature
        case defaultPersonaId
        case customSystemPrompt
        case hapticsEnabled
        case autoScroll
        case favoriteModels
        case oledTheme
        case fontSize
        case autoSpeak
        case rubPerUsd
        case totalSpendRub
        case todaySpendRub
        case todayDateKey
        case totalTokensSpent
        case totalRequestsCount
        case keepAliveInBackground
        case smartModelGrouping
        case groupModelsByCompany
        case memoryEnabled
        case userMemoryFacts
        case strictTokenSaver
        case autoPingOnLaunch
        case modelSpendStats
        case autoRouter
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature) ?? 0.4
        defaultPersonaId = try c.decodeIfPresent(String.self, forKey: .defaultPersonaId) ?? "universal"
        customSystemPrompt = try c.decodeIfPresent(String.self, forKey: .customSystemPrompt) ?? ""
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        autoScroll = try c.decodeIfPresent(Bool.self, forKey: .autoScroll) ?? true
        favoriteModels = try c.decodeIfPresent([String].self, forKey: .favoriteModels) ?? []
        oledTheme = try c.decodeIfPresent(Bool.self, forKey: .oledTheme) ?? false
        fontSize = try c.decodeIfPresent(String.self, forKey: .fontSize) ?? "md"
        autoSpeak = try c.decodeIfPresent(Bool.self, forKey: .autoSpeak) ?? false
        rubPerUsd = try c.decodeIfPresent(Double.self, forKey: .rubPerUsd) ?? 92.0
        totalSpendRub = try c.decodeIfPresent(Double.self, forKey: .totalSpendRub) ?? 0.0
        todaySpendRub = try c.decodeIfPresent(Double.self, forKey: .todaySpendRub) ?? 0.0
        todayDateKey = try c.decodeIfPresent(String.self, forKey: .todayDateKey) ?? ""
        totalTokensSpent = try c.decodeIfPresent(Int.self, forKey: .totalTokensSpent) ?? 0
        totalRequestsCount = try c.decodeIfPresent(Int.self, forKey: .totalRequestsCount) ?? 0
        keepAliveInBackground = try c.decodeIfPresent(Bool.self, forKey: .keepAliveInBackground) ?? true
        smartModelGrouping = try c.decodeIfPresent(Bool.self, forKey: .smartModelGrouping) ?? true
        groupModelsByCompany = try c.decodeIfPresent(Bool.self, forKey: .groupModelsByCompany) ?? true
        memoryEnabled = try c.decodeIfPresent(Bool.self, forKey: .memoryEnabled) ?? true
        userMemoryFacts = try c.decodeIfPresent([String].self, forKey: .userMemoryFacts) ?? []
        strictTokenSaver = try c.decodeIfPresent(Bool.self, forKey: .strictTokenSaver) ?? false
        autoPingOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .autoPingOnLaunch) ?? true
        modelSpendStats = try c.decodeIfPresent([String: ModelSpendStat].self, forKey: .modelSpendStats) ?? [:]
        autoRouter = try c.decodeIfPresent(AutoRouterConfig.self, forKey: .autoRouter) ?? AutoRouterConfig()
    }
}

struct MobileChatMessage: Codable, Identifiable {
    let id: String
    let role: String
    var content: String
    var reasoning: String?
    var provider: String?
    var model: String?
    var reasoningEffort: String? = nil
    var imageBase64: String?
    var imageMimeType: String?
    var generatedImages: [String]? = nil
    var generatedFiles: [AgentGeneratedFile]? = nil
    var generatedArtifacts: [AgentHTMLArtifact]? = nil
    var toolCalls: [AgentToolRecord]? = nil
    var attachmentName: String? = nil
    var promptTokens: Int? = nil
    var completionTokens: Int? = nil
    var costRub: Double? = nil
    let createdAt: Int64
}

struct MobileConversation: Codable, Identifiable {
    let id: String
    var title: String
    var pinned: Bool
    var provider: String
    var model: String
    var personaId: String
    var reasoningEffort: String
    var folderTag: String
    var compressedSummary: String
    var summaryDismissedAtCount: Int
    var messages: [MobileChatMessage]
    let createdAt: Int64
    var updatedAt: Int64

    init(
        id: String,
        title: String,
        pinned: Bool,
        provider: String,
        model: String,
        personaId: String,
        reasoningEffort: String = "auto",
        folderTag: String = "",
        compressedSummary: String = "",
        summaryDismissedAtCount: Int = 0,
        messages: [MobileChatMessage],
        createdAt: Int64,
        updatedAt: Int64
    ) {
        self.id = id
        self.title = title
        self.pinned = pinned
        self.provider = provider
        self.model = model
        self.personaId = personaId
        self.reasoningEffort = reasoningEffort
        self.folderTag = folderTag
        self.compressedSummary = compressedSummary
        self.summaryDismissedAtCount = summaryDismissedAtCount
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, pinned, provider, model, personaId, reasoningEffort, folderTag, compressedSummary, summaryDismissedAtCount, messages, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        pinned = try c.decode(Bool.self, forKey: .pinned)
        provider = try c.decode(String.self, forKey: .provider)
        model = try c.decode(String.self, forKey: .model)
        personaId = try c.decode(String.self, forKey: .personaId)
        reasoningEffort = try c.decodeIfPresent(String.self, forKey: .reasoningEffort) ?? "auto"
        folderTag = try c.decodeIfPresent(String.self, forKey: .folderTag) ?? ""
        compressedSummary = try c.decodeIfPresent(String.self, forKey: .compressedSummary) ?? ""
        summaryDismissedAtCount = try c.decodeIfPresent(Int.self, forKey: .summaryDismissedAtCount) ?? 0
        messages = try c.decode([MobileChatMessage].self, forKey: .messages)
        createdAt = try c.decode(Int64.self, forKey: .createdAt)
        updatedAt = try c.decode(Int64.self, forKey: .updatedAt)
    }
}

final class MobileChatStore: ObservableObject {
    @Published var conversations: [MobileConversation] = []
    @Published var activeConversationId: String?
    @Published var isStreaming: Bool = false
    @Published var preferences: MobileChatPreferences = MobileChatPreferences()
    @Published var liveModelsByProvider: [AetherProvider: [AetherModelInfo]] = [:]
    @Published var isLoadingModels: Bool = false
    @Published var activeTurnLiveRub: Double = 0.0
    @Published var statusPhaseText: String = ""
    @Published var isCompressingChat: Bool = false
    @Published var pendingApprovalRecord: AgentToolRecord? = nil

    var onAssistantCompleted: ((String, String) -> Void)?

    private var streamTask: Task<Void, Never>?
    private var activeBgTaskId: UIBackgroundTaskIdentifier = .invalid
    private var approvalContinuation: CheckedContinuation<Bool, Never>?

    func resolvePendingApproval(approved: Bool) {
        let cont = approvalContinuation
        approvalContinuation = nil
        pendingApprovalRecord = nil
        cont?.resume(returning: approved)
    }

    init() {
        loadPreferences()
        loadCachedModels()
        loadConversations()
        if conversations.isEmpty {
            let first = makeConversation(provider: "auto", model: "")
            conversations = [first]
            activeConversationId = first.id
            saveConversations()
        } else {
            activeConversationId = sortedConversations.first?.id
        }
    }

    var sortedConversations: [MobileConversation] {
        conversations.sorted { lhs, rhs in
            if lhs.pinned != rhs.pinned { return lhs.pinned }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    var activeConversation: MobileConversation? {
        guard let id = activeConversationId else { return nil }
        return conversations.first(where: { $0.id == id })
    }

    func activeIndex() -> Int? {
        guard let id = activeConversationId else { return nil }
        return conversations.firstIndex(where: { $0.id == id })
    }

    func readyProviders(using router: ProviderRouter) -> [AetherProvider] {
        AetherProvider.allCases.filter { router.isReady($0) }
    }

    func models(for provider: AetherProvider, router: ProviderRouter) -> [AetherModelInfo] {
        if let live = liveModelsByProvider[provider], !live.isEmpty {
            return live
        }
        return router.fallbackModels(for: provider)
    }

    func refreshModels(for provider: AetherProvider, router: ProviderRouter) {
        isLoadingModels = true
        Task { [weak self] in
            let res = await router.fetchModels(for: provider)
            DispatchQueue.main.async {
                if !res.models.isEmpty {
                    self?.liveModelsByProvider[provider] = res.models
                    self?.saveCachedModels()
                }
                self?.isLoadingModels = false
            }
        }
    }

    func refreshAllModels(router: ProviderRouter) {
        let ready = readyProviders(using: router)
        guard !ready.isEmpty else { return }
        isLoadingModels = true
        Task { [weak self] in
            var updates: [AetherProvider: [AetherModelInfo]] = [:]
            for provider in ready {
                let res = await router.fetchModels(for: provider)
                if !res.models.isEmpty {
                    updates[provider] = res.models
                }
            }
            DispatchQueue.main.async {
                for (p, list) in updates {
                    self?.liveModelsByProvider[p] = list
                }
                if !updates.isEmpty {
                    self?.saveCachedModels()
                }
                self?.isLoadingModels = false
            }
        }
    }

    func cacheLiveModels(_ models: [AetherModelInfo], for provider: AetherProvider) {
        guard !models.isEmpty else { return }
        DispatchQueue.main.async {
            self.liveModelsByProvider[provider] = models
            self.saveCachedModels()
        }
    }

    func favoriteKey(provider: String, model: String) -> String {
        "\(provider)::\(model)"
    }

    func isFavorite(provider: String, model: String) -> Bool {
        preferences.favoriteModels.contains(favoriteKey(provider: provider, model: model))
    }

    func toggleFavorite(provider: String, model: String) {
        let key = favoriteKey(provider: provider, model: model)
        if let idx = preferences.favoriteModels.firstIndex(of: key) {
            preferences.favoriteModels.remove(at: idx)
        } else {
            preferences.favoriteModels.insert(key, at: 0)
        }
        savePreferences()
        haptic(.light)
    }

    @MainActor
    func syncDefaultSelection(router: ProviderRouter) {
        let ready = readyProviders(using: router)
        guard let idx = activeIndex() else { return }
        let curProvider = conversations[idx].provider
        if curProvider.hasPrefix("account:") {
            if ready.count >= 2 {
                conversations[idx].provider = "auto"
                conversations[idx].model = ""
            } else if let firstApi = ready.first {
                conversations[idx].provider = firstApi.rawValue
                conversations[idx].model = router.defaultModel(for: firstApi)
            } else {
                conversations[idx].provider = "auto"
                conversations[idx].model = ""
            }
            saveConversations()
            return
        }
        if curProvider == "auto" {
            return
        }
        if let p = AetherProvider(rawValue: curProvider), !router.isReady(p) {
            if ready.count >= 2 {
                conversations[idx].provider = "auto"
                conversations[idx].model = ""
            } else if let first = ready.first {
                conversations[idx].provider = first.rawValue
                conversations[idx].model = router.defaultModel(for: first)
            }
            saveConversations()
        }
    }

    @MainActor
    func createNewChat(router: ProviderRouter) {
        stopStreaming()
        let ready = readyProviders(using: router)
        let cur = activeConversation
        var p = cur?.provider ?? "auto"
        var m = cur?.model ?? ""
        if p.hasPrefix("account:") {
            if ready.count == 1, let only = ready.first {
                p = only.rawValue
                m = router.defaultModel(for: only)
            } else {
                p = "auto"
                m = ""
            }
        } else if p == "auto" && ready.count == 1, let only = ready.first {
            p = only.rawValue
            m = router.defaultModel(for: only)
        } else if let existingP = AetherProvider(rawValue: p), !router.isReady(existingP) {
            if let first = ready.first {
                p = first.rawValue
                m = router.defaultModel(for: first)
            } else {
                p = "auto"
                m = ""
            }
        }
        let conv = makeConversation(provider: p, model: m)
        conversations.insert(conv, at: 0)
        activeConversationId = conv.id
        saveConversations()
        haptic(.light)
    }

    func selectChat(_ id: String) {
        stopStreaming()
        activeConversationId = id
    }

    func updateActiveModel(provider: String, model: String, reasoningEffort: String? = nil) {
        guard let idx = activeIndex() else { return }
        conversations[idx].provider = provider
        conversations[idx].model = model
        if let effort = reasoningEffort {
            conversations[idx].reasoningEffort = effort
        }
        conversations[idx].updatedAt = nowMs()
        saveConversations()
    }

    func updateActiveReasoningEffort(_ effort: String) {
        guard let idx = activeIndex() else { return }
        conversations[idx].reasoningEffort = effort
        saveConversations()
        haptic(.light)
    }

    func modelInfo(providerRaw: String, modelId: String, router: ProviderRouter) -> AetherModelInfo? {
        guard let p = AetherProvider(rawValue: providerRaw.lowercased()) else { return nil }
        let list = models(for: p, router: router)
        return list.first(where: { $0.id == modelId })
    }

    var liveTodaySpendRub: Double {
        let today = Self.todayKey()
        let base = (preferences.todayDateKey == today) ? preferences.todaySpendRub : 0.0
        return base + (isStreaming ? activeTurnLiveRub : 0.0)
    }

    var liveTotalSpendRub: Double {
        preferences.totalSpendRub + (isStreaming ? activeTurnLiveRub : 0.0)
    }

    func resetSpendStats() {
        preferences.totalSpendRub = 0.0
        preferences.todaySpendRub = 0.0
        preferences.todayDateKey = Self.todayKey()
        preferences.totalTokensSpent = 0
        preferences.totalRequestsCount = 0
        preferences.modelSpendStats.removeAll()
        activeTurnLiveRub = 0.0
        savePreferences()
        haptic(.light)
    }

    var sortedModelSpendStats: [ModelSpendStat] {
        preferences.modelSpendStats.values.sorted { lhs, rhs in
            if lhs.costRub != rhs.costRub { return lhs.costRub > rhs.costRub }
            return lhs.tokens > rhs.tokens
        }
    }

    func updateFolderTag(_ convId: String, tag: String) {
        guard let idx = conversations.firstIndex(where: { $0.id == convId }) else { return }
        conversations[idx].folderTag = tag
        saveConversations()
        haptic(.light)
    }

    /// Recommends compression after 10 messages, and then every +5 messages if skipped!
    var shouldRecommendCompression: Bool {
        guard !isStreaming, !isCompressingChat, let conv = activeConversation else { return false }
        let count = conv.messages.count
        if count < 10 { return false }
        if conv.summaryDismissedAtCount == 0 {
            return true
        }
        return count >= (conv.summaryDismissedAtCount + 5)
    }

    func dismissCompressionRecommendation() {
        guard let idx = activeIndex() else { return }
        conversations[idx].summaryDismissedAtCount = conversations[idx].messages.count
        saveConversations()
    }

    func compressActiveChat(router: ProviderRouter) {
        guard !isStreaming, !isCompressingChat, let idx = activeIndex() else { return }
        let conv = conversations[idx]
        guard conv.messages.count >= 4 else { return }

        let convId = conv.id
        let keepTail = min(2, conv.messages.count)
        let olderMessages = Array(conv.messages.dropLast(keepTail))
        let existingSummary = conv.compressedSummary
        let providerRaw = conv.provider.hasPrefix("account:") ? "auto" : conv.provider
        let model = conv.provider.hasPrefix("account:") ? "" : conv.model

        var transcriptLines: [String] = []
        if !existingSummary.isEmpty {
            transcriptLines.append("Прошлый конспект:\n\(existingSummary)")
        }
        for m in olderMessages {
            let who = m.role == "user" ? "Пользователь" : "Ассистент"
            let body = String(m.content.prefix(1200))
            if !body.isEmpty { transcriptLines.append("\(who): \(body)") }
        }
        let compressPrompt = "Сожми историю диалога ниже в очень краткий, точный конспект (5–8 пунктов: ключевые факты, решения, код, формулы и контекст задачи) на языке диалога, без вводных фраз:\n\n" + transcriptLines.joined(separator: "\n")

        isCompressingChat = true
        haptic(.light)

        Task { [weak self] in
            guard let self = self else { return }
            do {
                let res = try await router.streamCompletion(
                    providerRaw: providerRaw,
                    model: model,
                    systemPrompt: "Ты сжимаешь историю диалога для экономии токенов. Сохраняй только важные факты и контекст.",
                    messages: [WireChatMessage(role: "user", content: compressPrompt, images: nil)],
                    temperature: 0.2,
                    reasoningEffort: nil,
                    enableWebSearch: false,
                    maxTokens: 700
                ) { _ in }

                let summaryText = res.content.trimmingCharacters(in: .whitespacesAndNewlines)
                DispatchQueue.main.async {
                    if !summaryText.isEmpty,
                       let cIdx = self.conversations.firstIndex(where: { $0.id == convId }) {
                        let tail = Array(self.conversations[cIdx].messages.suffix(keepTail))
                        self.conversations[cIdx].compressedSummary = summaryText
                        self.conversations[cIdx].summaryDismissedAtCount = 0
                        self.conversations[cIdx].messages = tail
                        self.conversations[cIdx].updatedAt = self.nowMs()
                        self.saveConversations()
                        self.haptic(.soft)
                    }
                    self.isCompressingChat = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.isCompressingChat = false
                }
            }
        }
    }

    func addMemoryFact(_ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if !preferences.userMemoryFacts.contains(clean) {
            preferences.userMemoryFacts.append(clean)
            savePreferences()
            haptic(.light)
        }
    }

    func removeMemoryFact(at index: Int) {
        guard preferences.userMemoryFacts.indices.contains(index) else { return }
        preferences.userMemoryFacts.remove(at: index)
        savePreferences()
    }

    func clearAllMemory() {
        preferences.userMemoryFacts.removeAll()
        savePreferences()
        haptic(.light)
    }

    private static func todayKey() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: Date())
    }

    func updateActivePersona(_ personaId: String) {
        guard let idx = activeIndex() else { return }
        conversations[idx].personaId = personaId
        saveConversations()
    }

    func togglePin(_ id: String) {
        guard let idx = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[idx].pinned.toggle()
        saveConversations()
    }

    func renameChat(_ id: String, title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let idx = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[idx].title = clean
        saveConversations()
    }

    func deleteChat(_ id: String) {
        if activeConversationId == id { stopStreaming() }
        conversations.removeAll(where: { $0.id == id })
        if conversations.isEmpty {
            let fresh = makeConversation(provider: "auto", model: "")
            conversations = [fresh]
            activeConversationId = fresh.id
        } else if activeConversationId == id {
            activeConversationId = sortedConversations.first?.id
        }
        saveConversations()
    }

    func clearActiveMessages() {
        stopStreaming()
        guard let idx = activeIndex() else { return }
        conversations[idx].messages.removeAll()
        conversations[idx].title = "Новый чат"
        conversations[idx].updatedAt = nowMs()
        saveConversations()
    }

    func clearAllChats() {
        stopStreaming()
        let fresh = makeConversation(provider: "auto", model: "")
        conversations = [fresh]
        activeConversationId = fresh.id
        saveConversations()
    }

    func send(
        prompt: String,
        imageBase64: String? = nil,
        imageMimeType: String? = nil,
        attachmentName: String? = nil,
        attachmentBase64: String? = nil,
        attachmentMimeType: String? = nil,
        webSearchEnabled: Bool = false,
        sshStore: SSHProfileStore? = nil,
        netHealth: NetworkHealthMonitor? = nil,
        router: ProviderRouter
    ) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!trimmed.isEmpty || imageBase64 != nil || attachmentBase64 != nil), !isStreaming else { return }
        guard let convIdx = activeIndex() else { return }

        let convId = conversations[convIdx].id
        let rawProvider = conversations[convIdx].provider
        let providerRaw = rawProvider.hasPrefix("account:") ? "auto" : rawProvider
        let model = rawProvider.hasPrefix("account:") ? "" : conversations[convIdx].model
        let effort = conversations[convIdx].reasoningEffort
        let strictSaver = preferences.strictTokenSaver
        let persona = MobilePersona.find(conversations[convIdx].personaId)

        // Smart Auto-Router planning (uses strategy, provider priority, per-task pins, live prices & pings!)
        let isAutoProvider = (providerRaw.lowercased() == "auto")
        let autoPlan: AutoRoutingPlan? = {
            guard isAutoProvider else { return nil }
            let hasVisualInput = (imageBase64 != nil)
                || ((attachmentMimeType ?? "").lowercased().hasPrefix("image/"))
            return AutoRouterEngine.plan(
                prompt: trimmed,
                hasImages: hasVisualInput,
                personaId: persona.id,
                config: preferences.autoRouter,
                router: router,
                liveModelsByProvider: liveModelsByProvider,
                providerPings: netHealth?.providerPings ?? [:],
                modelProbes: netHealth?.modelProbes ?? [:],
                rubPerUsd: preferences.rubPerUsd > 0 ? preferences.rubPerUsd : 92.0
            )
        }()
        let autoCandidatePairs: [(AetherProvider, String)]? = {
            guard let plan = autoPlan, !plan.candidates.isEmpty else { return nil }
            return plan.candidates.map { ($0.provider, $0.model.id) }
        }()
        let effectiveIsImageModel = isAutoProvider
            ? (autoPlan?.taskKind == .imageGen)
            : AetherModelInfo.isImageGenerationModel(id: model)

        let customSys = preferences.customSystemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        var sysParts: [String] = []
        if strictSaver {
            sysParts.append("Отвечай максимально кратко, точно и по сути без воды.")
        } else {
            sysParts.append(persona.systemPrompt)
            if !customSys.isEmpty { sysParts.append(customSys) }
        }
        sysParts.append("Текущее время устройства: \(NativeAgentTools.compactContextDateStamp()).")
        if preferences.memoryEnabled && !preferences.userMemoryFacts.isEmpty {
            let memList = preferences.userMemoryFacts.prefix(strictSaver ? 5 : 20).joined(separator: "; ")
            sysParts.append("Память о пользователе: \(memList)")
        }
        let prevSummary = conversations[convIdx].compressedSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prevSummary.isEmpty {
            sysParts.append("Краткий конспект предыдущей части диалога:\n\(prevSummary)")
        }
        let stagedUploadBase64 = attachmentBase64 ?? imageBase64
        let stagedUploadName = attachmentName ?? (imageBase64 != nil ? "photo.jpg" : nil)
        let agentToolsActive = (persona.id != "chat" && !effectiveIsImageModel)
        if agentToolsActive {
            let toolsPrompt = AgentToolEngine.buildToolsSystemPrompt(
                modeId: persona.id,
                sshStore: sshStore,
                hasUserAttachment: stagedUploadBase64 != nil,
                attachmentFileName: stagedUploadName
            )
            if !toolsPrompt.isEmpty {
                sysParts.append(toolsPrompt)
            }
        }
        let systemPrompt = sysParts.joined(separator: "\n")

        if conversations[convIdx].messages.isEmpty {
            conversations[convIdx].title = trimmed.isEmpty ? (attachmentName ?? "Фото задачи") : String(trimmed.prefix(44))
        }

        let userMsg = MobileChatMessage(
            id: UUID().uuidString,
            role: "user",
            content: trimmed,
            reasoning: nil,
            provider: nil,
            model: nil,
            imageBase64: imageBase64,
            imageMimeType: imageMimeType,
            attachmentName: attachmentName,
            createdAt: nowMs()
        )
        let initialReasoningNote: String = {
            if let plan = autoPlan, preferences.autoRouter.showRoutingReason, !plan.candidates.isEmpty {
                return "[\(plan.summaryLine)]\n"
            }
            return ""
        }()
        let assistantId = UUID().uuidString
        let assistantMsg = MobileChatMessage(
            id: assistantId,
            role: "assistant",
            content: "",
            reasoning: initialReasoningNote,
            provider: autoPlan?.primary?.provider.displayName ?? providerRaw,
            model: autoPlan?.primary?.model.id ?? model,
            reasoningEffort: (effort == "auto" ? autoPlan?.recommendedEffort : effort),
            imageBase64: nil,
            imageMimeType: nil,
            attachmentName: nil,
            createdAt: nowMs() + 1
        )

        conversations[convIdx].messages.append(userMsg)
        conversations[convIdx].messages.append(assistantMsg)
        conversations[convIdx].updatedAt = nowMs()
        saveConversations()

        isStreaming = true
        activeTurnLiveRub = 0.0
        if let top = autoPlan?.primary, preferences.autoRouter.showRoutingReason {
            statusPhaseText = "Auto → \(top.shortModelName)…"
        } else {
            statusPhaseText = webSearchEnabled ? "Ищу в интернете…" : (effectiveIsImageModel ? "Рисую изображение…" : "Думаю…")
        }
        haptic(.light)

        let rawHistory = Array(conversations[convIdx].messages.dropLast())
        let windowedHistory: [MobileChatMessage] = strictSaver ? Array(rawHistory.suffix(4)) : rawHistory
        var wireMessages: [WireChatMessage] = windowedHistory.enumerated().map { idx, m in
            let isLatest = (idx == windowedHistory.count - 1)
            var imgs: [WireImageInput]? = nil
            // In strict token-saver mode, never re-send old images from earlier turns & downscale current photo!
            if let b64 = m.imageBase64, !b64.isEmpty, (!strictSaver || isLatest) {
                let finalB64 = strictSaver ? Self.downscaleImageBase64(b64, maxDimension: 768, quality: 0.58) : b64
                imgs = [WireImageInput(base64: finalB64, mimeType: strictSaver ? "image/jpeg" : (m.imageMimeType ?? "image/jpeg"))]
            }
            var content = m.content
            if strictSaver && !isLatest && content.count > 550 {
                content = String(content.prefix(550)) + "…"
            }
            return WireChatMessage(role: m.role, content: content, images: imgs)
        }

        // Extract attached image / PDF (via PDFKit!) / text / code file so EVERY AI model can read it
        if let docB64 = attachmentBase64, !docB64.isEmpty, let lastIdx = wireMessages.indices.last {
            let docName = attachmentName ?? "document"
            let docMime = (attachmentMimeType ?? "application/octet-stream").lowercased()
            let prev = wireMessages[lastIdx]
            if docMime.hasPrefix("image/") {
                var imgs = prev.images ?? []
                imgs.append(WireImageInput(base64: docB64, mimeType: docMime))
                wireMessages[lastIdx] = WireChatMessage(role: prev.role, content: prev.content, images: imgs)
            } else if let rawData = Data(base64Encoded: docB64) {
                if docMime.contains("pdf") || docName.lowercased().hasSuffix(".pdf"),
                   let pdfText = Self.extractPDFText(from: rawData), !pdfText.isEmpty {
                    let clipped = String(pdfText.prefix(120_000))
                    let extra = "\n\n[Содержимое PDF-документа «\(docName)»]\n\(clipped)"
                    wireMessages[lastIdx] = WireChatMessage(role: prev.role, content: prev.content + extra, images: prev.images)
                } else if rawData.count <= 200_000,
                          let utf8 = String(data: rawData, encoding: .utf8),
                          !utf8.contains("\0") {
                    let extra = "\n\n[Прикреплённый файл: \(docName)]\n```\n\(utf8)\n```"
                    wireMessages[lastIdx] = WireChatMessage(role: prev.role, content: prev.content + extra, images: prev.images)
                } else {
                    let kb = max(1, rawData.count / 1024)
                    let note = "\n\n[Прикреплён бинарный файл: \(docName) (\(kb) КБ, \(docMime))]"
                    wireMessages[lastIdx] = WireChatMessage(role: prev.role, content: prev.content + note, images: prev.images)
                }
            }
        }

        // Estimate prompt tokens up front so live ₽ counter ticks accurately from the first token!
        let estPromptChars = systemPrompt.count + wireMessages.reduce(0) { $0 + $1.content.count }
        let imageTokenPenalty = wireMessages.reduce(0) { $0 + (($1.images?.count ?? 0) * 650) }
        let estPromptTokens = max(1, Int(ceil(Double(estPromptChars) / 3.5))) + imageTokenPenalty
        let rubRate = preferences.rubPerUsd > 0 ? preferences.rubPerUsd : 92.0
        let sub2apiIsSub: Bool = {
            if let ap = AetherProvider(rawValue: providerRaw.lowercased()), ap.isSub2API {
                return router.keyStore.sub2apiIsSubscription(for: ap)
            }
            return router.keyStore.sub2apiIsSubscription
        }()
        let initialModelInfo = modelInfo(providerRaw: providerRaw, modelId: model, router: router)

        let temp = preferences.temperature
        endBackgroundStreamTask()
        activeBgTaskId = UIApplication.shared.beginBackgroundTask(withName: "AetherAIStream") { [weak self] in
            self?.endBackgroundStreamTask()
        }
        streamTask = Task { [weak self] in
            guard let self = self else { return }
            var finalText = ""
            var resolvedProviderRaw = providerRaw
            var resolvedModelId = model
            var exactPromptToks: Int? = nil
            var exactCompToks: Int? = nil
            var exactUsdCost: Double? = nil
            var liveContentChars = 0
            var liveReasoningChars = 0
            var generatedImgCount = 0

            func computeCurrentRub() -> (rub: Double, pTok: Int, cTok: Int) {
                let pTok = exactPromptToks ?? estPromptTokens
                let estComp = max(0, Int(ceil(Double(liveContentChars + liveReasoningChars) / 3.5)))
                let cTok = exactCompToks ?? estComp
                // Never bill RUB when using sub2api in Subscription mode!
                if resolvedProviderRaw.lowercased().hasPrefix("sub2api") && sub2apiIsSub {
                    return (0.0, pTok, cTok)
                }
                if let usd = exactUsdCost, usd >= 0 {
                    return (usd * rubRate, pTok, cTok)
                }
                let info = initialModelInfo
                let rates = AetherModelInfo.effectiveRatesPerMillion(
                    providerRaw: resolvedProviderRaw,
                    modelId: resolvedModelId,
                    info: info,
                    sub2apiSubscription: sub2apiIsSub
                )
                let tokenUsd = (Double(pTok) / 1_000_000.0) * rates.input + (Double(cTok) / 1_000_000.0) * rates.output
                if generatedImgCount > 0 {
                    let perImgUsd = AetherModelInfo.effectiveImagePriceUsd(
                        providerRaw: resolvedProviderRaw,
                        modelId: resolvedModelId,
                        info: info,
                        sub2apiSubscription: sub2apiIsSub
                    )
                    let minImgUsd = (Double(pTok) / 1_000_000.0) * rates.input + Double(generatedImgCount) * perImgUsd
                    return (max(tokenUsd, minImgUsd) * rubRate, pTok, cTok)
                }
                return (tokenUsd * rubRate, pTok, cTok)
            }

            do {
                var finalWire = wireMessages
                let shouldRunWebSearch = webSearchEnabled && !trimmed.isEmpty && !AetherModelInfo.isImageGenerationModel(id: model)
                if shouldRunWebSearch {
                    let hits = await WebSearchService.search(query: trimmed, maxResults: 5)
                    let block = WebSearchService.formatContextBlock(query: trimmed, hits: hits)
                    if !block.isEmpty, let lastIdx = finalWire.indices.last {
                        let prev = finalWire[lastIdx]
                        finalWire[lastIdx] = WireChatMessage(role: prev.role, content: prev.content + "\n\n" + block, images: prev.images)
                    }
                    DispatchQueue.main.async {
                        self.statusPhaseText = hits.isEmpty ? "Думаю…" : "Найдено \(hits.count) ист. · пишу ответ…"
                    }
                }

                let effectiveEffort: String? = {
                    let chosen = (effort == "auto") ? autoPlan?.recommendedEffort : effort
                    guard let c = chosen, c != "auto" else { return nil }
                    if strictSaver && (c == "high" || c == "xhigh") { return "low" }
                    return c
                }()

                let maxAgentSteps = agentToolsActive ? 6 : 1
                var stepCount = 0
                var runningWire = finalWire
                var committedProse = ""

                while stepCount < maxAgentSteps && !Task.isCancelled {
                    stepCount += 1
                    var stepStreamBuffer = ""
                    let stepBaseProse = committedProse

                    let stepSummary = try await router.streamCompletion(
                        providerRaw: providerRaw,
                        model: model,
                        systemPrompt: systemPrompt,
                        messages: runningWire,
                        temperature: temp,
                        reasoningEffort: effectiveEffort,
                        enableWebSearch: webSearchEnabled && stepCount == 1,
                        maxTokens: strictSaver ? 1024 : nil,
                        autoCandidates: autoCandidatePairs
                    ) { event in
                        DispatchQueue.main.async {
                            guard let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                                  let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) else { return }
                            switch event.kind {
                            case .meta(let p, let m):
                                self.conversations[cIdx].messages[mIdx].provider = p
                                self.conversations[cIdx].messages[mIdx].model = m
                                resolvedModelId = m
                                if let matched = AetherProvider.allCases.first(where: { $0.displayName == p }) {
                                    resolvedProviderRaw = matched.rawValue
                                }
                            case .reasoning(let delta):
                                liveReasoningChars += delta.count
                                self.conversations[cIdx].messages[mIdx].reasoning = (self.conversations[cIdx].messages[mIdx].reasoning ?? "") + delta
                                let calc = computeCurrentRub()
                                self.activeTurnLiveRub = calc.rub
                                self.conversations[cIdx].messages[mIdx].promptTokens = calc.pTok
                                self.conversations[cIdx].messages[mIdx].completionTokens = calc.cTok
                                self.conversations[cIdx].messages[mIdx].costRub = calc.rub
                            case .token(let delta):
                                stepStreamBuffer += delta
                                liveContentChars += delta.count
                                // Strip complete AND partial <aether_tool> / DeepSeek DSML / <tool_call> tags live
                                let cleanStep = AgentToolEngine.stripToolMarkup(from: stepStreamBuffer)
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                if stepBaseProse.isEmpty {
                                    self.conversations[cIdx].messages[mIdx].content = cleanStep
                                } else if cleanStep.isEmpty {
                                    self.conversations[cIdx].messages[mIdx].content = stepBaseProse
                                } else {
                                    self.conversations[cIdx].messages[mIdx].content = stepBaseProse + "\n\n" + cleanStep
                                }
                                let calc = computeCurrentRub()
                                self.activeTurnLiveRub = calc.rub
                                self.conversations[cIdx].messages[mIdx].promptTokens = calc.pTok
                                self.conversations[cIdx].messages[mIdx].completionTokens = calc.cTok
                                self.conversations[cIdx].messages[mIdx].costRub = calc.rub
                            case .image(let b64, _):
                                var storedB64 = b64
                                if b64.count > 2_800_000,
                                   let rawData = Data(base64Encoded: b64),
                                   let uiImg = UIImage(data: rawData),
                                   let compressed = uiImg.jpegData(compressionQuality: 0.88) {
                                    storedB64 = compressed.base64EncodedString()
                                }
                                var imgs = self.conversations[cIdx].messages[mIdx].generatedImages ?? []
                                if !imgs.contains(storedB64) {
                                    imgs.append(storedB64)
                                    self.conversations[cIdx].messages[mIdx].generatedImages = imgs
                                    generatedImgCount = imgs.count
                                }
                                if self.conversations[cIdx].messages[mIdx].content.contains("data:image/") {
                                    var cleaned = self.conversations[cIdx].messages[mIdx].content
                                    if let rx = try? NSRegularExpression(pattern: "!\\[[^\\]]*\\]\\(data:image/[^)]+\\)|data:image/[a-zA-Z0-9.+-]+;base64,[A-Za-z0-9+/=\\r\\n]+", options: []) {
                                        cleaned = rx.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: "")
                                    }
                                    self.conversations[cIdx].messages[mIdx].content = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
                                }
                                let calc = computeCurrentRub()
                                self.activeTurnLiveRub = calc.rub
                                self.conversations[cIdx].messages[mIdx].costRub = calc.rub
                            case .usage(let pTok, let cTok, let usd):
                                if pTok > 0 { exactPromptToks = (exactPromptToks ?? 0) + pTok }
                                if cTok > 0 { exactCompToks = (exactCompToks ?? 0) + cTok }
                                if let usd = usd { exactUsdCost = (exactUsdCost ?? 0) + usd }
                                let calc = computeCurrentRub()
                                self.activeTurnLiveRub = calc.rub
                                self.conversations[cIdx].messages[mIdx].promptTokens = calc.pTok
                                self.conversations[cIdx].messages[mIdx].completionTokens = calc.cTok
                                self.conversations[cIdx].messages[mIdx].costRub = calc.rub
                            }
                        }
                    }

                    let stepRawOutput = stepSummary.content

                    // Check if the model invoked an agent tool (<aether_tool>, DeepSeek DSML, or <tool_call>)
                    guard agentToolsActive,
                          let extracted = AgentToolEngine.extractToolCall(from: stepRawOutput) else {
                        let finalCleanStep = AgentToolEngine.stripToolMarkup(from: stepRawOutput)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        let mergedFinal: String = {
                            if committedProse.isEmpty { return finalCleanStep }
                            if finalCleanStep.isEmpty { return committedProse }
                            return committedProse + "\n\n" + finalCleanStep
                        }()
                        await MainActor.run {
                            if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                               let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) {
                                self.conversations[cIdx].messages[mIdx].content = mergedFinal
                            }
                        }
                        break
                    }

                    // Move any intermediate prose emitted before a tool call into the collapsible reasoning trace
                    // so internal planning / English thoughts never pollute the final user-facing answer!
                    let intermediateNote = extracted.proseBefore.trimmingCharacters(in: .whitespacesAndNewlines)

                    let call = extracted.call
                    let targetLabel: String = {
                        switch call.tool {
                        case "web_search", "fetch_url", "http_request", "get_weather", "convert_currency", "youtube_transcript":
                            return "iPhone · Сеть"
                        case "generate_image":
                            return "Aether · Image AI"
                        case "get_time", "calc", "plot_chart", "create_pdf", "create_file", "render_artifact",
                             "generate_qr", "ocr_image", "schedule_notification", "run_shortcut",
                             "clipboard_read", "clipboard_write", "save_memory", "open_url":
                            return "iPhone · Локально"
                        case "run_python":
                            if (call.target == "local") || sshStore?.activeSSHProfile == nil {
                                return "iPhone · Pyodide"
                            }
                            return sshStore?.activeSSHProfile?.subtitle ?? "SSH"
                        default:
                            return sshStore?.activeSSHProfile?.subtitle ?? "SSH"
                        }
                    }()

                    let approvalMode = sshStore?.approvalMode ?? .smart
                    let needsAsk = AgentToolEngine.requiresApproval(
                        call: call,
                        mode: approvalMode,
                        hasSSH: sshStore?.activeSSHProfile != nil
                    )

                    let recId = UUID().uuidString
                    let initialRecord = AgentToolRecord(
                        id: recId,
                        toolName: call.tool,
                        targetLabel: targetLabel,
                        summary: call.shortTitle,
                        commandOrCode: call.displayCommand,
                        output: "",
                        status: needsAsk ? .pendingApproval : .running
                    )

                    let committedSnapshot = committedProse
                    await MainActor.run {
                        if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                           let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) {
                            self.conversations[cIdx].messages[mIdx].content = committedSnapshot
                            if !intermediateNote.isEmpty {
                                let prevR = self.conversations[cIdx].messages[mIdx].reasoning ?? ""
                                self.conversations[cIdx].messages[mIdx].reasoning = prevR.isEmpty
                                    ? intermediateNote
                                    : (prevR + "\n\n" + intermediateNote)
                            }
                            var calls = self.conversations[cIdx].messages[mIdx].toolCalls ?? []
                            calls.append(initialRecord)
                            self.conversations[cIdx].messages[mIdx].toolCalls = calls
                            if needsAsk {
                                self.pendingApprovalRecord = initialRecord
                                self.statusPhaseText = "Ожидает подтверждения…"
                            } else {
                                self.statusPhaseText = "Выполняю \(call.shortTitle)…"
                            }
                        }
                    }

                    var allowed = true
                    if needsAsk {
                        allowed = await withCheckedContinuation { cont in
                            DispatchQueue.main.async {
                                self.approvalContinuation = cont
                            }
                        }
                    }

                    if !allowed {
                        await MainActor.run {
                            if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                               let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }),
                               let tIdx = self.conversations[cIdx].messages[mIdx].toolCalls?.firstIndex(where: { $0.id == recId }) {
                                self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].status = .denied
                                self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].output = "Отклонено пользователем."
                            }
                            self.statusPhaseText = "Думаю…"
                        }
                        runningWire.append(WireChatMessage(role: "assistant", content: stepRawOutput, images: nil))
                        runningWire.append(WireChatMessage(role: "user", content: "[Инструмент \(call.tool) отклонён пользователем. Продолжи без его выполнения или предложи безопасный вариант.]", images: nil))
                        continue
                    }

                    await MainActor.run {
                        if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                           let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }),
                           let tIdx = self.conversations[cIdx].messages[mIdx].toolCalls?.firstIndex(where: { $0.id == recId }) {
                            self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].status = .running
                        }
                        self.statusPhaseText = "Выполняю \(call.shortTitle)…"
                    }

                    let modelsSnapshot = self.liveModelsByProvider
                    let autoConfigSnapshot = self.preferences.autoRouter
                    let effectiveImageB64 = imageBase64 ?? self.conversations.first(where: { $0.id == convId })?.messages.last(where: { ($0.imageBase64?.isEmpty == false) })?.imageBase64
                    let execResult = await AgentToolEngine.execute(
                        call: call,
                        sshStore: sshStore,
                        router: router,
                        modelsByProvider: modelsSnapshot,
                        netHealth: netHealth,
                        autoRouter: autoConfigSnapshot,
                        stagedAttachmentBase64: stagedUploadBase64,
                        stagedImageBase64: effectiveImageB64,
                        onSaveMemory: { [weak self] fact in
                            self?.addMemoryFact(fact)
                        }
                    ) { liveStatus in
                        DispatchQueue.main.async {
                            self.statusPhaseText = liveStatus
                            if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                               let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }),
                               let tIdx = self.conversations[cIdx].messages[mIdx].toolCalls?.firstIndex(where: { $0.id == recId }),
                               self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].status == .running {
                                self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].output = liveStatus
                            }
                        }
                    }

                    await MainActor.run {
                        if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                           let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) {
                            if let tIdx = self.conversations[cIdx].messages[mIdx].toolCalls?.firstIndex(where: { $0.id == recId }) {
                                self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].status = execResult.exitCode == 0 ? .completed : .failed
                                self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].output = execResult.output
                                self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].exitCode = execResult.exitCode
                                self.conversations[cIdx].messages[mIdx].toolCalls?[tIdx].durationMs = execResult.durationMs
                            }
                            if !execResult.generatedImages.isEmpty {
                                var imgs = self.conversations[cIdx].messages[mIdx].generatedImages ?? []
                                for b64 in execResult.generatedImages where !imgs.contains(b64) {
                                    imgs.append(b64)
                                }
                                self.conversations[cIdx].messages[mIdx].generatedImages = imgs
                            }
                            if !execResult.generatedFiles.isEmpty {
                                var files = self.conversations[cIdx].messages[mIdx].generatedFiles ?? []
                                files.append(contentsOf: execResult.generatedFiles)
                                self.conversations[cIdx].messages[mIdx].generatedFiles = files
                            }
                            if !execResult.generatedArtifacts.isEmpty {
                                var arts = self.conversations[cIdx].messages[mIdx].generatedArtifacts ?? []
                                arts.append(contentsOf: execResult.generatedArtifacts)
                                self.conversations[cIdx].messages[mIdx].generatedArtifacts = arts
                            }
                        }
                        self.statusPhaseText = "Анализирую вывод…"
                    }

                    let resultText = execResult.output.isEmpty ? "(пустой вывод)" : execResult.output
                    var attachNotes: [String] = []
                    if !execResult.generatedImages.isEmpty { attachNotes.append("изображений: \(execResult.generatedImages.count)") }
                    if !execResult.generatedFiles.isEmpty { attachNotes.append("файлов: \(execResult.generatedFiles.map(\.fileName).joined(separator: ", "))") }
                    if !execResult.generatedArtifacts.isEmpty { attachNotes.append("интерактивных виджетов: \(execResult.generatedArtifacts.count)") }
                    let imgNote = attachNotes.isEmpty ? "" : "\n[Прикреплено в чат: \(attachNotes.joined(separator: "; "))]"
                    runningWire.append(WireChatMessage(role: "assistant", content: stepRawOutput, images: nil))
                    runningWire.append(WireChatMessage(role: "user", content: "[Результат инструмента \(call.tool) (exit=\(execResult.exitCode), \(execResult.durationMs) мс)]:\n\(resultText)\(imgNote)\n\nПродолжи анализ или дай понятный итоговый ответ пользователю.", images: nil))
                }
            } catch is CancellationError {
                DispatchQueue.main.async {
                    if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                       let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }),
                       self.conversations[cIdx].messages[mIdx].content.isEmpty {
                        self.conversations[cIdx].messages[mIdx].content = "Генерация остановлена."
                    }
                }
            } catch {
                // Auto-hide models that return definitive 404 / Not Found / Upstream 404 at runtime
                if let rErr = error as? RouterError,
                   case .httpStatus(let code, let detail) = rErr,
                   let prov = AetherProvider(rawValue: resolvedProviderRaw.lowercased()),
                   !resolvedModelId.isEmpty {
                    let low = detail.lowercased()
                    if code == 404 || code == 410 || low.contains("model_not_found") || low.contains("does not exist") {
                        netHealth?.markModelUnavailable(provider: prov, modelId: resolvedModelId, httpStatus: code, detail: "HTTP \(code)")
                    }
                }
                DispatchQueue.main.async {
                    if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                       let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }),
                       self.conversations[cIdx].messages[mIdx].content.isEmpty {
                        self.conversations[cIdx].messages[mIdx].content = "Ошибка: \(error.localizedDescription)"
                    }
                }
            }
            DispatchQueue.main.async {
                if let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                   let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) {
                    finalText = self.conversations[cIdx].messages[mIdx].content
                    let hasImages = !(self.conversations[cIdx].messages[mIdx].generatedImages?.isEmpty ?? true)
                    let hasTools = !(self.conversations[cIdx].messages[mIdx].toolCalls?.isEmpty ?? true)
                    if finalText.isEmpty && !hasImages && !hasTools {
                        self.conversations[cIdx].messages[mIdx].content = "Модель завершила ответ без текста и изображения. Попробуйте уточнить запрос или сменить провайдера."
                        finalText = self.conversations[cIdx].messages[mIdx].content
                    }
                    if (!finalText.isEmpty || hasImages || hasTools) && !finalText.hasPrefix("Ошибка:") && finalText != "Генерация остановлена." {
                        let calc = computeCurrentRub()
                        self.conversations[cIdx].messages[mIdx].promptTokens = calc.pTok
                        self.conversations[cIdx].messages[mIdx].completionTokens = calc.cTok
                        self.conversations[cIdx].messages[mIdx].costRub = calc.rub

                        let today = Self.todayKey()
                        if self.preferences.todayDateKey != today {
                            self.preferences.todayDateKey = today
                            self.preferences.todaySpendRub = 0.0
                        }
                        self.preferences.todaySpendRub += calc.rub
                        self.preferences.totalSpendRub += calc.rub
                        self.preferences.totalTokensSpent += (calc.pTok + calc.cTok)
                        self.preferences.totalRequestsCount += 1

                        let statModel = resolvedModelId.isEmpty ? "default" : resolvedModelId
                        let statKey = "\(resolvedProviderRaw)::\(statModel)"
                        let isSubTurn = (resolvedProviderRaw.lowercased().hasPrefix("sub2api") && sub2apiIsSub)
                        var existing = self.preferences.modelSpendStats[statKey] ?? ModelSpendStat(
                            provider: resolvedProviderRaw,
                            model: statModel,
                            requests: 0,
                            tokens: 0,
                            costRub: 0,
                            isSubscription: isSubTurn
                        )
                        existing.requests += 1
                        existing.tokens += (calc.pTok + calc.cTok)
                        existing.costRub += calc.rub
                        existing.isSubscription = isSubTurn
                        self.preferences.modelSpendStats[statKey] = existing
                        self.savePreferences()
                    }
                }
                self.activeTurnLiveRub = 0.0
                self.statusPhaseText = ""
                self.isStreaming = false
                self.endBackgroundStreamTask()
                self.saveConversations()
                self.haptic(.soft)
                if self.preferences.autoSpeak && !finalText.isEmpty && !finalText.hasPrefix("Ошибка:") {
                    self.onAssistantCompleted?(assistantId, finalText)
                }
            }
        }
    }

    func regenerateLast(router: ProviderRouter, sshStore: SSHProfileStore? = nil, netHealth: NetworkHealthMonitor? = nil) {
        guard !isStreaming, let idx = activeIndex() else { return }
        let msgs = conversations[idx].messages
        guard msgs.count >= 2, msgs.last?.role == "assistant" else { return }
        guard let lastUser = msgs.dropLast().last(where: { $0.role == "user" }) else { return }
        conversations[idx].messages.removeLast()
        if let uIdx = conversations[idx].messages.lastIndex(where: { $0.id == lastUser.id }) {
            conversations[idx].messages.remove(at: uIdx)
        }
        send(
            prompt: lastUser.content,
            imageBase64: lastUser.imageBase64,
            imageMimeType: lastUser.imageMimeType,
            sshStore: sshStore,
            netHealth: netHealth,
            router: router
        )
    }

    func editAndResend(messageId: String, newPrompt: String, router: ProviderRouter, sshStore: SSHProfileStore? = nil, netHealth: NetworkHealthMonitor? = nil) {
        let clean = newPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !isStreaming, let idx = activeIndex() else { return }
        guard let msgIdx = conversations[idx].messages.firstIndex(where: { $0.id == messageId }) else { return }
        let orig = conversations[idx].messages[msgIdx]
        conversations[idx].messages.removeSubrange(msgIdx...)
        saveConversations()
        send(
            prompt: clean,
            imageBase64: orig.imageBase64,
            imageMimeType: orig.imageMimeType,
            sshStore: sshStore,
            netHealth: netHealth,
            router: router
        )
    }

    private static func downscaleImageBase64(_ b64: String, maxDimension: CGFloat, quality: CGFloat) -> String {
        guard let data = Data(base64Encoded: b64), let img = UIImage(data: data) else { return b64 }
        let size = img.size
        let maxSide = max(size.width, size.height)
        if maxSide <= maxDimension {
            return img.jpegData(compressionQuality: quality)?.base64EncodedString() ?? b64
        }
        let scale = maxDimension / maxSide
        let newSize = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in
            img.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: quality)?.base64EncodedString() ?? b64
    }

    private static func extractPDFText(from data: Data) -> String? {
        guard let doc = PDFDocument(data: data) else { return nil }
        let maxPages = min(doc.pageCount, 40)
        var pages: [String] = []
        for i in 0..<maxPages {
            if let page = doc.page(at: i), let txt = page.string?.trimmingCharacters(in: .whitespacesAndNewlines), !txt.isEmpty {
                pages.append("--- Стр. \(i + 1) ---\n\(txt)")
            }
        }
        return pages.isEmpty ? nil : pages.joined(separator: "\n\n")
    }

    func stopStreaming() {
        resolvePendingApproval(approved: false)
        streamTask?.cancel()
        streamTask = nil
        isStreaming = false
        activeTurnLiveRub = 0.0
        statusPhaseText = ""
        endBackgroundStreamTask()
    }

    private func endBackgroundStreamTask() {
        let taskId = activeBgTaskId
        activeBgTaskId = .invalid
        if taskId != .invalid {
            UIApplication.shared.endBackgroundTask(taskId)
        }
    }

    func exportActiveMarkdown() -> String {
        guard let conv = activeConversation else { return "" }
        var lines: [String] = ["# \(conv.title)\n"]
        for m in conv.messages {
            let author = m.role == "user" ? "**Вы**" : "**Aether** (\(m.model ?? m.provider ?? "AI"))"
            lines.append("\(author)\n\n\(m.content)\n\n---\n")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - True 2-Way LAN Sync (PC <-> iPhone)

    func exportForLanSync() -> (conversations: [[String: Any]], messages: [[String: Any]]) {
        var convOut: [[String: Any]] = []
        var msgOut: [[String: Any]] = []

        for conv in conversations {
            convOut.append([
                "id": conv.id,
                "title": conv.title,
                "pinned": conv.pinned,
                "provider": conv.provider,
                "model": conv.model,
                "createdAt": conv.createdAt,
                "updatedAt": conv.updatedAt
            ])
            for m in conv.messages {
                var dict: [String: Any] = [
                    "id": m.id,
                    "conversationId": conv.id,
                    "role": m.role,
                    "content": m.content,
                    "createdAt": m.createdAt
                ]
                if let r = m.reasoning, !r.isEmpty { dict["reasoning"] = r }
                if let p = m.provider, !p.isEmpty { dict["provider"] = p }
                if let model = m.model, !model.isEmpty { dict["model"] = model }
                msgOut.append(dict)
            }
        }
        return (convOut, msgOut)
    }

    func importFromLanSync(conversations rawConvs: [[String: Any]], messages rawMsgs: [[String: Any]]) {
        var msgsByConv: [String: [MobileChatMessage]] = [:]
        for item in rawMsgs {
            guard let id = item["id"] as? String,
                  let convId = item["conversationId"] as? String,
                  let role = item["role"] as? String else { continue }
            let content = (item["content"] as? String) ?? ""
            let createdAt = Self.parseInt64(item["createdAt"]) ?? nowMs()
            let msg = MobileChatMessage(
                id: id,
                role: role,
                content: content,
                reasoning: item["reasoning"] as? String,
                provider: item["provider"] as? String,
                model: item["model"] as? String,
                imageBase64: nil,
                imageMimeType: nil,
                attachmentName: nil,
                createdAt: createdAt
            )
            msgsByConv[convId, default: []].append(msg)
        }

        var changed = false
        for item in rawConvs {
            guard let id = item["id"] as? String, !id.isEmpty else { continue }
            let title = (item["title"] as? String) ?? "Чат с ПК"
            let pinned = (item["pinned"] as? Bool) ?? false
            let rawProvider = (item["provider"] as? String) ?? "auto"
            let provider = rawProvider.hasPrefix("account:") ? "auto" : rawProvider
            let model = rawProvider.hasPrefix("account:") ? "" : ((item["model"] as? String) ?? "")
            let createdAt = Self.parseInt64(item["createdAt"]) ?? nowMs()
            let updatedAt = Self.parseInt64(item["updatedAt"]) ?? createdAt
            let incomingMsgs = (msgsByConv[id] ?? []).sorted { $0.createdAt < $1.createdAt }

            if let idx = conversations.firstIndex(where: { $0.id == id }) {
                let existingIds = Set(conversations[idx].messages.map(\.id))
                var added = false
                for m in incomingMsgs where !existingIds.contains(m.id) {
                    conversations[idx].messages.append(m)
                    added = true
                }
                if added {
                    conversations[idx].messages.sort { $0.createdAt < $1.createdAt }
                    changed = true
                }
                if updatedAt > conversations[idx].updatedAt {
                    conversations[idx].updatedAt = updatedAt
                    if !title.isEmpty && title != "Новый чат" {
                        conversations[idx].title = title
                    }
                    changed = true
                }
            } else {
                let newConv = MobileConversation(
                    id: id,
                    title: title,
                    pinned: pinned,
                    provider: provider,
                    model: model,
                    personaId: preferences.defaultPersonaId,
                    messages: incomingMsgs,
                    createdAt: createdAt,
                    updatedAt: updatedAt
                )
                conversations.append(newConv)
                changed = true
            }
        }

        if changed {
            conversations.sort { $0.updatedAt > $1.updatedAt }
            if activeConversationId == nil {
                activeConversationId = sortedConversations.first?.id
            }
            saveConversations()
        }
    }

    private static func parseInt64(_ val: Any?) -> Int64? {
        if let n = val as? Int64 { return n }
        if let n = val as? Int { return Int64(n) }
        if let n = val as? Double { return Int64(n) }
        if let n = val as? NSNumber { return n.int64Value }
        return nil
    }

    func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            try? data.write(to: prefsFileURL(), options: .atomic)
        }
    }

    private func makeConversation(provider: String, model: String) -> MobileConversation {
        let now = nowMs()
        return MobileConversation(
            id: UUID().uuidString,
            title: "Новый чат",
            pinned: false,
            provider: provider,
            model: model,
            personaId: preferences.defaultPersonaId,
            messages: [],
            createdAt: now,
            updatedAt: now
        )
    }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard preferences.hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    private func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    private func chatsFileURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("aether_mobile_conversations.json")
    }

    private func prefsFileURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("aether_mobile_prefs.json")
    }

    private func cachedModelsFileURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("aether_cached_models.json")
    }

    private func loadCachedModels() {
        guard let data = try? Data(contentsOf: cachedModelsFileURL()),
              let decoded = try? JSONDecoder().decode([String: [AetherModelInfo]].self, from: data) else {
            return
        }
        var mapped: [AetherProvider: [AetherModelInfo]] = [:]
        for (k, v) in decoded {
            if let p = AetherProvider(rawValue: k), !v.isEmpty {
                mapped[p] = v
            }
        }
        liveModelsByProvider = mapped
    }

    private func saveCachedModels() {
        var raw: [String: [AetherModelInfo]] = [:]
        for (p, list) in liveModelsByProvider where !list.isEmpty {
            raw[p.rawValue] = list
        }
        if let data = try? JSONEncoder().encode(raw) {
            try? data.write(to: cachedModelsFileURL(), options: .atomic)
        }
    }

    private func loadConversations() {
        guard let data = try? Data(contentsOf: chatsFileURL()),
              let decoded = try? JSONDecoder().decode([MobileConversation].self, from: data) else {
            return
        }
        conversations = decoded
    }

    private func saveConversations() {
        // Keep stored images lightweight to avoid bloated JSON files
        let slim = conversations.map { conv -> MobileConversation in
            var copy = conv
            copy.messages = conv.messages.map { m in
                var mc = m
                if let b64 = mc.imageBase64, b64.count > 260_000 {
                    mc.imageBase64 = nil
                }
                return mc
            }
            return copy
        }
        if let data = try? JSONEncoder().encode(slim) {
            try? data.write(to: chatsFileURL(), options: .atomic)
        }
    }

    private func loadPreferences() {
        guard let data = try? Data(contentsOf: prefsFileURL()),
              let decoded = try? JSONDecoder().decode(MobileChatPreferences.self, from: data) else {
            return
        }
        preferences = decoded
    }
}
