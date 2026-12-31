import Foundation

enum AutoRoutingStrategy: String, CaseIterable, Codable, Identifiable {
    case smart = "smart"
    case cheapest = "cheapest"
    case fastest = "fastest"
    case quality = "quality"
    case pinnedOnly = "pinnedOnly"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .smart: return "Умный баланс"
        case .cheapest: return "Минимальная цена"
        case .fastest: return "Максимальная скорость"
        case .quality: return "Максимум качества"
        case .pinnedOnly: return "Только мой список"
        }
    }

    var shortLabel: String {
        switch self {
        case .smart: return "Баланс"
        case .cheapest: return "Дешевле"
        case .fastest: return "Быстрее"
        case .quality: return "Качество"
        case .pinnedOnly: return "Мой список"
        }
    }

    var descriptionText: String {
        switch self {
        case .smart:
            return "Сам определяет тип запроса (чат, код, логика, фото, картинка) и балансирует качество, скорость и цену."
        case .cheapest:
            return "Сначала использует подписку (0 ₽) и бесплатные модели, затем самые дешёвые по цене за 1M токенов."
        case .fastest:
            return "Выбирает сервер с минимальным пингом и самые быстрые модели (Flash, Mini, Haiku, Groq, Cerebras)."
        case .quality:
            return "Предпочитает топовые флагманские и думающие модели (Opus, Sonnet, GPT-5/6, o3, Pro, Carbon, DeepSeek V4)."
        case .pinnedOnly:
            return "Использует строго выбранные вами модели для задач и любимые модели в указанном порядке приоритета."
        }
    }
}

enum AutoTaskKind: String, CaseIterable, Codable, Identifiable {
    case general = "general"
    case code = "code"
    case reasoning = "reasoning"
    case vision = "vision"
    case imageGen = "imageGen"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "Обычный чат"
        case .code: return "Код, Python и SSH"
        case .reasoning: return "Математика и логика"
        case .vision: return "Анализ фото (Vision)"
        case .imageGen: return "Генерация картинок"
        }
    }

    var icon: String {
        switch self {
        case .general: return "bubble.left.and.bubble.right"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .reasoning: return "brain"
        case .vision: return "eye"
        case .imageGen: return "photo.badge.plus"
        }
    }
}

struct AutoRouterConfig: Codable, Equatable {
    var strategy: AutoRoutingStrategy = .smart
    var providerPriority: [String] = []
    var disabledProviders: [String] = []
    /// Preferred model keys formatted as `"providerRaw::modelId"`.
    var preferredModels: [String] = []
    /// Blacklisted model keys formatted as `"providerRaw::modelId"`.
    var excludedModels: [String] = []
    /// Per-task pinned model map: `[AutoTaskKind.rawValue: "providerRaw::modelId"]`.
    var taskPinnedModels: [String: String] = [:]
    var preferSubscriptionAndFree: Bool = true
    var freeAndSubscriptionOnly: Bool = false
    /// Max allowed output price per 1M tokens in RUB (`0` = no limit).
    var maxOutputPriceRubPerMillion: Double = 0
    var autoReasoningEffort: Bool = true
    var autoImageRouting: Bool = true
    var skipUnavailableModels: Bool = true
    var enableFallback: Bool = true
    var maxFallbackAttempts: Int = 3
    var showRoutingReason: Bool = true

    init() {}

    enum CodingKeys: String, CodingKey {
        case strategy
        case providerPriority
        case disabledProviders
        case preferredModels
        case excludedModels
        case taskPinnedModels
        case preferSubscriptionAndFree
        case freeAndSubscriptionOnly
        case maxOutputPriceRubPerMillion
        case autoReasoningEffort
        case autoImageRouting
        case skipUnavailableModels
        case enableFallback
        case maxFallbackAttempts
        case showRoutingReason
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        strategy = try c.decodeIfPresent(AutoRoutingStrategy.self, forKey: .strategy) ?? .smart
        providerPriority = try c.decodeIfPresent([String].self, forKey: .providerPriority) ?? []
        disabledProviders = try c.decodeIfPresent([String].self, forKey: .disabledProviders) ?? []
        preferredModels = try c.decodeIfPresent([String].self, forKey: .preferredModels) ?? []
        excludedModels = try c.decodeIfPresent([String].self, forKey: .excludedModels) ?? []
        taskPinnedModels = try c.decodeIfPresent([String: String].self, forKey: .taskPinnedModels) ?? [:]
        preferSubscriptionAndFree = try c.decodeIfPresent(Bool.self, forKey: .preferSubscriptionAndFree) ?? true
        freeAndSubscriptionOnly = try c.decodeIfPresent(Bool.self, forKey: .freeAndSubscriptionOnly) ?? false
        maxOutputPriceRubPerMillion = try c.decodeIfPresent(Double.self, forKey: .maxOutputPriceRubPerMillion) ?? 0
        autoReasoningEffort = try c.decodeIfPresent(Bool.self, forKey: .autoReasoningEffort) ?? true
        autoImageRouting = try c.decodeIfPresent(Bool.self, forKey: .autoImageRouting) ?? true
        skipUnavailableModels = try c.decodeIfPresent(Bool.self, forKey: .skipUnavailableModels) ?? true
        enableFallback = try c.decodeIfPresent(Bool.self, forKey: .enableFallback) ?? true
        maxFallbackAttempts = try c.decodeIfPresent(Int.self, forKey: .maxFallbackAttempts) ?? 3
        showRoutingReason = try c.decodeIfPresent(Bool.self, forKey: .showRoutingReason) ?? true
    }

