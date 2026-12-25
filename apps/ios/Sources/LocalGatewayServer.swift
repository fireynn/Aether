import Foundation
import Network
import Combine

struct GatewayLogItem: Identifiable {
    let id = UUID()
    let time: String
    let message: String
}

struct LocalNetworkAddress: Identifiable, Hashable {
    var id: String { "\(interface)_\(ip)" }
    let interface: String
    let label: String
    let ip: String
    let isWiFi: Bool
}

struct LocalMobileChatMessage: Codable, Identifiable {
    let id: String
    let role: String
    var content: String
    var reasoning: String?
    var provider: String?
    var model: String?
    let createdAt: Int64
}

enum LocalNetStatus {
    case unknown
    case requesting
    case granted
    case plainTCP
    case denied(String)

    var label: String {
        switch self {
        case .unknown: return "Проверка"
        case .requesting: return "Запрос..."
        case .granted: return "Разрешено"
        case .plainTCP: return "Plain TCP"
        case .denied: return "Нет доступа"
        }
    }

    var detail: String {
        switch self {
        case .unknown: return "Инициализация локального шлюза..."
        case .requesting: return "Нажмите «Разрешить» в системном окне iOS."
        case .granted: return "Bonjour активен — ПК может подключаться по :8080 и :8081."
        case .plainTCP: return "Режим совместимости (LiveContainer): шлюз работает по прямому IP без Bonjour."
        case .denied(let msg): return "Нет доступа (\(msg)). Включите «Локальная сеть» в Настройках iOS → Aether."
        }
    }
}

final class LocalGatewayServer: ObservableObject {
    @Published var isRunning: Bool = false
    @Published var statusText: String = "Остановлен"
    @Published var isProxyRunning: Bool = false
    @Published var proxyStatusText: String = "Прокси остановлен"
    @Published var activeProxyTunnels: Int = 0
    @Published var requestCount: Int = 0
    @Published var logs: [GatewayLogItem] = []
    @Published var localIPs: [String] = []
    @Published var localAddresses: [LocalNetworkAddress] = []
    @Published var localNetStatus: LocalNetStatus = .unknown
    @Published var isLiveContainer: Bool = LocalGatewayServer.detectLiveContainer()
    @Published var keysRevision: Int = 0
    @Published var mobileMessages: [LocalMobileChatMessage] = []
    @Published var isMobileStreaming: Bool = false

