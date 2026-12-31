import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private func dismissMobileKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

private func mobileApproxTokens(_ text: String) -> Int {
    guard !text.isEmpty else { return 0 }
    return max(1, Int(ceil(Double(text.count) / 3.6)))
}

private func formatCompactTokens(_ count: Int) -> String {
    if count >= 1_000_000 {
        return String(format: "%.1fM", Double(count) / 1_000_000.0)
    }
    if count >= 1_000 {
        return String(format: "%.1fk", Double(count) / 1_000.0)
    }
    return "\(count)"
}

// MARK: - Matrix Minimalist OLED Theme

private struct GeminiTheme {
    let oled: Bool

    var canvas: Color { oled ? .black : Color(red: 0.015, green: 0.026, blue: 0.018) }
    var sheetBg: Color { Color(red: 0.040, green: 0.055, blue: 0.044) }
    var pill: Color { Color(red: 0.07, green: 0.11, blue: 0.08).opacity(0.68) }
    var card: Color { Color(red: 0.055, green: 0.075, blue: 0.060) }
    var userBubble: Color { Color(red: 0.068, green: 0.112, blue: 0.080) }
    var border: Color { Color(red: 0.16, green: 0.88, blue: 0.44).opacity(0.15) }
    var borderBright: Color { Color(red: 0.20, green: 0.94, blue: 0.48).opacity(0.34) }
    var muted: Color { Color(red: 0.46, green: 0.58, blue: 0.50) }
    var accentBlue: Color { Color(red: 0.12, green: 0.85, blue: 0.42) }
    var accentIndigo: Color { Color(red: 0.05, green: 0.56, blue: 0.27) }

    static func bodyFont(for sizeKey: String) -> Font {
        switch sizeKey {
        case "sm": return .system(size: 14.5)
        case "lg": return .system(size: 18)
        default: return .system(size: 15.5)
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
        AetherOrbitLogoView(size: size, isActive: true)
    }
}

// MARK: - Matrix Rain Dome Glow (falling green 0 & 1 in the exact ambient dome shape)

private struct GeminiComposerAmbientGlow: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                RadialGradient(
                    colors: [
                        Color(red: 0.08, green: 0.78, blue: 0.34).opacity(0.24),
                        Color(red: 0.04, green: 0.45, blue: 0.20).opacity(0.11),
                        Color.clear
                    ],
                    center: .bottom,
                    startRadius: 8,
                    endRadius: 215
                )