    static func modelKey(provider: AetherProvider, modelId: String) -> String {
        "\(provider.rawValue)::\(modelId)"
    }

    static func splitModelKey(_ key: String) -> (provider: AetherProvider, modelId: String)? {
        guard let range = key.range(of: "::") else { return nil }
        let pRaw = String(key[..<range.lowerBound])
        let mId = String(key[range.upperBound...])
        guard let p = AetherProvider(rawValue: pRaw), !mId.isEmpty else { return nil }
        return (p, mId)
    }
}

struct AutoCandidate: Identifiable {
    let provider: AetherProvider
    let model: AetherModelInfo
    let score: Double
    let isFreeOrSub: Bool
    let outputPriceRubPerM: Double
    let latencyMs: Int?
    let tags: [String]

    var id: String { "\(provider.rawValue)::\(model.id)" }

    var shortModelName: String {
        let base = model.name.isEmpty ? model.id : model.name
        return base.split(separator: "/").last.map(String.init) ?? base
    }

    var badgeSummary: String {
        var parts: [String] = [provider.displayName]
        if isFreeOrSub {
            parts.append("0 ₽")
        } else {
            parts.append("\(Int(outputPriceRubPerM.rounded())) ₽/1M")
        }
        if let ms = latencyMs {
            parts.append("\(ms) мс")
        }
        if !tags.isEmpty {
            parts.append(tags.prefix(2).joined(separator: " · "))
        }
        return parts.joined(separator: " · ")
    }
}

struct AutoRoutingPlan {
    let taskKind: AutoTaskKind
    let candidates: [AutoCandidate]
    let recommendedEffort: String?
    let summaryLine: String

    var primary: AutoCandidate? { candidates.first }
}

enum AutoRouterEngine {

    // MARK: - 1. Zero-Cost Instant Task Classifier

    static func classifyTask(
        prompt: String,
        hasImages: Bool,
        personaId: String,
        allowImageGen: Bool
    ) -> AutoTaskKind {
        let low = prompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // Explicit image generation intent (when no input photo or asking to draw/generate)
        if allowImageGen && !hasImages {
            let imageTriggers = [
                "нарисуй", "сгенерируй картин", "сгенерируй изображ", "создай картин",
                "создай изображ", "сделай картин", "сделай арт", "сделай логотип",
                "generate image", "draw a ", "create an image", "make an image", "нарисуй мне"
            ]
            // Avoid mistaking chart/graph requests ("нарисуй синусоиду / график") for image gen
            let isChart = low.contains("график") || low.contains("синусоид") || low.contains("парабол") || low.contains("диаграмм")
            if !isChart && imageTriggers.contains(where: { low.contains($0) }) {
                return .imageGen
            }
        }

        if hasImages {
            return .vision
        }

        if personaId == "code" {
            return .code
        }

        let codeKeywords = [
            "```", "python", "пайтон", "питон", "swift", "javascript", "typescript", "html", "css",
            "sql", "bash", "ssh", "docker", "git ", "парсер", "парсинг", "скрипт", "код ", "напиши код",
            "функци", "класс ", "ошибк", "traceback", "regex", "api ", "json", "алгоритм", "исправь код"
        ]
        if codeKeywords.contains(where: { low.contains($0) }) {
            return .code
        }

        let reasoningKeywords = [
            "докажи", "интеграл", "производн", "уравнен", "матриц", "вероятност", "теорем",
            "реши задач", "биологи", "физик", "хими", "егэ", "огэ", "проанализируй", "сравни подробно",
            "пошагово", "математик", "оптимизируй", "архитектур", "prove ", "integral", "equation"
        ]
        if reasoningKeywords.contains(where: { low.contains($0) }) || low.count >= 420 {
            return .reasoning
        }

        return .general
    }

