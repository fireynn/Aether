import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

private func dismissMobileKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

private func mobileModelPriceBadge(provider: String, modelId: String) -> (badge: String, isFree: Bool) {
    let p = provider.lowercased()
    if p.hasPrefix("account:") || p == "google" || p == "chatgpt" || p == "perplexity" {
        return ("Подписка", true)
    }
    let m = modelId.lowercased()
    let freeProviders: Set<String> = ["groq", "github", "cerebras", "sambanova", "huggingface", "nvidia"]
    if m.contains(":free") || m == "openrouter/free" || freeProviders.contains(p) {
        return ("Бесплатно", true)
    }
    if m.contains("opus") { return ("~$15/$75", false) }
    if m.contains("sonnet") { return ("~$3/$15", false) }
    if m.contains("haiku") { return ("~$0.80/$4", false) }
    if m.contains("gpt-4o-mini") { return ("~$0.15/$0.60", false) }
    if m.contains("gpt-4.1-mini") || m.contains("o4-mini") { return ("~$0.40/$1.60", false) }
    if m.contains("gpt-4.1") { return ("~$2/$8", false) }
    if m.contains("gpt-4o") { return ("~$2.50/$10", false) }
    if m.contains("gemini") && m.contains("pro") { return ("~$1.25/$10", false) }
    if m.contains("gemini") && m.contains("lite") { return ("~$0.08/$0.30", false) }
    if m.contains("gemini") { return ("~$0.15/$0.60", false) }
    if m.contains("deepseek") && m.contains("r1") { return ("~$0.55/$2.19", false) }
    if m.contains("deepseek") { return ("~$0.27/$1.10", false) }
    if m.contains("mistral-large") || m.contains("pixtral-large") { return ("~$2/$6", false) }
    if m.contains("mistral") || m.contains("codestral") { return ("~$0.20/$0.60", false) }
    if p == "custom" { return ("Custom", true) }
    return ("~$0.50/$1.50", false)
}

private func mobileApproxTokens(_ text: String) -> Int {
    guard !text.isEmpty else { return 0 }
    return max(1, Int(ceil(Double(text.count) / 3.6)))
}

private struct AetherTheme {
    let oled: Bool

    var chrome: Color { oled ? .black : Color(red: 0.035, green: 0.035, blue: 0.043) }
    var root: Color { oled ? .black : Color(red: 0.047, green: 0.047, blue: 0.059) }
    var panel: Color { oled ? Color(red: 0.035, green: 0.035, blue: 0.042) : Color(red: 0.078, green: 0.078, blue: 0.094) }
    var elevated: Color { oled ? Color(red: 0.075, green: 0.075, blue: 0.09) : Color(red: 0.110, green: 0.110, blue: 0.133) }
    var codeBg: Color { oled ? Color(red: 0.02, green: 0.02, blue: 0.026) : Color(red: 0.043, green: 0.043, blue: 0.055) }
    var border: Color { Color.white.opacity(oled ? 0.12 : 0.09) }
    var borderStrong: Color { Color.white.opacity(oled ? 0.22 : 0.18) }
    var muted: Color { Color(red: 0.56, green: 0.56, blue: 0.62) }

    static func bodyFont(for sizeKey: String) -> Font {
        switch sizeKey {
        case "sm": return .system(size: 14)
        case "lg": return .system(size: 18)
        default: return .system(size: 16)
        }
    }

    static func codeFont(for sizeKey: String) -> Font {
        switch sizeKey {
        case "sm": return .system(size: 11.5, design: .monospaced)
        case "lg": return .system(size: 14.5, design: .monospaced)
        default: return .system(size: 13, design: .monospaced)
        }
    }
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
    @StateObject private var accountEngine = AccountWebEngine()
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: Int = 0
    @State private var pocketMode = false