                Canvas { ctx, size in
                    let colStep: CGFloat = 14
                    let rowStep: CGFloat = 14
                    let cols = Int(size.width / colStep) + 1
                    let rows = Int(size.height / rowStep) + 1
                    let centerX = size.width * 0.5
                    let centerY = size.height * 0.88
                    let maxDist = max(size.width * 0.58, 185)
                    let font = Font.system(size: 10.5, weight: .semibold, design: .monospaced)

                    for col in 0..<cols {
                        let x = CGFloat(col) * colStep + 7
                        let seed = Double((col * 73 + 19) % 97) / 97.0
                        let speed = 2.6 + seed * 3.8
                        let span = Double(rows + 6)
                        let headRow = (t * speed + seed * span * 2.3).truncatingRemainder(dividingBy: span) - 2.0
                        let trailLen = 4.5 + Double((col * 31) % 5)

                        for row in 0..<rows {
                            let y = CGFloat(row) * rowStep + 7
                            let dx = (x - centerX) * 0.92
                            let dy = (y - centerY) * 1.32
                            let dist = sqrt(dx * dx + dy * dy)
                            guard dist < maxDist else { continue }

                            let domeMask = pow(max(0.0, 1.0 - Double(dist / maxDist)), 1.2)
                            var delta = headRow - Double(row)
                            if delta < 0 { delta += span }

                            let bitTick = Int(t * (2.5 + seed * 3.0)) + col * 13 + row * 7
                            let glyph = ((bitTick ^ (col &* 3) ^ (row &* 5)) & 1) == 0 ? "0" : "1"

                            let alpha: Double
                            let color: Color
                            if delta < 1.1 {
                                alpha = domeMask * 0.84
                                color = Color(red: 0.72, green: 1.0, blue: 0.80)
                            } else if delta < trailLen {
                                let fade = 1.0 - (delta / trailLen)
                                alpha = domeMask * (0.14 + fade * 0.52)
                                color = Color(red: 0.14, green: 0.90, blue: 0.44)
                            } else {
                                alpha = domeMask * 0.11
                                color = Color(red: 0.10, green: 0.65, blue: 0.30)
                            }

                            guard alpha > 0.025 else { continue }
                            let text = Text(glyph).font(font).foregroundColor(color.opacity(alpha))
                            ctx.draw(text, at: CGPoint(x: x, y: y), anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(height: 205)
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
    @StateObject private var netHealth = NetworkHealthMonitor()
    @Environment(\.scenePhase) private var scenePhase
    @State private var pocketMode = false
    @State private var triggerLiveVoiceFromURL = false

    var body: some View {
        ZStack {
            GeminiChatMainView(
                gateway: gateway,
                chatStore: chatStore,
                netHealth: netHealth,
                sshStore: gateway.sshStore,
                pocketMode: $pocketMode,
                externalLiveVoiceTrigger: $triggerLiveVoiceFromURL
            )

            if pocketMode {
                OLEDPocketOverlay(gateway: gateway, isPresented: $pocketMode)
            }
        }
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "aether" else { return }
            let host = (url.host ?? "").lowercased()
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let q = comps?.queryItems?.first(where: { $0.name == "q" || $0.name == "prompt" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if host == "live" {
                triggerLiveVoiceFromURL = true
            } else if host == "new" {
                chatStore.createNewChat(router: gateway.router)
            } else if host == "ask" && !q.isEmpty {
                chatStore.createNewChat(router: gateway.router)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    chatStore.send(prompt: q, router: gateway.router)
                }
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            gateway.chatStore = chatStore
            gateway.requestLocalNetworkAccess()
            gateway.start()
            if chatStore.preferences.keepAliveInBackground {
                gateway.backgroundKeeper.start()
            }
            chatStore.syncDefaultSelection(router: gateway.router)
            netHealth.checkInternetReachability()
            netHealth.pingAllReadyProviders(router: gateway.router)
            netHealth.refreshAllBalances(router: gateway.router, rubPerUsd: chatStore.preferences.rubPerUsd)
            let ready = chatStore.readyProviders(using: gateway.router)
            let missingCache = ready.filter {
                chatStore.liveModelsByProvider[$0] == nil
            }
            for p in missingCache {
                chatStore.refreshModels(for: p, router: gateway.router)
            }
            // Auto-ping all models across all providers on app launch when enabled!
            if chatStore.preferences.autoPingOnLaunch && !ready.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                    let currentReady = chatStore.readyProviders(using: gateway.router)
                    netHealth.autoPingAllProviders(
                        providers: currentReady,
                        modelsByProvider: chatStore.liveModelsByProvider,
                        router: gateway.router
                    )
                }
            }
            // Quietly prewarm local Pyodide WASM + numpy/matplotlib so Python scripts run in <0.4s
            if gateway.sshStore.isLocalPythonSelected {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    LocalPyodideEngine.shared.prewarmInBackground()
                }
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: gateway.keysRevision) { _ in
            chatStore.syncDefaultSelection(router: gateway.router)
            chatStore.refreshAllModels(router: gateway.router)
            netHealth.pingAllReadyProviders(router: gateway.router)
            netHealth.refreshAllBalances(router: gateway.router, rubPerUsd: chatStore.preferences.rubPerUsd)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = true
                gateway.chatStore = chatStore
                gateway.refreshIPs()
                netHealth.checkInternetReachability()
                netHealth.refreshAllBalances(router: gateway.router, rubPerUsd: chatStore.preferences.rubPerUsd)
                if !gateway.isRunning {
                    gateway.requestLocalNetworkAccess()
                    gateway.start()
                }
                if chatStore.preferences.keepAliveInBackground {
                    gateway.backgroundKeeper.ensureRunning()
                }
            } else if phase == .inactive || phase == .background {
                if chatStore.preferences.keepAliveInBackground || chatStore.isStreaming {
                    gateway.backgroundKeeper.start()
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
    @ObservedObject var netHealth: NetworkHealthMonitor
    @ObservedObject var sshStore: SSHProfileStore
    @Binding var pocketMode: Bool
    @Binding var externalLiveVoiceTrigger: Bool

    @StateObject private var voice = MobileVoiceManager()
    @FocusState private var isComposerFocused: Bool
    @State private var inputText = ""
    @State private var showLeftDrawer = false
    @State private var showModelSheet = false
    @State private var showPlusSheet = false
    @State private var showSettingsSheet = false
    @State private var settingsInitialTab: AetherSettingsTab = .general
    @State private var showAutoSettingsSheet = false
    @State private var showKeysSheet = false
    @State private var showSSHSheet = false
    @State private var showLiveVoiceModal = false
    @State private var showCameraPicker = false
    @State private var showFileImporter = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var pendingImageData: Data?
    @State private var pendingDocument: MobileDocumentAttachment?
    @State private var webSearchEnabled = false
    @State private var editingMessage: MobileChatMessage? = nil
    @State private var editDraftText = ""
    @State private var summaryExpanded = false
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

                    if !netHealth.isOnline {
                        HStack(spacing: 8) {
                            Image(systemName: "wifi.slash")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.orange)
                            Text("Нет подключения к интернету")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.white)
                            Spacer()
                            Button {
                                netHealth.checkInternetReachability()
                            } label: {
                                Text(netHealth.isCheckingInternet ? "Проверка…" : "Проверить")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.orange)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.orange.opacity(0.18))
                        .overlay(
                            Rectangle().fill(Color.orange.opacity(0.35)).frame(height: 1),
                            alignment: .bottom
                        )
                    }

                    if chatStore.shouldRecommendCompression {
                        HStack(spacing: 8) {
                            Spacer()
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.down.right.and.arrow.up.left")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(theme.accentBlue)
                                Text("Рекомендуется сжатие")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.white)
                                Button {
                                    chatStore.compressActiveChat(router: gateway.router)
                                } label: {
                                    Text("Сжать")
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(theme.accentBlue)
                                        .clipShape(Capsule())
                                }
                                Button {
                                    chatStore.dismissCompressionRecommendation()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(theme.muted)
                                        .padding(4)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(theme.card)
                            .overlay(Capsule().stroke(theme.accentBlue.opacity(0.45), lineWidth: 1))
                            .clipShape(Capsule())
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                        .transition(.opacity)
                    }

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
                                    if let sum = conv?.compressedSummary, !sum.isEmpty {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Button {
                                                withAnimation(.easeInOut(duration: 0.18)) { summaryExpanded.toggle() }
                                            } label: {
                                                HStack(spacing: 6) {
                                                    Image(systemName: "text.badge.checkmark")
                                                        .font(.caption2)
                                                        .foregroundColor(theme.accentBlue)
                                                    Text("Сжатый конспект истории")
                                                        .font(.caption.weight(.semibold))
                                                        .foregroundColor(.white.opacity(0.85))
                                                    Spacer()
                                                    Image(systemName: summaryExpanded ? "chevron.up" : "chevron.down")
                                                        .font(.caption2)
                                                        .foregroundColor(theme.muted)
                                                }
                                            }
                                            if summaryExpanded {
                                                Text(sum)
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

                                    if let messages = conv?.messages {
                                        ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                                            let isLastAssistant = msg.role == "assistant" && idx == messages.count - 1 && !chatStore.isStreaming
                                            GeminiMessageRow(
                                                message: msg,
                                                theme: theme,
                                                fontSizeKey: chatStore.preferences.fontSize,
                                                isStreaming: chatStore.isStreaming && idx == messages.count - 1 && msg.role == "assistant",
                                                statusPhaseText: chatStore.statusPhaseText,
                                                canRegenerate: isLastAssistant,
                                                isSpeaking: voice.isSpeaking && voice.speakingMessageId == msg.id,
                                                onToggleSpeak: {
                                                    voice.toggleSpeak(messageId: msg.id, text: msg.content)
                                                },
                                                onRegenerate: {
                                                    chatStore.regenerateLast(router: gateway.router, sshStore: sshStore, netHealth: netHealth)
                                                },
                                                onEditUserMessage: {
                                                    editDraftText = msg.content
                                                    editingMessage = msg
                                                },
                                                onApproveTool: {
                                                    chatStore.resolvePendingApproval(approved: true)
                                                },
                                                onApproveToolTurbo: {
                                                    sshStore.setApprovalMode(.turbo)
                                                    chatStore.resolvePendingApproval(approved: true)
                                                },
                                                onDenyTool: {
                                                    chatStore.resolvePendingApproval(approved: false)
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
            voice.onMicrophoneActiveChanged = { active in
                if active {
                    gateway.backgroundKeeper.suspendForMicrophone()
                } else if !showLiveVoiceModal && chatStore.preferences.keepAliveInBackground {
                    gateway.backgroundKeeper.resumeAfterMicrophone()
                }
            }
        }
        .onChange(of: externalLiveVoiceTrigger) { triggered in
            if triggered {
                externalLiveVoiceTrigger = false
                isComposerFocused = false
                dismissMobileKeyboard()
                showLiveVoiceModal = true
            }
        }
        .fullScreenCover(isPresented: $showLiveVoiceModal) {
            GeminiLiveVoiceOverlay(
                chatStore: chatStore,
                gateway: gateway,
                sshStore: sshStore,
                voice: voice
            ) {
                showLiveVoiceModal = false
                if chatStore.preferences.keepAliveInBackground {
                    gateway.backgroundKeeper.resumeAfterMicrophone()
                }
            }
        }
        .onDisappear {
            voice.stopListening()
        }
        .sheet(isPresented: $showPlusSheet) {
            GeminiPlusSheet(
                activePersonaId: conv?.personaId ?? "universal",
                webSearchEnabled: webSearchEnabled,
                strictTokenSaver: chatStore.preferences.strictTokenSaver,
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
                onToggleWebSearch: {
                    webSearchEnabled.toggle()
                    showPlusSheet = false
                },
                onToggleTokenSaver: {
                    chatStore.preferences.strictTokenSaver.toggle()
                    chatStore.savePreferences()
                    showPlusSheet = false
                },
                onOpenSSH: {
                    showPlusSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        showSSHSheet = true
                    }
                },
                onPickImageGenMode: {
                    showPlusSheet = false
                    if let (p, m) = findFirstImageGenModel(ready: ready) {
                        chatStore.updateActiveModel(provider: p.rawValue, model: m.id, reasoningEffort: "auto")
                        showToast("Выбрана модель: \(m.name)")
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            showModelSheet = true
                        }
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
                netHealth: netHealth,
                onOpenKeys: {
                    showModelSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showKeysSheet = true
                    }
                },
                onOpenAutoSettings: {
                    showModelSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showAutoSettingsSheet = true
                    }
                }
            )
        }
        .sheet(isPresented: $showSettingsSheet) {
            MobileSettingsAndGatewaySheet(
                gateway: gateway,
                keeper: gateway.backgroundKeeper,
                chatStore: chatStore,
                netHealth: netHealth,
                sshStore: sshStore,
                pocketMode: $pocketMode,
                initialTab: settingsInitialTab,
                onOpenKeys: {
                    showSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showKeysSheet = true
                    }
                },
                onOpenSSH: {
                    showSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showSSHSheet = true
                    }
                },
                onOpenAutoSettings: {
                    showSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showAutoSettingsSheet = true
                    }
                }
            )
        }
        .sheet(isPresented: $showAutoSettingsSheet) {
            AutoRouterSettingsSheet(
                gateway: gateway,
                chatStore: chatStore,
                netHealth: netHealth
            )
        }
        .sheet(isPresented: $showSSHSheet) {
            SSHServersSheet(sshStore: sshStore, pyodide: LocalPyodideEngine.shared)
        }
        .sheet(isPresented: $showKeysSheet) {
            KeychainKeysSheet(gateway: gateway, netHealth: netHealth)
        }
        .alert("Изменить сообщение", isPresented: Binding(
            get: { editingMessage != nil },
            set: { if !$0 { editingMessage = nil } }
        )) {
            TextField("Новый текст", text: $editDraftText)
            Button("Отмена", role: .cancel) { editingMessage = nil }
            Button("Переотправить") {
                if let m = editingMessage {
                    chatStore.editAndResend(messageId: m.id, newPrompt: editDraftText, router: gateway.router, sshStore: sshStore, netHealth: netHealth)
                }
                editingMessage = nil
            }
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

    // MARK: - Top Bar (Ultra-Clean: only Menu, Model Name, and New Chat / More)

    private func activeSmartCard(for conv: MobileConversation?) -> SmartModelCard? {
        guard let c = conv,
              let p = AetherProvider(rawValue: c.provider.lowercased()),
              !c.model.isEmpty else {
            return nil
        }
        return ModelCatalogParser.resolveActiveCard(
            providerRaw: c.provider,
            modelId: c.model,
            models: chatStore.models(for: p, router: gateway.router),
            smartGrouping: chatStore.preferences.smartModelGrouping
        )
    }

    private func geminiTopBar(conv: MobileConversation?, ready: [AetherProvider], isEmptyChat: Bool) -> some View {
        let activeCard = activeSmartCard(for: conv)
        return HStack(spacing: 10) {
            // Left circular hamburger menu button
            Button {
                isComposerFocused = false
                dismissMobileKeyboard()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.88)) {
                    showLeftDrawer = true
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.92))
                    .frame(width: 36, height: 36)
                    .background(theme.pill)
                    .overlay(Circle().stroke(theme.border, lineWidth: 1))
                    .clipShape(Circle())
            }

            // Full-width spacious model selector (reasoning & spend live cleanly in the bottom chip strip!)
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
                    Text(activeCard?.displayName ?? activeModelLabel(conv: conv, ready: ready))
                        .font(.system(size: 15.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.95))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(theme.muted)
                }
                .padding(.vertical, 6)
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            if isEmptyChat {
                Button {
                    isComposerFocused = false
                    dismissMobileKeyboard()
                    if ready.isEmpty {
                        showKeysSheet = true
                    } else {
                        settingsInitialTab = .general
                        showSettingsSheet = true
                    }
                } label: {
                    Image(systemName: ready.isEmpty ? "key.fill" : "slider.horizontal.3")
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.88))
                        .frame(width: 36, height: 36)
                        .background(theme.pill)
                        .overlay(Circle().stroke(theme.border, lineWidth: 1))
                        .clipShape(Circle())
                }
            } else {
                HStack(spacing: 0) {
                    Button {
                        isComposerFocused = false
                        dismissMobileKeyboard()
                        chatStore.createNewChat(router: gateway.router)
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.88))
                            .frame(width: 36, height: 36)
                    }

                    Menu {
                        if (conv?.messages.count ?? 0) >= 4 {
                            Button {
                                chatStore.compressActiveChat(router: gateway.router)
                            } label: {
                                Label(
                                    chatStore.isCompressingChat ? "Сжимаю историю…" : "Сжать историю чата",
                                    systemImage: "arrow.down.right.and.arrow.up.left"
                                )
                            }
                            .disabled(chatStore.isStreaming || chatStore.isCompressingChat)
                        }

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
        VStack(spacing: 18) {
            Spacer()

            AetherOrbitLogoView(size: 72, isActive: true)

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

            // Clean laconic chip strip above composer: Mode (Universal/Chat/Code + SSH/Python) · Reasoning · Spend/Sub · Attachments
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    // 1. Agent Mode + Script Runtime Menu Chip
                    Menu {
                        Section("Режим работы") {
                            ForEach(MobilePersona.all) { p in
                                Button {
                                    chatStore.updateActivePersona(p.id)
                                } label: {
                                    Label(p.name, systemImage: activePersona.id == p.id ? "checkmark" : p.icon)
                                }
                            }
                        }
                        if activePersona.id != "chat" {
                            Section("Среда скриптов (Эксперим.)") {
                                Button {
                                    sshStore.setActiveTarget(SSHProfileStore.targetLocalPython)
                                } label: {
                                    Label("Python (iPhone · Pyodide)", systemImage: sshStore.isLocalPythonSelected ? "checkmark" : "cpu")
                                }
                                ForEach(sshStore.profiles) { prof in
                                    Button {
                                        sshStore.setActiveTarget(prof.id)
                                    } label: {
                                        Label("SSH · \(prof.name)", systemImage: sshStore.activeTargetId == prof.id ? "checkmark" : "terminal.fill")
                                    }
                                }
                                Button {
                                    sshStore.setActiveTarget(SSHProfileStore.targetOff)
                                } label: {
                                    Label("Только быстрые инструменты", systemImage: !sshStore.isAgentToolsEnabled ? "checkmark" : "bolt")
                                }
                            }
                            Section("Подтверждение команд") {
                                ForEach(AgentApprovalMode.allCases) { mode in
                                    Button {
                                        sshStore.setApprovalMode(mode)
                                    } label: {
                                        Label(mode.shortLabel, systemImage: sshStore.approvalMode == mode ? "checkmark" : "shield")
                                    }
                                }
                            }
                            Divider()
                            Button {
                                showSSHSheet = true
                            } label: {
                                Label("Настроить SSH и Python…", systemImage: "server.rack")
                            }
                        }
                    } label: {
                        let envSuffix: String = {
                            if activePersona.id == "chat" { return "" }
                            if let ssh = sshStore.activeSSHProfile { return " · SSH \(ssh.name)" }
                            return ""
                        }()
                        HStack(spacing: 5) {
                            Circle()
                                .fill(activePersona.id == "chat" ? theme.muted : theme.accentBlue)
                                .frame(width: 5.5, height: 5.5)
                            Text(activePersona.name + envSuffix)
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.90))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(theme.muted)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(theme.pill)
                        .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                        .clipShape(Capsule())
                    }

                    // 2. Reasoning Effort Switcher Chip (moved cleanly out of top bar!)
                    if let card = activeSmartCard(for: conv), (card.isVariantMerged || card.isReasoningCapable) {
                        if card.isVariantMerged {
                            let currentVar = card.activeVariant(for: conv?.model ?? "")
                            let label = currentVar?.effort.shortLabel ?? "Уров."
                            Menu {
                                Section("Уровень (из ID модели)") {
                                    ForEach(card.variants) { v in
                                        Button {
                                            chatStore.updateActiveModel(
                                                provider: card.provider.rawValue,
                                                model: v.model.id,
                                                reasoningEffort: "auto"
                                            )
                                        } label: {
                                            if conv?.model == v.model.id {
                                                Label("\(v.effort.shortLabel)  (\(v.model.id))", systemImage: "checkmark")
                                            } else {
                                                Text("\(v.effort.shortLabel)  (\(v.model.id))")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "brain")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(label)
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .fixedSize(horizontal: true, vertical: false)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 8, weight: .semibold))
                                }
                                .foregroundColor(Color(red: 0.52, green: 0.96, blue: 0.66))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(theme.accentBlue.opacity(0.14))
                                .overlay(Capsule().stroke(theme.accentBlue.opacity(0.36), lineWidth: 1))
                                .clipShape(Capsule())
                            }
                        } else {
                            let curEff = AetherReasoningEffort(rawValue: conv?.reasoningEffort ?? "auto") ?? .auto
                            Menu {
                                Section("Уровень мышления (API)") {
                                    ForEach(AetherReasoningEffort.allCases) { level in
                                        Button {
                                            chatStore.updateActiveReasoningEffort(level.rawValue)
                                        } label: {
                                            if level == curEff {
                                                Label(level.shortLabel, systemImage: "checkmark")
                                            } else {
                                                Text(level.shortLabel)
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "brain")
                                        .font(.system(size: 10, weight: .semibold))
                                    if curEff != .auto {
                                        Text(curEff.shortLabel)
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 8, weight: .semibold))
                                }
                                .foregroundColor(curEff == .auto ? theme.muted : Color(red: 0.52, green: 0.96, blue: 0.66))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(curEff == .auto ? theme.pill : theme.accentBlue.opacity(0.14))
                                .overlay(
                                    Capsule().stroke(
                                        curEff == .auto ? theme.border : theme.accentBlue.opacity(0.36),
                                        lineWidth: 1
                                    )
                                )
                                .clipShape(Capsule())
                            }
                        }
                    }

                    // 3. Real-time Spend / Subscription Chip (opens Spend tab in Settings)
                    if !ready.isEmpty {
                        let activeProvEnum = AetherProvider(rawValue: (conv?.provider ?? "").lowercased())
                        let isSub2Active = (activeProvEnum?.isSub2API == true && gateway.keyStore.sub2apiIsSubscription(for: activeProvEnum!))
                        let pillText: String = {
                            if isSub2Active, let ap = activeProvEnum {
                                if let bal = netHealth.providerBalances[ap], bal.ok {
                                    return "Подп."
                                }
                                return "0 ₽"
                            }
                            return AetherModelInfo.formatRubPrice(chatStore.liveTodaySpendRub)
                        }()

                        Button {
                            isComposerFocused = false
                            dismissMobileKeyboard()
                            settingsInitialTab = .spend
                            showSettingsSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                if chatStore.isStreaming {
                                    Circle()
                                        .fill(theme.accentBlue)
                                        .frame(width: 5.5, height: 5.5)
                                }
                                Text(pillText)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor((isSub2Active || chatStore.isStreaming) ? theme.accentBlue : .white.opacity(0.76))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(theme.pill)
                            .overlay(
                                Capsule().stroke(
                                    (isSub2Active || chatStore.isStreaming) ? theme.accentBlue.opacity(0.38) : theme.border,
                                    lineWidth: 1
                                )
                            )
                            .clipShape(Capsule())
                        }
                    }

                    if chatStore.preferences.strictTokenSaver {
                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill")
                                .font(.caption2)
                                .foregroundColor(.yellow)
                            Text("Эконом")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.white)
                                .fixedSize(horizontal: true, vertical: false)
                            Button {
                                chatStore.preferences.strictTokenSaver = false
                                chatStore.savePreferences()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(theme.muted)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.yellow.opacity(0.14))
                        .overlay(Capsule().stroke(Color.yellow.opacity(0.42), lineWidth: 1))
                        .clipShape(Capsule())
                    }

                    if webSearchEnabled {
                        HStack(spacing: 5) {
                            Image(systemName: "globe")
                                .font(.caption2)
                                .foregroundColor(theme.accentBlue)
                            Text("Поиск")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.white)
                                .fixedSize(horizontal: true, vertical: false)
                            Button {
                                webSearchEnabled = false
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(theme.muted)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(theme.accentBlue.opacity(0.14))
                        .overlay(Capsule().stroke(theme.accentBlue.opacity(0.42), lineWidth: 1))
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
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(theme.card)
                        .overlay(Capsule().stroke(theme.borderBright, lineWidth: 1))
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 16)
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
                            .foregroundColor(.black)
                            .frame(width: 36, height: 36)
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
                    // Matrix emerald waveform circle launches Hands-Free Live Voice mode
                    Button {
                        isComposerFocused = false
                        dismissMobileKeyboard()
                        showLiveVoiceModal = true
                    } label: {
                        Image(systemName: "waveform")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundColor(.black)
                            .frame(width: 36, height: 36)
                            .background(theme.accentBlue)
                            .clipShape(Circle())
                    }
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(isEmptyChat ? Color(red: 0.04, green: 0.07, blue: 0.05).opacity(0.84) : theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(
                        voice.isListening
                            ? Color.red.opacity(0.75)
                            : (isEmptyChat ? theme.borderBright : theme.border),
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
            webSearchEnabled: webSearchEnabled,
            sshStore: sshStore,
            netHealth: netHealth,
            router: gateway.router
        )
    }

    private func findFirstImageGenModel(ready: [AetherProvider]) -> (AetherProvider, AetherModelInfo)? {
        for p in ready {
            let list = chatStore.models(for: p, router: gateway.router)
            if let imgM = list.first(where: { $0.isImageGeneration }) {
                return (p, imgM)
            }
        }
        return nil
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
            return "Aether Auto · \(chatStore.preferences.autoRouter.strategy.shortLabel)"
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
    let webSearchEnabled: Bool
    let strictTokenSaver: Bool
    @Binding var selectedPhotoItem: PhotosPickerItem?
    let onPickCamera: () -> Void
    let onPickDocument: () -> Void
    let onToggleWebSearch: () -> Void
    let onToggleTokenSaver: () -> Void
    let onOpenSSH: () -> Void
    let onPickImageGenMode: () -> Void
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
                        Button(action: onToggleWebSearch) {
                            sheetListRow(
                                icon: "globe",
                                title: "Поиск в интернете",
                                subtitle: "Актуальные факты и ссылки для любой модели",
                                badge: webSearchEnabled ? "Вкл" : nil,
                                accent: webSearchEnabled
                            )
                        }
                        .buttonStyle(.plain)

                        Button(action: onOpenSSH) {
                            sheetListRow(
                                icon: "terminal.fill",
                                title: "SSH-серверы и Python-агент",
                                subtitle: "VPS, ПК, CloudCompute SSH + локальный Python на iPhone",
                                badge: nil,
                                accent: false
                            )
                        }
                        .buttonStyle(.plain)

                        Button(action: onToggleTokenSaver) {
                            sheetListRow(
                                icon: "bolt.fill",
                                title: "Жёсткая экономия токенов",
                                subtitle: "4 последних сообщения, сжатые фото, краткий ответ",
                                badge: strictTokenSaver ? "Вкл" : nil,
                                accent: strictTokenSaver
                            )
                        }
                        .buttonStyle(.plain)

                        Button(action: onPickImageGenMode) {
                            sheetListRow(
                                icon: "photo.badge.plus",
                                title: "Создать картинку",
                                subtitle: "Nano Banana, Gemini Image, DALL-E, Flux, Imagen",
                                badge: nil,
                                accent: false
                            )
                        }
                        .buttonStyle(.plain)

                        Divider()
                            .background(Color.white.opacity(0.08))
                            .padding(.vertical, 4)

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
                                title: "API-ключи и sub2api",
                                subtitle: "sub2api, CloudCompute, OpenRouter, Groq, Mistral…",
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
    let statusPhaseText: String
    let canRegenerate: Bool
    let isSpeaking: Bool
    let onToggleSpeak: () -> Void
    let onRegenerate: () -> Void
    let onEditUserMessage: () -> Void
    let onApproveTool: () -> Void
    let onApproveToolTurbo: () -> Void
    let onDenyTool: () -> Void

    @State private var thinkingExpanded = false
    @State private var copied = false
    @State private var savedImageIdx: Int? = nil
    @State private var copiedImageIdx: Int? = nil
    @State private var fullscreenImage: UIImage? = nil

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
                .contextMenu {
                    if !message.content.isEmpty {
                        Button {
                            UIPasteboard.general.string = message.content
                        } label: {
                            Label("Копировать", systemImage: "doc.on.doc")
                        }
                        Button {
                            onEditUserMessage()
                        } label: {
                            Label("Изменить и переотправить", systemImage: "pencil")
                        }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                let genImgs = message.generatedImages ?? []
                let hasGenImgs = !genImgs.isEmpty
                let genFiles = message.generatedFiles ?? []
                let hasGenFiles = !genFiles.isEmpty
                let genArts = message.generatedArtifacts ?? []
                let hasGenArts = !genArts.isEmpty
                let toolCalls = message.toolCalls ?? []
                let hasTools = !toolCalls.isEmpty
                let hasReasoning = !(message.reasoning ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let isImageModel = AetherModelInfo.isImageGenerationModel(id: message.model ?? "")

                // Unified 2-level Antigravity-style Thinking & Agent Steps Accordion
                if hasReasoning || hasTools {
                    AgentActivityAccordionView(
                        reasoning: message.reasoning,
                        toolCalls: toolCalls,
                        isStreaming: isStreaming,
                        statusPhaseText: statusPhaseText,
                        onApproveTool: onApproveTool,
                        onApproveToolTurbo: onApproveToolTurbo,
                        onDenyTool: onDenyTool
                    )
                }

                if isStreaming && message.content.isEmpty && !hasGenImgs && !hasGenFiles && !hasGenArts && !hasTools && !hasReasoning {
                    HStack(spacing: 8) {
                        AetherOrbitLogoView(size: 20, isActive: true)
                        let phaseLabel = statusPhaseText.isEmpty
                            ? (isImageModel ? "Рисую изображение…" : "Думаю…")
                            : statusPhaseText
                        Text(phaseLabel)
                            .font(GeminiTheme.bodyFont(for: fontSizeKey))
                            .foregroundColor(theme.muted)
                    }
                } else {
                    if hasGenFiles {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(genFiles) { f in
                                AgentGeneratedFileCardView(file: f)
                            }
                        }
                    }

                    if hasGenArts {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(genArts) { art in
                                AgentHTMLArtifactCardView(artifact: art)
                            }
                        }
                    }

                    if hasGenImgs {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(genImgs.enumerated()), id: \.offset) { idx, b64 in
                                if let data = Data(base64Encoded: b64),
                                   let uiImg = UIImage(data: data) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Image(uiImage: uiImg)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(maxWidth: .infinity, maxHeight: 420)
                                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                    .stroke(theme.borderBright, lineWidth: 1)
                                            )
                                            .onTapGesture {
                                                fullscreenImage = uiImg
                                            }

                                        HStack(spacing: 10) {
                                            Button {
                                                UIImageWriteToSavedPhotosAlbum(uiImg, nil, nil, nil)
                                                savedImageIdx = idx
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                                                    if savedImageIdx == idx { savedImageIdx = nil }
                                                }
                                            } label: {
                                                Label(
                                                    savedImageIdx == idx ? "Сохранено" : "В Фото",
                                                    systemImage: savedImageIdx == idx ? "checkmark" : "square.and.arrow.down"
                                                )
                                                .font(.caption.weight(.medium))
                                                .foregroundColor(savedImageIdx == idx ? .green : .white.opacity(0.9))
                                                .padding(.horizontal, 11)
                                                .padding(.vertical, 6)
                                                .background(theme.card)
                                                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                                                .clipShape(Capsule())
                                            }

                                            Button {
                                                UIPasteboard.general.image = uiImg
                                                copiedImageIdx = idx
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                                    if copiedImageIdx == idx { copiedImageIdx = nil }
                                                }
                                            } label: {
                                                Label(
                                                    copiedImageIdx == idx ? "Скопировано" : "Копировать",
                                                    systemImage: copiedImageIdx == idx ? "checkmark" : "doc.on.doc"
                                                )
                                                .font(.caption.weight(.medium))
                                                .foregroundColor(copiedImageIdx == idx ? .green : .white.opacity(0.9))
                                                .padding(.horizontal, 11)
                                                .padding(.vertical, 6)
                                                .background(theme.card)
                                                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                                                .clipShape(Capsule())
                                            }

                                            Button {
                                                fullscreenImage = uiImg
                                            } label: {
                                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundColor(.white.opacity(0.85))
                                                    .padding(7)
                                                    .background(theme.card)
                                                    .overlay(Circle().stroke(theme.border, lineWidth: 1))
                                                    .clipShape(Circle())
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !message.content.isEmpty {
                        MobileRichMarkdownView(
                            rawText: message.content,
                            fontSizeKey: fontSizeKey,
                            oled: theme.oled
                        )
                    }
                }

                // Real-time streaming RUB telemetry bar
                if isStreaming {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        let shortModel = (message.model ?? "").split(separator: "/").last.map(String.init) ?? ""
                        let effortBadge = message.reasoningEffort.flatMap { AetherReasoningEffort(rawValue: $0)?.badgeLabel }
                        let totalToks = (message.promptTokens ?? 0) + (message.completionTokens ?? 0)
                        let costText = AetherModelInfo.formatRubPrice(message.costRub ?? 0)
                        Text(
                            [
                                shortModel.isEmpty ? nil : shortModel,
                                effortBadge,
                                totalToks > 0 ? "\(formatCompactTokens(totalToks)) ток." : nil,
                                costText
                            ]
                            .compactMap { $0 }
                            .joined(separator: " · ")
                        )
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.green.opacity(0.9))
                        .lineLimit(1)
                        Spacer()
                    }
                    .padding(.top, 2)
                }

                // Minimal Gemini icon action row underneath response
                if !isStreaming && (!message.content.isEmpty || hasGenImgs) {
                    HStack(spacing: 16) {
                        if !message.content.isEmpty {
                            Button {
                                UIPasteboard.general.string = message.content
                                copied = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                            } label: {
                                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 14))
                                    .foregroundColor(copied ? .green : theme.muted)
                            }
                        }

                        if canRegenerate {
                            Button(action: onRegenerate) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 14))
                                    .foregroundColor(theme.muted)
                            }
                        }