    static func recommendedEffort(
        for task: AutoTaskKind,
        prompt: String,
        strategy: AutoRoutingStrategy,
        autoReasoning: Bool
    ) -> String? {
        guard autoReasoning else { return nil }
        if task == .imageGen { return nil }
        let len = prompt.trimmingCharacters(in: .whitespacesAndNewlines).count
        switch strategy {
        case .fastest:
            return nil
        case .quality:
            return (task == .reasoning || task == .code) ? "high" : "medium"
        case .cheapest:
            return task == .reasoning ? "low" : nil
        case .smart, .pinnedOnly:
            switch task {
            case .reasoning:
                return len > 220 ? "high" : "medium"
            case .code:
                return len > 160 ? "medium" : "low"
            case .vision:
                return "low"
            case .general:
                return len > 320 ? "low" : nil
            case .imageGen:
                return nil
            }
        }
    }

    // MARK: - 2. Multi-Factor Model Planner

    static func plan(
        prompt: String,
        hasImages: Bool,
        personaId: String,
        config: AutoRouterConfig,
        router: ProviderRouter,
        liveModelsByProvider: [AetherProvider: [AetherModelInfo]],
        providerPings: [AetherProvider: ProviderPingResult],
        modelProbes: [String: ModelProbeResult],
        rubPerUsd: Double
    ) -> AutoRoutingPlan {
        let task = classifyTask(
            prompt: prompt,
            hasImages: hasImages,
            personaId: personaId,
            allowImageGen: config.autoImageRouting
        )
        let effort = recommendedEffort(
            for: task,
            prompt: prompt,
            strategy: config.strategy,
            autoReasoning: config.autoReasoningEffort
        )

        let readyProviders = AetherProvider.allCases.filter { router.isReady($0) }
        guard !readyProviders.isEmpty else {
            return AutoRoutingPlan(taskKind: task, candidates: [], recommendedEffort: effort, summaryLine: "Нет подключённых API")
        }

        let disabledSet = Set(config.disabledProviders)
        let enabledProviders = readyProviders.filter { !disabledSet.contains($0.rawValue) }
        let activeProviders = enabledProviders.isEmpty ? readyProviders : enabledProviders

        // Effective ordered provider priority
        var orderedProviders: [AetherProvider] = []
        for raw in config.providerPriority {
            if let p = AetherProvider(rawValue: raw), activeProviders.contains(p), !orderedProviders.contains(p) {
                orderedProviders.append(p)
            }
        }
        for p in activeProviders where !orderedProviders.contains(p) {
            orderedProviders.append(p)
        }
        var providerRank: [AetherProvider: Int] = [:]
        for (idx, p) in orderedProviders.enumerated() {
            providerRank[p] = idx
        }

        let preferredSet = Set(config.preferredModels)
        let excludedSet = Set(config.excludedModels)
        let pinnedTaskKey = config.taskPinnedModels[task.rawValue]
        let pinnedGeneralKey = config.taskPinnedModels[AutoTaskKind.general.rawValue]

        func scoreAll(strictBudget: Bool) -> [AutoCandidate] {
            var results: [AutoCandidate] = []
            for p in orderedProviders {
                let isSub2Sub = p.isSub2API && router.keyStore.sub2apiIsSubscription(for: p)
                let rawModels = (liveModelsByProvider[p]?.isEmpty == false)
                    ? liveModelsByProvider[p]!
                    : router.fallbackModels(for: p)
                let provPingMs = providerPings[p]?.ok == true ? providerPings[p]?.latencyMs : nil
                let pRank = providerRank[p] ?? 99

                for m in rawModels {
                    let key = AutoRouterConfig.modelKey(provider: p, modelId: m.id)
                    if excludedSet.contains(key) { continue }

                    // Capability filtering
                    if task == .imageGen {
                        if !m.isImageGeneration { continue }
                    } else {
                        if m.isImageGeneration { continue }
                        if task == .vision && !m.supportsVision { continue }
                    }

                    // Skip dead/404 models from auto-ping
                    let probe = modelProbes[key]
                    if config.skipUnavailableModels && probe?.isUnavailable == true {
                        continue
                    }

                    // Price calculation in RUB
                    let rates = AetherModelInfo.effectiveRatesPerMillion(
                        providerRaw: p.rawValue,
                        modelId: m.id,
                        info: m,
                        sub2apiSubscription: isSub2Sub
                    )
                    let outRubPerM = rates.output * rubPerUsd
                    let isFreeOrSub: Bool = {
                        if isSub2Sub { return true }
                        if task == .imageGen {
                            return AetherModelInfo.effectiveImagePriceUsd(providerRaw: p.rawValue, modelId: m.id, info: m, sub2apiSubscription: isSub2Sub) <= 0
                        }
                        return rates.input <= 0 && rates.output <= 0
                    }()

                    if strictBudget {
                        if config.freeAndSubscriptionOnly && !isFreeOrSub { continue }
                        if config.maxOutputPriceRubPerMillion > 0 && !isFreeOrSub && outRubPerM > config.maxOutputPriceRubPerMillion {
                            continue
                        }
                    }

                    let isPinnedForTask = (pinnedTaskKey == key)
                    let isPinnedGeneral = (task == .general && pinnedGeneralKey == key)
                    let isPreferred = preferredSet.contains(key)

                    if config.strategy == .pinnedOnly && !isPinnedForTask && !isPinnedGeneral && !isPreferred {
                        continue
                    }

                    let latencyMs = probe?.latencyMs ?? provPingMs
                    let low = (m.id + " " + m.name).lowercased()

                    var score: Double = 0
                    var tags: [String] = []

                    // 1. User pins & preferred models
                    if isPinnedForTask {
                        score += 600
                        tags.append("Закреплена")
                    } else if isPreferred {
                        score += 170
                        tags.append("Избранная")
                    }

                    // 2. Provider priority order
                    score += max(0.0, 55.0 - Double(pRank) * 9.0)

                    // 3. Verified alive bonus
                    if probe?.ok == true {
                        score += 18
                    }

                    // 4. Price & Subscription scoring
                    let priceScore: Double = {
                        if isFreeOrSub { return 80.0 }
                        if outRubPerM <= 40 { return 62.0 }
                        if outRubPerM <= 150 { return 46.0 }
                        if outRubPerM <= 500 { return 26.0 }
                        if outRubPerM <= 1500 { return 10.0 }
                        return -15.0
                    }()

                    // 5. Speed scoring (ping + fast model family)
                    let isFastModel = low.contains("flash") || low.contains("mini") || low.contains("haiku")
                        || low.contains("lite") || low.contains("instant") || low.contains("nano")
                        || low.contains("fast") || p == .groq || p == .cerebras
                    let pingBonus: Double = {
                        guard let ms = latencyMs else { return 12.0 }
                        if ms < 250 { return 42.0 }
                        if ms < 500 { return 30.0 }
                        if ms < 900 { return 18.0 }
                        return 4.0
                    }()
                    let speedScore = pingBonus + (isFastModel ? 34.0 : 0.0)

                    // 6. Task-specific quality scoring
                    let qualityScore = taskQualityScore(low: low, task: task, isReasoning: m.isReasoningCapable)

                    switch config.strategy {
                    case .smart:
                        score += qualityScore * 1.15 + speedScore * 0.65 + priceScore * (config.preferSubscriptionAndFree ? 0.95 : 0.45)
                        if task == .general && isFastModel { score += 18 }
                    case .cheapest:
                        score += priceScore * 2.4 + qualityScore * 0.5 + speedScore * 0.3
                        if isFreeOrSub { score += 110 }
                    case .fastest:
                        score += speedScore * 2.2 + qualityScore * 0.45 + (config.preferSubscriptionAndFree ? priceScore * 0.4 : 0)
                    case .quality:
                        score += qualityScore * 2.4 + (config.preferSubscriptionAndFree && isFreeOrSub ? 35 : 0) + pingBonus * 0.25
                    case .pinnedOnly:
                        score += qualityScore * 0.5 + speedScore * 0.3
                    }

                    if isFastModel && tags.isEmpty && (config.strategy == .fastest || task == .general) {
                        tags.append("Быстрая")
                    } else if qualityScore >= 75 && tags.isEmpty {
                        tags.append("Флагман")
                    }

                    results.append(AutoCandidate(
                        provider: p,
                        model: m,
                        score: score,
                        isFreeOrSub: isFreeOrSub,
                        outputPriceRubPerM: outRubPerM,
                        latencyMs: latencyMs,
                        tags: tags
                    ))
                }
            }
            return results.sorted { $0.score > $1.score }
        }

        var ranked = scoreAll(strictBudget: true)

        // Graceful fallback if strict filters (e.g. pinnedOnly with empty list or maxPrice too low) filtered everything out
        if ranked.isEmpty {
            var relaxed = config
            relaxed.freeAndSubscriptionOnly = false
            relaxed.maxOutputPriceRubPerMillion = 0
            if relaxed.strategy == .pinnedOnly { relaxed.strategy = .smart }
            // Re-score with relaxed constraints if needed
            if relaxed != config {
                return plan(
                    prompt: prompt,
                    hasImages: hasImages,
                    personaId: personaId,
                    config: relaxed,
                    router: router,
                    liveModelsByProvider: liveModelsByProvider,
                    providerPings: providerPings,
                    modelProbes: modelProbes,
                    rubPerUsd: rubPerUsd
                )
            }
        }

        // Deduplicate by (provider, model.id) and keep top N candidates (diversified across providers for fallback!)
        let limit = config.enableFallback ? max(1, min(config.maxFallbackAttempts, 6)) : 1
        var selected: [AutoCandidate] = []
        var seenIds: Set<String> = []
        if let best = ranked.first {
            selected.append(best)
            seenIds.insert(best.id)
        }
        // Prefer diverse providers for fallback attempts #2..N, then fill remaining slots by score
        for cand in ranked where selected.count < limit {
            if !seenIds.contains(cand.id) && !selected.contains(where: { $0.provider == cand.provider }) {
                selected.append(cand)
                seenIds.insert(cand.id)
            }
        }
        for cand in ranked where selected.count < limit {
            if !seenIds.contains(cand.id) {
                selected.append(cand)
                seenIds.insert(cand.id)
            }
        }

        let summary: String = {
            guard let top = selected.first else { return "Auto: нет подходящей модели" }
            let effStr = effort.map { " · 🧠 \($0)" } ?? ""
            return "Auto [\(task.title)] → \(top.shortModelName) (\(top.badgeSummary)\(effStr))"
        }()

        return AutoRoutingPlan(
            taskKind: task,
            candidates: selected,
            recommendedEffort: effort,
            summaryLine: summary
        )
    }

