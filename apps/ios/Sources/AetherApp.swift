import PhotosUI
import SwiftUI
import UIKit
import WebKit

private enum AetherPalette {
    static let chrome = Color(red: 0.035, green: 0.035, blue: 0.043)
    static let root = Color(red: 0.047, green: 0.047, blue: 0.059)
    static let panel = Color(red: 0.078, green: 0.078, blue: 0.094)
    static let elevated = Color(red: 0.110, green: 0.110, blue: 0.133)
    static let border = Color.white.opacity(0.09)
    static let borderStrong = Color.white.opacity(0.18)
    static let muted = Color(red: 0.54, green: 0.54, blue: 0.60)
}

@main
struct AetherApp: App {
    var body: some Scene {
        WindowGroup {
            AetherRootView()
                .preferredColorScheme(.dark)
        }
    }
}

struct AetherRootView: View {
    @StateObject private var gateway = LocalGatewayServer()
    @StateObject private var chatStore = MobileChatStore()
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: Int = 0
    @State private var pocketMode = false

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                MobileChatTabView(
                    gateway: gateway,
                    chatStore: chatStore,
                    onOpenSettingsTab: { selectedTab = 2 },
                    onOpenAccountsTab: { selectedTab = 1 }
                )
                .tabItem {
                    Label("Чат", systemImage: "bubble.left.and.bubble.right.fill")
                }
                .tag(0)

                MobileWebChatsTabView()
                    .tabItem {
                        Label("Аккаунты", systemImage: "globe")
                    }
                    .tag(1)

                MobileSettingsAndGatewayTabView(
                    gateway: gateway,
                    keeper: gateway.backgroundKeeper,
                    chatStore: chatStore,
                    pocketMode: $pocketMode
                )
                .tabItem {
                    Label("Настройки", systemImage: "slider.horizontal.3")
                }
                .tag(2)
            }
            .tint(.white)

            if pocketMode {
                OLEDPocketOverlay(gateway: gateway, isPresented: $pocketMode)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            gateway.requestLocalNetworkAccess()
            gateway.start()
            chatStore.syncDefaultSelection(router: gateway.router)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: gateway.keysRevision) { _ in
            chatStore.syncDefaultSelection(router: gateway.router)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = true
                gateway.refreshIPs()
                if !gateway.isRunning {
                    gateway.requestLocalNetworkAccess()
                    gateway.start()
                }
            }
        }
    }
}

// MARK: - OLED Pocket Shield Mode

struct OLEDPocketOverlay: View {
    @ObservedObject var gateway: LocalGatewayServer
    @Binding var isPresented: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Circle()
                    .fill(gateway.isRunning ? Color.green.opacity(0.6) : Color.red.opacity(0.6))
                    .frame(width: 9, height: 9)
                Text("Aether · OLED Карман")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white.opacity(0.35))
                Text("API :8080 · Proxy :8081 · Туннелей: \(gateway.activeProxyTunnels)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.white.opacity(0.26))
                Text("Двойное нажатие для выхода")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.2))
                    .padding(.top, 20)
            }
        }
        .onTapGesture(count: 2) {
            isPresented = false
        }
    }
}

// MARK: - TAB 1 (MAIN SCREEN): Flagship Chatbot with Multi-Chat, Available Models & PhotosPicker