    static func detectLiveContainer() -> Bool {
        let env = ProcessInfo.processInfo.environment
        if env["LC_HOME_PATH"] != nil || env["LIVECONTAINER_APP"] != nil {
            return true
        }
        let bundleId = (Bundle.main.bundleIdentifier ?? "").lowercased()
        let bundlePath = Bundle.main.bundlePath.lowercased()
        if bundleId.contains("livecontainer") || bundlePath.contains("livecontainer") {
            return true
        }
        let bonjour = Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String] ?? []
        if !bonjour.contains("_aether._tcp") {
            return true
        }
        return false
    }

    let port: UInt16 = 8080
    let proxyPort: UInt16 = 8081
    let hotspotURL = "http://172.20.10.1:8080"

    let keyStore = KeychainStore()
    let router: ProviderRouter
    let backgroundKeeper = BackgroundKeeper()
    weak var chatStore: MobileChatStore?
    weak var accountEngine: AccountWebEngine?
    private let proxyServer = ForwardProxyServer(port: 8081)

    private let bonjourType = "_aether._tcp"
    private let queue = DispatchQueue(label: "com.local.aether.gateway", qos: .userInitiated)
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var pathMonitor: NWPathMonitor?
    private var mobileStreamTask: Task<Void, Never>?
    private var syncedConversationsJSON: Data = Data("[]".utf8)
    private var syncedMessagesJSON: Data = Data("[]".utf8)

    private static let clockFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    init() {
        self.router = ProviderRouter(keyStore: keyStore)
        let addrs = Self.discoverNetworkAddresses()
        self.localAddresses = addrs
        self.localIPs = addrs.map(\.ip)
        loadMobileMessages()

        proxyServer.onStateChange = { [weak self] running, text in
            self?.isProxyRunning = running
            self?.proxyStatusText = text
        }
        proxyServer.onTunnelCountChange = { [weak self] count in
            self?.activeProxyTunnels = count
        }
        proxyServer.onLog = { [weak self] line in
            self?.appendLog(line)
        }

        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] _ in
            self?.refreshIPs()
        }
        monitor.start(queue: queue)
        pathMonitor = monitor
    }

    deinit {
        listener?.cancel()
        browser?.cancel()
        pathMonitor?.cancel()
        proxyServer.stop()
    }

    var configuredCount: Int {
        _ = keysRevision
        return AetherProvider.allCases.filter { router.isReady($0) }.count
    }

    func notifyKeysChanged() {
        DispatchQueue.main.async { self.keysRevision += 1 }
    }

    var wifiAddress: LocalNetworkAddress? {
        localAddresses.first(where: { $0.isWiFi })
    }

    func refreshIPs() {
        let addrs = Self.discoverNetworkAddresses()
        DispatchQueue.main.async {
            self.localAddresses = addrs
            self.localIPs = addrs.map(\.ip)
        }
    }

    func requestLocalNetworkAccess() {
        if isLiveContainer {
            DispatchQueue.main.async { self.localNetStatus = .plainTCP }
            appendLog("LiveContainer обнаружен: Bonjour отключён, используется Plain TCP")
            return
        }
        queue.async { [weak self] in
            guard let self = self else { return }
            self.browser?.cancel()
            self.browser = nil

            DispatchQueue.main.async { self.localNetStatus = .requesting }
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let b = NWBrowser(for: .bonjour(type: self.bonjourType, domain: nil), using: params)
            self.browser = b
            b.browseResultsChangedHandler = { _, _ in }
            b.stateUpdateHandler = { [weak self] state in
                guard let self = self, self.browser === b else { return }
                switch state {
                case .ready:
                    DispatchQueue.main.async { self.localNetStatus = .granted }
                    self.queue.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                        guard let self = self, self.browser === b else { return }
                        b.cancel()
                        self.browser = nil
                    }
                case .waiting(let err):
                    let desc = err.localizedDescription.lowercased()
                    if desc.contains("policy") || desc.contains("65570") || desc.contains("dns") {
                        DispatchQueue.main.async { self.localNetStatus = .plainTCP }
                    } else {
                        DispatchQueue.main.async { self.localNetStatus = .denied(err.localizedDescription) }
                    }
                    b.cancel()
                    self.browser = nil
                case .failed(let err):
                    let desc = err.localizedDescription.lowercased()
                    if desc.contains("policy") || desc.contains("65570") || desc.contains("dns") {
                        DispatchQueue.main.async { self.localNetStatus = .plainTCP }
                    } else {
                        DispatchQueue.main.async { self.localNetStatus = .denied(err.localizedDescription) }
                    }
                    b.cancel()
                    self.browser = nil
                default:
                    break
                }
            }
            b.start(queue: self.queue)
        }
    }

    func toggleAll() {
        if isRunning {
            stop()
        } else {
            stop()
            start()
        }
    }

    func toggleProxy() {
        if isProxyRunning {
            proxyServer.stop()
        } else {
            proxyServer.stop()
            proxyServer.start()
        }
    }

    func start() {
        refreshIPs()
        proxyServer.start()
        let shouldUseBonjour = !isLiveContainer
        queue.async { [weak self] in
            self?.startListenerOnQueue(useBonjour: shouldUseBonjour)
        }
    }

    private func startListenerOnQueue(useBonjour: Bool) {
        guard listener == nil else { return }
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            if useBonjour {
                params.includePeerToPeer = true
            }
            let newListener = try NWListener(using: params, on: nwPort)
            if useBonjour {
                newListener.service = NWListener.Service(name: "Aether", type: bonjourType)
            }
            listener = newListener
            DispatchQueue.main.async { self.statusText = "Запуск шлюза..." }

            if useBonjour {
                newListener.serviceRegistrationUpdateHandler = { [weak self] change in
                    if case .add = change {
                        DispatchQueue.main.async { self?.localNetStatus = .granted }
                        self?.appendLog("Bonjour \(self?.bonjourType ?? "") активен")
                    }
                }
            }

            newListener.stateUpdateHandler = { [weak self] state in
                guard let self = self, self.listener === newListener else { return }
                switch state {
                case .ready:
                    DispatchQueue.main.async {
                        self.isRunning = true
                        self.statusText = useBonjour ? "Шлюз активен (:\(self.port))" : "Шлюз активен (:\(self.port) · Plain TCP)"
                        if !useBonjour {
                            self.localNetStatus = .plainTCP
                        }
                    }
                    self.appendLog(useBonjour ? "Aether Gateway запущен (:\(self.port))" : "Aether Gateway запущен в режиме Plain TCP (:\(self.port))")
                case .waiting(let err):
                    if useBonjour {
                        // In LiveContainer or when Bonjour is restricted, seamlessly fall back to Plain TCP
                        newListener.cancel()
                        self.listener = nil
                        self.appendLog("Bonjour недоступен (\(err.localizedDescription)) → переход на Plain TCP")
                        DispatchQueue.main.async { self.localNetStatus = .plainTCP }
                        self.startListenerOnQueue(useBonjour: false)
                    } else {
                        DispatchQueue.main.async {
                            self.isRunning = false
                            self.statusText = "Ожидание сети: \(err.localizedDescription)"
                        }
                    }
                case .failed(let err):
                    newListener.cancel()
                    self.listener = nil
                    if useBonjour {
                        self.appendLog("Bonjour ошибка (\(err.localizedDescription)) → переход на Plain TCP")
                        DispatchQueue.main.async { self.localNetStatus = .plainTCP }
                        self.startListenerOnQueue(useBonjour: false)
                    } else {
                        DispatchQueue.main.async {
                            self.isRunning = false
                            self.statusText = "Ошибка: \(err.localizedDescription)"
                        }
                    }
                case .cancelled:
                    self.listener = nil
                    DispatchQueue.main.async {
                        self.isRunning = false
                        self.statusText = "Остановлен"
                    }
                default:
                    break
                }
            }

            newListener.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            newListener.start(queue: queue)
        } catch {
            if useBonjour {
                listener = nil
                appendLog("Bonjour init ошибка → переход на Plain TCP")
                startListenerOnQueue(useBonjour: false)
            } else {
                DispatchQueue.main.async {
                    self.isRunning = false
                    self.statusText = "Ошибка запуска: \(error.localizedDescription)"
                }
            }
        }
    }

    func stop() {
        proxyServer.stop()
        queue.async { [weak self] in
            guard let self = self else { return }
            let cur = self.listener
            self.listener = nil
            cur?.cancel()
            DispatchQueue.main.async {
                self.isRunning = false
                self.statusText = "Остановлен"
            }
        }
    }

    func clearLogs() {
        DispatchQueue.main.async { self.logs.removeAll() }
    }

    func appendLog(_ text: String) {
        let ts = Self.clockFmt.string(from: Date())
        DispatchQueue.main.async {
            self.logs.insert(GatewayLogItem(time: ts, message: text), at: 0)
            if self.logs.count > 40 { self.logs.removeLast(self.logs.count - 40) }
        }
    }

    // MARK: - Native Mobile Chat

    func sendMobileChat(prompt: String, provider: String, model: String) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isMobileStreaming else { return }

        let userMsg = LocalMobileChatMessage(
            id: UUID().uuidString,
            role: "user",
            content: trimmed,
            reasoning: nil,
            provider: nil,
            model: nil,
            createdAt: Int64(Date().timeIntervalSince1970 * 1000)
        )
        let assistantId = UUID().uuidString
        let assistantMsg = LocalMobileChatMessage(
            id: assistantId,
            role: "assistant",
            content: "",
            reasoning: "",
            provider: provider,
            model: model,
            createdAt: Int64(Date().timeIntervalSince1970 * 1000) + 1
        )

        mobileMessages.append(userMsg)
        mobileMessages.append(assistantMsg)
        saveMobileMessages()
        isMobileStreaming = true

        let wire = mobileMessages.dropLast().map { WireChatMessage(role: $0.role, content: $0.content, images: nil) }

        mobileStreamTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                _ = try await self.router.streamCompletion(
                    providerRaw: provider,
                    model: model,
                    systemPrompt: nil,
                    messages: Array(wire)
                ) { event in
                    DispatchQueue.main.async {
                        guard let idx = self.mobileMessages.firstIndex(where: { $0.id == assistantId }) else { return }
                        switch event.kind {
                        case .meta(let p, let m):
                            self.mobileMessages[idx].provider = p
                            self.mobileMessages[idx].model = m
                        case .reasoning(let delta):
                            self.mobileMessages[idx].reasoning = (self.mobileMessages[idx].reasoning ?? "") + delta
                        case .token(let delta):
                            self.mobileMessages[idx].content += delta
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    if let idx = self.mobileMessages.firstIndex(where: { $0.id == assistantId }) {
                        if self.mobileMessages[idx].content.isEmpty {
                            self.mobileMessages[idx].content = "Ошибка: \(error.localizedDescription)"
                        }
                    }
                }
            }
            DispatchQueue.main.async {
                self.isMobileStreaming = false
                self.saveMobileMessages()
            }
        }
    }

    func stopMobileChat() {
        mobileStreamTask?.cancel()
        mobileStreamTask = nil
        isMobileStreaming = false
    }

    func clearMobileChat() {
        stopMobileChat()
        mobileMessages.removeAll()
        saveMobileMessages()
    }

    private func mobileChatFileURL() -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("aether_mobile_chat.json")
    }

    private func loadMobileMessages() {
        guard let data = try? Data(contentsOf: mobileChatFileURL()),
              let decoded = try? JSONDecoder().decode([LocalMobileChatMessage].self, from: data) else {
            return
        }
        mobileMessages = decoded
    }

    private func saveMobileMessages() {
        if let data = try? JSONEncoder().encode(mobileMessages) {
            try? data.write(to: mobileChatFileURL(), options: .atomic)
        }
    }

    // MARK: - HTTP Connection Handling

    private func handleConnection(_ connection: NWConnection) {
        let reader = GatewayHTTPReader(connection: connection, queue: queue)
        reader.read { [weak self] result in
            guard let self = self else { connection.cancel(); return }
            switch result {
            case .success(let req):
                self.route(req: req, on: connection)
            case .failure(let err):
                if case .empty = err {
                    connection.cancel()
                } else {
                    self.sendHTTP(on: connection, status: 400, statusText: "Bad Request", contentType: "text/plain; charset=utf-8", body: Data("Bad Request".utf8))
                }
            }
        }
    }

    private func isAuthorized(_ req: GatewayHTTPRequest) -> Bool {
        let configuredPin = keyStore.gatewayPin
        guard !configuredPin.isEmpty else { return true }
        let headerPin = req.headers["x-aether-pin"] ?? ""
        return headerPin == configuredPin
    }

    private func route(req: GatewayHTTPRequest, on connection: NWConnection) {
        let method = req.method.uppercased()
        let path = req.path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? req.path

        if method == "OPTIONS" {
            sendHTTP(on: connection, status: 204, statusText: "No Content", contentType: "text/plain", body: Data())
            return
        }

        if method == "GET" && (path == "/" || path == "/index.html") {
            let htmlData = loadBundledWebUI()
            sendHTTP(on: connection, status: 200, statusText: "OK", contentType: "text/html; charset=utf-8", body: htmlData)
            return
        }

        if method == "GET" && path == "/health" {
            let json = #"{"status":"ok","app":"Aether","proxyPort":8081}"#
            sendHTTP(on: connection, status: 200, statusText: "OK", contentType: "application/json; charset=utf-8", body: Data(json.utf8))
            return
        }

        if method == "GET" && path == "/favicon.ico" {
            sendHTTP(on: connection, status: 204, statusText: "No Content", contentType: "text/plain", body: Data())
            return
        }

        guard isAuthorized(req) else {
            sendHTTP(on: connection, status: 401, statusText: "Unauthorized", contentType: "text/plain; charset=utf-8", body: Data("PIN_REQUIRED".utf8))
            return
        }

        switch (method, path) {
        case ("GET", "/config"):
            let data = buildConfigJSON()
            sendHTTP(on: connection, status: 200, statusText: "OK", contentType: "application/json; charset=utf-8", body: data)

        case ("GET", "/accounts"):
            Task { @MainActor [weak self] in
                guard let self = self else { connection.cancel(); return }
                await self.accountEngine?.refreshSignInStatuses()
                let arr = self.accountEngine?.exportAccountsPayload() ?? []
                let data = (try? JSONSerialization.data(withJSONObject: arr)) ?? Data("[]".utf8)
                self.sendHTTP(on: connection, status: 200, statusText: "OK", contentType: "application/json; charset=utf-8", body: data)
            }

        case ("POST", "/settings"):
            handleSettings(req: req, on: connection)

        case ("GET", "/models"):
            let comps = URLComponents(string: "http://localhost" + req.path)
            let pRaw = comps?.queryItems?.first(where: { $0.name == "provider" })?.value?.lowercased() ?? "openrouter"
            let provider = AetherProvider(rawValue: pRaw) ?? .openrouter
            Task { [weak self] in
                guard let self = self else { connection.cancel(); return }
                let result = await self.router.fetchModels(for: provider)
                if result.source == "live" && !result.models.isEmpty {
                    self.chatStore?.cacheLiveModels(result.models, for: provider)
                }
                let body = (try? JSONEncoder().encode(result)) ?? Data("{}".utf8)
                self.sendHTTP(on: connection, status: 200, statusText: "OK", contentType: "application/json; charset=utf-8", body: body)
            }

        case ("POST", "/solve/stream"):
            handleSolve(req: req, streamSSE: true, on: connection)

        case ("POST", "/solve"):
            handleSolve(req: req, streamSSE: false, on: connection)

        case ("GET", "/sync"):
            handleSyncExport(on: connection)

        case ("POST", "/sync"):
            handleSyncImport(req: req, on: connection)

        default:
            sendHTTP(on: connection, status: 404, statusText: "Not Found", contentType: "text/plain; charset=utf-8", body: Data("404 Not Found".utf8))
        }
    }

    private func loadBundledWebUI() -> Data {
        if let url = Bundle.main.url(forResource: "webui", withExtension: "html"),
           let data = try? Data(contentsOf: url), !data.isEmpty {
            return data
        }
        return Data("<!doctype html><html><body style='background:#080b10;color:#fff;font-family:sans-serif;padding:24px'><h1>Aether Gateway</h1><p>webui.html not bundled.</p></body></html>".utf8)
    }

    private func buildConfigJSON() -> Data {
        var providersMap: [String: Any] = [:]
        var readyCount = 0
        var firstReady: AetherProvider?

        for p in AetherProvider.allCases {
            let ready = router.isReady(p)
            if ready {
                readyCount += 1
                if firstReady == nil { firstReady = p }
            }
            let keys = keyStore.effectiveKeys(for: p)
            let cachedModels = chatStore?.liveModelsByProvider[p]
            let sourceModels = (cachedModels?.isEmpty == false ? cachedModels! : router.fallbackModels(for: p))
            let modelsArr: [[String: Any]] = sourceModels.map { m in
                var dict: [String: Any] = [
                    "id": m.id,
                    "name": m.name,
                    "supportsVision": m.supportsVision
                ]
                if let ctx = m.contextLength { dict["contextLength"] = ctx }
                return dict
            }
            var entry: [String: Any] = [
                "id": p.rawValue,
                "name": p.displayName,
                "configured": ready,
                "keyCount": keys.count,
                "keyHint": p.keyHint,
                "signupURL": p.signupURL,
                "defaultModel": router.defaultModel(for: p),
                "models": modelsArr
            ]
            if let first = keys.first {
                entry["maskedKey"] = first.count > 10 ? "\(first.prefix(5))…\(first.suffix(4))" : "****"
            }
            providersMap[p.rawValue] = entry
        }

        let defaultProvider = readyCount >= 2 ? "auto" : (firstReady?.rawValue ?? "auto")
        let root: [String: Any] = [
            "defaultProvider": defaultProvider,
            "providerOrder": AetherProvider.allCases.map(\.rawValue),
            "providers": providersMap,
            "customBaseURL": keyStore.customBaseURL,
            "customDefaultModel": keyStore.customDefaultModel,
            "pinEnabled": !keyStore.gatewayPin.isEmpty,
            "proxyPort": Int(proxyPort)
        ]
        return (try? JSONSerialization.data(withJSONObject: root)) ?? Data("{}".utf8)
    }

    private func handleSettings(req: GatewayHTTPRequest, on connection: NWConnection) {
        guard let obj = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any] else {
            sendHTTP(on: connection, status: 400, statusText: "Bad Request", contentType: "text/plain; charset=utf-8", body: Data("Invalid JSON".utf8))
            return
        }
        if let keys = obj["keys"] as? [String: String] {
            for (k, v) in keys {
                if let p = AetherProvider(rawValue: k.lowercased()) {
                    keyStore.setRuntimeRawKeys(v, for: p)
                }
            }
        }
        if obj["customBaseURL"] != nil || obj["customDefaultModel"] != nil {
            let base = (obj["customBaseURL"] as? String) ?? keyStore.customBaseURL
            let model = (obj["customDefaultModel"] as? String) ?? keyStore.customDefaultModel
            keyStore.setCustomEndpoint(baseURL: base, defaultModel: model)
        }
        notifyKeysChanged()
        appendLog("Настройки ключей обновлены по сети")
        sendHTTP(on: connection, status: 200, statusText: "OK", contentType: "application/json; charset=utf-8", body: buildConfigJSON())
    }

    private func handleSolve(req: GatewayHTTPRequest, streamSSE: Bool, on connection: NWConnection) {
        DispatchQueue.main.async { self.requestCount += 1 }

        guard let obj = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any] else {
            sendHTTP(on: connection, status: 400, statusText: "Bad Request", contentType: "text/plain; charset=utf-8", body: Data("Invalid JSON".utf8))
            return
        }

        let providerRaw = (obj["provider"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "auto"
        let model = (obj["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let systemPrompt = obj["systemPrompt"] as? String
        let temperature = obj["temperature"] as? Double

        var wireMessages: [WireChatMessage] = []
        if let rawMsgs = obj["messages"],
           let msgsData = try? JSONSerialization.data(withJSONObject: rawMsgs),
           let decoded = try? JSONDecoder().decode([WireChatMessage].self, from: msgsData),
           !decoded.isEmpty {
            wireMessages = decoded
        } else {
            let text = (obj["text"] as? String) ?? ""
            var imgs: [WireImageInput]?
            if let img = obj["image"] as? String, !img.isEmpty {
                imgs = [WireImageInput(base64: img, mimeType: obj["mimeType"] as? String)]
            }
            wireMessages = [WireChatMessage(role: "user", content: text, images: imgs)]
        }

        appendLog("\(streamSSE ? "SSE" : "POST") /solve [\(providerRaw)\(model.isEmpty ? "" : " • \(model)")]")

        // Bridge iPhone subscription accounts (Google, ChatGPT, Claude, DeepSeek, Perplexity) to :8080 Web UI
        if let accService = MobileAccountService.fromProviderRaw(providerRaw) {
            let lastUserMsg = wireMessages.last(where: { $0.role == "user" })
            let promptText = lastUserMsg?.content ?? (obj["text"] as? String) ?? ""
            let convKey = (obj["conversationId"] as? String) ?? "web_\(accService.rawValue)"

            var accAttachments: [AccountAttachmentPayload] = []
            if let imgs = lastUserMsg?.images {
                for (idx, img) in imgs.enumerated() where !img.base64.isEmpty {
                    let mime = img.mimeType ?? "image/jpeg"
                    let ext = mime.lowercased().contains("png") ? "png" : "jpg"
                    accAttachments.append(
                        AccountAttachmentPayload(
                            fileName: "image_\(idx + 1).\(ext)",
                            mimeType: mime,
                            base64: img.base64
                        )
                    )
                }
            }
            if let rawAtts = obj["attachments"] as? [[String: Any]] {
                for att in rawAtts {
                    if let b64 = att["base64"] as? String, !b64.isEmpty {
                        accAttachments.append(
                            AccountAttachmentPayload(
                                fileName: (att["fileName"] as? String) ?? "file.bin",
                                mimeType: (att["mimeType"] as? String) ?? "application/octet-stream",
                                base64: b64
                            )
                        )
                    }
                }
            }

            if streamSSE {
                let headers = [
                    "HTTP/1.1 200 OK",
                    "Content-Type: text/event-stream; charset=utf-8",
                    "Cache-Control: no-cache",
                    "Access-Control-Allow-Origin: *",
                    "Access-Control-Allow-Headers: Content-Type, X-Aether-Pin",
                    "Connection: close",
                    "",
                    ""
                ].joined(separator: "\r\n")
                connection.send(content: Data(headers.utf8), completion: .idempotent)

                Task { @MainActor [weak self] in
                    guard let self = self else { connection.cancel(); return }
                    do {
                        guard let engine = self.accountEngine else {
                            throw AccountEngineError.notSignedIn(accService)
                        }
                        _ = try await engine.runChatTurn(
                            service: accService,
                            model: model,
                            conversationId: convKey,
                            prompt: promptText,
                            attachments: accAttachments,
                            onMeta: { p, m in
                                if let json = try? JSONSerialization.data(withJSONObject: ["type": "meta", "provider": p, "model": m]),
                                   let str = String(data: json, encoding: .utf8) {
                                    connection.send(content: Data("data: \(str)\n\n".utf8), completion: .idempotent)
                                }
                            },
                            onReasoning: { delta in
                                if let json = try? JSONSerialization.data(withJSONObject: ["type": "reasoning", "delta": delta]),
                                   let str = String(data: json, encoding: .utf8) {
                                    connection.send(content: Data("data: \(str)\n\n".utf8), completion: .idempotent)
                                }
                            },
                            onToken: { delta in
                                if let json = try? JSONSerialization.data(withJSONObject: ["type": "token", "delta": delta]),
                                   let str = String(data: json, encoding: .utf8) {
                                    connection.send(content: Data("data: \(str)\n\n".utf8), completion: .idempotent)
                                }
                            }
                        )
                        self.appendLog("SSE Account OK [\(accService.shortName)]")
                        connection.send(
                            content: Data("data: [DONE]\n\n".utf8),
                            contentContext: .finalMessage,
                            isComplete: true,
                            completion: .contentProcessed { _ in connection.cancel() }
                        )
                    } catch {
                        self.appendLog("SSE Account ошибка: \(error.localizedDescription)")
                        let errPayload = (try? JSONSerialization.data(withJSONObject: ["type": "error", "error": error.localizedDescription]))
                            .flatMap { String(data: $0, encoding: .utf8) } ?? #"{"type":"error","error":"failed"}"#
                        connection.send(
                            content: Data("data: \(errPayload)\n\ndata: [DONE]\n\n".utf8),
                            contentContext: .finalMessage,
                            isComplete: true,
                            completion: .contentProcessed { _ in connection.cancel() }
                        )
                    }
                }
                return
            }

            Task { @MainActor [weak self] in
                guard let self = self else { connection.cancel(); return }
                do {
                    guard let engine = self.accountEngine else {
                        throw AccountEngineError.notSignedIn(accService)
                    }
                    let answer = try await engine.runChatTurn(
                        service: accService,
                        model: model,
                        conversationId: convKey,
                        prompt: promptText,
                        attachments: accAttachments,
                        onMeta: { _, _ in },
                        onReasoning: nil,
                        onToken: { _ in }
                    )
                    self.sendHTTP(
                        on: connection,
                        status: 200,
                        statusText: "OK",
                        contentType: "text/plain; charset=utf-8",
                        body: Data(answer.utf8),
                        extraHeaders: [
                            "X-Aether-Provider": accService.shortName,
                            "X-Aether-Model": model.isEmpty ? "Auto" : model
                        ]
                    )
                } catch {
                    self.sendHTTP(on: connection, status: 502, statusText: "Bad Gateway", contentType: "text/plain; charset=utf-8", body: Data(error.localizedDescription.utf8))
                }
            }
            return
        }

        if streamSSE {
            let headers = [
                "HTTP/1.1 200 OK",
                "Content-Type: text/event-stream; charset=utf-8",
                "Cache-Control: no-cache",
                "Access-Control-Allow-Origin: *",
                "Access-Control-Allow-Headers: Content-Type, X-Aether-Pin",
                "Connection: close",
                "",
                ""
            ].joined(separator: "\r\n")
            connection.send(content: Data(headers.utf8), completion: .idempotent)

            Task { [weak self] in
                guard let self = self else { connection.cancel(); return }
                do {
                    let summary = try await self.router.streamCompletion(
                        providerRaw: providerRaw,
                        model: model,
                        systemPrompt: systemPrompt,
                        messages: wireMessages,
                        temperature: temperature
                    ) { event in
                        var frameObj: [String: String] = [:]
                        switch event.kind {
                        case .meta(let p, let m):
                            frameObj = ["type": "meta", "provider": p, "model": m]
                        case .reasoning(let d):
                            frameObj = ["type": "reasoning", "delta": d]
                        case .token(let d):
                            frameObj = ["type": "token", "delta": d]
                        }
                        if let json = try? JSONSerialization.data(withJSONObject: frameObj),
                           let str = String(data: json, encoding: .utf8) {
                            connection.send(content: Data("data: \(str)\n\n".utf8), completion: .idempotent)
                        }
                    }
                    self.appendLog("SSE OK [\(summary.provider.displayName) • \(summary.model)]")
                    connection.send(
                        content: Data("data: [DONE]\n\n".utf8),
                        contentContext: .finalMessage,
                        isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() }
                    )
                } catch {
                    self.appendLog("SSE ошибка: \(error.localizedDescription)")
                    let errPayload = (try? JSONSerialization.data(withJSONObject: ["type": "error", "error": error.localizedDescription]))
                        .flatMap { String(data: $0, encoding: .utf8) } ?? #"{"type":"error","error":"failed"}"#
                    connection.send(
                        content: Data("data: \(errPayload)\n\ndata: [DONE]\n\n".utf8),
                        contentContext: .finalMessage,
                        isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() }
                    )
                }
            }
            return
        }

        Task { [weak self] in
            guard let self = self else { connection.cancel(); return }
            do {
                let summary = try await self.router.streamCompletion(
                    providerRaw: providerRaw,
                    model: model,
                    systemPrompt: systemPrompt,
                    messages: wireMessages,
                    temperature: temperature
                ) { _ in }
                self.sendHTTP(
                    on: connection,
                    status: 200,
                    statusText: "OK",
                    contentType: "text/plain; charset=utf-8",
                    body: Data(summary.content.utf8),
                    extraHeaders: [
                        "X-Aether-Provider": summary.provider.displayName,
                        "X-Aether-Model": summary.model
                    ]
                )
            } catch {
                self.sendHTTP(on: connection, status: 502, statusText: "Bad Gateway", contentType: "text/plain; charset=utf-8", body: Data(error.localizedDescription.utf8))
            }
        }
    }

    private func handleSyncExport(on connection: NWConnection) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { connection.cancel(); return }
            let exported = self.chatStore?.exportForLanSync()
            let convsObj: Any = exported?.conversations ?? ((try? JSONSerialization.jsonObject(with: self.syncedConversationsJSON)) ?? [])
            let msgsObj: Any = exported?.messages ?? ((try? JSONSerialization.jsonObject(with: self.syncedMessagesJSON)) ?? [])
            let payload: [String: Any] = [
                "exportedAt": Int64(Date().timeIntervalSince1970 * 1000),
                "keys": self.keyStore.exportAllRuntimeKeys(),
                "customBaseURL": self.keyStore.customBaseURL,
                "customDefaultModel": self.keyStore.customDefaultModel,
                "conversations": convsObj,
                "messages": msgsObj
            ]
            let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{}".utf8)
            self.appendLog("LAN Sync: отданы ключи и \(exported?.conversations.count ?? 0) чатов на ПК")
            self.sendHTTP(on: connection, status: 200, statusText: "OK", contentType: "application/json; charset=utf-8", body: data)
        }
    }

    private func handleSyncImport(req: GatewayHTTPRequest, on connection: NWConnection) {
        guard let obj = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any] else {
            sendHTTP(on: connection, status: 400, statusText: "Bad Request", contentType: "text/plain", body: Data("Invalid JSON".utf8))
            return
        }
        if let keys = obj["keys"] as? [String: String] {
            for (k, v) in keys {
                if let p = AetherProvider(rawValue: k.lowercased()), !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    keyStore.setRuntimeRawKeys(v, for: p)
                }
            }
        }
        if let base = obj["customBaseURL"] as? String {
            keyStore.setCustomEndpoint(baseURL: base, defaultModel: (obj["customDefaultModel"] as? String) ?? keyStore.customDefaultModel)
        }
        let incomingConvs = (obj["conversations"] as? [[String: Any]]) ?? []
        let incomingMsgs = (obj["messages"] as? [[String: Any]]) ?? []
        if let convs = obj["conversations"], let d = try? JSONSerialization.data(withJSONObject: convs) {
            syncedConversationsJSON = d
        }
        if let msgs = obj["messages"], let d = try? JSONSerialization.data(withJSONObject: msgs) {
            syncedMessagesJSON = d
        }
        notifyKeysChanged()
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { connection.cancel(); return }
            if !incomingConvs.isEmpty || !incomingMsgs.isEmpty {
                self.chatStore?.importFromLanSync(conversations: incomingConvs, messages: incomingMsgs)
            }
            self.appendLog("LAN Sync: получены ключи и \(incomingConvs.count) чатов с ПК")
            self.handleSyncExport(on: connection)
        }
    }

    private func sendHTTP(
        on connection: NWConnection,
        status: Int,
        statusText: String,
        contentType: String,
        body: Data,
        extraHeaders: [String: String] = [:]
    ) {
        var header = "HTTP/1.1 \(status) \(statusText)\r\n"
        header += "Content-Type: \(contentType)\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Access-Control-Allow-Origin: *\r\n"
        header += "Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n"
        header += "Access-Control-Allow-Headers: Content-Type, X-Aether-Pin\r\n"
        header += "Access-Control-Expose-Headers: X-Aether-Provider, X-Aether-Model\r\n"
        header += "Cache-Control: no-store\r\n"
        for (k, v) in extraHeaders {
            let safe = v.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
            header += "\(k): \(safe)\r\n"
        }
        header += "Connection: close\r\n\r\n"
        var out = Data(header.utf8)
        out.append(body)
        connection.send(content: out, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private static func discoverNetworkAddresses() -> [LocalNetworkAddress] {
        var list: [LocalNetworkAddress] = []
        var seenIPs: Set<String> = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return list }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            let flags = Int32(cur.pointee.ifa_flags)
            if (flags & IFF_UP) != 0, (flags & IFF_RUNNING) != 0, (flags & IFF_LOOPBACK) == 0,
               let addr = cur.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: cur.pointee.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("bridge") || name.hasPrefix("ap") {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let ip = String(cString: host)
                        if !ip.isEmpty && !ip.hasPrefix("169.254.") && !seenIPs.contains(ip) {
                            seenIPs.insert(ip)
                            let isWiFi = name == "en0" || name == "en1"
                            let label: String
                            if isWiFi {
                                label = "Wi-Fi (\(name))"
                            } else if name.hasPrefix("bridge") || name.hasPrefix("ap") || ip.hasPrefix("172.20.10.") {
                                label = "Точка доступа (\(name))"
                            } else {
                                label = "Локальная сеть (\(name))"
                            }
                            list.append(LocalNetworkAddress(interface: name, label: label, ip: ip, isWiFi: isWiFi))
                        }
                    }
                }
            }
            ptr = cur.pointee.ifa_next
        }
        // Sort Wi-Fi first, then Hotspot, then others
        return list.sorted { lhs, rhs in
            if lhs.isWiFi != rhs.isWiFi { return lhs.isWiFi }
            return lhs.interface < rhs.interface
        }
    }

    private static func discoverIPv4() -> [String] {
        discoverNetworkAddresses().map(\.ip)
    }
}

