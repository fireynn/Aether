import SwiftUI
import UIKit
import WebKit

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
    @Environment(\.scenePhase) private var scenePhase
    @State private var pocketMode = false

    var body: some View {
        ZStack {
            TabView {
                GatewayTabView(gateway: gateway, keeper: gateway.backgroundKeeper, pocketMode: $pocketMode)
                    .tabItem {
                        Label("Шлюз", systemImage: "bolt.shield.fill")
                    }

                MobileChatTabView(gateway: gateway)
                    .tabItem {
                        Label("Чат", systemImage: "sparkles")
                    }

                MobileWebChatsTabView()
                    .tabItem {
                        Label("Подписки", systemImage: "globe")
                    }
            }
            .tint(Color(red: 0.42, green: 0.55, blue: 1.0))

            if pocketMode {
                OLEDPocketOverlay(gateway: gateway, isPresented: $pocketMode)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            gateway.requestLocalNetworkAccess()
            gateway.start()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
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
            VStack(spacing: 16) {
                Circle()
                    .fill(gateway.isRunning ? Color.green.opacity(0.6) : Color.red.opacity(0.6))
                    .frame(width: 10, height: 10)
                Text("Aether • Карманный OLED режим")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white.opacity(0.35))
                Text("API :8080 • Proxy :8081 • Туннелей: \(gateway.activeProxyTunnels)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.white.opacity(0.28))
                Text("Двойное нажатие для выхода")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.2))
                    .padding(.top, 24)
            }
        }
        .onTapGesture(count: 2) {
            isPresented = false
        }
    }
}

// MARK: - Gateway Tab (Antigravity Dark Design)

struct GatewayTabView: View {
    @ObservedObject var gateway: LocalGatewayServer
    @ObservedObject var keeper: BackgroundKeeper
    @Binding var pocketMode: Bool
    @State private var copied: String?
    @State private var showKeysSheet = false

    private let bg = Color(red: 0.03, green: 0.04, blue: 0.06)
    private let cardBg = Color(red: 0.07, green: 0.09, blue: 0.13)