struct MobileChatTabView: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    let onOpenSettingsTab: () -> Void
    let onOpenAccountsTab: () -> Void

    @State private var inputText = ""
    @State private var showChatsSheet = false
    @State private var showModelSheet = false
    @State private var showKeysSheet = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var pendingImageData: Data?

    private let starterPrompts: [(String, String, String)] = [
        ("Объясни сложное просто", "lightbulb", "Объясни простыми словами с примерами: "),
        ("Напиши и проверь код", "chevron.left.forwardslash.chevron.right", "Напиши чистый код на Python/TypeScript для задачи: "),
        ("Разбери фото задачи", "camera.viewfinder", "Посмотри на прикреплённое фото и подробно реши задачу."),
        ("Сделай краткий итог", "text.alignleft", "Сделай чёткий структурированный конспект по тексту: ")
    ]

    var body: some View {
        let conv = chatStore.activeConversation
        let ready = chatStore.readyProviders(using: gateway.router)

        VStack(spacing: 0) {
            topHeaderBar(conv: conv, ready: ready)

            Divider().background(AetherPalette.border)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if let messages = conv?.messages, !messages.isEmpty {
                            ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                                let isLastAssistant = msg.role == "assistant" && idx == messages.count - 1 && !chatStore.isStreaming
                                MobileMessageRow(
                                    message: msg,
                                    isStreaming: chatStore.isStreaming && idx == messages.count - 1 && msg.role == "assistant",
                                    canRegenerate: isLastAssistant,
                                    onRegenerate: { chatStore.regenerateLast(router: gateway.router) }
                                )
                                .id(msg.id)
                            }
                        } else {
                            emptyChatHero(readyCount: ready.count, conv: conv)
                        }
                        Color.clear.frame(height: 6).id("chat_bottom")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }
                .onChange(of: conv?.messages.last?.content ?? "") { _ in
                    if chatStore.preferences.autoScroll {
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo("chat_bottom", anchor: .bottom)
                        }
                    }
                }
            }

            Divider().background(AetherPalette.border)

            composerDock(conv: conv, ready: ready)
        }
        .background(AetherPalette.root.ignoresSafeArea())
        .sheet(isPresented: $showChatsSheet) {
            MobileChatsSheet(chatStore: chatStore, router: gateway.router)
        }
        .sheet(isPresented: $showModelSheet) {
            MobileModelPickerSheet(
                gateway: gateway,
                chatStore: chatStore,
                onOpenKeys: {
                    showModelSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showKeysSheet = true
                    }
                },
                onOpenAccounts: {
                    showModelSheet = false
                    onOpenAccountsTab()
                }
            )
        }
        .sheet(isPresented: $showKeysSheet) {
            KeychainKeysSheet(gateway: gateway)
        }
        .onChange(of: selectedPhotoItem) { item in
            guard let item = item else { return }
            Task {
                if let rawData = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: rawData),
                   let jpeg = img.jpegData(compressionQuality: 0.72) {
                    DispatchQueue.main.async {
                        pendingImageData = jpeg
                    }
                }
            }
        }
    }

    private func topHeaderBar(conv: MobileConversation?, ready: [AetherProvider]) -> some View {
        HStack(spacing: 8) {
            Button {
                showChatsSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 14, weight: .semibold))
                    Text("\(chatStore.conversations.count)")
                        .font(.system(.caption2, design: .monospaced).weight(.semibold))
                        .foregroundColor(AetherPalette.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(AetherPalette.panel)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherPalette.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Spacer(minLength: 4)

            Button {
                showModelSheet = true
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(ready.isEmpty ? Color.gray : Color.green)
                        .frame(width: 6, height: 6)
                    Text(activeModelLabel(conv: conv, ready: ready))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(AetherPalette.muted)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(AetherPalette.panel)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherPalette.borderStrong, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Spacer(minLength: 4)

            Button {
                chatStore.createNewChat(router: gateway.router)
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(AetherPalette.panel)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherPalette.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Menu {
                Section("Персона чата") {
                    ForEach(MobilePersona.all) { persona in
                        Button {
                            chatStore.updateActivePersona(persona.id)
                        } label: {
                            Label(
                                persona.name,
                                systemImage: conv?.personaId == persona.id ? "checkmark" : persona.icon
                            )
                        }
                    }
                }
                if let conv = conv, !conv.messages.isEmpty {
                    ShareLink(item: chatStore.exportActiveMarkdown()) {
                        Label("Поделиться чатом", systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) {
                        chatStore.clearActiveMessages()
                    } label: {
                        Label("Очистить сообщения", systemImage: "trash")
                    }
                }
                Button {
                    onOpenSettingsTab()
                } label: {
                    Label("Все настройки и Шлюз", systemImage: "slider.horizontal.3")
                }
                Button {
                    showKeysSheet = true
                } label: {
                    Label("Подключить API-ключи", systemImage: "key")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(AetherPalette.panel)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherPalette.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(AetherPalette.chrome)
    }

    private func emptyChatHero(readyCount: Int, conv: MobileConversation?) -> some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(AetherPalette.panel)
                    .frame(width: 54, height: 54)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(AetherPalette.borderStrong, lineWidth: 1))
                Circle()
                    .stroke(Color.white.opacity(0.85), lineWidth: 2)
                    .frame(width: 24, height: 24)
                Circle()
                    .fill(Color.white)
                    .frame(width: 8, height: 8)
            }
            .padding(.top, 26)

            VStack(spacing: 5) {
                Text("Aether")
                    .font(.title2.weight(.bold))
                Text("Ваш личный AI-чат на iPhone. Только ваши подключённые модели, фото-распознавание и история чатов.")
                    .font(.caption)
                    .foregroundColor(AetherPalette.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }

            // Persona quick strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(MobilePersona.all) { persona in
                        let active = (conv?.personaId ?? "universal") == persona.id
                        Button {
                            chatStore.updateActivePersona(persona.id)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: persona.icon)
                                    .font(.caption2)
                                Text(persona.name)
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(active ? Color.white : AetherPalette.panel)
                            .foregroundColor(active ? .black : .white.opacity(0.8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherPalette.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(.horizontal, 2)
            }

            if readyCount == 0 {
                VStack(spacing: 10) {
                    Text("Нет подключённых API-моделей")
                        .font(.subheadline.weight(.semibold))
                    Text("Добавьте хотя бы один API-ключ или откройте вкладку «Аккаунты» для работы через Google / ChatGPT / Claude.")
                        .font(.caption)
                        .foregroundColor(AetherPalette.muted)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 8) {
                        Button {
                            showKeysSheet = true
                        } label: {
                            Text("Добавить API-ключ")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.white)
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        Button {
                            onOpenAccountsTab()
                        } label: {
                            Text("Веб-аккаунты")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(AetherPalette.elevated)
                                .foregroundColor(.white)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherPalette.borderStrong, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(14)
                .background(AetherPalette.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherPalette.borderStrong, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(starterPrompts, id: \.0) { title, icon, prefix in
                        Button {
                            inputText = prefix
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: icon)
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.85))
                                Text(title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(11)
                            .background(AetherPalette.panel)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(AetherPalette.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func composerDock(conv: MobileConversation?, ready: [AetherProvider]) -> some View {
        VStack(spacing: 8) {
            if let data = pendingImageData, let uiImg = UIImage(data: data) {
                HStack {
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherPalette.borderStrong, lineWidth: 1))
                        Button {
                            pendingImageData = nil
                            selectedPhotoItem = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundColor(.white)
                                .background(Color.black.clipShape(Circle()))
                        }
                        .offset(x: 4, y: -4)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }

            HStack(alignment: .bottom, spacing: 8) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 36, height: 36)
                        .background(AetherPalette.panel)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(AetherPalette.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                TextField("Сообщение или задача...", text: $inputText, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.callout)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(AetherPalette.panel)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AetherPalette.borderStrong, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                if chatStore.isStreaming {
                    Button {
                        chatStore.stopStreaming()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Color.red.opacity(0.85))
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                } else {
                    let canSend = !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pendingImageData != nil
                    Button {
                        let txt = inputText
                        let imgB64 = pendingImageData?.base64EncodedString()
                        inputText = ""
                        pendingImageData = nil
                        selectedPhotoItem = nil
                        chatStore.send(
                            prompt: txt,
                            imageBase64: imgB64,
                            imageMimeType: imgB64 != nil ? "image/jpeg" : nil,
                            router: gateway.router
                        )
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(canSend ? Color.white : AetherPalette.elevated)
                            .foregroundColor(canSend ? .black : AetherPalette.muted)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .disabled(!canSend)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(AetherPalette.chrome)
    }

    private func activeModelLabel(conv: MobileConversation?, ready: [AetherProvider]) -> String {
        if ready.isEmpty { return "Подключить модель" }
        guard let conv = conv else { return "Выбрать модель" }
        if conv.provider == "auto" {
            return ready.count >= 2 ? "Auto (\(ready.count) API)" : (ready.first?.displayName ?? "Выбрать")
        }
        let pName = AetherProvider(rawValue: conv.provider)?.displayName ?? conv.provider
        if conv.model.isEmpty { return pName }
        let short = conv.model.split(separator: "/").last.map(String.init) ?? conv.model
        return short.count > 22 ? String(short.prefix(22)) + "…" : short
    }
}

// MARK: - Message Row (Markdown + Collapsible Thinking + Copy/Regenerate)

struct MobileMessageRow: View {
    let message: MobileChatMessage
    let isStreaming: Bool
    let canRegenerate: Bool
    let onRegenerate: () -> Void

    @State private var thinkingExpanded = false
    @State private var copied = false

    var body: some View {
        if message.role == "user" {
            HStack {
                Spacer(minLength: 44)
                VStack(alignment: .trailing, spacing: 6) {
                    if let b64 = message.imageBase64,
                       let data = Data(base64Encoded: b64),
                       let uiImg = UIImage(data: data) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 220, maxHeight: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    if !message.content.isEmpty {
                        Text(message.content)
                            .font(.callout)
                            .foregroundColor(.white)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(AetherPalette.elevated)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(AetherPalette.borderStrong, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Aether")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                    if let model = message.model, !model.isEmpty {
                        Text(model.split(separator: "/").last.map(String.init) ?? model)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(AetherPalette.muted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AetherPalette.panel)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    if isStreaming {
                        ProgressView()
                            .scaleEffect(0.65)
                    }
                }

                if let r = message.reasoning, !r.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                thinkingExpanded.toggle()
                            }
                        } label: {
                            HStack {
                                Label("Размышления (\(r.count) симв.)", systemImage: "sparkles")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(.white.opacity(0.78))
                                Spacer()
                                Image(systemName: thinkingExpanded ? "chevron.down" : "chevron.right")
                                    .font(.caption2)
                                    .foregroundColor(AetherPalette.muted)
                            }
                        }
                        if thinkingExpanded {
                            Text(r)
                                .font(.caption)
                                .foregroundColor(AetherPalette.muted)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(10)
                    .background(AetherPalette.panel)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(AetherPalette.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                renderedMarkdownText(message.content.isEmpty ? "Думаю..." : message.content)
                    .font(.callout)
                    .foregroundColor(message.content.isEmpty ? AetherPalette.muted : .white.opacity(0.95))
                    .textSelection(.enabled)

                if !isStreaming && !message.content.isEmpty {
                    HStack(spacing: 14) {
                        Button {
                            UIPasteboard.general.string = message.content
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                        } label: {
                            Label(copied ? "Скопировано" : "Копировать", systemImage: copied ? "checkmark" : "doc.on.doc")
                                .font(.caption2)
                                .foregroundColor(copied ? .green : AetherPalette.muted)
                        }

                        if canRegenerate {
                            Button {
                                onRegenerate()
                            } label: {
                                Label("Повторить", systemImage: "arrow.clockwise")
                                    .font(.caption2)
                                    .foregroundColor(AetherPalette.muted)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(AetherPalette.panel.opacity(0.65))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherPalette.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private func renderedMarkdownText(_ raw: String) -> some View {
        if let attr = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attr)
        } else {
            Text(raw)
        }
    }
}

// MARK: - Multi-Chat Selector Sheet

struct MobileChatsSheet: View {
    @ObservedObject var chatStore: MobileChatStore
    let router: ProviderRouter
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var renamingConv: MobileConversation?
    @State private var renameDraft = ""

    private var filtered: [MobileConversation] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = chatStore.sortedConversations
        guard !q.isEmpty else { return list }
        return list.filter {
            $0.title.lowercased().contains(q) ||
            $0.messages.contains(where: { $0.content.lowercased().contains(q) })
        }
    }

    var body: some View {
        NavigationStack {
            List {
                let pinned = filtered.filter(\.pinned)
                let regular = filtered.filter { !$0.pinned }

                if !pinned.isEmpty {
                    Section("Закреплённые") {
                        ForEach(pinned) { conv in
                            chatRow(conv)
                        }
                    }
                }

                Section(pinned.isEmpty ? "Все чаты (\(filtered.count))" : "Недавние") {
                    ForEach(regular) { conv in
                        chatRow(conv)
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Поиск по чатам...")
            .navigationTitle("Чаты")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        chatStore.createNewChat(router: router)
                        dismiss()
                    } label: {
                        Label("Новый чат", systemImage: "plus")
                    }
                }
            }
            .alert("Переименовать чат", isPresented: Binding(
                get: { renamingConv != nil },
                set: { if !$0 { renamingConv = nil } }
            )) {
                TextField("Название", text: $renameDraft)
                Button("Отмена", role: .cancel) { renamingConv = nil }
                Button("Сохранить") {
                    if let c = renamingConv {
                        chatStore.renameChat(c.id, title: renameDraft)
                    }
                    renamingConv = nil
                }
            }
        }
    }

    private func chatRow(_ conv: MobileConversation) -> some View {
        let isActive = chatStore.activeConversationId == conv.id
        return Button {
            chatStore.selectChat(conv.id)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                if conv.pinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(conv.title)
                        .font(.subheadline.weight(isActive ? .bold : .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text("\(conv.model.isEmpty ? conv.provider : conv.model) · \(conv.messages.count) сообщ.")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(AetherPalette.muted)
                        .lineLimit(1)
                }
                Spacer()
                if isActive {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                }
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                chatStore.togglePin(conv.id)
            } label: {
                Label(conv.pinned ? "Открепить" : "Закрепить", systemImage: conv.pinned ? "pin.slash" : "pin")
            }
            .tint(.gray)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                chatStore.deleteChat(conv.id)
            } label: {
                Label("Удалить", systemImage: "trash")
            }
            Button {
                renameDraft = conv.title
                renamingConv = conv
            } label: {
                Label("Имя", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }
}

// MARK: - Available-Only Model Picker Sheet (Zero Clutter)

struct MobileModelPickerSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    let onOpenKeys: () -> Void
    let onOpenAccounts: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var customModelId = ""

    var body: some View {
        let ready = chatStore.readyProviders(using: gateway.router)
        let conv = chatStore.activeConversation
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        NavigationStack {
            List {
                if ready.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Нет подключённых API-моделей")
                                .font(.subheadline.weight(.semibold))
                            Text("Добавьте ключи нужных сервисов — в этом списке отображаются только реально доступные модели без лишнего шума.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            HStack(spacing: 10) {
                                Button("Добавить ключ") { onOpenKeys() }
                                    .buttonStyle(.borderedProminent)
                                Button("Веб-аккаунты") { onOpenAccounts() }
                                    .buttonStyle(.bordered)
                            }
                            .padding(.top, 4)
                        }
                        .padding(.vertical, 6)
                    }
                } else {
                    if ready.count >= 2 && (q.isEmpty || "авто auto".contains(q)) {
                        Section("Умный режим") {
                            Button {
                                chatStore.updateActiveModel(provider: "auto", model: "")
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Авто-выбор среди ваших API")
                                            .foregroundColor(.white)
                                        Text("Автоматический переход при лимите 429 (\(ready.count) активных)")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if conv?.provider == "auto" {
                                        Image(systemName: "checkmark").foregroundColor(.white)
                                    }
                                }
                            }
                        }
                    }

                    ForEach(ready, id: \.rawValue) { provider in
                        let models = chatStore.models(for: provider, router: gateway.router).filter {
                            q.isEmpty || $0.id.lowercased().contains(q) || $0.name.lowercased().contains(q) || provider.displayName.lowercased().contains(q)
                        }
                        if !models.isEmpty {
                            Section {
                                ForEach(models.prefix(20), id: \.id) { m in
                                    let isSel = conv?.provider == provider.rawValue && conv?.model == m.id
                                    Button {
                                        chatStore.updateActiveModel(provider: provider.rawValue, model: m.id)
                                        dismiss()
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(m.name)
                                                    .font(.subheadline)
                                                    .foregroundColor(.white)
                                                Text(m.id)
                                                    .font(.system(.caption2, design: .monospaced))
                                                    .foregroundColor(.secondary)
                                            }
                                            Spacer()
                                            if m.supportsVision {
                                                Text("Vision")
                                                    .font(.caption2)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.white.opacity(0.08))
                                                    .clipShape(Capsule())
                                            }
                                            if isSel {
                                                Image(systemName: "checkmark").foregroundColor(.white)
                                            }
                                        }
                                    }
                                }
                            } header: {
                                HStack {
                                    Text(provider.displayName)
                                    Spacer()
                                    Button("Обновить") {
                                        chatStore.refreshModels(for: provider, router: gateway.router)
                                    }
                                    .font(.caption2)
                                }
                            }
                        }
                    }

                    if let activeP = conv.flatMap({ AetherProvider(rawValue: $0.provider) }) {
                        Section("Свой ID модели для \(activeP.displayName)") {
                            HStack {
                                TextField("Например: gpt-4o или claude-sonnet-4", text: $customModelId)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled(true)
                                    .font(.system(.caption, design: .monospaced))
                                Button("Выбрать") {
                                    let clean = customModelId.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !clean.isEmpty else { return }
                                    chatStore.updateActiveModel(provider: activeP.rawValue, model: clean)
                                    dismiss()
                                }
                                .disabled(customModelId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Найти доступную модель...")
            .navigationTitle("Доступные модели")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        onOpenKeys()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
    }
}

// MARK: - TAB 2: Subscription Web Accounts (Google / ChatGPT / Claude / DeepSeek)

struct MobileWebChatsTabView: View {
    private let sites: [(String, String)] = [
        ("Google Gemini", "https://gemini.google.com"),
        ("ChatGPT", "https://chatgpt.com"),
        ("Claude", "https://claude.ai"),
        ("DeepSeek", "https://chat.deepseek.com"),
        ("Perplexity", "https://www.perplexity.ai"),
        ("Le Chat", "https://chat.mistral.ai")
    ]

    @State private var activeName = "Google Gemini"
    @StateObject private var controller = MobileWebController()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(sites, id: \.0) { name, urlStr in
                            Button {
                                activeName = name
                                if let url = URL(string: urlStr) { controller.load(url) }
                            } label: {
                                Text(name)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(activeName == name ? Color.white : AetherPalette.panel)
                                    .foregroundColor(activeName == name ? .black : .white)
                                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(AetherPalette.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                            }
                        }
                    }
                }

                Button { controller.goBack() } label: {
                    Image(systemName: "chevron.left").font(.caption.weight(.bold)).frame(width: 28, height: 28)
                }
                Button { controller.reload() } label: {
                    Image(systemName: "arrow.clockwise").font(.caption.weight(.bold)).frame(width: 28, height: 28)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(AetherPalette.chrome)

            Divider().background(AetherPalette.border)

            MobileAccountWebView(controller: controller, initialURL: URL(string: sites[0].1)!)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

final class MobileWebController: ObservableObject {
    fileprivate weak var webView: WKWebView?
    func load(_ url: URL) { webView?.load(URLRequest(url: url)) }
    func reload() { webView?.reload() }
    func goBack() { if webView?.canGoBack == true { webView?.goBack() } }
}

struct MobileAccountWebView: UIViewRepresentable {
    @ObservedObject var controller: MobileWebController
    let initialURL: URL

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.allowsBackForwardNavigationGestures = true
        controller.webView = wv
        wv.load(URLRequest(url: initialURL))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// MARK: - TAB 3: Rich Settings + Optional PC Gateway & Background Controls

struct MobileSettingsAndGatewayTabView: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var keeper: BackgroundKeeper
    @ObservedObject var chatStore: MobileChatStore
    @Binding var pocketMode: Bool

    @State private var showKeysSheet = false
    @State private var copied: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Подключённые API (Keychain)") {
                    let ready = chatStore.readyProviders(using: gateway.router)
                    if ready.isEmpty {
                        Text("Нет подключённых провайдеров — добавьте нужные API-ключи.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(ready, id: \.rawValue) { p in
                            HStack {
                                Circle().fill(Color.green).frame(width: 7, height: 7)
                                Text(p.displayName)
                                Spacer()
                                Text(gateway.router.defaultModel(for: p))
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Button {
                        showKeysSheet = true
                    } label: {
                        Label("Управление API-ключами и PIN", systemImage: "key.fill")
                    }
                }

                Section("Параметры чата и ИИ") {
                    Picker("Персона по умолчанию", selection: $chatStore.preferences.defaultPersonaId) {
                        ForEach(MobilePersona.all) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    .onChange(of: chatStore.preferences.defaultPersonaId) { _ in
                        chatStore.savePreferences()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Температура")
                            Spacer()
                            Text(String(format: "%.1f", chatStore.preferences.temperature))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $chatStore.preferences.temperature, in: 0...1.5, step: 0.1)
                            .onChange(of: chatStore.preferences.temperature) { _ in
                                chatStore.savePreferences()
                            }
                    }

                    TextField("Доп. системный промпт (опционально)", text: $chatStore.preferences.customSystemPrompt, axis: .vertical)
                        .lineLimit(1...3)
                        .font(.caption)
                        .onChange(of: chatStore.preferences.customSystemPrompt) { _ in
                            chatStore.savePreferences()
                        }

                    Toggle("Тактильный отклик (Haptics)", isOn: $chatStore.preferences.hapticsEnabled)
                        .onChange(of: chatStore.preferences.hapticsEnabled) { _ in chatStore.savePreferences() }

                    Toggle("Авто-прокрутка при ответе", isOn: $chatStore.preferences.autoScroll)
                        .onChange(of: chatStore.preferences.autoScroll) { _ in chatStore.savePreferences() }
                }

                Section("Фоновая работа и Шлюз для ПК (доп.)") {
                    HStack {
                        Text("Статус сервера")
                        Spacer()
                        Text(gateway.isRunning ? "Активен (:\(gateway.port))" : "Остановлен")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(gateway.isRunning ? .green : .orange)
                    }

                    endpointCopyRow(label: "Web + API", value: gateway.hotspotURL)
                    endpointCopyRow(label: "Proxy", value: "172.20.10.1:\(gateway.proxyPort)")

                    Button {
                        keeper.toggle()
                    } label: {
                        Label(
                            keeper.isActive ? "Остановить Audio Keep-Alive" : "Включить Audio Keep-Alive (фон)",
                            systemImage: keeper.isActive ? "pause.circle.fill" : "waveform.path.ecg"
                        )
                        .foregroundColor(keeper.isActive ? .green : .white)
                    }

                    Button {
                        pocketMode = true
                    } label: {
                        Label("Карманный OLED режим", systemImage: "moon.fill")
                    }

                    Button {
                        gateway.toggleAll()
                    } label: {
                        Label(
                            gateway.isRunning ? "Остановить шлюз и прокси" : "Запустить шлюз и прокси",
                            systemImage: gateway.isRunning ? "stop.fill" : "play.fill"
                        )
                        .foregroundColor(gateway.isRunning ? .red : .green)
                    }

                    Button("Проверить доступ локальной сети (Bonjour)") {
                        gateway.requestLocalNetworkAccess()
                    }
                    .font(.caption)
                }

                Section("Данные") {
                    Button(role: .destructive) {
                        chatStore.clearAllChats()
                    } label: {
                        Label("Удалить всю историю чатов", systemImage: "trash")
                    }
                }

                if !gateway.logs.isEmpty {
                    Section("Журнал шлюза") {
                        ForEach(gateway.logs.prefix(10)) { item in
                            Text("\(item.time)  \(item.message)")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Настройки Aether")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showKeysSheet) {
                KeychainKeysSheet(gateway: gateway)
            }
        }
    }

    private func endpointCopyRow(label: String, value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundColor(.secondary)
            Spacer()
            Text(value).font(.system(.caption, design: .monospaced))
            Button {
                UIPasteboard.general.string = value
                copied = value
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                    if copied == value { copied = nil }
                }
            } label: {
                Image(systemName: copied == value ? "checkmark" : "doc.on.doc")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
        }
    }
}

// MARK: - Clean Keychain Keys & PIN Editor (Only Added Providers Shown)

struct KeychainKeysSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @Environment(\.dismiss) private var dismiss

    @State private var keys: [AetherProvider: String] = [:]
    @State private var visibleProviders: [AetherProvider] = []
    @State private var selectedToAdd: AetherProvider = .gemini
    @State private var customURL = ""
    @State private var customModel = ""
    @State private var pin = ""

    private var availableToAdd: [AetherProvider] {
        AetherProvider.allCases.filter { !visibleProviders.contains($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Добавить API-провайдер"), footer: Text("Добавляйте только нужные сервисы — в чате появятся только их модели.")) {
                    if !availableToAdd.isEmpty {
                        Picker("Провайдер", selection: $selectedToAdd) {
                            ForEach(availableToAdd, id: \.rawValue) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                        Button {
                            if !visibleProviders.contains(selectedToAdd) {
                                visibleProviders.append(selectedToAdd)
                                if let next = availableToAdd.first { selectedToAdd = next }
                            }
                        } label: {
                            Label("Добавить \(selectedToAdd.displayName)", systemImage: "plus.circle.fill")
                        }
                    }
                }

                if !visibleProviders.isEmpty {
                    Section(header: Text("Подключённые провайдеры (Keychain)")) {
                        ForEach(visibleProviders, id: \.rawValue) { p in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(p.displayName).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(p.keyHint).font(.caption2).foregroundColor(.secondary)
                                    Button(role: .destructive) {
                                        keys[p] = ""
                                        if p == .custom {
                                            customURL = ""
                                            customModel = ""
                                        }
                                        visibleProviders.removeAll(where: { $0 == p })
                                    } label: {
                                        Image(systemName: "trash").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                }

                                if p == .custom {
                                    TextField("Base URL (напр. https://api.openai.com/v1)", text: $customURL)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled(true)
                                        .font(.system(.caption, design: .monospaced))
                                    TextField("Модель по умолчанию", text: $customModel)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled(true)
                                        .font(.system(.caption, design: .monospaced))
                                }

                                TextField("API-ключ(и)...", text: binding(for: p), axis: .vertical)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled(true)
                                    .font(.system(.caption, design: .monospaced))
                                    .lineLimit(1...3)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section(header: Text("Защита шлюза (опционально)")) {
                    SecureField("PIN-код для подключения с ПК", text: $pin)
                }
            }
            .navigationTitle("API-провайдеры")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        for p in AetherProvider.allCases {
                            gateway.keyStore.setRuntimeRawKeys(keys[p] ?? "", for: p)
                        }
                        gateway.keyStore.setCustomEndpoint(baseURL: customURL, defaultModel: customModel)
                        gateway.keyStore.setGatewayPin(pin)
                        gateway.notifyKeysChanged()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                var readyList: [AetherProvider] = []
                for p in AetherProvider.allCases {
                    let raw = gateway.keyStore.runtimeRawKeys(for: p)
                    keys[p] = raw
                    if gateway.router.isReady(p) {
                        readyList.append(p)
                    }
                }
                visibleProviders = readyList
                customURL = gateway.keyStore.customBaseURL
                customModel = gateway.keyStore.customDefaultModel
                pin = gateway.keyStore.gatewayPin
                if let firstAvail = AetherProvider.allCases.first(where: { !readyList.contains($0) }) {
                    selectedToAdd = firstAvail
                }
            }
        }
    }

    private func binding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { keys[p] ?? "" }, set: { keys[p] = $0 })
    }
}