private struct GatewayHTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data
}

private enum GatewayReadError: Error {
    case empty
    case malformed
}

private final class GatewayHTTPReader {
    private static let sep = Data([0x0D, 0x0A, 0x0D, 0x0A])
    private let connection: NWConnection
    private let queue: DispatchQueue
    private var buf = Data()
    private var bodyStart: Int?
    private var contentLength = 0
    private var method = ""
    private var path = "/"
    private var headers: [String: String] = [:]
    private var done = false
    private var timeout: DispatchWorkItem?

    init(connection: NWConnection, queue: DispatchQueue) {
        self.connection = connection
        self.queue = queue
    }

    func read(completion: @escaping (Result<GatewayHTTPRequest, GatewayReadError>) -> Void) {
        let item = DispatchWorkItem { [weak self] in
            guard let self = self, !self.done else { return }
            self.finish(.failure(.empty), completion: completion)
            self.connection.cancel()
        }
        timeout = item
        queue.asyncAfter(deadline: .now() + 60, execute: item)
        connection.start(queue: queue)
        receiveNext(completion: completion)
    }

    private func receiveNext(completion: @escaping (Result<GatewayHTTPRequest, GatewayReadError>) -> Void) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
            guard !self.done else { return }
            if let data = data, !data.isEmpty { self.buf.append(data) }

