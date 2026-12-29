import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private func dismissMobileKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

private func mobileModelPriceBadge(provider: String, modelId: String) -> (badge: String, isFree: Bool) {
    let p = provider.lowercased()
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

// MARK: - Gemini-Inspired Obsidian Theme

private struct GeminiTheme {
    let oled: Bool

    var canvas: Color { oled ? .black : Color(red: 0.024, green: 0.026, blue: 0.032) }
    var sheetBg: Color { Color(red: 0.075, green: 0.078, blue: 0.090) }
    var pill: Color { Color.white.opacity(0.085) }
    var card: Color { Color(red: 0.11, green: 0.115, blue: 0.132) }
    var userBubble: Color { Color(red: 0.125, green: 0.130, blue: 0.148) }
    var border: Color { Color.white.opacity(0.10) }
    var borderBright: Color { Color.white.opacity(0.18) }
    var muted: Color { Color(red: 0.56, green: 0.58, blue: 0.64) }
    var accentBlue: Color { Color(red: 0.22, green: 0.44, blue: 0.98) }
    var accentIndigo: Color { Color(red: 0.42, green: 0.34, blue: 0.96) }

    static func bodyFont(for sizeKey: String) -> Font {
        switch sizeKey {
        case "sm": return .system(size: 14.5)
        case "lg": return .system(size: 18)
        default: return .system(size: 16)
        }
    }
}

// MARK: - Signature 4-Point Gemini-Style Luminous Sparkle

private struct GeminiSparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        let cy = rect.midY
        let curve: CGFloat = 0.14
        var p = Path()
        p.move(to: CGPoint(x: cx, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: cy),
            control: CGPoint(x: cx + w * curve, y: cy - h * curve)
        )
        p.addQuadCurve(
            to: CGPoint(x: cx, y: rect.maxY),
            control: CGPoint(x: cx + w * curve, y: cy + h * curve)
        )
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: cy),
            control: CGPoint(x: cx - w * curve, y: cy + h * curve)
        )
        p.addQuadCurve(
            to: CGPoint(x: cx, y: rect.minY),
            control: CGPoint(x: cx - w * curve, y: cy - h * curve)
        )
        p.closeSubpath()
        return p
    }
}

private struct GeminiSparkleIcon: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            GeminiSparkleShape()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.30, green: 0.62, blue: 1.0),
                            Color(red: 0.58, green: 0.42, blue: 1.0),
                            Color(red: 0.25, green: 0.85, blue: 0.72)
                        ],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    )
                )
                .frame(width: size, height: size)
                .blur(radius: size * 0.35)
                .opacity(0.55)

            GeminiSparkleShape()
                .fill(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            Color(red: 0.32, green: 0.58, blue: 1.0),
                            Color(red: 0.24, green: 0.84, blue: 0.66),
                            Color(red: 0.98, green: 0.78, blue: 0.32),
                            Color(red: 0.94, green: 0.38, blue: 0.46),
                            Color(red: 0.56, green: 0.44, blue: 1.0),
                            Color(red: 0.32, green: 0.58, blue: 1.0)
                        ]),
                        center: .center
                    )
                )
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Ambient Dotted Mesh Glow behind Gemini Composer

private struct GeminiComposerAmbientGlow: View {
    var body: some View {
        ZStack {
            RadialGradient(
                colors: [
                    Color(red: 0.34, green: 0.24, blue: 0.72).opacity(0.42),
                    Color(red: 0.18, green: 0.32, blue: 0.82).opacity(0.26),
                    Color.clear
                ],
                center: .bottom,
                startRadius: 10,
                endRadius: 210
            )

            Canvas { ctx, size in
                let spacing: CGFloat = 10
                let cols = Int(size.width / spacing)
                let rows = Int(size.height / spacing)
                let centerX = size.width * 0.5
                let centerY = size.height * 0.85
                let maxDist = max(size.width * 0.58, 180)
                for row in 0...rows {
                    for col in 0...cols {
                        let x = CGFloat(col) * spacing
                        let y = CGFloat(row) * spacing
                        let dx = (x - centerX) * 0.92
                        let dy = (y - centerY) * 1.35
                        let dist = sqrt(dx * dx + dy * dy)
                        if dist < maxDist {
                            let alpha = max(0, 1.0 - dist / maxDist) * 0.24
                            let rect = CGRect(x: x - 1, y: y - 1, width: 2.0, height: 2.0)
                            ctx.fill(
                                Path(ellipseIn: rect),
                                with: .color(Color(red: 0.68, green: 0.64, blue: 1.0).opacity(alpha))
                            )
                        }
                    }
                }
            }
        }
        .frame(height: 190)
        .allowsHitTesting(false)
    }
}

