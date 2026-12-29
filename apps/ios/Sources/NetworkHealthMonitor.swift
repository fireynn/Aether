import Foundation
import Network
import Combine

struct ProviderPingResult: Identifiable {
    let provider: AetherProvider
    let ok: Bool
    let latencyMs: Int?
    let httpStatus: Int?
    let detail: String
    let checkedAt: Date

    var id: String { provider.rawValue }

    var shortLabel: String {
        if let ms = latencyMs, ok {
            return "\(ms) мс"
        }
        if let code = httpStatus {
            return "HTTP \(code)"
        }
        return detail
    }
}

final class NetworkHealthMonitor: ObservableObject {
    @Published var isOnline: Bool = true
    @Published var connectionType: String = "Проверка..."
    @Published var isVPNActive: Bool = false
    @Published var internetLatencyMs: Int? = nil
    @Published var isCheckingInternet: Bool = false
    @Published var isPingingAPIs: Bool = false
    @Published var providerPings: [AetherProvider: ProviderPingResult] = [:]
    @Published var modelProbes: [String: ModelProbeResult] = [:]
    @Published var isProbingModels: Bool = false
    @Published var probeProgressText: String = ""

    private let probesDefaultsKey = "aether_model_probes_v1"
    private var probeTask: Task<Void, Never>?
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.local.aether.nethealth", qos: .utility)

