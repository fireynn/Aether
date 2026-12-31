import SwiftUI

// MARK: - Detailed Aether Auto-Router Settings Sheet

struct AutoRouterSettingsSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var netHealth: NetworkHealthMonitor
    @Environment(\.dismiss) private var dismiss

    @State private var pickingModelMode: ModelPickDestination? = nil
    @State private var testPrompt: String = "Напиши парсер новостей на Python"

    enum ModelPickDestination: Identifiable {
        case taskPin(AutoTaskKind)
        case addPreferred
        case addExcluded

        var id: String {
            switch self {
            case .taskPin(let t): return "task_\(t.rawValue)"
            case .addPreferred: return "preferred"
            case .addExcluded: return "excluded"
            }
        }

        var title: String {
            switch self {
            case .taskPin(let t): return "Модель для: \(t.title)"
            case .addPreferred: return "Добавить любимую модель"
            case .addExcluded: return "Исключить модель из Auto"
            }
        }
    }

    private var readyProviders: [AetherProvider] {
        chatStore.readyProviders(using: gateway.router)
    }

    private var orderedReadyProviders: [AetherProvider] {
        let ready = readyProviders
        var ordered: [AetherProvider] = []
        for raw in chatStore.preferences.autoRouter.providerPriority {
            if let p = AetherProvider(rawValue: raw), ready.contains(p), !ordered.contains(p) {
                ordered.append(p)
            }
        }
        for p in ready where !ordered.contains(p) {
            ordered.append(p)
        }
        return ordered
    }

    var body: some View {
        NavigationStack {
            Form {
                strategySection
                budgetAndBehaviorSection
                providersPrioritySection
                taskModelsSection
                preferredAndExcludedSection
                liveDryRunTestSection
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Настройка Aether Auto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Сброс") {
                        chatStore.preferences.autoRouter = AutoRouterConfig()
                        chatStore.savePreferences()
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        chatStore.savePreferences()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(item: $pickingModelMode) { dest in
                AutoModelSelectSheet(
                    destination: dest,
                    gateway: gateway,
                    chatStore: chatStore,
                    netHealth: netHealth,
                    onSelect: { provider, modelId in
                        handlePickedModel(dest: dest, provider: provider, modelId: modelId)
                    },
                    onClearPin: {
                        if case .taskPin(let t) = dest {
                            chatStore.preferences.autoRouter.taskPinnedModels.removeValue(forKey: t.rawValue)
                            chatStore.savePreferences()
                        }
                    }
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Section 1: Strategy

    @ViewBuilder
    private var strategySection: some View {
        Section(
            header: Text("Стратегия выбора модели"),
            footer: Text(chatStore.preferences.autoRouter.strategy.descriptionText)
        ) {
            Picker("Приоритет", selection: $chatStore.preferences.autoRouter.strategy) {
                ForEach(AutoRoutingStrategy.allCases) { s in
                    Text(s.label).tag(s)
                }
            }
            .onChange(of: chatStore.preferences.autoRouter.strategy) { _ in
                chatStore.savePreferences()
            }
        }
    }

    // MARK: - Section 2: Budget, Speed & Fallback Behavior

    @ViewBuilder
    private var budgetAndBehaviorSection: some View {
        Section(
            header: Text("Цена, скорость и поведение"),
            footer: Text("Если включить «Только 0 ₽», Auto будет выбирать только подписку sub2api и бесплатные модели, не тратя баланс.")
        ) {
            Toggle("Только 0 ₽ (подписка и бесплатные)", isOn: $chatStore.preferences.autoRouter.freeAndSubscriptionOnly)
                .onChange(of: chatStore.preferences.autoRouter.freeAndSubscriptionOnly) { _ in chatStore.savePreferences() }

            if !chatStore.preferences.autoRouter.freeAndSubscriptionOnly {
                Toggle("Отдавать приоритет подписке / 0 ₽", isOn: $chatStore.preferences.autoRouter.preferSubscriptionAndFree)
                    .onChange(of: chatStore.preferences.autoRouter.preferSubscriptionAndFree) { _ in chatStore.savePreferences() }

                VStack(alignment: .leading, spacing: 4) {
                    let cap = chatStore.preferences.autoRouter.maxOutputPriceRubPerMillion
                    HStack {
                        Text("Макс. цена за 1M вых. ток.")
                            .font(.subheadline)
                        Spacer()
                        Text(cap <= 0 ? "Без лимита" : "до \(Int(cap)) ₽")
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .foregroundColor(cap <= 0 ? .secondary : Color(red: 0.14, green: 0.88, blue: 0.44))
                    }
                    Slider(value: $chatStore.preferences.autoRouter.maxOutputPriceRubPerMillion, in: 0...2000, step: 50)
                        .onChange(of: chatStore.preferences.autoRouter.maxOutputPriceRubPerMillion) { _ in chatStore.savePreferences() }
                }
            }

            Toggle("Авто-уровень рассуждений (Low/Med/High)", isOn: $chatStore.preferences.autoRouter.autoReasoningEffort)
                .onChange(of: chatStore.preferences.autoRouter.autoReasoningEffort) { _ in chatStore.savePreferences() }

            Toggle("Авто-рисование картинок («нарисуй…»)", isOn: $chatStore.preferences.autoRouter.autoImageRouting)
                .onChange(of: chatStore.preferences.autoRouter.autoImageRouting) { _ in chatStore.savePreferences() }

            Toggle("Пропускать недоступные (404) модели", isOn: $chatStore.preferences.autoRouter.skipUnavailableModels)
                .onChange(of: chatStore.preferences.autoRouter.skipUnavailableModels) { _ in chatStore.savePreferences() }

            Toggle("Показывать причину выбора в «Шагах»", isOn: $chatStore.preferences.autoRouter.showRoutingReason)
                .onChange(of: chatStore.preferences.autoRouter.showRoutingReason) { _ in chatStore.savePreferences() }

            Toggle("Авто-фолбэк при ошибке / 429 / 502", isOn: $chatStore.preferences.autoRouter.enableFallback)
                .onChange(of: chatStore.preferences.autoRouter.enableFallback) { _ in chatStore.savePreferences() }

            if chatStore.preferences.autoRouter.enableFallback {
                Stepper(
                    value: $chatStore.preferences.autoRouter.maxFallbackAttempts,
                    in: 1...5
                ) {
                    HStack {
                        Text("Макс. попыток фолбэка")
                        Spacer()
                        Text("\(chatStore.preferences.autoRouter.maxFallbackAttempts)")
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .foregroundColor(.secondary)
                    }
                }
                .onChange(of: chatStore.preferences.autoRouter.maxFallbackAttempts) { _ in chatStore.savePreferences() }
            }
        }
    }

    // MARK: - Section 3: Preferred Providers Order

    @ViewBuilder
    private var providersPrioritySection: some View {
        let ordered = orderedReadyProviders
        Section(
            header: Text("Предпочтительные провайдеры (порядок)"),
            footer: Text("Стрелками ↑/↓ задайте приоритет провайдеров. Выключенные провайдеры не участвуют в Aether Auto.")
        ) {
            if ordered.isEmpty {
                Text("Сначала подключите хотя бы один API-ключ в Настройки → Сеть.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(Array(ordered.enumerated()), id: \.element.rawValue) { idx, p in
                    providerPriorityRow(provider: p, index: idx, total: ordered.count)
                }
            }
        }
    }

    @ViewBuilder
    private func providerPriorityRow(provider p: AetherProvider, index idx: Int, total: Int) -> some View {
        let isEnabled = !chatStore.preferences.autoRouter.disabledProviders.contains(p.rawValue)
        let ping = netHealth.providerPings[p]
        let isSub = p.isSub2API && gateway.keyStore.sub2apiIsSubscription(for: p)

        HStack(spacing: 8) {
            Text("#\(idx + 1)")
                .font(.system(.caption2, design: .monospaced).weight(.bold))
                .foregroundColor(isEnabled ? Color(red: 0.14, green: 0.88, blue: 0.44) : .secondary)
                .frame(width: 22, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(p.displayName)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(isEnabled ? .white : .secondary)
                    if isSub {
                        Text("0 ₽")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color(red: 0.14, green: 0.88, blue: 0.44).opacity(0.16))
                            .clipShape(Capsule())
                    }
                }
                if let ping = ping {
                    Text(ping.shortLabel)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(ping.ok ? .green : .red)
                }
            }

            Spacer()

            Button {
                moveProvider(p, delta: -1)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(idx > 0 ? .white : .secondary.opacity(0.35))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Circle())
            }
            .buttonStyle(.borderless)
            .disabled(idx == 0)

            Button {
                moveProvider(p, delta: 1)
            } label: {
                Image(systemName: "arrow.down")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(idx < total - 1 ? .white : .secondary.opacity(0.35))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Circle())
            }
            .buttonStyle(.borderless)
            .disabled(idx >= total - 1)

            Toggle("", isOn: Binding(
                get: { isEnabled },
                set: { on in
                    var disabled = chatStore.preferences.autoRouter.disabledProviders
                    if on {
                        disabled.removeAll(where: { $0 == p.rawValue })
                    } else if !disabled.contains(p.rawValue) {
                        disabled.append(p.rawValue)
                    }
                    chatStore.preferences.autoRouter.disabledProviders = disabled
                    chatStore.savePreferences()
                }
            ))
            .labelsHidden()
        }
        .padding(.vertical, 2)
    }

    // MARK: - Section 4: Per-Task Preferred Models

    @ViewBuilder
    private var taskModelsSection: some View {
        Section(
            header: Text("Модели по типам задач"),
            footer: Text("Можно закрепить конкретную модель для любого типа задач или оставить «Авто» — тогда роутер подберёт лучшую сам.")
        ) {
            ForEach(AutoTaskKind.allCases) { task in
                let pinnedKey = chatStore.preferences.autoRouter.taskPinnedModels[task.rawValue]
                Button {
                    pickingModelMode = .taskPin(task)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: task.icon)
                            .font(.subheadline)
                            .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(task.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.white)
                            Text(displayLabel(forModelKey: pinnedKey) ?? "Авто (подберёт роутер)")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(pinnedKey != nil ? Color(red: 0.46, green: 0.94, blue: 0.64) : .secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Section 5: Preferred & Excluded Models

    @ViewBuilder
    private var preferredAndExcludedSection: some View {
        Section(
            header: Text("Любимые модели для Auto"),
            footer: Text("Получают высокий приоритет при выборе. В стратегии «Только мой список» Auto выбирает строго из них и закреплённых по задачам.")
        ) {
            ForEach(chatStore.preferences.autoRouter.preferredModels, id: \.self) { key in
                HStack {
                    Text(displayLabel(forModelKey: key) ?? key)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    Button(role: .destructive) {
                        chatStore.preferences.autoRouter.preferredModels.removeAll(where: { $0 == key })
                        chatStore.savePreferences()
                    } label: {
                        Image(systemName: "trash").font(.caption2)
                    }
                    .buttonStyle(.borderless)
                }
            }
            Button {
                pickingModelMode = .addPreferred
            } label: {
                Label("Добавить любимую модель", systemImage: "star.fill")
                    .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
            }
        }

        Section(header: Text("Чёрный список моделей (исключить)")) {
            ForEach(chatStore.preferences.autoRouter.excludedModels, id: \.self) { key in
                HStack {
                    Text(displayLabel(forModelKey: key) ?? key)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.red.opacity(0.9))
                        .lineLimit(1)
                    Spacer()
                    Button(role: .destructive) {
                        chatStore.preferences.autoRouter.excludedModels.removeAll(where: { $0 == key })
                        chatStore.savePreferences()
                    } label: {
                        Image(systemName: "xmark.circle").font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
            }
            Button {
                pickingModelMode = .addExcluded
            } label: {
                Label("Исключить модель из Auto", systemImage: "nosign")
                    .foregroundColor(.orange)
            }
        }
    }

    // MARK: - Section 6: Zero-Cost Live Routing Dry-Run Tester

    @ViewBuilder
    private var liveDryRunTestSection: some View {
        let previewPlan = AutoRouterEngine.plan(
            prompt: testPrompt,
            hasImages: false,
            personaId: "universal",
            config: chatStore.preferences.autoRouter,
            router: gateway.router,
            liveModelsByProvider: chatStore.liveModelsByProvider,
            providerPings: netHealth.providerPings,
            modelProbes: netHealth.modelProbes,
            rubPerUsd: chatStore.preferences.rubPerUsd
        )

        Section(
            header: Text("Проверка маршрутизации (0 ₽, без API)"),
            footer: Text("Мгновенно показывает, какую модель и резерв выберет Aether Auto для любого промпта с вашими текущими настройками.")
        ) {
            TextField("Введите тестовый запрос…", text: $testPrompt)
                .font(.caption)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    presetBtn("Привет", prompt: "Привет, как дела?")
                    presetBtn("Код", prompt: "Напиши парсер на Python")
                    presetBtn("Логика", prompt: "Докажи теорему и реши интеграл")
                    presetBtn("Картинка", prompt: "Нарисуй неонового кота")
                }
            }

            HStack {
                Text("Определён тип:")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Label(previewPlan.taskKind.title, systemImage: previewPlan.taskKind.icon)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
            }

            if let eff = previewPlan.recommendedEffort {
                HStack {
                    Text("Уровень рассуждений:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(eff)
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundColor(.white)
                }
            }

            if previewPlan.candidates.isEmpty {
                Text("Нет доступных кандидатов (проверьте API-ключи).")
                    .font(.caption2)
                    .foregroundColor(.orange)
            } else {
                ForEach(Array(previewPlan.candidates.prefix(3).enumerated()), id: \.element.id) { idx, cand in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(idx == 0 ? "★ #1" : "Резерв #\(idx + 1)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(idx == 0 ? Color(red: 0.14, green: 0.88, blue: 0.44) : .secondary)
                            Text(cand.shortModelName)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Spacer()
                        }
                        Text(cand.badgeSummary)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func presetBtn(_ title: String, prompt: String) -> some View {
        Button(title) {
            testPrompt = prompt
        }
        .font(.caption2.weight(.semibold))
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08))
        .clipShape(Capsule())
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func moveProvider(_ provider: AetherProvider, delta: Int) {
        var list = orderedReadyProviders.map(\.rawValue)
        guard let idx = list.firstIndex(of: provider.rawValue) else { return }
        let target = idx + delta
        guard target >= 0 && target < list.count else { return }
        list.swapAt(idx, target)
        chatStore.preferences.autoRouter.providerPriority = list
        chatStore.savePreferences()
    }

    private func displayLabel(forModelKey key: String?) -> String? {
        guard let key = key, let (p, mId) = AutoRouterConfig.splitModelKey(key) else { return nil }
        let short = mId.split(separator: "/").last.map(String.init) ?? mId
        return "\(p.displayName) · \(short)"
    }

    private func handlePickedModel(dest: ModelPickDestination, provider: AetherProvider, modelId: String) {
        let key = AutoRouterConfig.modelKey(provider: provider, modelId: modelId)
        switch dest {
        case .taskPin(let task):
            chatStore.preferences.autoRouter.taskPinnedModels[task.rawValue] = key
        case .addPreferred:
            if !chatStore.preferences.autoRouter.preferredModels.contains(key) {
                chatStore.preferences.autoRouter.preferredModels.append(key)
            }
            chatStore.preferences.autoRouter.excludedModels.removeAll(where: { $0 == key })
        case .addExcluded:
            if !chatStore.preferences.autoRouter.excludedModels.contains(key) {
                chatStore.preferences.autoRouter.excludedModels.append(key)
            }
            chatStore.preferences.autoRouter.preferredModels.removeAll(where: { $0 == key })
        }
        chatStore.savePreferences()
    }
}

// MARK: - Searchable Model Picker for Auto Rules

private struct AutoModelSelectSheet: View {
    let destination: AutoRouterSettingsSheet.ModelPickDestination
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var netHealth: NetworkHealthMonitor
    let onSelect: (AetherProvider, String) -> Void
    let onClearPin: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""

    private struct AutoModelEntry: Identifiable {
        let id: String
        let provider: AetherProvider
        let model: AetherModelInfo
    }

    private var entries: [AutoModelEntry] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let ready = chatStore.readyProviders(using: gateway.router)
        var list: [AutoModelEntry] = []
        for p in ready {
            let models = chatStore.models(for: p, router: gateway.router)
            for m in models {
                // Show ONLY working models across all lists
                if netHealth.isMarkedUnavailable(provider: p, modelId: m.id) { continue }
                if case .taskPin(let task) = destination {
                    if task == .imageGen && !m.isImageGeneration { continue }
                    if task != .imageGen && m.isImageGeneration { continue }
                    if task == .vision && !m.supportsVision { continue }
                }
                if !q.isEmpty {
                    let hay = "\(p.displayName) \(m.id) \(m.name)".lowercased()
                    if !hay.contains(q) { continue }
                }
                list.append(AutoModelEntry(id: "\(p.rawValue)::\(m.id)", provider: p, model: m))
            }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            List {
                if case .taskPin = destination {
                    Section {
                        Button {
                            onClearPin()
                            dismiss()
                        } label: {
                            Label("Авто (подберёт роутер сам)", systemImage: "sparkles")
                                .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
                        }
                    }
                }

                Section("Рабочие модели (\(entries.count))") {
                    ForEach(entries.prefix(120)) { item in
                        Button {
                            onSelect(item.provider, item.model.id)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.model.name.isEmpty ? item.model.id : item.model.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text("\(item.provider.displayName) · \(item.model.id)")
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                let isSub = item.provider.isSub2API && gateway.keyStore.sub2apiIsSubscription(for: item.provider)
                                let badge = AetherModelInfo.formatRatesBadgeRub(
                                    providerRaw: item.provider.rawValue,
                                    modelId: item.model.id,
                                    info: item.model,
                                    rubPerUsd: chatStore.preferences.rubPerUsd,
                                    sub2apiSubscription: isSub
                                )
                                Text(badge.badge)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(badge.isFree ? Color(red: 0.14, green: 0.88, blue: 0.44) : .secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Поиск модели или провайдера")
            .navigationTitle(destination.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