// MARK: - App Entry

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
    @State private var pocketMode = false

    var body: some View {
        ZStack {
            GeminiChatMainView(
                gateway: gateway,
                chatStore: chatStore,
                pocketMode: $pocketMode
            )

            if pocketMode {
                OLEDPocketOverlay(gateway: gateway, isPresented: $pocketMode)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            gateway.chatStore = chatStore
            gateway.requestLocalNetworkAccess()
            gateway.start()
            chatStore.syncDefaultSelection(router: gateway.router)
            let missingCache = chatStore.readyProviders(using: gateway.router).filter {
                chatStore.liveModelsByProvider[$0] == nil
            }
            for p in missingCache {
                chatStore.refreshModels(for: p, router: gateway.router)
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: gateway.keysRevision) { _ in
            chatStore.syncDefaultSelection(router: gateway.router)
            chatStore.refreshAllModels(router: gateway.router)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = true
                gateway.chatStore = chatStore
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

// MARK: - Main Gemini-Style Chat Screen

struct GeminiChatMainView: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    @Binding var pocketMode: Bool

    @StateObject private var voice = MobileVoiceManager()
    @FocusState private var isComposerFocused: Bool
    @State private var inputText = ""
    @State private var showLeftDrawer = false
    @State private var showModelSheet = false
    @State private var showPlusSheet = false
    @State private var showSettingsSheet = false
    @State private var showKeysSheet = false
    @State private var showCameraPicker = false
    @State private var showFileImporter = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var pendingImageData: Data?
    @State private var pendingDocument: MobileDocumentAttachment?
    @State private var fileImportError: String?
    @State private var copiedToast: String?

    private var theme: GeminiTheme {
        GeminiTheme(oled: chatStore.preferences.oledTheme || true)
    }

    var body: some View {
        let conv = chatStore.activeConversation
        let ready = chatStore.readyProviders(using: gateway.router)
        let isEmptyChat = (conv?.messages.isEmpty ?? true)

        ZStack(alignment: .leading) {
            ZStack(alignment: .bottom) {
                theme.canvas.ignoresSafeArea()

                // Ambient Gemini glow rising behind the floating composer when chat is empty
                if isEmptyChat {
                    GeminiComposerAmbientGlow()
                        .ignoresSafeArea(edges: .horizontal)
                }

                VStack(spacing: 0) {
                    geminiTopBar(conv: conv, ready: ready, isEmptyChat: isEmptyChat)

                    if isEmptyChat {
                        geminiEmptyHero(hasProviders: !ready.isEmpty)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                isComposerFocused = false
                                dismissMobileKeyboard()
                            }
                    } else {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: 22) {
                                    if let messages = conv?.messages {
                                        ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                                            let isLastAssistant = msg.role == "assistant" && idx == messages.count - 1 && !chatStore.isStreaming
                                            GeminiMessageRow(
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
                                                    chatStore.regenerateLast(router: gateway.router)
                                                }
                                            )
                                            .id(msg.id)
                                        }
                                    }
                                    Color.clear
                                        .frame(maxWidth: .infinity, minHeight: 24)
                                        .id("chat_bottom")
                                }
                                .padding(.horizontal, 18)
                                .padding(.top, 12)
                                .padding(.bottom, 16)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                isComposerFocused = false
                                dismissMobileKeyboard()
                            }
                            .scrollDismissesKeyboard(.interactively)
                            .onChange(of: conv?.messages.last?.content ?? "") { _ in
                                if chatStore.preferences.autoScroll {
                                    withAnimation(.easeOut(duration: 0.14)) {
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
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                                        withAnimation(.easeOut(duration: 0.2)) {
                                            proxy.scrollTo("chat_bottom", anchor: .bottom)
                                        }
                                    }
                                }
                            }
                            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                    withAnimation(.easeOut(duration: 0.2)) {
                                        proxy.scrollTo("chat_bottom", anchor: .bottom)
                                    }
                                }
                            }
                        }
                    }

                    geminiFloatingComposer(conv: conv, ready: ready, isEmptyChat: isEmptyChat)
                }

                if let toast = copiedToast {
                    VStack {
                        Text(toast)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.14))
                            .clipShape(Capsule())
                            .padding(.top, 58)
                        Spacer()
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 26, coordinateSpace: .local)
                    .onEnded { value in
                        // Swipe right from left side opens the Gemini left drawer
                        if value.translation.width > 55 && abs(value.translation.height) < 60 && !showLeftDrawer {
                            isComposerFocused = false
                            dismissMobileKeyboard()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.88)) {
                                showLeftDrawer = true
                            }
                        }
                    }
            )

            // Left Slide-Over Drawer (Exact Gemini Sidebar)
            if showLeftDrawer {
                Color.black.opacity(0.6)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                            showLeftDrawer = false
                        }
                    }
                    .transition(.opacity)

                GeminiLeftChatDrawer(
                    chatStore: chatStore,
                    gateway: gateway,
                    theme: theme,
                    onClose: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                            showLeftDrawer = false
                        }
                    },
                    onOpenModels: {
                        showLeftDrawer = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            showModelSheet = true
                        }
                    },
                    onOpenKeys: {
                        showLeftDrawer = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            showKeysSheet = true
                        }
                    },
                    onOpenSettings: {
                        showLeftDrawer = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            showSettingsSheet = true
                        }
                    }
                )
                .transition(.move(edge: .leading))
                .zIndex(20)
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
        .sheet(isPresented: $showPlusSheet) {
            GeminiPlusSheet(
                activePersonaId: conv?.personaId ?? "universal",
                selectedPhotoItem: $selectedPhotoItem,
                onPickCamera: {
                    showPlusSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        showCameraPicker = true
                    }
                },
                onPickDocument: {
                    showPlusSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        showFileImporter = true
                    }
                },
                onSelectPersona: { personaId in
                    chatStore.updateActivePersona(personaId)
                    showPlusSheet = false
                },
                onOpenKeys: {
                    showPlusSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        showKeysSheet = true
                    }
                },
                onOpenSettings: {
                    showPlusSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        showSettingsSheet = true
                    }
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showModelSheet) {
            MobileModelPickerSheet(
                gateway: gateway,
                chatStore: chatStore,
                onOpenKeys: {
                    showModelSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showKeysSheet = true
                    }
                }
            )
        }
        .sheet(isPresented: $showSettingsSheet) {
            MobileSettingsAndGatewaySheet(
                gateway: gateway,
                keeper: gateway.backgroundKeeper,
                chatStore: chatStore,
                pocketMode: $pocketMode,
                onOpenKeys: {
                    showSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showKeysSheet = true
                    }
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
                        pendingDocument = MobileDocumentAttachment(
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
            showPlusSheet = false
            Task {
                if let rawData = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: rawData),
                   let jpeg = img.jpegData(compressionQuality: 0.75) {
                    DispatchQueue.main.async {
                        pendingImageData = jpeg
                    }
                }
            }
        }
    }

    // MARK: - Top Bar (Exact Gemini Layout)

    private func geminiTopBar(conv: MobileConversation?, ready: [AetherProvider], isEmptyChat: Bool) -> some View {
        HStack(spacing: 12) {
            // Left circular 2-line hamburger menu button
            Button {
                isComposerFocused = false
                dismissMobileKeyboard()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.88)) {
                    showLeftDrawer = true
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white.opacity(0.92))
                    .frame(width: 40, height: 40)
                    .background(theme.pill)
                    .overlay(Circle().stroke(theme.border, lineWidth: 1))
                    .clipShape(Circle())
            }

            // Borderless Gemini-style model selector right beside menu
            Button {
                isComposerFocused = false
                dismissMobileKeyboard()
                if ready.isEmpty {
                    showKeysSheet = true
                } else {
                    showModelSheet = true
                }
            } label: {
                HStack(spacing: 5) {
                    Text(activeModelLabel(conv: conv, ready: ready))
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white.opacity(0.94))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(theme.muted)
                }
                .padding(.vertical, 6)
            }

            Spacer(minLength: 4)

            if isEmptyChat {
                // Single circular new-chat / settings pill on empty screen
                Button {
                    isComposerFocused = false
                    dismissMobileKeyboard()
                    if ready.isEmpty {
                        showKeysSheet = true
                    } else {
                        showSettingsSheet = true
                    }
                } label: {
                    Image(systemName: ready.isEmpty ? "key.fill" : "slider.horizontal.3")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 40, height: 40)
                        .background(theme.pill)
                        .overlay(Circle().stroke(theme.border, lineWidth: 1))
                        .clipShape(Circle())
                }
            } else {
                // Gemini-style combined pill: New Chat + More menu
                HStack(spacing: 0) {
                    Button {
                        isComposerFocused = false
                        dismissMobileKeyboard()
                        chatStore.createNewChat(router: gateway.router)
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                            .frame(width: 40, height: 38)
                    }

                    Menu {
                        Button {
                            let md = chatStore.exportActiveMarkdown()
                            UIPasteboard.general.string = md
                            showToast("Чат скопирован в Markdown")
                        } label: {
                            Label("Копировать чат (Markdown)", systemImage: "doc.on.doc")
                        }

                        Button {
                            showModelSheet = true
                        } label: {
                            Label("Выбрать модель", systemImage: "square.grid.2x2")
                        }

                        Button {
                            showKeysSheet = true
                        } label: {
                            Label("API-ключи", systemImage: "key.fill")
                        }

                        Button {
                            showSettingsSheet = true
                        } label: {
                            Label("Настройки и Шлюз", systemImage: "slider.horizontal.3")
                        }

                        Divider()

                        Button(role: .destructive) {
                            chatStore.clearActiveMessages()
                        } label: {
                            Label("Очистить текущий чат", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                            .frame(width: 36, height: 38)
                    }
                }
                .padding(.horizontal, 4)
                .background(theme.pill)
                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    // MARK: - Empty Chat Hero (Exact Gemini Minimalism)

    private func geminiEmptyHero(hasProviders: Bool) -> some View {
        VStack(spacing: 16) {
            Spacer()

            GeminiSparkleIcon(size: 36)

            Text("Над чем\nпоработаем?")
                .font(.system(size: 30, weight: .regular))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            if !hasProviders {
                Button {
                    showKeysSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "key.fill")
                            .font(.caption)
                        Text("Подключить API-ключ")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.10))
                    .overlay(Capsule().stroke(theme.borderBright, lineWidth: 1))
                    .clipShape(Capsule())
                }
                .padding(.top, 8)
            }

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 28)
    }

    // MARK: - Floating Gemini Capsule Composer

    private func geminiFloatingComposer(conv: MobileConversation?, ready: [AetherProvider], isEmptyChat: Bool) -> some View {
        let activePersona = MobilePersona.find(conv?.personaId ?? "universal")
        let hasTextOrMedia = !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pendingImageData != nil || pendingDocument != nil

        return VStack(spacing: 8) {
            if let voiceErr = voice.errorMessage {
                dismissibleBanner(text: voiceErr) { voice.errorMessage = nil }
            }
            if let fileErr = fileImportError {
                dismissibleBanner(text: fileErr) { fileImportError = nil }
            }

            // Active mode chip + photo/file previews above the capsule
            if activePersona.id != "universal" || pendingImageData != nil || pendingDocument != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if activePersona.id != "universal" {
                            HStack(spacing: 6) {
                                Image(systemName: activePersona.icon)
                                    .font(.caption2)
                                    .foregroundColor(theme.accentBlue)
                                Text(activePersona.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.white)
                                Button {
                                    chatStore.updateActivePersona("universal")
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(theme.muted)
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(theme.card)
                            .overlay(Capsule().stroke(theme.accentBlue.opacity(0.45), lineWidth: 1))
                            .clipShape(Capsule())
                        }

                        if let data = pendingImageData, let uiImg = UIImage(data: data) {
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 54, height: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.borderBright, lineWidth: 1))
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
                                    .foregroundColor(theme.accentBlue)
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
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(theme.card)
                            .overlay(Capsule().stroke(theme.borderBright, lineWidth: 1))
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            // Main frosted floating capsule
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    isComposerFocused = false
                    dismissMobileKeyboard()
                    showPlusSheet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(.white.opacity(0.86))
                        .frame(width: 36, height: 38)
                }

                TextField(
                    voice.isListening ? "Слушаю речь..." : "Спросить Aether",
                    text: $inputText,
                    axis: .vertical
                )
                .focused($isComposerFocused)
                .lineLimit(1...5)
                .font(GeminiTheme.bodyFont(for: chatStore.preferences.fontSize))
                .foregroundColor(.white)
                .padding(.vertical, 9)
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
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(voice.isListening ? .red : .white.opacity(0.82))
                        .frame(width: 34, height: 38)
                }

                if chatStore.isStreaming {
                    Button {
                        chatStore.stopStreaming()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.red.opacity(0.88))
                            .clipShape(Circle())
                    }
                } else if hasTextOrMedia {
                    Button {
                        sendCurrentPrompt()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(
                                LinearGradient(
                                    colors: [theme.accentBlue, theme.accentIndigo],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(Circle())
                    }
                } else {
                    // Signature Gemini cobalt-blue waveform circle when empty
                    Button {
                        voice.toggleListening { transcript in
                            inputText = transcript
                        }
                    } label: {
                        Image(systemName: voice.isListening ? "stop.fill" : "waveform")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(
                                voice.isListening
                                    ? Color.red.opacity(0.88)
                                    : theme.accentBlue
                            )
                            .clipShape(Circle())
                    }
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 7)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(isEmptyChat ? Color.white.opacity(0.085) : Color(red: 0.11, green: 0.115, blue: 0.132))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        voice.isListening
                            ? Color.red.opacity(0.75)
                            : (isEmptyChat ? Color.white.opacity(0.18) : Color.white.opacity(0.12)),
                        lineWidth: 1
                    )
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
    }

    private func sendCurrentPrompt() {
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
            router: gateway.router
        )
    }

    private func dismissibleBanner(text: String, onDismiss: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.caption2)
                .foregroundColor(.orange)
            Text(text)
                .font(.caption2)
                .foregroundColor(.white.opacity(0.88))
                .lineLimit(2)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundColor(theme.muted)
            }
        }
        .padding(.horizontal, 16)
    }

    private func showToast(_ text: String) {
        withAnimation(.easeInOut(duration: 0.18)) {
            copiedToast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeInOut(duration: 0.2)) {
                if copiedToast == text { copiedToast = nil }
            }
        }
    }

    private func activeModelLabel(conv: MobileConversation?, ready: [AetherProvider]) -> String {
        if ready.isEmpty { return "Aether · API" }
        guard let conv = conv else { return "Aether" }
        if conv.provider == "auto" {
            return ready.count >= 2 ? "Aether Auto" : (ready.first?.displayName ?? "Aether")
        }
        let pName = AetherProvider(rawValue: conv.provider)?.displayName ?? conv.provider
        if conv.model.isEmpty { return pName }
        let short = conv.model.split(separator: "/").last.map(String.init) ?? conv.model
        return short.count > 20 ? String(short.prefix(20)) + "…" : short
    }
}