    private static func taskQualityScore(low: String, task: AutoTaskKind, isReasoning: Bool) -> Double {
        switch task {
        case .imageGen:
            if low.contains("nano-banana") || low.contains("nanobanana") { return 95 }
            if low.contains("gpt-image") || low.contains("imagen-4") || low.contains("flux-pro") { return 90 }
            if low.contains("gemini") && low.contains("image") { return 86 }
            return 72

        case .code:
            if low.contains("claude") && (low.contains("sonnet") || low.contains("opus")) { return 96 }
            if low.contains("codex") || low.contains("gpt-6") || low.contains("gpt-5") { return 92 }
            if low.contains("deepseek-v4") || low.contains("deepseek-r1") || low.contains("deepseek-v3") { return 88 }
            if low.contains("qwen") && low.contains("coder") { return 86 }
            if low.contains("gemini") && (low.contains("pro") || low.contains("carbon") || low.contains("argon")) { return 84 }
            if low.contains("gpt-4.1") || low.contains("gpt-4o") || low.contains("o3") { return 80 }
            return isReasoning ? 70 : 56

        case .reasoning:
            if low.contains("o3") || low.contains("o4") || low.contains("opus") || low.contains("gpt-6") || low.contains("gpt-5") { return 95 }
            if low.contains("deepseek-r1") || low.contains("deepseek-v4") || low.contains("carbon") || low.contains("argon") { return 92 }
            if low.contains("sonnet") || low.contains("gemini-2.5-pro") || low.contains("gemini-3") || low.contains("grok-4") { return 86 }
            return isReasoning ? 78 : 50

        case .vision:
            if low.contains("gpt-6") || low.contains("gpt-5") || low.contains("gpt-4o") || low.contains("sonnet") { return 92 }
            if low.contains("gemini") || low.contains("neon") || low.contains("carbon") || low.contains("hydrogen") { return 88 }
            if low.contains("-vl") || low.contains("vision") || low.contains("pixtral") { return 78 }
            return 64

        case .general:
            if low.contains("flash") || low.contains("mini") || low.contains("haiku") || low.contains("hydrogen") || low.contains("neon") { return 82 }
            if low.contains("gpt-6") || low.contains("gpt-5") || low.contains("sonnet") || low.contains("deepseek-v4") { return 84 }
            if low.contains("gpt-4o") || low.contains("gemini") { return 78 }
            return 64
        }
    }
}
