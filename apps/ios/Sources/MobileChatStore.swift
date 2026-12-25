import Foundation
import UIKit

struct MobilePersona: Identifiable {
    let id: String
    let name: String
    let icon: String
    let systemPrompt: String

    static let all: [MobilePersona] = [
        MobilePersona(
            id: "universal",
            name: "Универсал",
            icon: "sparkles",
            systemPrompt: "Ты — Aether, умный ассистент. Отвечай ясно, структурированно и без воды на языке пользователя."
        ),
        MobilePersona(
            id: "hardcore",
            name: "Агент / Код",
            icon: "terminal.fill",
            systemPrompt: "Ты — Aether Hardcore Engineering Agent. Пиши чистый продакшн-код, предлагай точные шаги, проверяй граничные случаи и давай конкретные решения."
        ),
        MobilePersona(
            id: "analyst",
            name: "Аналитик",
            icon: "chart.bar.doc.horizontal",
            systemPrompt: "Ты — глубокий аналитик. Разбирай задачи по пунктам, сравнивай варианты и делай чёткие выводы."
        ),
        MobilePersona(
            id: "concise",
            name: "Кратко",
            icon: "bolt.fill",
            systemPrompt: "Отвечай максимально кратко, чётко и по существу — только главный ответ."
        )
    ]

    static func find(_ id: String) -> MobilePersona {
        all.first(where: { $0.id == id }) ?? all[0]
    }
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
    }
}

struct MobileChatMessage: Codable, Identifiable {
    let id: String
    let role: String
    var content: String
    var reasoning: String?
    var provider: String?
    var model: String?
    var imageBase64: String?
    var imageMimeType: String?
    var attachmentName: String? = nil
    let createdAt: Int64
}

struct MobileConversation: Codable, Identifiable {
    let id: String
    var title: String
    var pinned: Bool
    var provider: String
    var model: String
    var personaId: String
    var messages: [MobileChatMessage]
    let createdAt: Int64
    var updatedAt: Int64
}

final class MobileChatStore: ObservableObject {
    @Published var conversations: [MobileConversation] = []
    @Published var activeConversationId: String?
    @Published var isStreaming: Bool = false
    @Published var preferences: MobileChatPreferences = MobileChatPreferences()
    @Published var liveModelsByProvider: [AetherProvider: [AetherModelInfo]] = [:]
    @Published var isLoadingModels: Bool = false

    var onAssistantCompleted: ((String, String) -> Void)?