    var body: some View {
        ZStack {
            bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    heroHeader
                    backgroundCard
                    endpointsCard
                    providersOverview
                    localNetworkCard
                    actionRow
                    logsCard
                }
                .padding(16)
            }
        }
        .sheet(isPresented: $showKeysSheet) {
            KeychainKeysSheet(gateway: gateway)
        }
    }

    private var heroHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.42, green: 0.55, blue: 1.0), Color(red: 0.22, green: 0.74, blue: 0.97)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 40, height: 40)
                Image(systemName: "sparkles")
                    .font(.headline.weight(.bold))
                    .foregroundColor(.black)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Aether Gateway")
                    .font(.title3.weight(.bold))
                    .foregroundColor(.white)
                Text(gateway.statusText)
                    .font(.caption)
                    .foregroundColor(gateway.isRunning ? .green : .orange)
            }

            Spacer()

            Text("\(gateway.requestCount) запр.")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07))
                .clipShape(Capsule())
        }
        .padding(16)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var backgroundCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Фоновая работа (Sideload)", systemImage: "waveform.path.ecg")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Text(keeper.isActive ? "Фон ВКЛ" : "Фон ВЫКЛ")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(keeper.isActive ? .green : .secondary)
            }

            HStack(spacing: 10) {
                Button {
                    keeper.toggle()
                } label: {
                    Label(
                        keeper.isActive ? "Остановить фон" : "Audio Keep-Alive",
                        systemImage: keeper.isActive ? "pause.circle.fill" : "play.circle.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(keeper.isActive ? Color.green.opacity(0.22) : Color.blue.opacity(0.2))
                    .foregroundColor(keeper.isActive ? .green : .blue)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                Button {
                    pocketMode = true
                } label: {
                    Label("OLED Карман", systemImage: "moon.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.08))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            Text("Audio Keep-Alive удерживает порты :8080 и :8081 активными даже при свернутом приложении и выключенном экране.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var endpointsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Адреса для ПК и браузера")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)

            endpointRow(tag: "Web + API", value: gateway.hotspotURL)
            endpointRow(tag: "Proxy", value: "172.20.10.1:\(gateway.proxyPort)")

            HStack {
                Text(gateway.proxyStatusText)
                    .font(.caption2)
                    .foregroundColor(gateway.isProxyRunning ? .green : .orange)
                Spacer()
                Text("Туннелей: \(gateway.activeProxyTunnels)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Button(gateway.isProxyRunning ? "Стоп прокси" : "Старт прокси") {
                    gateway.toggleProxy()
                }
                .font(.caption2.weight(.semibold))
                .foregroundColor(.blue)
            }
        }
        .padding(16)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func endpointRow(tag: String, value: String) -> some View {
        HStack {
            Text(tag)
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.blue.opacity(0.18))
                .foregroundColor(.blue)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            Text(value)
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer()

            Button {
                UIPasteboard.general.string = value
                copied = value
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if copied == value { copied = nil }
                }
            } label: {
                Image(systemName: copied == value ? "checkmark" : "doc.on.doc")
                    .font(.caption)
                    .foregroundColor(copied == value ? .green : .blue)
                    .padding(7)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var providersOverview: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("Keychain • API-ключи")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                Text("Активно провайдеров: \(gateway.configuredCount) из \(AetherProvider.allCases.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                Text(gateway.keyStore.gatewayPin.isEmpty ? "PIN-защита: выкл" : "PIN-защита: активна")
                    .font(.caption2)
                    .foregroundColor(gateway.keyStore.gatewayPin.isEmpty ? .secondary : .green)
            }
            Spacer()
            Button {
                showKeysSheet = true
            } label: {
                Label("Ключи и PIN", systemImage: "key.fill")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.blue.opacity(0.22))
                    .foregroundColor(.blue)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(16)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var localNetworkCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Локальная сеть (Bonjour)")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Text(gateway.localNetStatus.label)
                    .font(.caption2.weight(.bold))
                    .foregroundColor(.green)
            }
            Text(gateway.localNetStatus.detail)
                .font(.caption)
                .foregroundColor(.white.opacity(0.8))
            HStack(spacing: 10) {
                Button("Проверить Bonjour") {
                    gateway.requestLocalNetworkAccess()
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(.blue)

                Spacer()

                Button("Настройки iOS") {
                    if let u = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(u)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var actionRow: some View {
        Button {
            gateway.toggleAll()
        } label: {
            HStack {
                Image(systemName: gateway.isRunning ? "stop.fill" : "play.fill")
                Text(gateway.isRunning ? "Остановить шлюз и прокси" : "Запустить шлюз и прокси")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(gateway.isRunning ? Color.red.opacity(0.85) : Color.green.opacity(0.85))
            .foregroundColor(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    private var logsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Журнал событий")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                Spacer()
                if !gateway.logs.isEmpty {
                    Button("Очистить") { gateway.clearLogs() }
                        .font(.caption2)
                        .foregroundColor(.blue)
                }
            }
            if gateway.logs.isEmpty {
                Text("Ожидание запросов...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(gateway.logs.prefix(15)) { item in
                    HStack(alignment: .top, spacing: 6) {
                        Text(item.time)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.secondary)
                        Text(item.message)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.white.opacity(0.9))
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(16)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Keychain Keys & PIN Editor

struct KeychainKeysSheet: View {
    @ObservedObject var gateway: LocalGatewayServer
    @Environment(\.dismiss) private var dismiss

    @State private var keys: [AetherProvider: String] = [:]
    @State private var customURL = ""
    @State private var customModel = ""
    @State private var pin = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Защита локального шлюза"), footer: Text("Оставьте пустым для быстрого доступа без пароля на своей точке доступа.")) {
                    SecureField("PIN-код (опционально)", text: $pin)
                }

                Section(header: Text("Ключи провайдеров (хранятся в iOS Keychain)"), footer: Text("Можно вставить несколько ключей через перенос строки — при лимите 429 Aether переключится автоматически.")) {
                    ForEach(AetherProvider.allCases.filter { $0 != .custom }, id: \.rawValue) { p in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(p.displayName).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(p.keyHint).font(.caption2).foregroundColor(.secondary)
                            }
                            TextField("Ключ(и)...", text: binding(for: p), axis: .vertical)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(1...3)
                        }
                    }
                }

                Section(header: Text("Custom OpenAI API")) {
                    TextField("Base URL", text: $customURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(.caption, design: .monospaced))
                    TextField("Модель по умолчанию", text: $customModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(.caption, design: .monospaced))
                    TextField("API-ключ (опционально)", text: binding(for: .custom))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(.caption, design: .monospaced))
                }
            }
            .navigationTitle("Keychain • Ключи API")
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
                for p in AetherProvider.allCases {
                    keys[p] = gateway.keyStore.runtimeRawKeys(for: p)
                }
                customURL = gateway.keyStore.customBaseURL
                customModel = gateway.keyStore.customDefaultModel
                pin = gateway.keyStore.gatewayPin
            }
        }
    }

    private func binding(for p: AetherProvider) -> Binding<String> {
        Binding(get: { keys[p] ?? "" }, set: { keys[p] = $0 })
    }
}

// MARK: - Mobile Native Chat Tab

struct MobileChatTabView: View {
    @ObservedObject var gateway: LocalGatewayServer
    @State private var selectedProvider: String = "auto"
    @State private var selectedModel: String = ""
    @State private var inputText: String = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Picker("Провайдер", selection: $selectedProvider) {
                    Text("⚡ Авто").tag("auto")
                    ForEach(AetherProvider.allCases, id: \.rawValue) { p in
                        Text(p.displayName).tag(p.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: selectedProvider) { next in
                    if let p = AetherProvider(rawValue: next) {
                        selectedModel = gateway.router.defaultModel(for: p)
                    } else {
                        selectedModel = ""
                    }
                }

                Spacer()

                if !gateway.mobileMessages.isEmpty {
                    Button("Очистить") { gateway.clearMobileChat() }
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(red: 0.07, green: 0.09, blue: 0.13))

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if gateway.mobileMessages.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .font(.largeTitle)
                                .foregroundColor(Color(red: 0.42, green: 0.55, blue: 1.0))
                            Text("Aether Mobile Chat")
                                .font(.headline)
                            Text("Переключайте любых провайдеров и модели прямо посреди одного диалога.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 70)
                    } else {
                        ForEach(gateway.mobileMessages) { msg in
                            VStack(alignment: msg.role == "user" ? .trailing : .leading, spacing: 4) {
                                if msg.role == "assistant", let p = msg.provider {
                                    Text("\(p)\(msg.model.map { " • \($0)" } ?? "")")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Text(msg.content.isEmpty ? "Думаю..." : msg.content)
                                    .font(.callout)
                                    .padding(12)
                                    .background(msg.role == "user" ? Color.blue.opacity(0.28) : Color(red: 0.08, green: 0.11, blue: 0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: msg.role == "user" ? .trailing : .leading)
                        }
                    }
                }
                .padding(14)
            }

            Divider()

            HStack(spacing: 8) {
                TextField("Сообщение...", text: $inputText, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(10)
                    .background(Color(red: 0.08, green: 0.11, blue: 0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                if gateway.isMobileStreaming {
                    Button {
                        gateway.stopMobileChat()
                    } label: {
                        Image(systemName: "stop.fill")
                            .padding(11)
                            .background(Color.red.opacity(0.8))
                            .foregroundColor(.white)
                            .clipShape(Circle())
                    }
                } else {
                    Button {
                        let txt = inputText
                        inputText = ""
                        gateway.sendMobileChat(prompt: txt, provider: selectedProvider, model: selectedModel)
                    } label: {
                        Image(systemName: "arrow.up")
                            .fontWeight(.bold)
                            .padding(11)
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .clipShape(Circle())
                    }
                    .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(10)
            .background(Color(red: 0.06, green: 0.08, blue: 0.11))
        }
        .background(Color(red: 0.03, green: 0.04, blue: 0.06))
    }
}

// MARK: - Mobile Subscriptions WebView Tab

struct MobileWebChatsTabView: View {
    private let sites: [(String, String)] = [
        ("Gemini Pro", "https://gemini.google.com"),
        ("ChatGPT", "https://chatgpt.com"),
        ("Claude", "https://claude.ai"),
        ("DeepSeek", "https://chat.deepseek.com"),
        ("Le Chat", "https://chat.mistral.ai"),
        ("Qwen", "https://chat.qwen.ai"),
        ("Perplexity", "https://www.perplexity.ai")
    ]

    @State private var activeName = "Gemini Pro"
    @StateObject private var controller = MobileWebController()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(sites, id: \.0) { name, urlStr in
                        Button {
                            activeName = name
                            if let url = URL(string: urlStr) { controller.load(url) }
                        } label: {
                            Text(name)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(activeName == name ? Color.blue : Color.white.opacity(0.08))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(10)
            }
            .background(Color(red: 0.07, green: 0.09, blue: 0.13))

            MobileAccountWebView(controller: controller, initialURL: URL(string: sites[0].1)!)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

final class MobileWebController: ObservableObject {
    fileprivate weak var webView: WKWebView?
    func load(_ url: URL) { webView?.load(URLRequest(url: url)) }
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