                        Spacer(minLength: 4)

                        let totalToks: Int = {
                            if let p = message.promptTokens, let c = message.completionTokens, (p + c) > 0 {
                                return p + c
                            }
                            return mobileApproxTokens(message.content + (message.reasoning ?? ""))
                        }()
                        let shortModel = (message.model ?? "").split(separator: "/").last.map(String.init) ?? ""
                        let effortBadge = message.reasoningEffort.flatMap { AetherReasoningEffort(rawValue: $0)?.badgeLabel }
                        let costPart = message.costRub.map { AetherModelInfo.formatRubPrice($0) }
                        let metaText = [
                            shortModel.isEmpty ? nil : shortModel,
                            effortBadge,
                            totalToks > 0 ? "\(formatCompactTokens(totalToks)) ток." : nil,
                            costPart
                        ]
                        .compactMap { $0 }
                        .joined(separator: " · ")

                        if !metaText.isEmpty {
                            Text(metaText)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(theme.muted.opacity(0.82))
                                .lineLimit(1)
                        }

                        if !message.content.isEmpty {
                            Button(action: onToggleSpeak) {
                                Image(systemName: isSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                                    .font(.system(size: 14))
                                    .foregroundColor(isSpeaking ? .white : theme.muted)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fullScreenCover(isPresented: Binding(
                get: { fullscreenImage != nil },
                set: { if !$0 { fullscreenImage = nil } }
            )) {
                if let img = fullscreenImage {
                    GeneratedImageFullscreenView(image: img) {
                        fullscreenImage = nil
                    }
                }
            }
        }
    }
}

private struct GeneratedImageFullscreenView: View {
    let image: UIImage
    let onClose: () -> Void
    @State private var saved = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 52)

            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Circle())
                }
                Spacer()
                Button {
                    UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                    saved = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { saved = false }
                } label: {
                    Label(saved ? "Сохранено" : "Сохранить", systemImage: saved ? "checkmark" : "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(saved ? .green : .white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Hands-Free Live Voice Mode (Gemini / ChatGPT Live Style)

private struct GeminiLiveVoiceOverlay: View {
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var sshStore: SSHProfileStore
    @ObservedObject var voice: MobileVoiceManager
    let onClose: () -> Void

    @State private var isMuted = false
    @State private var liveStateText = "Слушаю…"
    @State private var transcript = ""
    @State private var pulse = false
    @State private var awaitingAssistantReply = false

    private func startListeningCycle() {
        guard !isMuted else {
            liveStateText = "Микрофон на паузе"
            return
        }
        transcript = ""
        liveStateText = "Слушаю…"
        gateway.backgroundKeeper.suspendForMicrophone()
        voice.startLiveListening(
            onTranscript: { text in
                transcript = text
            },
            onSilenceAutoSend: { finalPrompt in
                guard !finalPrompt.isEmpty else { return }
                liveStateText = "Думаю…"
                awaitingAssistantReply = true
                chatStore.send(prompt: finalPrompt, sshStore: sshStore, router: gateway.router)
            }
        )
    }

    var body: some View {
        let lastAssistantText = chatStore.activeConversation?.messages.last(where: { $0.role == "assistant" })?.content ?? ""
        let matrixGreen = Color(red: 0.14, green: 0.88, blue: 0.44)
        let deepGreen = Color(red: 0.05, green: 0.56, blue: 0.27)

        ZStack {
            Color.black.ignoresSafeArea()

            RadialGradient(
                colors: [
                    (voice.isSpeaking ? Color(red: 0.42, green: 0.98, blue: 0.64) : (chatStore.isStreaming ? deepGreen : matrixGreen)).opacity(0.28),
                    Color.clear
                ],
                center: .center,
                startRadius: 20,
                endRadius: 240
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(voice.isListening ? matrixGreen : (voice.isSpeaking ? Color(red: 0.56, green: 1.0, blue: 0.72) : .orange))
                            .frame(width: 8, height: 8)
                        Text("Aether Live")
                            .font(.headline.weight(.semibold))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Button {
                        voice.stopListening()
                        voice.stopSpeaking()
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.white.opacity(0.10))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                Spacer()

                // Animated Matrix Live Orb
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: voice.isSpeaking
                                    ? [Color(red: 0.56, green: 1.0, blue: 0.72), matrixGreen]
                                    : [matrixGreen, deepGreen],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: pulse ? 154 : 132, height: pulse ? 154 : 132)
                        .blur(radius: 26)
                        .opacity(0.55)

                    Circle()
                        .fill(Color(red: 0.05, green: 0.09, blue: 0.06))
                        .frame(width: 118, height: 118)
                        .overlay(Circle().stroke(matrixGreen.opacity(0.45), lineWidth: 1.5))

                    AetherOrbitLogoView(size: 86, isActive: true)
                }
                .onTapGesture {
                    if voice.isSpeaking {
                        voice.stopSpeaking()
                        startListeningCycle()
                    } else if chatStore.isStreaming {
                        chatStore.stopStreaming()
                        awaitingAssistantReply = false
                        startListeningCycle()
                    } else if !voice.isListening {
                        isMuted = false
                        startListeningCycle()
                    }
                }

                Text(liveStateText)
                    .font(.title3.weight(.medium))
                    .foregroundColor(.white)

                if !transcript.isEmpty {
                    Text(transcript)
                        .font(.body)
                        .foregroundColor(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                        .padding(.horizontal, 28)
                } else if voice.isSpeaking && !lastAssistantText.isEmpty {
                    Text(lastAssistantText)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .lineLimit(5)
                        .padding(.horizontal, 28)
                }

                if let err = voice.errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.orange)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                Spacer()

                // Bottom Hands-Free Controls
                HStack(spacing: 28) {
                    Button {
                        isMuted.toggle()
                        if isMuted {
                            voice.stopListening()
                            liveStateText = "Микрофон на паузе"
                        } else {
                            startListeningCycle()
                        }
                    } label: {
                        Image(systemName: isMuted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 22))
                            .foregroundColor(isMuted ? .red : .white)
                            .frame(width: 60, height: 60)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Circle())
                    }

                    Button {
                        voice.stopListening()
                        voice.stopSpeaking()
                        if chatStore.isStreaming { chatStore.stopStreaming() }
                        onClose()
                    } label: {
                        Image(systemName: "phone.down.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.white)
                            .frame(width: 66, height: 66)
                            .background(Color.red.opacity(0.9))
                            .clipShape(Circle())
                    }
                }
                .padding(.bottom, 36)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            gateway.backgroundKeeper.suspendForMicrophone()
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
            voice.onSpeechFinished = {
                if !isMuted {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        startListeningCycle()
                    }
                }
            }
            // Start microphone after fullScreenCover transition & BackgroundKeeper suspend settle
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
                startListeningCycle()
            }
        }
        .onDisappear {
            voice.onSpeechFinished = nil
            voice.stopListening()
            voice.stopSpeaking()
            gateway.backgroundKeeper.resumeAfterMicrophone()
        }
        .onChange(of: chatStore.isStreaming) { streaming in
            if !streaming && awaitingAssistantReply {
                awaitingAssistantReply = false
                if let last = chatStore.activeConversation?.messages.last,
                   last.role == "assistant",
                   !last.content.isEmpty {
                    liveStateText = "Говорю…"
                    voice.speak(messageId: last.id, text: last.content)
                } else {
                    startListeningCycle()
                }
            }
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
    @State private var selectedFolderId: String = ""
    @State private var renamingConv: MobileConversation?
    @State private var renameDraft = ""

    private var filtered: [MobileConversation] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = chatStore.sortedConversations.filter { conv in
            if !selectedFolderId.isEmpty && conv.folderTag != selectedFolderId {
                return false
            }
            guard !q.isEmpty else { return true }
            return conv.title.lowercased().contains(q)
                || conv.messages.contains(where: { $0.content.lowercased().contains(q) })
        }
        return list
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

            // Folder / Tag Filter Pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    drawerFolderPill(id: "", name: "Все", icon: "tray.full")
                    ForEach(MobileChatFolder.all) { folder in
                        drawerFolderPill(id: folder.id, name: folder.name, icon: folder.icon)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }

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

    private func drawerFolderPill(id: String, name: String, icon: String) -> some View {
        let active = selectedFolderId == id
        return Button {
            selectedFolderId = id
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(name)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundColor(active ? .black : .white.opacity(0.84))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(active ? Color.white : Color.white.opacity(0.08))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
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
                    HStack(spacing: 5) {
                        Text(conv.title)
                            .font(.subheadline.weight(isActive ? .semibold : .regular))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if let folder = MobileChatFolder.find(conv.folderTag) {
                            Text(folder.name)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(theme.accentBlue)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(theme.accentBlue.opacity(0.18))
                                .clipShape(Capsule())
                        }
                    }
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
            Menu {
                Button {
                    chatStore.updateFolderTag(conv.id, tag: "")
                } label: {
                    Label("Без папки", systemImage: conv.folderTag.isEmpty ? "checkmark" : "folder")
                }
                ForEach(MobileChatFolder.all) { folder in
                    Button {
                        chatStore.updateFolderTag(conv.id, tag: folder.id)
                    } label: {
                        Label(folder.name, systemImage: conv.folderTag == folder.id ? "checkmark" : folder.icon)
                    }
                }
            } label: {
                Label("Папка / Тег", systemImage: "folder")
            }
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

// MARK: - 3-Level Smart Model Catalog (Brand -> Series -> Model + Dual-Mode Slider)

private enum MobileModelSourceTab: Hashable {
    case all
    case favorites
    case api(AetherProvider)
}

private enum MobileModelSortOrder: String, CaseIterable {
    case popular = "Популярные"
    case cheapest = "Дешевле ₽"
    case alphabetical = "А–Я"
}

private enum MobileModelQuickFilter: String, CaseIterable {
    case all = "Все"
    case free = "Бесплатные"
    case reasoning = "Думающие"
    case vision = "Фото"
}

struct MobileModelPickerSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var netHealth: NetworkHealthMonitor
    let onOpenKeys: () -> Void
    let onOpenAutoSettings: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var selectedSource: MobileModelSourceTab = .all
    @State private var sortOrder: MobileModelSortOrder = .popular
    @State private var quickFilter: MobileModelQuickFilter = .all
    @State private var expandedBrands: Set<String> = []
    @State private var expandedSeries: Set<String> = []
    @State private var showUnavailableSection = false
    @State private var pingingModelKey: String? = nil
    @State private var customProvider: AetherProvider = .cloudcompute
    @State private var customModelId = ""

    private var showsManualApiSection: Bool {
        switch selectedSource {
        case .all, .api: return true
        case .favorites: return false
        }
    }

    private func brandColor(_ brand: String) -> Color {
        switch brand {
        case "Anthropic": return Color(red: 0.90, green: 0.56, blue: 0.36)
        case "OpenAI": return Color(red: 0.22, green: 0.80, blue: 0.62)
        case "Google": return Color(red: 0.32, green: 0.58, blue: 1.0)
        case "DeepSeek": return Color(red: 0.42, green: 0.54, blue: 1.0)
        case "xAI": return Color.white.opacity(0.9)
        case "Meta": return Color(red: 0.24, green: 0.56, blue: 0.98)
        case "Qwen": return Color(red: 0.60, green: 0.44, blue: 1.0)
        case "Mistral": return Color(red: 1.0, green: 0.52, blue: 0.22)
        case "NVIDIA": return Color(red: 0.46, green: 0.78, blue: 0.16)
        case "Perplexity": return Color(red: 0.18, green: 0.74, blue: 0.78)
        case "Cohere": return Color(red: 0.82, green: 0.44, blue: 0.64)
        default: return Color.gray
        }
    }

    private func isCardFavorite(_ card: SmartModelCard) -> Bool {
        card.variants.contains(where: { chatStore.isFavorite(provider: card.provider.rawValue, model: $0.model.id) })
            || chatStore.isFavorite(provider: card.provider.rawValue, model: card.defaultModel.id)
    }

    private func isCardUnavailable(_ card: SmartModelCard) -> Bool {
        if card.isVariantMerged {
            return card.variants.allSatisfy { netHealth.isMarkedUnavailable(provider: card.provider, modelId: $0.model.id) }
        }
        return netHealth.isMarkedUnavailable(provider: card.provider, modelId: card.defaultModel.id)
    }

    private func buildBrandGroups(ready: [AetherProvider], query: String) -> (available: [SmartBrandGroup], unavailable: [SmartModelCard]) {
        let visibleAPIs: [AetherProvider] = {
            switch selectedSource {
            case .all, .favorites: return ready
            case .api(let p): return ready.contains(p) ? [p] : []
            }
        }()

        let smartOn = chatStore.preferences.smartModelGrouping
        var availableCards: [SmartModelCard] = []
        var unavailableCards: [SmartModelCard] = []

        for provider in visibleAPIs {
            let rawModels = chatStore.models(for: provider, router: gateway.router)
            let providerCards = ModelCatalogParser.buildCards(
                for: provider,
                models: rawModels,
                smartGrouping: smartOn
            )

            for card in providerCards {
                if case .favorites = selectedSource {
                    if !isCardFavorite(card) { continue }
                }

                switch quickFilter {
                case .all: break
                case .free: if !card.isFree { continue }
                case .reasoning: if !card.isReasoningCapable && !card.isVariantMerged { continue }
                case .vision: if !card.supportsVision { continue }
                }

                if !query.isEmpty {
                    let variantIds = card.variants.map(\.model.id).joined(separator: " ")
                    let hay = "\(card.displayName) \(card.series) \(card.brand) \(card.provider.displayName) \(card.defaultModel.id) \(variantIds)".lowercased()
                    if !hay.contains(query) { continue }
                }

                if isCardUnavailable(card) {
                    unavailableCards.append(card)
                } else {
                    availableCards.append(card)
                }
            }
        }

        let byBrand = Dictionary(grouping: availableCards, by: \.brand)
        let orderIndex = Dictionary(uniqueKeysWithValues: AetherModelInfo.brandOrder.enumerated().map { ($0.element, $0.offset) })

        let groups: [SmartBrandGroup] = byBrand.map { brand, brandCards in
            let bySeries = Dictionary(grouping: brandCards, by: \.series)
            let seriesGroups: [SmartSeriesGroup] = bySeries.map { series, cards in
                let sortedCards: [SmartModelCard]
                switch sortOrder {
                case .popular:
                    sortedCards = cards.sorted { lhs, rhs in
                        let lFav = isCardFavorite(lhs)
                        let rFav = isCardFavorite(rhs)
                        if lFav != rFav { return lFav }
                        if lhs.isVariantMerged != rhs.isVariantMerged { return lhs.isVariantMerged }
                        if lhs.isReasoningCapable != rhs.isReasoningCapable { return lhs.isReasoningCapable }
                        return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
                    }
                case .cheapest:
                    sortedCards = cards.sorted { lhs, rhs in
                        if lhs.blendedRate != rhs.blendedRate { return lhs.blendedRate < rhs.blendedRate }
                        return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
                    }
                case .alphabetical:
                    sortedCards = cards.sorted {
                        $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
                    }
                }
                return SmartSeriesGroup(brand: brand, series: series, cards: sortedCards)
            }
            .sorted { lhs, rhs in
                lhs.series.localizedStandardCompare(rhs.series) == .orderedDescending
            }

            return SmartBrandGroup(brand: brand, seriesGroups: seriesGroups)
        }
        .sorted { lhs, rhs in
            if sortOrder == .cheapest {
                if lhs.hasFree != rhs.hasFree { return lhs.hasFree }
                if lhs.minInputUsd != rhs.minInputUsd { return lhs.minInputUsd < rhs.minInputUsd }
            }
            let lIdx = orderIndex[lhs.brand] ?? 999
            let rIdx = orderIndex[rhs.brand] ?? 999
            if lIdx != rIdx { return lIdx < rIdx }
            return lhs.brand < rhs.brand
        }

        return (groups, unavailableCards.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending })
    }

    var body: some View {
        let ready = chatStore.readyProviders(using: gateway.router)
        let conv = chatStore.activeConversation
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let rubRate = chatStore.preferences.rubPerUsd > 0 ? chatStore.preferences.rubPerUsd : 92.0
        let smartOn = chatStore.preferences.smartModelGrouping
        let catalog = buildBrandGroups(ready: ready, query: q)
        let brandGroups = catalog.available
        let unavailableCards = catalog.unavailable
        let totalVisibleCount = brandGroups.reduce(0) { $0 + $1.totalCards }
        let autoExpandAll = !q.isEmpty || selectedSource == .favorites || quickFilter != .all || brandGroups.count <= 2

        NavigationStack {
            VStack(spacing: 0) {
                if !ready.isEmpty {
                    // Row 1: Combined ("Все") + Favorites + Per-provider tabs
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            sourceTabPill(title: "Все (\(totalVisibleCount))", dotGreen: false, tab: .all)
                            sourceTabPill(title: "⭐", dotGreen: false, tab: .favorites)
                            ForEach(ready, id: \.rawValue) { p in
                                let ping = netHealth.providerPings[p]
                                let pillTitle: String = {
                                    if let ms = ping?.latencyMs, ping?.ok == true {
                                        return "\(p.displayName) · \(ms)мс"
                                    }
                                    return p.displayName
                                }()
                                sourceTabPill(
                                    title: pillTitle,
                                    dotGreen: ping?.ok ?? true,
                                    tab: .api(p)
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .padding(.bottom, 6)
                    }

                    // Search field
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("Поиск: Neon, Argon, Fable, GPT, Claude...", text: $search)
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
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
                    .padding(.horizontal, 14)
                    .padding(.bottom, 7)

                    // Row 2: Sort menu + Quick filter pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            Menu {
                                ForEach(MobileModelSortOrder.allCases, id: \.self) { order in
                                    Button {
                                        sortOrder = order
                                    } label: {
                                        if sortOrder == order {
                                            Label(order.rawValue, systemImage: "checkmark")
                                        } else {
                                            Text(order.rawValue)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up.arrow.down")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(sortOrder.rawValue)
                                        .font(.caption2.weight(.semibold))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(red: 0.22, green: 0.44, blue: 0.98).opacity(0.26))
                                .overlay(Capsule().stroke(Color(red: 0.35, green: 0.58, blue: 1.0).opacity(0.45), lineWidth: 1))
                                .clipShape(Capsule())
                            }

                            ForEach(MobileModelQuickFilter.allCases, id: \.self) { filter in
                                let active = quickFilter == filter
                                Button {
                                    quickFilter = filter
                                } label: {
                                    Text(filter.rawValue)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(active ? .black : .white.opacity(0.86))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(active ? Color.white : Color.white.opacity(0.08))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }

                            // Micro-Ping batch check button (~1 token per text model, 0 RUB for image models)
                            if netHealth.isProbingModels {
                                Button {
                                    netHealth.cancelModelProbing()
                                } label: {
                                    HStack(spacing: 5) {
                                        ProgressView().scaleEffect(0.6)
                                        Text("Стоп \(netHealth.probeProgressText)")
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.red.opacity(0.35))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            } else {
                                Menu {
                                    ForEach(ready, id: \.rawValue) { p in
                                        let list = chatStore.models(for: p, router: gateway.router)
                                        Button {
                                            netHealth.probeProviderModels(provider: p, models: list, router: gateway.router)
                                        } label: {
                                            Label("Проверить \(p.displayName) (\(list.count))", systemImage: "waveform.path.ecg")
                                        }
                                    }
                                    if !netHealth.modelProbes.isEmpty {
                                        Divider()
                                        Button(role: .destructive) {
                                            netHealth.clearModelProbes()
                                        } label: {
                                            Label("Сбросить результаты проверок", systemImage: "arrow.counterclockwise")
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "waveform.path.ecg")
                                            .font(.system(size: 10, weight: .semibold))
                                        Text("Пинг (~1 ток.)")
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .foregroundColor(.green)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.green.opacity(0.16))
                                    .overlay(Capsule().stroke(Color.green.opacity(0.4), lineWidth: 1))
                                    .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 8)
                    }

                    Divider()
                }

                List {
                    if ready.isEmpty {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Нет подключённых API")
                                    .font(.subheadline.weight(.semibold))
                                Text("Добавьте API-ключ (CloudCompute, OpenRouter, Groq, Mistral, Gemini API или Custom / sub2api) — модели автоматически отсортируются по брендам и сериям.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Button("Добавить API-ключ") { onOpenKeys() }
                                    .buttonStyle(.borderedProminent)
                                    .padding(.top, 4)
                            }
                            .padding(.vertical, 6)
                        }
                    } else {
                        if selectedSource == .all && quickFilter == .all && ready.count >= 1 && (q.isEmpty || "авто auto".contains(q)) {
                            Section("Умный режим Auto") {
                                HStack(spacing: 10) {
                                    Button {
                                        chatStore.updateActiveModel(provider: "auto", model: "", reasoningEffort: "auto")
                                        dismiss()
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text("Aether Auto")
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundColor(.white)
                                                    Text(chatStore.preferences.autoRouter.strategy.shortLabel)
                                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                        .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Color(red: 0.14, green: 0.88, blue: 0.44).opacity(0.16))
                                                        .clipShape(Capsule())
                                                }
                                                let lockNote = chatStore.preferences.autoRouter.freeAndSubscriptionOnly ? " · Только 0 ₽" : ""
                                                Text("Подбор модели под задачу (\(ready.count) пров.\(lockNote))")
                                                    .font(.caption2)
                                                    .foregroundColor(.secondary)
                                            }
                                            Spacer()
                                            if conv?.provider == "auto" {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
                                            }
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        onOpenAutoSettings()
                                    } label: {
                                        Image(systemName: "slider.horizontal.3")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.85))
                                            .frame(width: 32, height: 32)
                                            .background(Color.white.opacity(0.08))
                                            .clipShape(Circle())
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }

                        if brandGroups.isEmpty {
                            Section {
                                Text("Ничего не найдено по текущему фильтру.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        } else {
                            ForEach(brandGroups) { group in
                                let brandExpanded = autoExpandAll || expandedBrands.contains(group.brand)
                                let showSeriesNesting = smartOn && (group.seriesGroups.count > 1 || (group.seriesGroups.first?.series != group.brand))

                                Section {
                                    // Level 1: Collapsible Brand Row (e.g. Google (8) ⌄)
                                    Button {
                                        withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                            if expandedBrands.contains(group.brand) {
                                                expandedBrands.remove(group.brand)
                                            } else {
                                                expandedBrands.insert(group.brand)
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Circle()
                                                .fill(brandColor(group.brand))
                                                .frame(width: 9, height: 9)
                                            Text(group.brand)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(.white)
                                            Text("\(group.totalCards)")
                                                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                                                .foregroundColor(.secondary)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Color.white.opacity(0.08))
                                                .clipShape(Capsule())
                                            Spacer()
                                            if group.hasFree {
                                                Text("Есть бесплатные")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundColor(.green)
                                            }
                                            Image(systemName: brandExpanded ? "chevron.down" : "chevron.right")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(.secondary)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if brandExpanded {
                                        ForEach(group.seriesGroups) { seriesGroup in
                                            if showSeriesNesting {
                                                let seriesKey = seriesGroup.id
                                                let seriesExpanded = autoExpandAll || expandedSeries.contains(seriesKey) || group.seriesGroups.count == 1

                                                // Level 2: Collapsible Series Sub-Row (e.g. Gemini 4 (3) ⌄)
                                                Button {
                                                    withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                                                        if expandedSeries.contains(seriesKey) {
                                                            expandedSeries.remove(seriesKey)
                                                        } else {
                                                            expandedSeries.insert(seriesKey)
                                                        }
                                                    }
                                                } label: {
                                                    HStack(spacing: 8) {
                                                        RoundedRectangle(cornerRadius: 2)
                                                            .fill(brandColor(group.brand).opacity(0.75))
                                                            .frame(width: 3, height: 15)
                                                        Text(seriesGroup.series)
                                                            .font(.caption.weight(.semibold))
                                                            .foregroundColor(.white.opacity(0.92))
                                                        Text("\(seriesGroup.modelCount)")
                                                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                                            .foregroundColor(.secondary)
                                                        Spacer()
                                                        Image(systemName: seriesExpanded ? "chevron.down" : "chevron.right")
                                                            .font(.system(size: 10, weight: .semibold))
                                                            .foregroundColor(.secondary)
                                                    }
                                                    .padding(.leading, 8)
                                                    .padding(.vertical, 2)
                                                    .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)

                                                if seriesExpanded {
                                                    ForEach(seriesGroup.cards) { card in
                                                        smartModelRow(
                                                            card: card,
                                                            conv: conv,
                                                            rubRate: rubRate,
                                                            showProviderTag: selectedSource == .all || selectedSource == .favorites,
                                                            indented: true
                                                        )
                                                    }
                                                }
                                            } else {
                                                ForEach(seriesGroup.cards) { card in
                                                    smartModelRow(
                                                        card: card,
                                                        conv: conv,
                                                        rubRate: rubRate,
                                                        showProviderTag: selectedSource == .all || selectedSource == .favorites,
                                                        indented: false
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if !unavailableCards.isEmpty {
                            Section {
                                Button {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                                        showUnavailableSection.toggle()
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.caption)
                                            .foregroundColor(.red.opacity(0.85))
                                        Text("Недоступные")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.85))
                                        Text("\(unavailableCards.count)")
                                            .font(.system(.caption2, design: .monospaced).weight(.semibold))
                                            .foregroundColor(.red)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Color.red.opacity(0.16))
                                            .clipShape(Capsule())
                                        Spacer()
                                        Image(systemName: showUnavailableSection ? "chevron.down" : "chevron.right")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if showUnavailableSection {
                                    ForEach(unavailableCards) { card in
                                        smartModelRow(
                                            card: card,
                                            conv: conv,
                                            rubRate: rubRate,
                                            showProviderTag: true,
                                            indented: false
                                        )
                                        .opacity(0.75)
                                    }
                                    Button(role: .destructive) {
                                        netHealth.clearModelProbes()
                                    } label: {
                                        Label("Сбросить список недоступных", systemImage: "arrow.counterclockwise")
                                            .font(.caption)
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
                                    TextField("ID модели (напр. gemini-4-neon-extra)", text: $customModelId)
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
            .navigationTitle(smartOn ? "Модели" : "Модели (сырой список)")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let activeP = conv.flatMap({ AetherProvider(rawValue: $0.provider) }), ready.contains(activeP) {
                    customProvider = activeP
                    if let activeModel = conv?.model, !activeModel.isEmpty {
                        if let resolved = ModelCatalogParser.resolveActiveCard(
                            providerRaw: activeP.rawValue,
                            modelId: activeModel,
                            models: chatStore.models(for: activeP, router: gateway.router),
                            smartGrouping: smartOn
                        ) {
                            expandedBrands.insert(resolved.brand)
                            expandedSeries.insert("\(resolved.brand)::\(resolved.series)")
                        } else {
                            expandedBrands.insert(AetherModelInfo.detectBrand(id: activeModel, provider: activeP))
                        }
                    }
                } else if let first = ready.first {
                    customProvider = first
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Готово") { dismiss() }
                        .fontWeight(.semibold)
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

    @ViewBuilder
    private func smartModelRow(
        card: SmartModelCard,
        conv: MobileConversation?,
        rubRate: Double,
        showProviderTag: Bool,
        indented: Bool
    ) -> some View {
        let isSel = conv?.provider == card.provider.rawValue && card.contains(modelId: conv?.model ?? "")
        let activeVariant = isSel ? card.activeVariant(for: conv?.model ?? "") : nil
        let targetModel = activeVariant?.model ?? card.defaultModel
        let isFav = isCardFavorite(card)
        let price = AetherModelInfo.formatRatesBadgeRub(
            providerRaw: card.provider.rawValue,
            modelId: targetModel.id,
            info: targetModel,
            rubPerUsd: rubRate,
            sub2apiSubscription: gateway.keyStore.sub2apiIsSubscription
        )
        let hasSlider = card.isVariantMerged || card.isReasoningCapable

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    chatStore.toggleFavorite(provider: card.provider.rawValue, model: targetModel.id)
                } label: {
                    Image(systemName: isFav ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundColor(isFav ? .yellow : .secondary)
                }
                .buttonStyle(.plain)

                Button {
                    if isSel {
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            if card.isVariantMerged {
                                chatStore.updateActiveModel(
                                    provider: card.provider.rawValue,
                                    model: card.defaultModel.id,
                                    reasoningEffort: "auto"
                                )
                            } else {
                                chatStore.updateActiveModel(
                                    provider: card.provider.rawValue,
                                    model: card.defaultModel.id,
                                    reasoningEffort: card.isReasoningCapable ? (conv?.reasoningEffort ?? "medium") : "auto"
                                )
                            }
                        }
                        if !hasSlider {
                            dismiss()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(card.displayName)
                                .font(.subheadline.weight(isSel ? .semibold : .medium))
                                .foregroundColor(.white)
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                if showProviderTag {
                                    Text(card.provider.displayName)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(Color(red: 0.56, green: 0.72, blue: 1.0))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Color(red: 0.22, green: 0.44, blue: 0.98).opacity(0.18))
                                        .clipShape(Capsule())
                                }
                                Text(price.badge)
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundColor(price.isFree ? .green : .secondary)
                                if card.isVariantMerged {
                                    Text("\(card.variants.count) ур.")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundColor(.green)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.green.opacity(0.18))
                                        .clipShape(Capsule())
                                } else if card.isReasoningCapable {
                                    Text("Дум.")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundColor(Color(red: 0.74, green: 0.64, blue: 1.0))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color(red: 0.42, green: 0.34, blue: 0.96).opacity(0.22))
                                        .clipShape(Capsule())
                                }
                                if targetModel.isImageGeneration {
                                    Text("Картинки")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundColor(.orange)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.18))
                                        .clipShape(Capsule())
                                }
                                if card.supportsVision {
                                    Text("Фото")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.8))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.white.opacity(0.10))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        Spacer(minLength: 4)
                        let probe = netHealth.probeResult(provider: card.provider, modelId: targetModel.id)
                        if let pr = probe {
                            Text(pr.shortBadge)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(pr.ok ? .green : (pr.isUnavailable ? .red : .orange))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((pr.ok ? Color.green : (pr.isUnavailable ? Color.red : Color.orange)).opacity(0.16))
                                .clipShape(Capsule())
                        }
                        if isSel {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(Color(red: 0.35, green: 0.60, blue: 1.0))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // Single-model micro-ping button (~1 token, 0 RUB for image models)
                let singleProbeKey = netHealth.probeKey(provider: card.provider, modelId: targetModel.id)
                Button {
                    pingingModelKey = singleProbeKey
                    Task {
                        let res = await gateway.router.probeModelMicroPing(provider: card.provider, model: targetModel.id)
                        DispatchQueue.main.async {
                            netHealth.recordModelProbe(res)
                            if pingingModelKey == singleProbeKey { pingingModelKey = nil }
                        }
                    }
                } label: {
                    if pingingModelKey == singleProbeKey {
                        ProgressView().scaleEffect(0.6)
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.06))
                            .clipShape(Circle())
                    }
                }
                .buttonStyle(.plain)
            }

            // Dual-Mode Reasoning Slider (Mode A: Variant-ID from model name | Mode B: API reasoning_effort)
            if isSel && hasSlider {
                if card.isVariantMerged {
                    let curIndex = card.variants.firstIndex(where: { $0.model.id == conv?.model }) ?? 0
                    let selectedVariant = card.variants[min(max(0, curIndex), card.variants.count - 1)]
                    let maxIdx = Double(max(1, card.variants.count - 1))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "brain")
                                .font(.caption2)
                                .foregroundColor(.green)
                            Text("Уровень (из ID модели)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white.opacity(0.9))
                            Spacer()
                            Text(selectedVariant.effort.shortLabel)
                                .font(.system(.caption2, design: .rounded).weight(.bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.38))
                                .clipShape(Capsule())
                        }

                        if card.variants.count > 1 {
                            Slider(
                                value: Binding(
                                    get: { Double(curIndex) },
                                    set: { newVal in
                                        let idx = min(max(0, Int(newVal.rounded())), card.variants.count - 1)
                                        let chosen = card.variants[idx]
                                        if chosen.model.id != conv?.model {
                                            chatStore.updateActiveModel(
                                                provider: card.provider.rawValue,
                                                model: chosen.model.id,
                                                reasoningEffort: "auto"
                                            )
                                        }
                                    }
                                ),
                                in: 0...maxIdx,
                                step: 1
                            )
                            .tint(.green)
                        }

                        HStack(spacing: 4) {
                            ForEach(card.variants) { v in
                                let active = v.model.id == selectedVariant.model.id
                                Button {
                                    chatStore.updateActiveModel(
                                        provider: card.provider.rawValue,
                                        model: v.model.id,
                                        reasoningEffort: "auto"
                                    )
                                } label: {
                                    Text(v.effort.shortLabel)
                                        .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                        .foregroundColor(active ? .white : .secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5)
                                        .background(active ? Color.green.opacity(0.36) : Color.white.opacity(0.05))
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text("ID: \(selectedVariant.model.id)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Button {
                            dismiss()
                        } label: {
                            Text("Выбрать \(card.displayName) · \(selectedVariant.effort.shortLabel)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color(red: 0.22, green: 0.44, blue: 0.98))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(11)
                    .background(Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.green.opacity(0.32), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 4)
                } else {
                    let currentEffort = AetherReasoningEffort(rawValue: conv?.reasoningEffort ?? "auto") ?? .auto
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "brain")
                                .font(.caption2)
                                .foregroundColor(Color(red: 0.72, green: 0.64, blue: 1.0))
                            Text("Уровень (параметр API)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white.opacity(0.9))
                            Spacer()
                            Text(currentEffort.shortLabel)
                                .font(.system(.caption2, design: .rounded).weight(.bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color(red: 0.42, green: 0.34, blue: 0.96).opacity(0.55))
                                .clipShape(Capsule())
                        }

                        Slider(
                            value: Binding(
                                get: { currentEffort.sliderIndex },
                                set: { newVal in
                                    let picked = AetherReasoningEffort.fromSliderIndex(newVal)
                                    if picked.rawValue != conv?.reasoningEffort {
                                        chatStore.updateActiveReasoningEffort(picked.rawValue)
                                    }
                                }
                            ),
                            in: 0...4,
                            step: 1
                        )
                        .tint(Color(red: 0.50, green: 0.42, blue: 1.0))

                        HStack(spacing: 4) {
                            ForEach(AetherReasoningEffort.allCases) { level in
                                let active = level == currentEffort
                                Button {
                                    chatStore.updateActiveReasoningEffort(level.rawValue)
                                } label: {
                                    Text(level.shortLabel)
                                        .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                        .foregroundColor(active ? .white : .secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5)
                                        .background(active ? Color(red: 0.42, green: 0.34, blue: 0.96).opacity(0.45) : Color.white.opacity(0.05))
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text("ID: \(targetModel.id)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Button {
                            dismiss()
                        } label: {
                            Text("Выбрать \(card.displayName) · \(currentEffort.shortLabel)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color(red: 0.22, green: 0.44, blue: 0.98))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(11)
                    .background(Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(red: 0.42, green: 0.34, blue: 0.96).opacity(0.35), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 4)
                }
            }
        }
        .padding(.leading, indented ? 14 : 0)
        .padding(.vertical, 3)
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

enum AetherSettingsTab: String, CaseIterable, Identifiable {
    case general
    case spend
    case network
    case experimental

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "Основные"
        case .spend: return "Расходы"
        case .network: return "Сеть"
        case .experimental: return "Эксперим."
        }
    }
}

struct MobileSettingsAndGatewaySheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var keeper: BackgroundKeeper
    @ObservedObject var chatStore: MobileChatStore
    @ObservedObject var netHealth: NetworkHealthMonitor
    @ObservedObject var sshStore: SSHProfileStore
    @Binding var pocketMode: Bool
    var initialTab: AetherSettingsTab = .general
    let onOpenKeys: () -> Void
    let onOpenSSH: () -> Void
    let onOpenAutoSettings: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: AetherSettingsTab = .general
    @State private var didInitTab = false
    @State private var copied: String?
    @State private var newMemoryFact = ""

    private func pingColor(_ res: ProviderPingResult) -> Color {
        guard res.ok, let ms = res.latencyMs else { return .red }
        if ms < 350 { return .green }
        if ms < 900 { return .yellow }
        return .orange
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Раздел настроек", selection: $selectedTab) {
                    ForEach(AetherSettingsTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 6)

                Form {
                    switch selectedTab {
                    case .general:
                        generalTab
                    case .spend:
                        spendTab
                    case .network:
                        networkTab
                    case .experimental:
                        experimentalTab
                    }
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Настройки Aether")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                if !didInitTab {
                    selectedTab = initialTab
                    didInitTab = true
                }
                gateway.refreshIPs()
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Tab 1: Основные

    @ViewBuilder
    private var generalTab: some View {
        Section(
            header: Text("Умный Aether Auto"),
            footer: Text("Настройка стратегии (цена / скорость / качество / баланс), порядка провайдеров, любимых моделей под каждую задачу и тест маршрутизации.")
        ) {
            Button {
                onOpenAutoSettings()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Настроить Aether Auto")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                        let cfg = chatStore.preferences.autoRouter
                        let lockStr = cfg.freeAndSubscriptionOnly ? " · Только 0 ₽" : (cfg.maxOutputPriceRubPerMillion > 0 ? " · до \(Int(cfg.maxOutputPriceRubPerMillion)) ₽/1M" : "")
                        Text("\(cfg.strategy.label)\(lockStr)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }

        Section(
            header: Text("Параметры ИИ и моделей"),
            footer: Text("Универсальный режим сам выбирает самый быстрый путь: обычный ответ, мгновенный график, поиск в сети, калькулятор или Python/SSH.")
        ) {
            Picker("Режим по умолчанию", selection: $chatStore.preferences.defaultPersonaId) {
                ForEach(MobilePersona.all) { p in
                    Text(p.name).tag(p.id)
                }
            }
            .onChange(of: chatStore.preferences.defaultPersonaId) { _ in
                chatStore.savePreferences()
            }

            Toggle("Умная группировка моделей", isOn: $chatStore.preferences.smartModelGrouping)
                .onChange(of: chatStore.preferences.smartModelGrouping) { _ in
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

        Section(
            header: Text("Память пользователя (Memory)"),
            footer: Text("Факты автоматически учитываются во всех чатах. Агент также может сам сохранять важные факты.")
        ) {
            Toggle("Использовать память между чатами", isOn: $chatStore.preferences.memoryEnabled)
                .onChange(of: chatStore.preferences.memoryEnabled) { _ in
                    chatStore.savePreferences()
                }

            ForEach(Array(chatStore.preferences.userMemoryFacts.enumerated()), id: \.offset) { idx, fact in
                HStack(spacing: 8) {
                    Text(fact)
                        .font(.caption)
                        .foregroundColor(.white)
                    Spacer()
                    Button(role: .destructive) {
                        chatStore.removeMemoryFact(at: idx)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                }
            }

            HStack {
                TextField("Добавить факт (напр. Отвечай кратко)", text: $newMemoryFact)
                    .font(.caption)
                Button("Добавить") {
                    chatStore.addMemoryFact(newMemoryFact)
                    newMemoryFact = ""
                }
                .font(.caption.weight(.semibold))
                .disabled(newMemoryFact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if !chatStore.preferences.userMemoryFacts.isEmpty {
                Button(role: .destructive) {
                    chatStore.clearAllMemory()
                } label: {
                    Label("Очистить всю память", systemImage: "trash")
                        .font(.caption)
                }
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

        Section(
            header: Text("Быстрый запуск (Action Button / Siri)"),
            footer: Text("Добавьте действие «Открыть URL» в приложении «Команды» на iPhone.")
        ) {
            endpointCopyRow(label: "Голосовой Live", value: "aether://live", accentGreen: true)
            endpointCopyRow(label: "Новый чат", value: "aether://new", accentGreen: false)
            endpointCopyRow(label: "Быстрый вопрос", value: "aether://ask?q=Привет", accentGreen: false)
        }

        Section("Данные") {
            Button(role: .destructive) {
                chatStore.clearAllChats()
            } label: {
                Label("Удалить всю историю чатов", systemImage: "trash")
            }
        }
    }

    // MARK: - Tab 2: Расходы

    @ViewBuilder
    private var spendTab: some View {
        Section(
            header: Text("Баланс и лимиты API"),
            footer: Text("Баланс CloudCompute, квоты sub2api и кредиты OpenRouter обновляются напрямую по вашим ключам.")
        ) {
            let balanceTargets: [AetherProvider] = [.cloudcompute, .sub2api, .sub2api2, .sub2api3, .openrouter].filter { gateway.router.isReady($0) }
            if balanceTargets.isEmpty {
                Text("Подключите CloudCompute, sub2api или OpenRouter, чтобы видеть баланс и лимиты.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(balanceTargets, id: \.rawValue) { p in
                    let bal = netHealth.providerBalances[p]
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(p.displayName)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(bal?.headline ?? "Загрузка…")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundColor(bal?.ok == true ? Color(red: 0.14, green: 0.88, blue: 0.44) : .secondary)
                        }
                        if let detail = bal?.detail, !detail.isEmpty {
                            Text(detail)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Button {
                    netHealth.refreshAllBalances(router: gateway.router, rubPerUsd: chatStore.preferences.rubPerUsd)
                } label: {
                    HStack(spacing: 6) {
                        if netHealth.isLoadingBalances {
                            ProgressView().scaleEffect(0.75)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text("Обновить баланс и лимиты")
                    }
                    .font(.subheadline.weight(.medium))
                }
            }
        }

        Section(
            header: Text("Расходы API (₽ в реальном времени)"),
            footer: Text("Считается в реальном времени и уточняется по точным токенам usage от провайдера.")
        ) {
            HStack {
                Text("Сегодня")
                Spacer()
                Text(AetherModelInfo.formatRubPrice(chatStore.liveTodaySpendRub))
                    .font(.system(.subheadline, design: .monospaced).weight(.bold))
                    .foregroundColor(.green)
            }

            HStack {
                Text("Всего потрачено")
                Spacer()
                Text(AetherModelInfo.formatRubPrice(chatStore.liveTotalSpendRub))
                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    .foregroundColor(.white)
            }

            HStack {
                Text("Запросов · Токенов")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(chatStore.preferences.totalRequestsCount) · \(formatCompactTokens(chatStore.preferences.totalTokensSpent))")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            Stepper(
                value: $chatStore.preferences.rubPerUsd,
                in: 50...200,
                step: 1
            ) {
                HStack {
                    Text("Курс ₽ / $")
                    Spacer()
                    Text(String(format: "%.0f ₽", chatStore.preferences.rubPerUsd))
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundColor(.secondary)
                }
            }
            .onChange(of: chatStore.preferences.rubPerUsd) { _ in
                chatStore.savePreferences()
            }

            Toggle("Жёсткая экономия токенов (до −80%)", isOn: $chatStore.preferences.strictTokenSaver)
                .onChange(of: chatStore.preferences.strictTokenSaver) { _ in
                    chatStore.savePreferences()
                }

            let modelStats = chatStore.sortedModelSpendStats
            if !modelStats.isEmpty {
                DisclosureGroup("Статистика по моделям (\(modelStats.count))") {
                    ForEach(modelStats.prefix(20)) { stat in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stat.model.split(separator: "/").last.map(String.init) ?? stat.model)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Text("\(stat.provider) · \(stat.requests) запр. · \(formatCompactTokens(stat.tokens)) ток.")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Text(stat.isSubscription ? "Подписка" : AetherModelInfo.formatRubPrice(stat.costRub))
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .foregroundColor(.green)
                        }
                    }
                }
            }

            Button(role: .destructive) {
                chatStore.resetSpendStats()
            } label: {
                Label("Сбросить счётчик расходов", systemImage: "arrow.counterclockwise")
            }
        }
    }

    // MARK: - Tab 3: Сеть и API

    @ViewBuilder
    private var networkTab: some View {
        Section("Подключённые API (Keychain)") {
            let ready = chatStore.readyProviders(using: gateway.router)
            if ready.isEmpty {
                Text("Нет подключённых API-ключей. Добавьте sub2api, CloudCompute, OpenRouter, Groq или Custom API.")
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
            header: Text("Интернет и Пинг API"),
            footer: Text("Проверяет доступ в интернет (включая VPN) и измеряет задержку до каждого подключённого API.")
        ) {
            HStack {
                Circle()
                    .fill(netHealth.isOnline ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text("Интернет")
                Spacer()
                Text(netHealth.statusSummary)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundColor(netHealth.isOnline ? .green : .red)
            }

            let readyForPing = chatStore.readyProviders(using: gateway.router)
            ForEach(readyForPing, id: \.rawValue) { p in
                HStack {
                    Text(p.displayName)
                        .font(.subheadline)
                    if p.isSub2API {
                        Text(gateway.keyStore.sub2apiProtocolMode(for: p).shortLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Capsule())
                    }
                    Spacer()
                    if let res = netHealth.providerPings[p] {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(pingColor(res))
                                .frame(width: 6, height: 6)
                            Text(res.shortLabel)
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .foregroundColor(pingColor(res))
                        }
                    } else {
                        Text("—")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Toggle("Автопинг всех моделей при запуске", isOn: $chatStore.preferences.autoPingOnLaunch)
                .onChange(of: chatStore.preferences.autoPingOnLaunch) { _ in
                    chatStore.savePreferences()
                }

            Button {
                netHealth.checkInternetReachability()
                netHealth.pingAllReadyProviders(router: gateway.router)
                netHealth.refreshAllBalances(router: gateway.router, rubPerUsd: chatStore.preferences.rubPerUsd)
            } label: {
                HStack(spacing: 6) {
                    if netHealth.isPingingAPIs || netHealth.isCheckingInternet {
                        ProgressView().scaleEffect(0.75)
                    } else {
                        Image(systemName: "waveform.path.ecg")
                    }
                    Text("Проверить интернет и пинг API")
                }
                .font(.subheadline.weight(.medium))
            }
        }

        Section("Фоновая работа") {
            Toggle(
                "Работа в фоне (не обрывать сеть)",
                isOn: Binding(
                    get: { chatStore.preferences.keepAliveInBackground },
                    set: { enabled in
                        chatStore.preferences.keepAliveInBackground = enabled
                        chatStore.savePreferences()
                        if enabled {
                            keeper.start()
                        } else {
                            keeper.stop()
                        }
                    }
                )
            )

            HStack {
                Text("Статус фона")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text(keeper.isActive ? "Активен · сеть не рвётся" : "Выключен")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(keeper.isActive ? .green : .orange)
            }
        }
    }

    // MARK: - Tab 4: Экспериментальные (SSH, Python, Веб-чат :8080, Прокси :8081)

    @ViewBuilder
    private var experimentalTab: some View {
        Section(
            header: Text("SSH-серверы и Python-агент"),
            footer: Text("Подключение по SSH к VPS/ПК, запуск Python 3 (удалённо или на iPhone через Pyodide WASM), grep по коду и работа с файлами.")
        ) {
            HStack {
                Text("Активная среда")
                Spacer()
                Text("\(sshStore.activeTargetDisplayName) · \(sshStore.approvalMode.shortLabel)")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
            }
            Button {
                onOpenSSH()
            } label: {
                Label("Настроить SSH и локальный Python (\(sshStore.profiles.count))", systemImage: "terminal.fill")
            }
        }

        Section(
            header: Text("Веб-чат по ссылке (:8080) и Прокси (:8081)"),
            footer: Text("Откройте Wi-Fi адрес в браузере компьютера в той же сети, чтобы пользоваться чатами и прокси через iPhone.")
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
                    label: "Веб-чат (Wi-Fi)",
                    value: "http://\(wifi.ip):\(gateway.port)",
                    accentGreen: true
                )
                endpointCopyRow(
                    label: "HTTP Прокси",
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

        Section("Дополнительно") {
            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    pocketMode = true
                }
            } label: {
                Label("Карманный OLED режим", systemImage: "moon.fill")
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
    @ObservedObject var netHealth: NetworkHealthMonitor
    @Environment(\.dismiss) private var dismiss

    @State private var keys: [AetherProvider: String] = [:]
    @State private var visibleProviders: [AetherProvider] = []
    @State private var selectedToAdd: AetherProvider = .sub2api
    @State private var sub2apiURLs: [AetherProvider: String] = [:]
    @State private var sub2apiModels: [AetherProvider: String] = [:]
    @State private var sub2apiProtocols: [AetherProvider: Sub2APIProtocolMode] = [:]
    @State private var sub2apiGroups: [AetherProvider: String] = [:]
    @State private var sub2apiCompat: [AetherProvider: Bool] = [:]
    @State private var sub2apiSearch: [AetherProvider: Bool] = [:]
    @State private var sub2apiSubs: [AetherProvider: Bool] = [:]
    @State private var customURLs: [AetherProvider: String] = [:]
    @State private var customModels: [AetherProvider: String] = [:]
    @State private var pin = ""
    @State private var pingingProvider: AetherProvider? = nil

    private var availableToAdd: [AetherProvider] {
        AetherProvider.allCases.filter { !visibleProviders.contains($0) }
    }

    private func persistAllTemporarily() {
        for p in AetherProvider.allCases {
            gateway.keyStore.setRuntimeRawKeys(keys[p] ?? "", for: p)
            if p.isSub2API {
                gateway.keyStore.setSub2APIConfig(
                    for: p,
                    baseURL: sub2apiURLs[p] ?? "",
                    defaultModel: sub2apiModels[p] ?? "",
                    protocolMode: sub2apiProtocols[p] ?? .auto,
                    group: sub2apiGroups[p] ?? "",
                    compatHeaders: sub2apiCompat[p] ?? true,
                    nativeSearch: sub2apiSearch[p] ?? false,
                    isSubscription: sub2apiSubs[p] ?? true
                )
            } else if p.isCustomAPI {
                gateway.keyStore.setCustomEndpoint(
                    for: p,
                    baseURL: customURLs[p] ?? "",
                    defaultModel: customModels[p] ?? ""
                )
            }
        }
        gateway.keyStore.setGatewayPin(pin)
    }

    var body: some View {
        NavigationStack {
            Form {
                addProviderSection
                if !visibleProviders.isEmpty {
                    connectedProvidersSection
                }
                Section(header: Text("Защита шлюза (опционально)")) {
                    SecureField("PIN-код для подключения с ПК", text: $pin)
                }
            }
            .navigationTitle("API-ключи и sub2api")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        persistAllTemporarily()
                        gateway.notifyKeysChanged()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear { loadAll() }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var addProviderSection: some View {
        Section(
            header: Text("Добавить API-провайдер"),
            footer: Text("Можно подключить до 3 разных серверов sub2api (sub2api, sub2api #2, sub2api #3), до 2 Custom API, CloudCompute, OpenRouter, Groq, Mistral, Gemini и др.")
        ) {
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
    }

    @ViewBuilder
    private var connectedProvidersSection: some View {
        Section(header: Text("Подключённые провайдеры (Keychain)")) {
            ForEach(visibleProviders, id: \.rawValue) { p in
                providerEditorRow(p)
            }
        }
    }

    @ViewBuilder
    private func providerEditorRow(_ p: AetherProvider) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(p.displayName).font(.subheadline.weight(.semibold))
                if let ping = netHealth.providerPings[p] {
                    Text(ping.shortLabel)
                        .font(.system(.caption2, design: .monospaced).weight(.semibold))
                        .foregroundColor(ping.ok ? .green : .red)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((ping.ok ? Color.green : Color.red).opacity(0.16))
                        .clipShape(Capsule())
                }
                Spacer()
                Button {
                    persistAllTemporarily()
                    pingingProvider = p
                    Task {
                        let res = await netHealth.measurePing(for: p, router: gateway.router)
                        await MainActor.run {
                            netHealth.providerPings[p] = res
                            pingingProvider = nil
                        }
                    }
                } label: {
                    if pingingProvider == p {
                        ProgressView().scaleEffect(0.65)
                    } else {
                        Text("Пинг")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(Color(red: 0.14, green: 0.88, blue: 0.44))
                    }
                }
                .buttonStyle(.borderless)

                Button(role: .destructive) {
                    keys[p] = ""
                    if p.isSub2API {
                        sub2apiURLs[p] = ""
                        sub2apiModels[p] = ""
                        sub2apiGroups[p] = ""
                    } else if p.isCustomAPI {
                        customURLs[p] = ""
                        customModels[p] = ""
                    }
                    visibleProviders.removeAll(where: { $0 == p })
                    if !availableToAdd.contains(selectedToAdd), let first = availableToAdd.first {
                        selectedToAdd = first
                    }
                } label: {
                    Image(systemName: "trash").font(.caption)
                }
                .buttonStyle(.borderless)
            }

            if p.isSub2API {
                TextField("URL сервера \(p.displayName) (напр. https://sub.example.com/v1)", text: sub2URLBinding(for: p))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(.system(.caption, design: .monospaced))

                TextField("API-ключ(и) (sk-...) — по одному на строку", text: binding(for: p), axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1...3)

                Picker("Протокол", selection: sub2ProtoBinding(for: p)) {
                    ForEach(Sub2APIProtocolMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .font(.caption)

                TextField("Группа / канал X-Group (опционально)", text: sub2GroupBinding(for: p))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(.system(.caption, design: .monospaced))

                TextField("Модель по умолчанию (опционально)", text: sub2ModelBinding(for: p))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(.system(.caption, design: .monospaced))

                Toggle("Подписочный режим (0 ₽, не считать деньги)", isOn: sub2SubBinding(for: p))
                    .font(.caption)

                Toggle("Совместимые заголовки (Claude + Gemini)", isOn: sub2CompatBinding(for: p))
                    .font(.caption)

                Toggle("Нативный веб-поиск sub2api", isOn: sub2SearchBinding(for: p))
                    .font(.caption)
            } else {
                if p.isCustomAPI {
                    TextField("Base URL (напр. https://api.openai.com/v1)", text: customURLBinding(for: p))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(.caption, design: .monospaced))
                    TextField("Модель по умолчанию", text: customModelBinding(for: p))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(.caption, design: .monospaced))
                }

                TextField("API-ключ(и) (\(p.keyHint))...", text: binding(for: p), axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1...3)
            }
        }
        .padding(.vertical, 4)
    }

    private func loadAll() {
        var readyList: [AetherProvider] = []
        for p in AetherProvider.allCases {
            keys[p] = gateway.keyStore.runtimeRawKeys(for: p)
            if p.isSub2API {
                sub2apiURLs[p] = gateway.keyStore.sub2apiBaseURL(for: p)
                sub2apiModels[p] = gateway.keyStore.sub2apiDefaultModel(for: p)
                sub2apiProtocols[p] = gateway.keyStore.sub2apiProtocolMode(for: p)
                sub2apiGroups[p] = gateway.keyStore.sub2apiGroup(for: p)
                sub2apiCompat[p] = gateway.keyStore.sub2apiCompatHeaders(for: p)
                sub2apiSearch[p] = gateway.keyStore.sub2apiNativeSearch(for: p)
                sub2apiSubs[p] = gateway.keyStore.sub2apiIsSubscription(for: p)
            } else if p.isCustomAPI {
                customURLs[p] = gateway.keyStore.customBaseURL(for: p)
                customModels[p] = gateway.keyStore.customDefaultModel(for: p)
            }
            if gateway.router.isReady(p) {
                readyList.append(p)
            }
        }
        visibleProviders = readyList
        if let firstAvail = AetherProvider.allCases.first(where: { !readyList.contains($0) }) {
            selectedToAdd = firstAvail
        }
        pin = gateway.keyStore.gatewayPin
    }

    private func binding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { keys[p] ?? "" }, set: { keys[p] = $0 })
    }
    private func sub2URLBinding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { sub2apiURLs[p] ?? "" }, set: { sub2apiURLs[p] = $0 })
    }
    private func sub2ModelBinding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { sub2apiModels[p] ?? "" }, set: { sub2apiModels[p] = $0 })
    }
    private func sub2GroupBinding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { sub2apiGroups[p] ?? "" }, set: { sub2apiGroups[p] = $0 })
    }
    private func sub2ProtoBinding(for p: AetherProvider) -> Binding<Sub2APIProtocolMode> {
        Binding(get: { sub2apiProtocols[p] ?? .auto }, set: { sub2apiProtocols[p] = $0 })
    }
    private func sub2CompatBinding(for p: AetherProvider) -> Binding<Bool> {
        Binding(get: { sub2apiCompat[p] ?? true }, set: { sub2apiCompat[p] = $0 })
    }
    private func sub2SearchBinding(for p: AetherProvider) -> Binding<Bool> {
        Binding(get: { sub2apiSearch[p] ?? false }, set: { sub2apiSearch[p] = $0 })
    }
    private func sub2SubBinding(for p: AetherProvider) -> Binding<Bool> {
        Binding(get: { sub2apiSubs[p] ?? true }, set: { sub2apiSubs[p] = $0 })
    }
    private func customURLBinding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { customURLs[p] ?? "" }, set: { customURLs[p] = $0 })
    }
    private func customModelBinding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { customModels[p] ?? "" }, set: { customModels[p] = $0 })
    }
}