            if self.bodyStart == nil {
                if let r = self.buf.range(of: Self.sep) {
                    let hData = self.buf.subdata(in: self.buf.startIndex..<r.lowerBound)
                    let hStr = String(data: hData, encoding: .utf8) ?? String(data: hData, encoding: .isoLatin1) ?? ""
                    let lines = hStr.components(separatedBy: "\r\n")
                    guard let first = lines.first else { self.finish(.failure(.malformed), completion: completion); return }
                    let parts = first.split(separator: " ", omittingEmptySubsequences: true)
                    guard parts.count >= 2 else { self.finish(.failure(.malformed), completion: completion); return }
                    self.method = String(parts[0])
                    self.path = String(parts[1])
                    var h: [String: String] = [:]
                    for line in lines.dropFirst() {
                        if let idx = line.firstIndex(of: ":") {
                            let k = line[..<idx].trimmingCharacters(in: .whitespaces).lowercased()
                            let v = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
                            h[k] = v
                        }
                    }
                    self.headers = h
                    if let cl = h["content-length"], let len = Int(cl), len >= 0, len <= 30 * 1024 * 1024 {
                        self.contentLength = len
                    }
                    self.bodyStart = r.upperBound
                    if h["expect"]?.lowercased() == "100-continue" {
                        self.connection.send(content: Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), completion: .idempotent)
                    }
                } else if self.buf.count > 65536 {
                    self.finish(.failure(.malformed), completion: completion)
                    return
                }
            }

            if let start = self.bodyStart {
                let got = self.buf.endIndex - start
                if got >= self.contentLength {
                    let body = self.buf.subdata(in: start..<(start + self.contentLength))
                    self.finish(.success(GatewayHTTPRequest(method: self.method, path: self.path, headers: self.headers, body: body)), completion: completion)
                    return
                }
            }

            if error != nil || isComplete {
                self.finish(.failure(self.buf.isEmpty ? .empty : .malformed), completion: completion)
                return
            }

            self.receiveNext(completion: completion)
        }
    }

    private func finish(_ res: Result<GatewayHTTPRequest, GatewayReadError>, completion: @escaping (Result<GatewayHTTPRequest, GatewayReadError>) -> Void) {
        guard !done else { return }
        done = true
        timeout?.cancel()
        timeout = nil
        completion(res)
    }
}