// MARK: - Gemini-Style `+` Bottom Sheet (Photos / Camera / Files + Modes)

private struct GeminiPlusSheet: View {
    let activePersonaId: String
    @Binding var selectedPhotoItem: PhotosPickerItem?
    let onPickCamera: () -> Void
    let onPickDocument: () -> Void
    let onSelectPersona: (String) -> Void
    let onOpenKeys: () -> Void
    let onOpenSettings: () -> Void

    private let bg = Color(red: 0.075, green: 0.078, blue: 0.090)
    private let cardBg = Color.white.opacity(0.065)
    private let muted = Color(red: 0.56, green: 0.58, blue: 0.64)

    var body: some View {
        ZStack {
            bg.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Top squircle cards row: Photos | Camera | Files (exact Gemini sheet top!)
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            squircleCard(icon: "photo.on.rectangle", title: "Фото")
                        }
                        .buttonStyle(.plain)

                        Button(action: onPickCamera) {
                            squircleCard(icon: "camera", title: "Камера")
                        }
                        .buttonStyle(.plain)

                        Button(action: onPickDocument) {
                            squircleCard(icon: "doc.badge.plus", title: "Файлы")
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 18)

                    // Vertical Gemini tool / mode list
                    VStack(spacing: 4) {
                        ForEach(MobilePersona.all.filter { $0.id != "universal" }) { persona in
                            let isActive = activePersonaId == persona.id
                            Button {
                                onSelectPersona(isActive ? "universal" : persona.id)
                            } label: {
                                sheetListRow(
                                    icon: persona.icon,
                                    title: persona.name,
                                    subtitle: persona.subtitle,
                                    badge: isActive ? "Активно" : nil,
                                    accent: isActive
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Divider()
                            .background(Color.white.opacity(0.08))
                            .padding(.vertical, 6)

                        Button(action: onOpenKeys) {
                            sheetListRow(
                                icon: "key.fill",
                                title: "API-ключи и провайдеры",
                                subtitle: "CloudCompute, OpenRouter, Groq, Mistral, Custom…",
                                badge: nil,
                                accent: false
                            )
                        }
                        .buttonStyle(.plain)

                        Button(action: onOpenSettings) {
                            sheetListRow(
                                icon: "slider.horizontal.3",
                                title: "Настройки и Wi-Fi шлюз",
                                subtitle: "Локальный IP :8080, OLED-тема, голос, температура",
                                badge: nil,
                                accent: false
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func squircleCard(icon: String, title: String) -> some View {
        VStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 21, weight: .regular))
                .foregroundColor(.white.opacity(0.92))
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundColor(.white.opacity(0.92))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 86)
        .background(cardBg)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func sheetListRow(icon: String, title: String, subtitle: String, badge: String?, accent: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .regular))
                .foregroundColor(accent ? Color(red: 0.35, green: 0.58, blue: 1.0) : .white.opacity(0.88))
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(muted)
                    .lineLimit(1)
            }

            Spacer()

            if let badge = badge {
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(Color(red: 0.45, green: 0.68, blue: 1.0))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(red: 0.22, green: 0.44, blue: 0.98).opacity(0.18))
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(accent ? Color.white.opacity(0.05) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Gemini-Style Message Row

private struct GeminiMessageRow: View {
    let message: MobileChatMessage
    let theme: GeminiTheme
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
                Spacer(minLength: 48)
                VStack(alignment: .trailing, spacing: 8) {
                    if let b64 = message.imageBase64,
                       let data = Data(base64Encoded: b64),
                       let uiImg = UIImage(data: data) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 230, maxHeight: 190)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    if let docName = message.attachmentName, !docName.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.fill")
                                .font(.caption2)
                                .foregroundColor(theme.accentBlue)
                            Text(docName)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                        }
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())
                    }
                    if !message.content.isEmpty {
                        Text(message.content)
                            .font(GeminiTheme.bodyFont(for: fontSizeKey))
                            .foregroundColor(.white)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(theme.userBubble)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                // Collapsible Thinking / Reasoning pill
                if let r = message.reasoning, !r.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                thinkingExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 7) {
                                GeminiSparkleIcon(size: 13)
                                Text("Размышления (\(r.count) симв.)")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.white.opacity(0.8))
                                Spacer()
                                Image(systemName: thinkingExpanded ? "chevron.up" : "chevron.down")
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
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(theme.card)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                if message.content.isEmpty {
                    HStack(spacing: 8) {
                        GeminiSparkleIcon(size: 16)
                        Text("Думаю…")
                            .font(GeminiTheme.bodyFont(for: fontSizeKey))
                            .foregroundColor(theme.muted)
                    }
                } else {
                    MobileRichMarkdownView(
                        rawText: message.content,
                        fontSizeKey: fontSizeKey,
                        oled: theme.oled
                    )
                }

                // Minimal Gemini icon action row underneath response
                if !isStreaming && !message.content.isEmpty {
                    HStack(spacing: 18) {
                        Button {
                            UIPasteboard.general.string = message.content
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                        } label: {
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 14))
                                .foregroundColor(copied ? .green : theme.muted)
                        }

                        if canRegenerate {
                            Button(action: onRegenerate) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 14))
                                    .foregroundColor(theme.muted)
                            }
                        }

                        Spacer()

                        let toks = mobileApproxTokens(message.content + (message.reasoning ?? ""))
                        let shortModel = (message.model ?? "").split(separator: "/").last.map(String.init) ?? ""
                        if !shortModel.isEmpty {
                            Text("\(shortModel) · ~\(toks) ток.")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(theme.muted.opacity(0.75))
                                .lineLimit(1)
                        }

                        Button(action: onToggleSpeak) {
                            Image(systemName: isSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                                .font(.system(size: 14))
                                .foregroundColor(isSpeaking ? .white : theme.muted)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Gemini Left Slide-Over Chat Drawer

private struct GeminiLeftChatDrawer: View {
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var gateway: LocalGatewayServer
    let theme: GeminiTheme
    let onClose: () -> Void
    let onOpenModels: () -> Void
    let onOpenKeys: () -> Void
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
            // Top search + close
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundColor(theme.muted)
                    TextField("Поиск чатов", text: $searchText)
                        .font(.subheadline)
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(theme.muted)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 12)

            // Quick Actions (New chat + Models)
            VStack(spacing: 4) {
                Button {
                    chatStore.createNewChat(router: gateway.router)
                    onClose()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16))
                            .frame(width: 22)
                        Text("Новый чат")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button(action: onOpenModels) {
                    HStack(spacing: 12) {
                        GeminiSparkleIcon(size: 16)
                            .frame(width: 22)
                        Text("Все модели")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(theme.muted)
                    }
                    .foregroundColor(.white.opacity(0.92))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            Divider().background(theme.border)

            // Conversations list
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    let pinned = filtered.filter(\.pinned)
                    let regular = filtered.filter { !$0.pinned }

                    if !pinned.isEmpty {
                        Text("Закреплённые")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(theme.muted)
                            .padding(.horizontal, 14)
                            .padding(.top, 10)
                            .padding(.bottom, 2)
                        ForEach(pinned) { conv in
                            drawerChatRow(conv)
                        }
                    }

                    Text(pinned.isEmpty ? "Недавние" : "Чаты")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(theme.muted)
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 2)

                    ForEach(regular) { conv in
                        drawerChatRow(conv)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
            }

            Divider().background(theme.border)

            // Bottom Footer: API Keys + Settings & Gateway
            VStack(spacing: 2) {
                Button(action: onOpenKeys) {
                    HStack(spacing: 12) {
                        Image(systemName: "key.fill")
                            .font(.system(size: 15))
                            .frame(width: 22)
                        Text("API-ключи")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(chatStore.readyProviders(using: gateway.router).count)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(theme.muted)
                    }
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }

                Button(action: onOpenSettings) {
                    HStack(spacing: 12) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15))
                            .frame(width: 22)
                        Text("Настройки и Шлюз")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Circle()
                            .fill(gateway.isRunning ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                    }
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
            .padding(.vertical, 6)
        }
        .frame(maxWidth: 312, maxHeight: .infinity)
        .background(Color(red: 0.06, green: 0.063, blue: 0.072).ignoresSafeArea())
        .overlay(
            Rectangle()
                .fill(theme.border)
                .frame(width: 1),
            alignment: .trailing
        )
        .shadow(color: .black.opacity(0.65), radius: 24, x: 6, y: 0)
        .gesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.translation.width < -55 {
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
                        .foregroundColor(theme.accentBlue)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(conv.title)
                        .font(.subheadline.weight(isActive ? .semibold : .regular))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    let subtitleModel = conv.model.isEmpty ? conv.provider : (conv.model.split(separator: "/").last.map(String.init) ?? conv.model)
                    Text("\(subtitleModel) · \(conv.messages.count)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(isActive ? Color.white.opacity(0.10) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 12))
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
               let jpeg = img.jpegData(compressionQuality: 0.75) {
                parent.onImageData(jpeg)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - All Models Catalog Sheet (Pure APIs, Zero Subscription Clutter)

private enum MobileModelSourceTab: Hashable {
    case all
    case favorites
    case api(AetherProvider)
}

struct MobileModelPickerSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    let onOpenKeys: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var selectedSource: MobileModelSourceTab = .all
    @State private var customProvider: AetherProvider = .cloudcompute
    @State private var customModelId = ""

    private var showsManualApiSection: Bool {
        switch selectedSource {
        case .all, .api: return true
        case .favorites: return false
        }
    }

    var body: some View {
        let ready = chatStore.readyProviders(using: gateway.router)
        let conv = chatStore.activeConversation
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        NavigationStack {
            VStack(spacing: 0) {
                if !ready.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            sourceTabPill(title: "Все", dotGreen: false, tab: .all)
                            sourceTabPill(title: "⭐", dotGreen: false, tab: .favorites)
                            ForEach(ready, id: \.rawValue) { p in
                                sourceTabPill(title: p.displayName, dotGreen: true, tab: .api(p))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("Поиск модели...", text: $search)
                            .font(.subheadline)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                        if !search.isEmpty {
                            Button { search = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)

                    Divider()
                }

                List {
                    if ready.isEmpty {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Нет подключённых API")
                                    .font(.subheadline.weight(.semibold))
                                Text("Добавьте API-ключ (CloudCompute, OpenRouter, Groq, Mistral, Gemini API или Custom) — все доступные модели появятся здесь.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Button("Добавить API-ключ") { onOpenKeys() }
                                    .buttonStyle(.borderedProminent)
                                    .padding(.top, 4)
                            }
                            .padding(.vertical, 6)
                        }
                    } else {
                        if selectedSource == .all && ready.count >= 2 && (q.isEmpty || "авто auto".contains(q)) {
                            Section("Умный режим") {
                                Button {
                                    chatStore.updateActiveModel(provider: "auto", model: "")
                                    dismiss()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Aether Auto")
                                                .foregroundColor(.white)
                                            Text("Автопереход при лимите 429 (\(ready.count) провайдеров)")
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

                        let visibleAPIs: [AetherProvider] = {
                            switch selectedSource {
                            case .all, .favorites: return ready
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
                                        Button("Обновить") {
                                            chatStore.refreshModels(for: provider, router: gateway.router)
                                        }
                                        .font(.caption2)
                                    }
                                }
                            }
                        }

                        if showsManualApiSection {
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
                    }
                }
                .listStyle(.insetGrouped)
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Модели")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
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
                    if !ready.isEmpty {
                        Button {
                            chatStore.refreshAllModels(router: gateway.router)
                        } label: {
                            if chatStore.isLoadingModels {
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
        .preferredColorScheme(.dark)
    }

    private func sourceTabPill(title: String, dotGreen: Bool, tab: MobileModelSourceTab) -> some View {
        let selected = selectedSource == tab
        return Button {
            selectedSource = tab
        } label: {
            HStack(spacing: 5) {
                if dotGreen {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? Color.white : Color.white.opacity(0.10))
            .foregroundColor(selected ? .black : .white)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Settings & Wi-Fi Gateway Sheet (Clean, No Subscription Accounts)

struct MobileSettingsAndGatewaySheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var keeper: BackgroundKeeper
    @ObservedObject var chatStore: MobileChatStore
    @Binding var pocketMode: Bool
    let onOpenKeys: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var copied: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Подключённые API (Keychain)") {
                    let ready = chatStore.readyProviders(using: gateway.router)
                    if ready.isEmpty {
                        Text("Нет подключённых API-ключей. Добавьте CloudCompute, OpenRouter, Groq, Mistral или Custom API.")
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
                        onOpenKeys()
                    } label: {
                        Label("Управление API-ключами и PIN", systemImage: "key.fill")
                    }
                }

                Section(
                    header: Text("Локальный Wi-Fi и Шлюз (:8080)"),
                    footer: Text("Откройте Wi-Fi адрес в браузере любого компьютера в той же сети Wi-Fi, чтобы пользоваться чатами и API через iPhone.")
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
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            pocketMode = true
                        }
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

                Section("Параметры ИИ") {
                    Picker("Режим по умолчанию", selection: $chatStore.preferences.defaultPersonaId) {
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
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                gateway.refreshIPs()
            }
        }
        .preferredColorScheme(.dark)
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

// MARK: - Keychain API Keys & PIN Sheet

struct KeychainKeysSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @Environment(\.dismiss) private var dismiss

    @State private var keys: [AetherProvider: String] = [:]
    @State private var visibleProviders: [AetherProvider] = []
    @State private var selectedToAdd: AetherProvider = .cloudcompute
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
            .navigationTitle("API-ключи")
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
                if let firstAvail = AetherProvider.allCases.first(where: { !readyList.contains($0) }) {
                    selectedToAdd = firstAvail
                }
                customURL = gateway.keyStore.customBaseURL
                customModel = gateway.keyStore.customDefaultModel
                pin = gateway.keyStore.gatewayPin
            }
        }
        .preferredColorScheme(.dark)
    }

    private func binding(for p: AetherProvider) -> Binding<String> {
        Binding(
            get: { keys[p] ?? "" },
            set: { keys[p] = $0 }
        )
    }
}