    var body: some View {
        ZStack {
            // Full-alpha 390x844 live host placed BEHIND an opaque black shield + TabView
            // so iOS WebKit NEVER suspends WKWebViews AND zero pixels bleed through!
            AccountWebHostView(engine: accountEngine)
                .frame(width: 390, height: 844)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            Color.black.ignoresSafeArea()

            TabView(selection: $selectedTab) {
                MobileChatTabView(
                    gateway: gateway,
                    chatStore: chatStore,
                    accountEngine: accountEngine,
                    onOpenSettingsTab: {
                        dismissMobileKeyboard()
                        selectedTab = 1
                    }
                )
                .tabItem {
                    Label("Чаты", systemImage: "bubble.left.and.bubble.right.fill")
                }
                .tag(0)

                MobileSettingsAndGatewayTabView(
                    gateway: gateway,
                    keeper: gateway.backgroundKeeper,
                    chatStore: chatStore,
                    accountEngine: accountEngine,
                    pocketMode: $pocketMode
                )
                .tabItem {
                    Label("Настройки", systemImage: "slider.horizontal.3")
                }
                .tag(1)
            }
            .tint(.white)

            if pocketMode {
                OLEDPocketOverlay(gateway: gateway, isPresented: $pocketMode)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            gateway.chatStore = chatStore
            gateway.accountEngine = accountEngine
            gateway.requestLocalNetworkAccess()
            gateway.start()
            Task {
                await accountEngine.refreshSignInStatuses()
                accountEngine.prewarmSignedInAccounts()
                chatStore.syncDefaultSelection(router: gateway.router, accountEngine: accountEngine)
                // Only auto-fetch providers that don't have a cached model list in DB yet
                let missingCache = chatStore.readyProviders(using: gateway.router).filter {
                    chatStore.liveModelsByProvider[$0] == nil
                }
                for p in missingCache {
                    chatStore.refreshModels(for: p, router: gateway.router)
                }
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: gateway.keysRevision) { _ in
            chatStore.syncDefaultSelection(router: gateway.router, accountEngine: accountEngine)
            chatStore.refreshAllModels(router: gateway.router)
        }
        .onChange(of: accountEngine.signedInServices) { _ in
            chatStore.syncDefaultSelection(router: gateway.router, accountEngine: accountEngine)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = true
                gateway.chatStore = chatStore
                gateway.accountEngine = accountEngine
                gateway.refreshIPs()
                Task {
                    await accountEngine.refreshSignInStatuses()
                }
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

// MARK: - TAB 1 (MAIN SCREEN): Flagship Chatbot v2.0

struct MobileChatTabView: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var accountEngine: AccountWebEngine
    let onOpenSettingsTab: () -> Void

    @StateObject private var voice = MobileVoiceManager()
    @FocusState private var isComposerFocused: Bool
    @State private var inputText = ""
    @State private var showRightDrawer = false
    @State private var showModelSheet = false
    @State private var showKeysSheet = false
    @State private var showCameraPicker = false
    @State private var showFileImporter = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var pendingImageData: Data?
    @State private var pendingDocument: AccountAttachmentPayload?
    @State private var fileImportError: String?

    private let starterPrompts: [(String, String, String)] = [
        ("Объясни сложное просто", "lightbulb", "Объясни простыми словами с примерами: "),
        ("Напиши и проверь код", "chevron.left.forwardslash.chevron.right", "Напиши чистый код на Python/TypeScript для задачи: "),
        ("Разбери фото задачи", "camera.viewfinder", "Посмотри на прикреплённое фото и подробно реши задачу."),
        ("Сделай краткий итог", "text.alignleft", "Сделай чёткий структурированный конспект по тексту: ")
    ]

    private var theme: AetherTheme {
        AetherTheme(oled: chatStore.preferences.oledTheme)
    }

    var body: some View {
        let conv = chatStore.activeConversation
        let ready = chatStore.readyProviders(using: gateway.router)
        let hasAnySource = !ready.isEmpty || !accountEngine.signedInList.isEmpty

        ZStack(alignment: .trailing) {
            VStack(spacing: 0) {
                topHeaderBar(conv: conv, ready: ready, hasAnySource: hasAnySource)

                Divider().background(theme.border)

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            if let messages = conv?.messages, !messages.isEmpty {
                                ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                                    let isLastAssistant = msg.role == "assistant" && idx == messages.count - 1 && !chatStore.isStreaming
                                    MobileMessageRow(
                                        message: msg,
                                        theme: theme,
                                        fontSizeKey: chatStore.preferences.fontSize,
                                        isStreaming: chatStore.isStreaming && idx == messages.count - 1 && msg.role == "assistant",
                                        canRegenerate: isLastAssistant,
                                        isSpeaking: voice.isSpeaking && voice.speakingMessageId == msg.id,
                                        onToggleSpeak: {
                                            voice.toggleSpeak(messageId: msg.id, text: msg.content)
                                        },
                                        onRegenerate: {
                                            chatStore.regenerateLast(router: gateway.router, accountEngine: accountEngine)
                                        }
                                    )
                                    .id(msg.id)
                                }
                            } else {
                                emptyChatHero(hasAnySource: hasAnySource, conv: conv)
                            }
                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: 28)
                                .contentShape(Rectangle())
                                .id("chat_bottom")
                        }
                        .frame(maxWidth: .infinity, minHeight: 320, alignment: .top)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isComposerFocused = false
                        dismissMobileKeyboard()
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: conv?.messages.last?.content ?? "") { _ in
                        if chatStore.preferences.autoScroll {
                            withAnimation(.easeOut(duration: 0.15)) {
                                proxy.scrollTo("chat_bottom", anchor: .bottom)
                            }
                        }
                    }
                    .onChange(of: conv?.messages.count ?? 0) { _ in
                        withAnimation(.easeOut(duration: 0.18)) {
                            proxy.scrollTo("chat_bottom", anchor: .bottom)
                        }
                    }
                    .onChange(of: isComposerFocused) { focused in
                        if focused {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                withAnimation(.easeOut(duration: 0.22)) {
                                    proxy.scrollTo("chat_bottom", anchor: .bottom)
                                }
                            }
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            withAnimation(.easeOut(duration: 0.22)) {
                                proxy.scrollTo("chat_bottom", anchor: .bottom)
                            }
                        }
                    }
                }

                composerDock(conv: conv, ready: ready)
            }
            .background(theme.root.ignoresSafeArea())
            .toolbar(isComposerFocused ? .hidden : .visible, for: .tabBar)
            .gesture(
                DragGesture(minimumDistance: 28, coordinateSpace: .local)
                    .onEnded { value in
                        // Swipe left from right side to open the Antigravity/Gemini right chat panel
                        if value.translation.width < -55 && abs(value.translation.height) < 60 && !showRightDrawer {
                            isComposerFocused = false
                            dismissMobileKeyboard()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                                showRightDrawer = true
                            }
                        }
                    }
            )

            if showRightDrawer {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showRightDrawer = false
                        }
                    }
                    .transition(.opacity)

                MobileRightChatDrawer(
                    chatStore: chatStore,
                    gateway: gateway,
                    accountEngine: accountEngine,
                    theme: theme,
                    onClose: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showRightDrawer = false
                        }
                    },
                    onOpenModels: {
                        showRightDrawer = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            showModelSheet = true
                        }
                    },
                    onOpenSettings: {
                        showRightDrawer = false
                        onOpenSettingsTab()
                    }
                )
                .transition(.move(edge: .trailing))
                .zIndex(10)
            }
        }
        .onAppear {
            chatStore.onAssistantCompleted = { msgId, text in
                voice.speak(messageId: msgId, text: text)
            }
        }
        .onDisappear {
            voice.stopListening()
        }
        .sheet(isPresented: $showModelSheet) {
            MobileModelPickerSheet(
                gateway: gateway,
                chatStore: chatStore,
                accountEngine: accountEngine,
                onOpenKeys: {
                    showModelSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showKeysSheet = true
                    }
                },
                onOpenSettings: {
                    showModelSheet = false
                    onOpenSettingsTab()
                }
            )
        }
        .sheet(isPresented: $showKeysSheet) {
            KeychainKeysSheet(gateway: gateway)
        }
        .sheet(isPresented: $showCameraPicker) {
            MobileCameraPicker { data in
                pendingImageData = data
            }
            .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.pdf, .plainText, .sourceCode, .json, .commaSeparatedText, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    if data.count > 15 * 1024 * 1024 {
                        fileImportError = "Файл больше 15 МБ — выберите файл поменьше."
                        return
                    }
                    let ext = url.pathExtension
                    let mime = UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
                    if mime.hasPrefix("image/"),
                       let img = UIImage(data: data),
                       let jpeg = img.jpegData(compressionQuality: 0.78) {
                        pendingImageData = jpeg
                    } else {
                        pendingDocument = AccountAttachmentPayload(
                            fileName: url.lastPathComponent,
                            mimeType: mime,
                            base64: data.base64EncodedString()
                        )
                    }
                    fileImportError = nil
                } catch {
                    fileImportError = "Не удалось прочитать файл: \(error.localizedDescription)"
                }
            case .failure(let err):
                fileImportError = "Ошибка выбора файла: \(err.localizedDescription)"
            }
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

    private func topHeaderBar(conv: MobileConversation?, ready: [AetherProvider], hasAnySource: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                isComposerFocused = false
                dismissMobileKeyboard()
                showModelSheet = true
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(hasAnySource ? Color.green : Color.gray)
                        .frame(width: 6, height: 6)
                    Text(activeModelLabel(conv: conv, ready: ready))
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(theme.muted)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(theme.panel)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.borderStrong, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Button {
                isComposerFocused = false
                dismissMobileKeyboard()
                showModelSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Все")
                        .font(.caption2.weight(.bold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(Color.white)
                .foregroundColor(.black)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Spacer(minLength: 2)

            Button {
                isComposerFocused = false
                dismissMobileKeyboard()
                chatStore.createNewChat(router: gateway.router, accountEngine: accountEngine)
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(theme.panel)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            // Right side slide-over chat panel button (Gemini / Antigravity style)
            Button {
                isComposerFocused = false
                dismissMobileKeyboard()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                    showRightDrawer.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 15, weight: .semibold))
                    Text("\(chatStore.conversations.count)")
                        .font(.system(.caption2, design: .monospaced).weight(.semibold))
                        .foregroundColor(theme.muted)
                }
                .padding(.horizontal, 9)
                .frame(height: 34)
                .background(theme.panel)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.borderStrong, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.chrome)
        .onTapGesture {
            isComposerFocused = false
            dismissMobileKeyboard()
        }
    }

    private func emptyChatHero(hasAnySource: Bool, conv: MobileConversation?) -> some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(red: 0.04, green: 0.04, blue: 0.05))
                    .frame(width: 64, height: 64)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .shadow(color: Color.white.opacity(0.08), radius: 14, x: 0, y: 0)
                Ellipse()
                    .stroke(Color.white.opacity(0.45), lineWidth: 1.4)
                    .frame(width: 48, height: 18)
                    .rotationEffect(.degrees(-24))
                Path { p in
                    p.move(to: CGPoint(x: 32, y: 14))
                    p.addLine(to: CGPoint(x: 19, y: 48))
                    p.addLine(to: CGPoint(x: 24.5, y: 48))
                    p.addLine(to: CGPoint(x: 32, y: 27.5))
                    p.addLine(to: CGPoint(x: 39.5, y: 48))
                    p.addLine(to: CGPoint(x: 45, y: 48))
                    p.closeSubpath()
                }
                .fill(Color.white)
                .frame(width: 64, height: 64)
                Image(systemName: "sparkle")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .offset(y: 4)
            }
            .padding(.top, 22)

            VStack(spacing: 5) {
                Text("Aether")
                    .font(.title2.weight(.bold))
                Text("Подключите Google / ChatGPT в Настройках или добавьте API-ключ и выбирайте модели прямо в чате.")
                    .font(.caption)
                    .foregroundColor(theme.muted)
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
                            .background(active ? Color.white : theme.panel)
                            .foregroundColor(active ? .black : .white.opacity(0.82))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(.horizontal, 2)
            }

            if !hasAnySource {
                VStack(spacing: 10) {
                    Text("Подключите аккаунт или API")
                        .font(.subheadline.weight(.semibold))
                    Text("Войдите в Google / ChatGPT в Настройках → Аккаунты, чтобы пользоваться подпиской прямо из чата, или добавьте API-ключ.")
                        .font(.caption)
                        .foregroundColor(theme.muted)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 8) {
                        Button {
                            onOpenSettingsTab()
                        } label: {
                            Text("Войти в аккаунт")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.white)
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        Button {
                            showKeysSheet = true
                        } label: {
                            Text("Добавить API-ключ")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(theme.elevated)
                                .foregroundColor(.white)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderStrong, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(14)
                .background(theme.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.borderStrong, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Button {
                    showModelSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.caption)
                        Text("Открыть каталог всех доступных моделей")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(theme.muted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(theme.panel)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.borderStrong, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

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
                            .background(theme.panel)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.border, lineWidth: 1))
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
            if let voiceErr = voice.errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.caption2)
                        .foregroundColor(.orange)
                    Text(voiceErr)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(2)
                    Spacer()
                    Button {
                        voice.errorMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2)
                            .foregroundColor(theme.muted)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }

            if let fileErr = fileImportError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.caption2)
                        .foregroundColor(.orange)
                    Text(fileErr)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(2)
                    Spacer()
                    Button {
                        fileImportError = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2)
                            .foregroundColor(theme.muted)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }

            if pendingImageData != nil || pendingDocument != nil {
                HStack(spacing: 10) {
                    if let data = pendingImageData, let uiImg = UIImage(data: data) {
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: uiImg)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 60, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderStrong, lineWidth: 1))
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
                    }

                    if let doc = pendingDocument {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.fill")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.88))
                            Text(doc.fileName)
                                .font(.caption.weight(.medium))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Button {
                                pendingDocument = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundColor(theme.muted)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(theme.elevated)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(theme.borderStrong, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }

                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }

            HStack(alignment: .bottom, spacing: 6) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.82))
                        .frame(width: 32, height: 36)
                        .background(theme.panel)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                Button {
                    showCameraPicker = true
                } label: {
                    Image(systemName: "camera")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.82))
                        .frame(width: 32, height: 36)
                        .background(theme.panel)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                Button {
                    isComposerFocused = false
                    dismissMobileKeyboard()
                    showFileImporter = true
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.82))
                        .frame(width: 32, height: 36)
                        .background(theme.panel)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                TextField(voice.isListening ? "Слушаю речь..." : "Сообщение или задача...", text: $inputText, axis: .vertical)
                    .focused($isComposerFocused)
                    .lineLimit(1...5)
                    .font(AetherTheme.bodyFont(for: chatStore.preferences.fontSize))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(theme.panel)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(voice.isListening ? Color.red.opacity(0.75) : theme.borderStrong, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button("Готово") {
                                isComposerFocused = false
                                dismissMobileKeyboard()
                            }
                            .fontWeight(.semibold)
                        }
                    }

                Button {
                    voice.toggleListening { transcript in
                        inputText = transcript
                    }
                } label: {
                    Image(systemName: voice.isListening ? "mic.fill" : "mic")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 36)
                        .background(voice.isListening ? Color.red.opacity(0.85) : theme.panel)
                        .foregroundColor(voice.isListening ? .white : .white.opacity(0.82))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }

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
                    let canSend = !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pendingImageData != nil || pendingDocument != nil
                    Button {
                        voice.stopListening()
                        isComposerFocused = false
                        dismissMobileKeyboard()
                        let txt = inputText
                        let imgB64 = pendingImageData?.base64EncodedString()
                        let doc = pendingDocument
                        inputText = ""
                        pendingImageData = nil
                        selectedPhotoItem = nil
                        pendingDocument = nil
                        chatStore.send(
                            prompt: txt,
                            imageBase64: imgB64,
                            imageMimeType: imgB64 != nil ? "image/jpeg" : nil,
                            attachmentName: doc?.fileName,
                            attachmentBase64: doc?.base64,
                            attachmentMimeType: doc?.mimeType,
                            router: gateway.router,
                            accountEngine: accountEngine
                        )
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(canSend ? Color.white : theme.elevated)
                            .foregroundColor(canSend ? .black : theme.muted)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .disabled(!canSend)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(theme.chrome)
    }

    private func activeModelLabel(conv: MobileConversation?, ready: [AetherProvider]) -> String {
        let signedAccounts = accountEngine.signedInList
        if ready.isEmpty && signedAccounts.isEmpty { return "Подключить" }
        guard let conv = conv else { return "Модель" }
        if let accSvc = MobileAccountService.fromProviderRaw(conv.provider) {
            if conv.model.isEmpty || conv.model.lowercased().hasPrefix("auto") || conv.model.lowercased().hasPrefix("авто") {
                return "\(accSvc.shortName) · Авто"
            }
            let short = conv.model.count > 16 ? String(conv.model.prefix(16)) + "…" : conv.model
            return "\(accSvc.shortName) · \(short)"
        }
        if conv.provider == "auto" {
            if ready.isEmpty, let firstAcc = signedAccounts.first {
                return "\(firstAcc.shortName) · Auto"
            }
            return ready.count >= 2 ? "Auto (\(ready.count))" : (ready.first?.displayName ?? "Выбрать")
        }
        let pName = AetherProvider(rawValue: conv.provider)?.displayName ?? conv.provider
        if conv.model.isEmpty { return pName }
        let short = conv.model.split(separator: "/").last.map(String.init) ?? conv.model
        return short.count > 16 ? String(short.prefix(16)) + "…" : short
    }
}