    private var streamTask: Task<Void, Never>?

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
    func syncDefaultSelection(router: ProviderRouter, accountEngine: AccountWebEngine? = nil) {
        let ready = readyProviders(using: router)
        let signedAccounts = accountEngine?.signedInList ?? []
        guard let idx = activeIndex() else { return }
        let curProvider = conversations[idx].provider
        if let accSvc = MobileAccountService.fromProviderRaw(curProvider) {
            if signedAccounts.contains(accSvc) { return }
            if let firstAcc = signedAccounts.first {
                conversations[idx].provider = firstAcc.providerKey
                conversations[idx].model = ""
                saveConversations()
                return
            }
            if let firstApi = ready.first {
                conversations[idx].provider = firstApi.rawValue
                conversations[idx].model = router.defaultModel(for: firstApi)
                saveConversations()
                return
            }
            return
        }
        if curProvider == "auto" {
            if ready.isEmpty, let firstAcc = signedAccounts.first {
                conversations[idx].provider = firstAcc.providerKey
                conversations[idx].model = ""
                saveConversations()
                return
            }
            if ready.count == 1 && signedAccounts.isEmpty, let only = ready.first {
                conversations[idx].provider = only.rawValue
                conversations[idx].model = router.defaultModel(for: only)
                saveConversations()
            }
            return
        }
        if let p = AetherProvider(rawValue: curProvider), !router.isReady(p) {
            if let firstAcc = signedAccounts.first {
                conversations[idx].provider = firstAcc.providerKey
                conversations[idx].model = ""
            } else if ready.count >= 2 {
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
    func createNewChat(router: ProviderRouter, accountEngine: AccountWebEngine? = nil) {
        stopStreaming()
        let ready = readyProviders(using: router)
        let signedAccounts = accountEngine?.signedInList ?? []
        let cur = activeConversation
        var p = cur?.provider ?? "auto"
        var m = cur?.model ?? ""
        if let accSvc = MobileAccountService.fromProviderRaw(p) {
            if !signedAccounts.contains(accSvc) {
                if let firstAcc = signedAccounts.first {
                    p = firstAcc.providerKey
                    m = ""
                } else if let firstApi = ready.first {
                    p = firstApi.rawValue
                    m = router.defaultModel(for: firstApi)
                } else {
                    p = "auto"
                    m = ""
                }
            }
        } else if p == "auto" && ready.isEmpty, let firstAcc = signedAccounts.first {
            p = firstAcc.providerKey
            m = ""
        } else if p == "auto" && ready.count == 1, let only = ready.first {
            p = only.rawValue
            m = router.defaultModel(for: only)
        } else if let existingP = AetherProvider(rawValue: p), !router.isReady(existingP) {
            if let firstAcc = signedAccounts.first {
                p = firstAcc.providerKey
                m = ""
            } else if let first = ready.first {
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

    func updateActiveModel(provider: String, model: String) {
        guard let idx = activeIndex() else { return }
        conversations[idx].provider = provider
        conversations[idx].model = model
        conversations[idx].updatedAt = nowMs()
        saveConversations()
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
        router: ProviderRouter,
        accountEngine: AccountWebEngine? = nil
    ) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!trimmed.isEmpty || imageBase64 != nil || attachmentBase64 != nil), !isStreaming else { return }
        guard let convIdx = activeIndex() else { return }

        let convId = conversations[convIdx].id
        let providerRaw = conversations[convIdx].provider
        let model = conversations[convIdx].model
        let persona = MobilePersona.find(conversations[convIdx].personaId)
        let customSys = preferences.customSystemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let systemPrompt = customSys.isEmpty ? persona.systemPrompt : "\(persona.systemPrompt)\n\n\(customSys)"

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
        let assistantId = UUID().uuidString
        let assistantMsg = MobileChatMessage(
            id: assistantId,
            role: "assistant",
            content: "",
            reasoning: "",
            provider: providerRaw,
            model: model,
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
        haptic(.light)

        var wireMessages: [WireChatMessage] = conversations[convIdx].messages.dropLast().map { m in
            var imgs: [WireImageInput]? = nil
            if let b64 = m.imageBase64, !b64.isEmpty {
                imgs = [WireImageInput(base64: b64, mimeType: m.imageMimeType ?? "image/jpeg")]
            }
            return WireChatMessage(role: m.role, content: m.content, images: imgs)
        }

        // If a text/code/image document was attached for an API provider, include it in the latest wire message
        if let docB64 = attachmentBase64, !docB64.isEmpty, let lastIdx = wireMessages.indices.last {
            let docName = attachmentName ?? "document"
            let docMime = (attachmentMimeType ?? "application/octet-stream").lowercased()
            let prev = wireMessages[lastIdx]
            if docMime.hasPrefix("image/") {
                var imgs = prev.images ?? []
                imgs.append(WireImageInput(base64: docB64, mimeType: docMime))
                wireMessages[lastIdx] = WireChatMessage(role: prev.role, content: prev.content, images: imgs)
            } else if let rawData = Data(base64Encoded: docB64),
                      rawData.count <= 150_000,
                      let utf8 = String(data: rawData, encoding: .utf8),
                      !utf8.contains("\0") {
                let extra = "\n\n[Прикреплённый файл: \(docName)]\n```\n\(utf8)\n```"
                wireMessages[lastIdx] = WireChatMessage(role: prev.role, content: prev.content + extra, images: prev.images)
            } else if let rawData = Data(base64Encoded: docB64) {
                let kb = max(1, rawData.count / 1024)
                let note = "\n\n[Прикреплён бинарный файл: \(docName) (\(kb) КБ, \(docMime))]"
                wireMessages[lastIdx] = WireChatMessage(role: prev.role, content: prev.content + note, images: prev.images)
            }
        }

        var accAttachments: [AccountAttachmentPayload] = []
        if let b64 = imageBase64, !b64.isEmpty {
            let ext = (imageMimeType ?? "").lowercased().contains("png") ? "png" : "jpg"
            accAttachments.append(
                AccountAttachmentPayload(
                    fileName: "photo.\(ext)",
                    mimeType: imageMimeType ?? "image/jpeg",
                    base64: b64
                )
            )
        }
        if let docB64 = attachmentBase64, !docB64.isEmpty {
            accAttachments.append(
                AccountAttachmentPayload(
                    fileName: attachmentName ?? "document.pdf",
                    mimeType: attachmentMimeType ?? "application/octet-stream",
                    base64: docB64
                )
            )
        }

        let temp = preferences.temperature
        streamTask = Task { [weak self] in
            guard let self = self else { return }
            var finalText = ""
            do {
                if let accService = MobileAccountService.fromProviderRaw(providerRaw) {
                    guard let engine = accountEngine else {
                        throw AccountEngineError.notSignedIn(accService)
                    }
                    _ = try await engine.runChatTurn(
                        service: accService,
                        model: model,
                        conversationId: convId,
                        prompt: trimmed,
                        attachments: accAttachments,
                        onMeta: { p, m in
                            DispatchQueue.main.async {
                                guard let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                                      let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) else { return }
                                self.conversations[cIdx].messages[mIdx].provider = p
                                self.conversations[cIdx].messages[mIdx].model = m
                            }
                        },
                        onReasoning: { delta in
                            DispatchQueue.main.async {
                                guard let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                                      let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) else { return }
                                self.conversations[cIdx].messages[mIdx].reasoning = (self.conversations[cIdx].messages[mIdx].reasoning ?? "") + delta
                            }
                        },
                        onToken: { delta in
                            DispatchQueue.main.async {
                                guard let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                                      let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) else { return }
                                self.conversations[cIdx].messages[mIdx].content += delta
                            }
                        }
                    )
                } else {
                    _ = try await router.streamCompletion(
                        providerRaw: providerRaw,
                        model: model,
                        systemPrompt: systemPrompt,
                        messages: wireMessages,
                        temperature: temp
                    ) { event in
                        DispatchQueue.main.async {
                            guard let cIdx = self.conversations.firstIndex(where: { $0.id == convId }),
                                  let mIdx = self.conversations[cIdx].messages.firstIndex(where: { $0.id == assistantId }) else { return }
                            switch event.kind {
                            case .meta(let p, let m):
                                self.conversations[cIdx].messages[mIdx].provider = p
                                self.conversations[cIdx].messages[mIdx].model = m
                            case .reasoning(let delta):
                                self.conversations[cIdx].messages[mIdx].reasoning = (self.conversations[cIdx].messages[mIdx].reasoning ?? "") + delta
                            case .token(let delta):
                                self.conversations[cIdx].messages[mIdx].content += delta
                            }
                        }
                    }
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
                }
                self.isStreaming = false
                self.saveConversations()
                self.haptic(.soft)
                if self.preferences.autoSpeak && !finalText.isEmpty && !finalText.hasPrefix("Ошибка:") {
                    self.onAssistantCompleted?(assistantId, finalText)
                }
            }
        }
    }

    func regenerateLast(router: ProviderRouter, accountEngine: AccountWebEngine? = nil) {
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
            router: router,
            accountEngine: accountEngine
        )
    }

    func stopStreaming() {
        streamTask?.cancel()
        streamTask = nil
        isStreaming = false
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
            let validAccount = MobileAccountService.fromProviderRaw(rawProvider) != nil
            let provider = (rawProvider.hasPrefix("account:") && !validAccount) ? "auto" : rawProvider
            let model = (rawProvider.hasPrefix("account:") && !validAccount) ? "" : ((item["model"] as? String) ?? "")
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