    private let pingSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 10
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    init() {
        if let data = UserDefaults.standard.data(forKey: probesDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: ModelProbeResult].self, from: data) {
            self.modelProbes = decoded
        }
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }
            let satisfied = (path.status == .satisfied)
            let ifaceName: String
            if !satisfied {
                ifaceName = "Нет сети"
            } else if path.usesInterfaceType(.wifi) {
                ifaceName = "Wi-Fi"
            } else if path.usesInterfaceType(.cellular) {
                ifaceName = "Сотовая"
            } else if path.usesInterfaceType(.wiredEthernet) {
                ifaceName = "Ethernet"
            } else {
                ifaceName = "Сеть"
            }
            let vpn = Self.detectVPNInterface()
            DispatchQueue.main.async {
                self.isOnline = satisfied
                self.connectionType = ifaceName
                self.isVPNActive = vpn
            }
            if satisfied {
                self.checkInternetReachability()
            } else {
                DispatchQueue.main.async {
                    self.internetLatencyMs = nil
                }
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    var statusSummary: String {
        if !isOnline { return "Нет интернета" }
        let vpnSuffix = isVPNActive ? " + VPN" : ""
        if let ms = internetLatencyMs {
            return "\(connectionType)\(vpnSuffix) · \(ms) мс"
        }
        return "\(connectionType)\(vpnSuffix)"
    }

    func checkInternetReachability() {
        DispatchQueue.main.async { self.isCheckingInternet = true }
        Task { [weak self] in
            guard let self = self else { return }
            let probes = [
                "https://connectivitycheck.gstatic.com/generate_204",
                "https://1.1.1.1/cdn-cgi/trace",
                "https://ya.ru/generate_204"
            ]
            var reachable = false
            var bestMs: Int? = nil

            for raw in probes {
                guard let url = URL(string: raw) else { continue }
                var req = URLRequest(url: url)
                req.httpMethod = "HEAD"
                req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                let start = CFAbsoluteTimeGetCurrent()
                do {
                    let (_, resp) = try await self.pingSession.data(for: req)
                    if let http = resp as? HTTPURLResponse, (200...399).contains(http.statusCode) {
                        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
                        reachable = true
                        bestMs = ms
                        break
                    }
                } catch {
                    continue
                }
            }

            let vpn = Self.detectVPNInterface()
            DispatchQueue.main.async {
                self.isCheckingInternet = false
                self.isVPNActive = vpn
                if reachable {
                    self.isOnline = true
                    self.internetLatencyMs = bestMs
                } else {
                    self.isOnline = false
                    self.internetLatencyMs = nil
                }
            }
        }
    }

    func pingAllReadyProviders(router: ProviderRouter) {
        let ready = AetherProvider.allCases.filter { router.isReady($0) }
        guard !ready.isEmpty else { return }
        DispatchQueue.main.async { self.isPingingAPIs = true }
        Task { [weak self] in
            guard let self = self else { return }
            await withTaskGroup(of: ProviderPingResult.self) { group in
                for p in ready {
                    group.addTask {
                        await self.measurePing(for: p, router: router)
                    }
                }
                for await result in group {
                    DispatchQueue.main.async {
                        self.providerPings[result.provider] = result
                    }
                }
            }
            DispatchQueue.main.async {
                self.isPingingAPIs = false
            }
        }
    }

    func pingProvider(_ provider: AetherProvider, router: ProviderRouter) {
        Task { [weak self] in
            guard let self = self else { return }
            let result = await self.measurePing(for: provider, router: router)
            DispatchQueue.main.async {
                self.providerPings[provider] = result
            }
        }
    }

    func measurePing(for provider: AetherProvider, router: ProviderRouter) async -> ProviderPingResult {
        let base = router.normalizedBaseURL(for: provider)
        let keys = router.keyStore.effectiveKeys(for: provider)
        let urlStr: String
        if provider == .github {
            urlStr = "https://models.github.ai/catalog/models"
        } else if provider == .gemini, let first = keys.first {
            let encoded = first.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? first
            urlStr = "https://generativelanguage.googleapis.com/v1beta/models?key=\(encoded)&pageSize=1"
        } else if base.isEmpty {
            return ProviderPingResult(provider: provider, ok: false, latencyMs: nil, httpStatus: nil, detail: "Нет URL", checkedAt: Date())
        } else {
            urlStr = router.modelsEndpointURL(for: provider)
        }

        guard let url = URL(string: urlStr) else {
            return ProviderPingResult(provider: provider, ok: false, latencyMs: nil, httpStatus: nil, detail: "Неверный URL", checkedAt: Date())
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let first = keys.first, provider != .gemini {
            req.setValue("Bearer \(first)", forHTTPHeaderField: "Authorization")
            if provider == .sub2api && router.keyStore.sub2apiCompatHeaders {
                req.setValue(first, forHTTPHeaderField: "x-api-key")
                req.setValue(first, forHTTPHeaderField: "x-goog-api-key")
            }
        }
        if provider == .sub2api {
            let grp = router.keyStore.sub2apiGroup
            if !grp.isEmpty {
                req.setValue(grp, forHTTPHeaderField: "X-Group")
            }
        }

        let start = CFAbsoluteTimeGetCurrent()
        do {
            let (_, resp) = try await pingSession.data(for: req)
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if (200...299).contains(code) {
                return ProviderPingResult(provider: provider, ok: true, latencyMs: ms, httpStatus: code, detail: "OK", checkedAt: Date())
            } else if code == 401 || code == 403 {
                return ProviderPingResult(provider: provider, ok: false, latencyMs: ms, httpStatus: code, detail: "Ключ (\(code))", checkedAt: Date())
            } else if code == 404 {
                return ProviderPingResult(provider: provider, ok: false, latencyMs: ms, httpStatus: code, detail: "404 URL", checkedAt: Date())
            } else {
                return ProviderPingResult(provider: provider, ok: false, latencyMs: ms, httpStatus: code, detail: "HTTP \(code)", checkedAt: Date())
            }
        } catch let err as URLError {
            let msg: String
            switch err.code {
            case .notConnectedToInternet, .networkConnectionLost: msg = "Нет сети"
            case .timedOut: msg = "Таймаут"
            case .cannotFindHost: msg = "DNS ошибка"
            default: msg = "Недоступен"
            }
            return ProviderPingResult(provider: provider, ok: false, latencyMs: nil, httpStatus: nil, detail: msg, checkedAt: Date())
        } catch {
            return ProviderPingResult(provider: provider, ok: false, latencyMs: nil, httpStatus: nil, detail: "Ошибка", checkedAt: Date())
        }
    }

    func probeKey(provider: AetherProvider, modelId: String) -> String {
        "\(provider.rawValue)::\(modelId)"
    }

    func probeResult(provider: AetherProvider, modelId: String) -> ModelProbeResult? {
        modelProbes[probeKey(provider: provider, modelId: modelId)]
    }

    func isMarkedUnavailable(provider: AetherProvider, modelId: String) -> Bool {
        probeResult(provider: provider, modelId: modelId)?.isUnavailable == true
    }

    func recordModelProbe(_ res: ModelProbeResult) {
        modelProbes[res.id] = res
        saveModelProbes()
    }

    func probeSingleModel(provider: AetherProvider, modelId: String, router: ProviderRouter) {
        Task { [weak self] in
            guard let self = self else { return }
            let res = await router.probeModelMicroPing(provider: provider, model: modelId)
            DispatchQueue.main.async {
                self.modelProbes[res.id] = res
                self.saveModelProbes()
            }
        }
    }

    func probeProviderModels(provider: AetherProvider, models: [AetherModelInfo], router: ProviderRouter) {
        probeTask?.cancel()
        let uniqueIds = Array(NSOrderedSet(array: models.map(\.id))) as? [String] ?? models.map(\.id)
        guard !uniqueIds.isEmpty else { return }
        DispatchQueue.main.async {
            self.isProbingModels = true
            self.probeProgressText = "0 / \(uniqueIds.count)"
        }
        probeTask = Task { [weak self] in
            guard let self = self else { return }
            let total = uniqueIds.count
            var done = 0
            var consecutive429 = 0

            // Run in small chunks of 3 to stay fast while respecting rate limits
            var idx = 0
            while idx < total && !Task.isCancelled {
                let end = min(idx + 3, total)
                let slice = Array(uniqueIds[idx..<end])
                var chunkResults: [ModelProbeResult] = []

                await withTaskGroup(of: ModelProbeResult.self) { group in
                    for mId in slice {
                        group.addTask {
                            await router.probeModelMicroPing(provider: provider, model: mId)
                        }
                    }
                    for await r in group {
                        chunkResults.append(r)
                    }
                }

                done += chunkResults.count
                for r in chunkResults {
                    if r.httpStatus == 429 { consecutive429 += 1 } else { consecutive429 = 0 }
                }

                DispatchQueue.main.async {
                    for r in chunkResults {
                        self.modelProbes[r.id] = r
                    }
                    self.probeProgressText = "\(done) / \(total)"
                    self.saveModelProbes()
                }

                // Stop batch early if provider starts rate-limiting heavily
                if consecutive429 >= 3 { break }
                idx = end
                try? await Task.sleep(nanoseconds: 120_000_000)
            }

            DispatchQueue.main.async {
                self.isProbingModels = false
                self.probeProgressText = ""
            }
        }
    }

    func cancelModelProbing() {
        probeTask?.cancel()
        probeTask = nil
        DispatchQueue.main.async {
            self.isProbingModels = false
            self.probeProgressText = ""
        }
    }

    func clearModelProbes(for provider: AetherProvider? = nil) {
        if let p = provider {
            let prefix = "\(p.rawValue)::"
            modelProbes = modelProbes.filter { !$0.key.hasPrefix(prefix) }
        } else {
            modelProbes.removeAll()
        }
        saveModelProbes()
    }

    private func saveModelProbes() {
        if let data = try? JSONEncoder().encode(modelProbes) {
            UserDefaults.standard.set(data, forKey: probesDefaultsKey)
        }
    }

    private static func detectVPNInterface() -> Bool {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return false }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let name = String(cString: ptr.pointee.ifa_name).lowercased()
            let flags = Int32(ptr.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0
            if isUp && (name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp") || name.hasPrefix("tun")) {
                if let sa = ptr.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) {
                    return true
                }
            }
        }
        return false
    }
}