// MARK: - Native Camera Picker

struct MobileCameraPicker: UIViewControllerRepresentable {
    let onImageData: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: MobileCameraPicker
        init(_ parent: MobileCameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage,
               let jpeg = img.jpegData(compressionQuality: 0.72) {
                parent.onImageData(jpeg)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Message Content Block Parser (Text + Fenced Code Cards)

private enum MobileContentBlock: Identifiable {
    case text(id: Int, content: String)
    case code(id: Int, language: String, code: String)

    var id: Int {
        switch self {
        case .text(let id, _): return id
        case .code(let id, _, _): return id
        }
    }
}

private func parseMobileContentBlocks(_ raw: String) -> [MobileContentBlock] {
    let lines = raw.components(separatedBy: "\n")
    var blocks: [MobileContentBlock] = []
    var inCode = false
    var currentLang = ""
    var buffer: [String] = []
    var nextId = 0

    func flushText() {
        let joined = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if !joined.isEmpty {
            blocks.append(.text(id: nextId, content: joined))
            nextId += 1
        }
        buffer.removeAll()
    }

    func flushCode() {
        let joined = buffer.joined(separator: "\n")
        blocks.append(.code(id: nextId, language: currentLang, code: joined))
        nextId += 1
        buffer.removeAll()
        currentLang = ""
    }

    for line in lines {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") {
            if inCode {
                flushCode()
                inCode = false
            } else {
                flushText()
                inCode = true
                currentLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            }
        } else {
            buffer.append(line)
        }
    }

    if inCode {
        flushCode()
    } else {
        flushText()
    }
    return blocks
}

private struct MobileCodeBlockCard: View {
    let language: String
    let code: String
    let theme: AetherTheme
    let fontSizeKey: String

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "code" : language)
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundColor(theme.muted)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { copied = false }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "Скопировано" : "Копировать")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(copied ? .green : .white.opacity(0.85))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.elevated)

            Divider().background(theme.border)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(AetherTheme.codeFont(for: fontSizeKey))
                    .foregroundColor(.white.opacity(0.94))
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(theme.codeBg)
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(theme.borderStrong, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

// MARK: - Message Row (Markdown + Code Cards + Thinking + TTS + Copy/Regenerate)

private struct MobileMessageRow: View {
    let message: MobileChatMessage
    let theme: AetherTheme
    let fontSizeKey: String
    let isStreaming: Bool
    let canRegenerate: Bool
    let isSpeaking: Bool
    let onToggleSpeak: () -> Void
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
                    if let docName = message.attachmentName, !docName.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.fill")
                                .font(.caption2)
                            Text(docName)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                        }
                        .foregroundColor(.white.opacity(0.9))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(theme.panel)
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    if !message.content.isEmpty {
                        Text(message.content)
                            .font(AetherTheme.bodyFont(for: fontSizeKey))
                            .foregroundColor(.white)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(theme.elevated)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.borderStrong, lineWidth: 1))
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
                            .foregroundColor(theme.muted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(theme.panel)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    if !isStreaming && !message.content.isEmpty {
                        let toks = mobileApproxTokens(message.content + (message.reasoning ?? ""))
                        let priceInfo = mobileModelPriceBadge(provider: message.provider ?? "", modelId: message.model ?? "")
                        Text("~\(toks) ток. · \(priceInfo.isFree ? "$0" : priceInfo.badge)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(theme.muted)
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
                                    .foregroundColor(theme.muted)
                            }
                        }
                        if thinkingExpanded {
                            Text(r)
                                .font(.caption)
                                .foregroundColor(theme.muted)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(10)
                    .background(theme.panel)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(theme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                if message.content.isEmpty {
                    Text("Думаю...")
                        .font(AetherTheme.bodyFont(for: fontSizeKey))
                        .foregroundColor(theme.muted)
                } else {
                    MobileRichMarkdownView(
                        rawText: message.content,
                        fontSizeKey: fontSizeKey,
                        oled: theme.oled
                    )
                }

                if !isStreaming && !message.content.isEmpty {
                    HStack(spacing: 14) {
                        Button {
                            UIPasteboard.general.string = message.content
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                        } label: {
                            Label(copied ? "Скопировано" : "Копировать", systemImage: copied ? "checkmark" : "doc.on.doc")
                                .font(.caption2)
                                .foregroundColor(copied ? .green : theme.muted)
                        }

                        Button {
                            onToggleSpeak()
                        } label: {
                            Label(isSpeaking ? "Стоп" : "Озвучить", systemImage: isSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                                .font(.caption2)
                                .foregroundColor(isSpeaking ? .white : theme.muted)
                        }

                        if canRegenerate {
                            Button {
                                onRegenerate()
                            } label: {
                                Label("Повторить", systemImage: "arrow.clockwise")
                                    .font(.caption2)
                                    .foregroundColor(theme.muted)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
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

// MARK: - Right Side Slide-Over Chat Panel (Gemini / Antigravity style)

private struct MobileRightChatDrawer: View {
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var accountEngine: AccountWebEngine
    let theme: AetherTheme
    let onClose: () -> Void
    let onOpenModels: () -> Void
    let onOpenSettings: () -> Void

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
        VStack(spacing: 0) {
            // Drawer Header
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .stroke(Color.white.opacity(0.85), lineWidth: 1.8)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().fill(Color.white).frame(width: 5, height: 5))
                    Text("Aether")
                        .font(.headline.weight(.bold))
                        .foregroundColor(.white)
                }
                Spacer()
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(theme.muted)
                        .frame(width: 30, height: 30)
                        .background(theme.panel)
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            // New Chat + Search
            VStack(spacing: 8) {
                Button {
                    chatStore.createNewChat(router: gateway.router, accountEngine: accountEngine)
                    onClose()
                } label: {
                    HStack {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                        Text("Новый чат")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.white)
                    .foregroundColor(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                }

                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundColor(theme.muted)
                    TextField("Поиск по чатам...", text: $searchText)
                        .font(.callout)
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(theme.panel)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            // Quick Actions (Gemini / Antigravity style)
            VStack(spacing: 2) {
                drawerNavButton(icon: "square.grid.2x2", title: "Все модели", action: onOpenModels)
                drawerNavButton(icon: "person.crop.circle", title: "Аккаунты и Настройки", action: onOpenSettings)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            Divider().background(theme.border)

            // Conversations List
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    let pinned = filtered.filter(\.pinned)
                    let regular = filtered.filter { !$0.pinned }

                    if !pinned.isEmpty {
                        Text("ЗАКРЕПЛЁННЫЕ")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(theme.muted)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                        ForEach(pinned) { conv in
                            drawerChatRow(conv)
                        }
                    }

                    Text(pinned.isEmpty ? "ЧАТЫ (\(filtered.count))" : "НЕДАВНИЕ")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(theme.muted)
                        .padding(.horizontal, 10)
                        .padding(.top, 8)

                    ForEach(regular) { conv in
                        drawerChatRow(conv)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
            }

            Divider().background(theme.border)

            // Footer
            HStack {
                Button {
                    onOpenSettings()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.callout)
                        Text("Настройки и Шлюз")
                            .font(.callout.weight(.medium))
                    }
                    .foregroundColor(.white)
                }
                Spacer()
                Circle()
                    .fill(gateway.isRunning ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(theme.chrome)
        }
        .frame(maxWidth: 320, maxHeight: .infinity)
        .background(theme.chrome.ignoresSafeArea())
        .overlay(
            Rectangle()
                .fill(theme.borderStrong)
                .frame(width: 1),
            alignment: .leading
        )
        .shadow(color: .black.opacity(0.6), radius: 22, x: -6, y: 0)
        .gesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.translation.width > 55 {
                        onClose()
                    }
                }
        )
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

    private func drawerNavButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.callout)
                    .foregroundColor(.white.opacity(0.85))
                    .frame(width: 20)
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundColor(theme.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }

    private func drawerChatRow(_ conv: MobileConversation) -> some View {
        let isActive = chatStore.activeConversationId == conv.id
        return Button {
            chatStore.selectChat(conv.id)
            onClose()
        } label: {
            HStack(spacing: 8) {
                if conv.pinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.8))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(conv.title)
                        .font(.subheadline.weight(isActive ? .semibold : .regular))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(drawerModelSubtitle(conv))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isActive ? theme.elevated : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .contextMenu {
            Button {
                chatStore.togglePin(conv.id)
            } label: {
                Label(conv.pinned ? "Открепить" : "Закрепить", systemImage: conv.pinned ? "pin.slash" : "pin")
            }
            Button {
                renameDraft = conv.title
                renamingConv = conv
            } label: {
                Label("Переименовать", systemImage: "pencil")
            }
            Button(role: .destructive) {
                chatStore.deleteChat(conv.id)
            } label: {
                Label("Удалить", systemImage: "trash")
            }
        }
    }

    private func drawerModelSubtitle(_ conv: MobileConversation) -> String {
        if let accSvc = MobileAccountService.fromProviderRaw(conv.provider) {
            let m = conv.model.isEmpty ? "Auto" : conv.model
            return "\(accSvc.shortName) · \(m) · \(conv.messages.count)"
        }
        return "\(conv.model.isEmpty ? conv.provider : conv.model) · \(conv.messages.count)"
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
                        .foregroundColor(.secondary)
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

// MARK: - All Models Catalog Sheet (Top Source Row: Google / DeepSeek / CloudCompute + Clean Cards Below)

private enum MobileModelSourceTab: Hashable {
    case all
    case favorites
    case account(MobileAccountService)
    case api(AetherProvider)
}

struct MobileModelPickerSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var accountEngine: AccountWebEngine
    let onOpenKeys: () -> Void
    let onOpenSettings: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var selectedSource: MobileModelSourceTab = .all
    @State private var customProvider: AetherProvider = .gemini
    @State private var customModelId = ""
    @State private var loginServiceSheet: MobileAccountService?

    private func normalizedAccountModel(_ raw: String) -> String {
        let low = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if low.hasPrefix("auto") || low.hasPrefix("авто") { return "" }
        return raw
    }

    private var showsManualApiSection: Bool {
        switch selectedSource {
        case .all, .api: return true
        case .favorites, .account: return false
        }
    }

    var body: some View {
        let ready = chatStore.readyProviders(using: gateway.router)
        let signedAccounts = accountEngine.signedInList
        let hasAny = !ready.isEmpty || !signedAccounts.isEmpty
        let conv = chatStore.activeConversation
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        NavigationStack {
            VStack(spacing: 0) {
                if hasAny {
                    // Single horizontal source bar at the very top: Все | ⭐ | Google | DeepSeek | CloudCompute | ...
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            sourceTabPill(title: "Все", dotGreen: false, tab: .all)
                            sourceTabPill(title: "⭐", dotGreen: false, tab: .favorites)

                            ForEach(signedAccounts) { svc in
                                sourceTabPill(title: svc.shortName, dotGreen: true, tab: .account(svc))
                            }

                            ForEach(ready, id: \.rawValue) { p in
                                sourceTabPill(title: p.displayName, dotGreen: true, tab: .api(p))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .padding(.bottom, 8)
                    }

                    // Clean top search bar (never overlaps bottom table rows!)
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("Поиск модели...", text: $search)
                            .font(.subheadline)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                        if !search.isEmpty {
                            Button {
                                search = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)

                    Divider()
                }

                List {
                    if !hasAny {
                        Section {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Нет подключённых моделей")
                                    .font(.subheadline.weight(.semibold))
                                Text("Войдите в Google / ChatGPT / Claude в Настройках → Аккаунты или добавьте API-ключ — все доступные модели появятся здесь.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                HStack(spacing: 10) {
                                    Button("Войти в аккаунт") { onOpenSettings() }
                                        .buttonStyle(.borderedProminent)
                                    Button("Добавить ключ") { onOpenKeys() }
                                        .buttonStyle(.bordered)
                                }
                                .padding(.top, 4)
                            }
                            .padding(.vertical, 6)
                        }
                    } else {
                        // 1. Subscription Account Sections
                        let visibleAccounts: [MobileAccountService] = {
                            switch selectedSource {
                            case .all, .favorites: return signedAccounts
                            case .account(let svc): return signedAccounts.contains(svc) ? [svc] : []
                            case .api: return []
                            }
                        }()

                        ForEach(visibleAccounts) { service in
                            let subModels = accountEngine.models(for: service).filter { name in
                                let norm = normalizedAccountModel(name)
                                if case .favorites = selectedSource {
                                    if !chatStore.isFavorite(provider: service.providerKey, model: norm) { return false }
                                }
                                return q.isEmpty
                                    || name.lowercased().contains(q)
                                    || service.displayName.lowercased().contains(q)
                                    || service.shortName.lowercased().contains(q)
                            }

                            if !subModels.isEmpty || selectedSource == .account(service) {
                                Section {
                                    ForEach(subModels, id: \.self) { subName in
                                        let norm = normalizedAccountModel(subName)
                                        let isSel = conv?.provider == service.providerKey && (conv?.model ?? "") == norm
                                        let isFav = chatStore.isFavorite(provider: service.providerKey, model: norm)

                                        HStack(spacing: 10) {
                                            Button {
                                                chatStore.toggleFavorite(provider: service.providerKey, model: norm)
                                            } label: {
                                                Image(systemName: isFav ? "star.fill" : "star")
                                                    .font(.caption)
                                                    .foregroundColor(isFav ? .yellow : .secondary)
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                chatStore.updateActiveModel(provider: service.providerKey, model: norm)
                                                dismiss()
                                            } label: {
                                                HStack {
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(subName)
                                                            .font(.subheadline.weight(.medium))
                                                            .foregroundColor(.white)
                                                        Text(service.displayName)
                                                            .font(.system(.caption2, design: .monospaced))
                                                            .foregroundColor(.secondary)
                                                    }
                                                    Spacer()
                                                    Text("Подписка")
                                                        .font(.system(.caption2, design: .monospaced))
                                                        .foregroundColor(.green)
                                                        .padding(.horizontal, 7)
                                                        .padding(.vertical, 2)
                                                        .background(Color.green.opacity(0.14))
                                                        .clipShape(Capsule())
                                                    if isSel {
                                                        Image(systemName: "checkmark").foregroundColor(.white)
                                                    }
                                                }
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.vertical, 2)
                                    }
                                } header: {
                                    HStack(spacing: 8) {
                                        Circle().fill(Color.green).frame(width: 6, height: 6)
                                        Text("\(service.shortName) (\(subModels.count))")
                                        Spacer()
                                        Button {
                                            Task { await accountEngine.discoverModels(for: service) }
                                        } label: {
                                            if accountEngine.isDiscoveringModels {
                                                ProgressView().scaleEffect(0.65)
                                            } else {
                                                Text("Обновить")
                                                    .font(.caption2)
                                            }
                                        }
                                        Button("Открыть") {
                                            loginServiceSheet = service
                                        }
                                        .font(.caption2)
                                    }
                                }
                            }
                        }

                        // 2. Smart Auto API mode (only on Все tab when 2+ APIs)
                        if selectedSource == .all && ready.count >= 2 && (q.isEmpty || "авто auto".contains(q)) {
                            Section("Умный режим API") {
                                Button {
                                    chatStore.updateActiveModel(provider: "auto", model: "")
                                    dismiss()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Авто-выбор среди ваших API")
                                                .foregroundColor(.white)
                                            Text("Автопереход при лимите 429 (\(ready.count) активных)")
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

                        // 3. Configured API Provider Sections
                        let visibleAPIs: [AetherProvider] = {
                            switch selectedSource {
                            case .all, .favorites: return ready
                            case .account: return []
                            case .api(let p): return ready.contains(p) ? [p] : []
                            }
                        }()

                        ForEach(visibleAPIs, id: \.rawValue) { provider in
                            let models = chatStore.models(for: provider, router: gateway.router).filter { m in
                                if case .favorites = selectedSource {
                                    if !chatStore.isFavorite(provider: provider.rawValue, model: m.id) { return false }
                                }
                                return q.isEmpty
                                    || m.id.lowercased().contains(q)
                                    || m.name.lowercased().contains(q)
                                    || provider.displayName.lowercased().contains(q)
                            }

                            if !models.isEmpty || selectedSource == .api(provider) {
                                Section {
                                    ForEach(models, id: \.id) { m in
                                        let isSel = conv?.provider == provider.rawValue && conv?.model == m.id
                                        let isFav = chatStore.isFavorite(provider: provider.rawValue, model: m.id)
                                        HStack(spacing: 10) {
                                            Button {
                                                chatStore.toggleFavorite(provider: provider.rawValue, model: m.id)
                                            } label: {
                                                Image(systemName: isFav ? "star.fill" : "star")
                                                    .font(.caption)
                                                    .foregroundColor(isFav ? .yellow : .secondary)
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                chatStore.updateActiveModel(provider: provider.rawValue, model: m.id)
                                                dismiss()
                                            } label: {
                                                HStack(spacing: 8) {
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(m.name)
                                                            .font(.subheadline.weight(.medium))
                                                            .foregroundColor(.white)
                                                            .lineLimit(1)
                                                        Text(m.id)
                                                            .font(.system(.caption2, design: .monospaced))
                                                            .foregroundColor(.secondary)
                                                            .lineLimit(1)
                                                    }
                                                    Spacer(minLength: 4)
                                                    let price = mobileModelPriceBadge(provider: provider.rawValue, modelId: m.id)
                                                    Text(price.badge)
                                                        .font(.system(.caption2, design: .monospaced))
                                                        .foregroundColor(price.isFree ? .green : .secondary)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Color.white.opacity(0.06))
                                                        .clipShape(Capsule())
                                                    if m.supportsVision {
                                                        Text("Фото")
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
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.vertical, 2)
                                    }
                                } header: {
                                    HStack {
                                        Text("\(provider.displayName) (\(models.count))")
                                        Spacer()
                                        Button("Обновить и сохранить") {
                                            chatStore.refreshModels(for: provider, router: gateway.router)
                                        }
                                        .font(.caption2)
                                    }
                                }
                            }
                        }

                        if !ready.isEmpty && showsManualApiSection {
                            Section("Ввести модель вручную") {
                                Picker("Провайдер", selection: $customProvider) {
                                    ForEach(ready, id: \.rawValue) { p in
                                        Text(p.displayName).tag(p)
                                    }
                                }
                                HStack {
                                    TextField("ID модели (напр. gpt-4o)", text: $customModelId)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled(true)
                                        .font(.system(.caption, design: .monospaced))
                                    Button("Выбрать") {
                                        let clean = customModelId.trimmingCharacters(in: .whitespacesAndNewlines)
                                        guard !clean.isEmpty else { return }
                                        chatStore.updateActiveModel(provider: customProvider.rawValue, model: clean)
                                        dismiss()
                                    }
                                    .disabled(customModelId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                            }
                        }

                        Section {
                            Button {
                                onOpenSettings()
                            } label: {
                                Label("Добавить аккаунт (Google, ChatGPT, Claude...)", systemImage: "person.badge.plus")
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Модели")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $loginServiceSheet) { svc in
                AccountLoginSheet(engine: accountEngine, service: svc)
            }
            .onAppear {
                Task { await accountEngine.refreshSignInStatuses() }
                if let activeP = conv.flatMap({ AetherProvider(rawValue: $0.provider) }), ready.contains(activeP) {
                    customProvider = activeP
                } else if let first = ready.first {
                    customProvider = first
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if hasAny {
                        Button {
                            chatStore.refreshAllModels(router: gateway.router)
                            Task {
                                for svc in signedAccounts {
                                    await accountEngine.discoverModels(for: svc)
                                }
                            }
                        } label: {
                            if chatStore.isLoadingModels || accountEngine.isDiscoveringModels {
                                ProgressView().scaleEffect(0.75)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                    }
                    Button {
                        onOpenKeys()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
    }

    private func sourceTabPill(title: String, dotGreen: Bool, tab: MobileModelSourceTab) -> some View {
        let selected = selectedSource == tab
        return Button {
            selectedSource = tab
        } label: {
            HStack(spacing: 5) {
                if dotGreen {
                    Circle()
                        .fill(selected ? Color.green : Color.green.opacity(0.8))
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? Color.white : Color.white.opacity(0.1))
            .foregroundColor(selected ? .black : .white)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - TAB 2: Settings, Subscription Accounts, Wi-Fi Gateway & LAN Sync

struct MobileSettingsAndGatewayTabView: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var keeper: BackgroundKeeper
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var accountEngine: AccountWebEngine
    @Binding var pocketMode: Bool

    @State private var showKeysSheet = false
    @State private var activeLoginService: MobileAccountService?
    @State private var testingService: MobileAccountService?
    @State private var copied: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(
                    header: Text("Аккаунты (подписки)"),
                    footer: Text("Войдите в Google, ChatGPT, Claude, DeepSeek или Perplexity — они сразу появятся в выборе моделей в Чатах и на локальном сайте (:8080).")
                ) {
                    ForEach(MobileAccountService.allCases) { service in
                        let signed = accountEngine.isSignedIn(service)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(signed ? Color.green : Color.gray.opacity(0.45))
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(service.displayName)
                                        .font(.subheadline.weight(.medium))
                                    Text(signed ? "Подключён · \(accountEngine.models(for: service).count) моделей" : "Не подключён")
                                        .font(.caption2)
                                        .foregroundColor(signed ? .green : .secondary)
                                }
                                Spacer()
                                if signed {
                                    Button {
                                        guard testingService == nil else { return }
                                        testingService = service
                                        Task {
                                            _ = await accountEngine.testAccount(service)
                                            testingService = nil
                                        }
                                    } label: {
                                        if testingService == service {
                                            ProgressView().scaleEffect(0.7)
                                        } else {
                                            Text("Тест")
                                                .font(.caption.weight(.semibold))
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(testingService != nil || accountEngine.isBusy)

                                    Button("Открыть") {
                                        activeLoginService = service
                                    }
                                    .font(.caption.weight(.semibold))
                                    .buttonStyle(.bordered)

                                    Button(role: .destructive) {
                                        Task { await accountEngine.signOut(service) }
                                    } label: {
                                        Image(systemName: "rectangle.portrait.and.arrow.right")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                } else {
                                    Button("Войти") {
                                        activeLoginService = service
                                    }
                                    .font(.caption.weight(.semibold))
                                    .buttonStyle(.borderedProminent)
                                }
                            }

                            if let diag = accountEngine.lastDiagnosticByService[service], !diag.isEmpty {
                                Text(diag)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(diag.hasPrefix("✅") ? .green : .orange)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    Button {
                        Task {
                            await accountEngine.refreshSignInStatuses()
                            accountEngine.prewarmSignedInAccounts()
                        }
                    } label: {
                        Label("Обновить и прогреть аккаунты", systemImage: "arrow.clockwise")
                            .font(.caption)
                    }

                    if !accountEngine.diagnosticLog.isEmpty {
                        Button {
                            let text = accountEngine.exportDiagnosticLogText()
                            UIPasteboard.general.string = text
                            copied = "diag_log"
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                if copied == "diag_log" { copied = nil }
                            }
                        } label: {
                            Label(
                                copied == "diag_log" ? "Лог диагностики скопирован ✓" : "Скопировать лог диагностики (\(accountEngine.diagnosticLog.count))",
                                systemImage: copied == "diag_log" ? "checkmark" : "doc.on.doc"
                            )
                            .font(.caption)
                        }
                    }
                }

                Section("Подключённые API (Keychain)") {
                    let ready = chatStore.readyProviders(using: gateway.router)
                    if ready.isEmpty {
                        Text("Нет подключённых API-ключей (опционально, если используете аккаунты выше).")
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

                Section(
                    header: Text("Локальный Wi-Fi и Шлюз (:8080)"),
                    footer: Text("Откройте Wi-Fi адрес в браузере любого компьютера в той же сети Wi-Fi, чтобы пользоваться чатами, API и аккаунтами с iPhone.")
                ) {
                    HStack {
                        Text("Статус сервера")
                        Spacer()
                        Text(gateway.isRunning ? gateway.statusText : "Остановлен")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(gateway.isRunning ? .green : .orange)
                    }

                    if let wifi = gateway.wifiAddress {
                        endpointCopyRow(
                            label: "Wi-Fi сайт",
                            value: "http://\(wifi.ip):\(gateway.port)",
                            accentGreen: true
                        )
                        endpointCopyRow(
                            label: "Wi-Fi Proxy",
                            value: "\(wifi.ip):\(gateway.proxyPort)",
                            accentGreen: false
                        )
                    } else {
                        HStack {
                            Text("Wi-Fi IP")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("Подключите iPhone к Wi-Fi")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }

                    ForEach(gateway.localAddresses.filter { !$0.isWiFi }) { addr in
                        endpointCopyRow(
                            label: addr.label,
                            value: "http://\(addr.ip):\(gateway.port)",
                            accentGreen: false
                        )
                    }

                    endpointCopyRow(label: "Точка доступа", value: gateway.hotspotURL, accentGreen: false)

                    Button {
                        gateway.refreshIPs()
                    } label: {
                        Label("Обновить локальный IP", systemImage: "wifi")
                            .font(.caption)
                    }

                    HStack {
                        Text("Локальная сеть")
                        Spacer()
                        Text(gateway.localNetStatus.label)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                    }

                    Text(gateway.localNetStatus.detail)
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    HStack {
                        Text("Чатов готово к LAN Sync")
                        Spacer()
                        Text("\(chatStore.conversations.count)")
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .foregroundColor(.secondary)
                    }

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

                    if !gateway.isLiveContainer {
                        Button("Проверить доступ локальной сети (Bonjour)") {
                            gateway.requestLocalNetworkAccess()
                        }
                        .font(.caption)
                    }
                }

                Section("Внешний вид и голос") {
                    Toggle("Чисто-чёрная OLED тема (#000)", isOn: $chatStore.preferences.oledTheme)
                        .onChange(of: chatStore.preferences.oledTheme) { _ in chatStore.savePreferences() }

                    Picker("Размер шрифта", selection: $chatStore.preferences.fontSize) {
                        Text("Компактный").tag("sm")
                        Text("Стандартный").tag("md")
                        Text("Крупный").tag("lg")
                    }
                    .onChange(of: chatStore.preferences.fontSize) { _ in chatStore.savePreferences() }

                    Toggle("Авто-озвучка ответов (TTS)", isOn: $chatStore.preferences.autoSpeak)
                        .onChange(of: chatStore.preferences.autoSpeak) { _ in chatStore.savePreferences() }

                    Toggle("Тактильный отклик (Haptics)", isOn: $chatStore.preferences.hapticsEnabled)
                        .onChange(of: chatStore.preferences.hapticsEnabled) { _ in chatStore.savePreferences() }

                    Toggle("Авто-прокрутка при ответе", isOn: $chatStore.preferences.autoScroll)
                        .onChange(of: chatStore.preferences.autoScroll) { _ in chatStore.savePreferences() }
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
                        ForEach(gateway.logs.prefix(12)) { item in
                            Text("\(item.time)  \(item.message)")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Настройки Aether")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                gateway.refreshIPs()
                Task { await accountEngine.refreshSignInStatuses() }
            }
            .sheet(isPresented: $showKeysSheet) {
                KeychainKeysSheet(gateway: gateway)
            }
            .sheet(item: $activeLoginService) { svc in
                AccountLoginSheet(engine: accountEngine, service: svc)
            }
        }
    }

    private func endpointCopyRow(label: String, value: String, accentGreen: Bool) -> some View {
        HStack {
            HStack(spacing: 6) {
                if accentGreen {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                }
                Text(label)
                    .font(.caption)
                    .foregroundColor(accentGreen ? .white : .secondary)
            }
            Spacer()
            Text(value)
                .font(.system(.caption, design: .monospaced).weight(accentGreen ? .semibold : .regular))
                .foregroundColor(accentGreen ? .green : .white)
                .lineLimit(1)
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
