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

struct ProviderBalanceInfo: Identifiable {
    let provider: AetherProvider
    let headline: String
    let detail: String
    let isSubscription: Bool
    let ok: Bool
    let checkedAt: Date

    var id: String { provider.rawValue }
}

final class NetworkHealthMonitor: ObservableObject {
    @Published var isOnline: Bool = true
    @Published var connectionType: String = "Проверка..."
    @Published var isVPNActive: Bool = false
    @Published var internetLatencyMs: Int? = nil
    @Published var isCheckingInternet: Bool = false
    @Published var isPingingAPIs: Bool = false
    @Published var isLoadingBalances: Bool = false
    @Published var providerPings: [AetherProvider: ProviderPingResult] = [:]
    @Published var providerBalances: [AetherProvider: ProviderBalanceInfo] = [:]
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
            if provider.isSub2API && router.keyStore.sub2apiCompatHeaders(for: provider) {
                req.setValue(first, forHTTPHeaderField: "x-api-key")
                req.setValue(first, forHTTPHeaderField: "x-goog-api-key")
            }
        }
        if provider.isSub2API {
            let grp = router.keyStore.sub2apiGroup(for: provider)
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
        if Thread.isMainThread {
            modelProbes[res.id] = res
            saveModelProbes()
        } else {
            DispatchQueue.main.async {
                self.modelProbes[res.id] = res
                self.saveModelProbes()
            }
        }
    }

    func markModelUnavailable(provider: AetherProvider, modelId: String, httpStatus: Int? = 404, detail: String = "404 недоступна") {
        let res = ModelProbeResult(
            provider: provider.rawValue,
            modelId: modelId,
            ok: false,
            isUnavailable: true,
            latencyMs: nil,
            httpStatus: httpStatus,
            workingProtocol: nil,
            detail: detail,
            checkedAt: Date()
        )
        recordModelProbe(res)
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

    func autoPingAllProviders(
        providers: [AetherProvider],
        modelsByProvider: [AetherProvider: [AetherModelInfo]],
        router: ProviderRouter
    ) {
        guard !providers.isEmpty else { return }
        probeTask?.cancel()

        var pairs: [(AetherProvider, String)] = []
        var seen = Set<String>()
        for p in providers {
            let list = (modelsByProvider[p]?.isEmpty == false ? modelsByProvider[p]! : router.fallbackModels(for: p))
            for m in list {
                let k = "\(p.rawValue)::\(m.id)"
                if !seen.contains(k) {
                    seen.insert(k)
                    pairs.append((p, m.id))
                }
            }
        }
        guard !pairs.isEmpty else { return }

        DispatchQueue.main.async {
            self.isProbingModels = true
            self.probeProgressText = "0 / \(pairs.count)"
        }

        probeTask = Task { [weak self] in
            guard let self = self else { return }
            let total = pairs.count
            var done = 0
            var idx = 0
            var rateLimitByProvider: [AetherProvider: Int] = [:]

            while idx < total && !Task.isCancelled {
                let end = min(idx + 3, total)
                let slice = Array(pairs[idx..<end]).filter { (rateLimitByProvider[$0.0] ?? 0) < 3 }
                if !slice.isEmpty {
                    var chunkResults: [ModelProbeResult] = []
                    await withTaskGroup(of: ModelProbeResult.self) { group in
                        for (prov, mId) in slice {
                            group.addTask {
                                await router.probeModelMicroPing(provider: prov, model: mId)
                            }
                        }
                        for await r in group {
                            chunkResults.append(r)
                        }
                    }

                    for r in chunkResults {
                        if let p = AetherProvider(rawValue: r.provider) {
                            if r.httpStatus == 429 {
                                rateLimitByProvider[p] = (rateLimitByProvider[p] ?? 0) + 1
                            } else {
                                rateLimitByProvider[p] = 0
                            }
                        }
                    }

                    done += slice.count
                    DispatchQueue.main.async {
                        for r in chunkResults {
                            self.modelProbes[r.id] = r
                        }
                        self.probeProgressText = "\(done) / \(total)"
                        self.saveModelProbes()
                    }
                    try? await Task.sleep(nanoseconds: 120_000_000)
                } else {
                    done += (end - idx)
                }
                idx = end
            }

            DispatchQueue.main.async {
                self.isProbingModels = false
                self.probeProgressText = ""
            }
        }
    }

    // MARK: - Live Balance & Quota Fetcher (CloudCompute / sub2api / OpenRouter)

    func refreshAllBalances(router: ProviderRouter, rubPerUsd: Double) {
        let targets: [AetherProvider] = [.cloudcompute, .sub2api, .sub2api2, .sub2api3, .openrouter].filter { router.isReady($0) }
        guard !targets.isEmpty else { return }
        DispatchQueue.main.async { self.isLoadingBalances = true }
        Task { [weak self] in
            guard let self = self else { return }
            await withTaskGroup(of: ProviderBalanceInfo?.self) { group in
                for p in targets {
                    group.addTask {
                        await self.fetchBalance(for: p, router: router, rubPerUsd: rubPerUsd)
                    }
                }
                for await info in group {
                    if let info = info {
                        DispatchQueue.main.async {
                            self.providerBalances[info.provider] = info
                        }
                    }
                }
            }
            DispatchQueue.main.async { self.isLoadingBalances = false }
        }
    }

    func fetchBalance(for provider: AetherProvider, router: ProviderRouter, rubPerUsd: Double) async -> ProviderBalanceInfo? {
        let keys = router.keyStore.effectiveKeys(for: provider)
        guard let key = keys.first, !key.isEmpty else { return nil }

        switch provider {
        case .cloudcompute:
            let endpoints = [
                "https://app.cloudcompute.ru/api/v1/usage",
                "https://app.cloudcompute.ru/api/v1/balance"
            ]
            for rawUrl in endpoints {
                guard let url = URL(string: rawUrl) else { continue }
                var req = URLRequest(url: url)
                req.httpMethod = "GET"
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                req.setValue("application/json", forHTTPHeaderField: "Accept")
                guard let (data, resp) = try? await pingSession.data(for: req),
                      let http = resp as? HTTPURLResponse,
                      (200...299).contains(http.statusCode),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

                let bal = Self.findDouble(in: obj, keys: ["balance_rub", "balance", "remaining_rub", "remaining", "credit", "credits"])
                let spent = Self.findDouble(in: obj, keys: ["spent_rub", "spent", "total_cost", "cost_rub", "month_spent", "usage_rub", "total_spent"])
                if let b = bal {
                    let head = AetherModelInfo.formatRubPrice(b)
                    let det = spent.map { "За период: \(AetherModelInfo.formatRubPrice($0))" } ?? "Баланс CloudCompute"
                    return ProviderBalanceInfo(provider: .cloudcompute, headline: head, detail: det, isSubscription: false, ok: true, checkedAt: Date())
                }
                if let sp = spent {
                    return ProviderBalanceInfo(provider: .cloudcompute, headline: "Потрачено \(AetherModelInfo.formatRubPrice(sp))", detail: "По данным /api/v1/usage", isSubscription: false, ok: true, checkedAt: Date())
                }
            }
            return ProviderBalanceInfo(provider: .cloudcompute, headline: "Ключ активен", detail: "Нет данных баланса в /usage", isSubscription: false, ok: false, checkedAt: Date())

        case .sub2api, .sub2api2, .sub2api3:
            let base = router.normalizedBaseURL(for: provider)
            let isSub = router.keyStore.sub2apiIsSubscription(for: provider)
            guard !base.isEmpty else { return nil }
            let endpoints = [
                "\(base)/usage",
                "\(base)/dashboard/billing/subscription"
            ]
            for rawUrl in endpoints {
                guard let url = URL(string: rawUrl) else { continue }
                var req = URLRequest(url: url)
                req.httpMethod = "GET"
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                req.setValue("application/json", forHTTPHeaderField: "Accept")
                let grp = router.keyStore.sub2apiGroup(for: provider)
                if !grp.isEmpty { req.setValue(grp, forHTTPHeaderField: "X-Group") }
                guard let (data, resp) = try? await pingSession.data(for: req),
                      let http = resp as? HTTPURLResponse,
                      (200...299).contains(http.statusCode),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

                let remaining = Self.findDouble(in: obj, keys: ["remaining", "balance", "remaining_quota", "hard_limit_usd", "quota_remaining"])
                let used = Self.findDouble(in: obj, keys: ["used", "usage", "total_usage", "daily_used", "window_used"])
                let limit = Self.findDouble(in: obj, keys: ["limit", "daily_limit", "window_limit", "quota_limit", "total"])
                let unit = (obj["unit"] as? String) ?? ((obj["quota"] as? [String: Any])?["unit"] as? String) ?? ""

                var parts: [String] = []
                if let u = used, let l = limit, l > 0 {
                    let pct = min(100, Int(((u / l) * 100.0).rounded()))
                    parts.append("Лимит: \(pct)% (\(Self.fmtCompact(u))/\(Self.fmtCompact(l))\(unit.isEmpty ? "" : " \(unit)"))")
                } else if let r = remaining {
                    parts.append("Остаток: \(Self.fmtCompact(r))\(unit.isEmpty ? "" : " \(unit)")")
                } else if let u = used {
                    parts.append("Использовано: \(Self.fmtCompact(u))\(unit.isEmpty ? "" : " \(unit)")")
                }
                let head = isSub ? "Подписка (0 ₽)" : (parts.first ?? "\(provider.displayName) OK")
                let det = parts.isEmpty ? "Подписка активна" : parts.joined(separator: " · ")
                return ProviderBalanceInfo(provider: provider, headline: head, detail: det, isSubscription: isSub, ok: true, checkedAt: Date())
            }
            return ProviderBalanceInfo(
                provider: provider,
                headline: isSub ? "Подписка (0 ₽)" : provider.displayName,
                detail: isSub ? "Без списания ₽ · лимиты не отданы /usage" : "Эндпоинт /usage недоступен",
                isSubscription: isSub,
                ok: isSub,
                checkedAt: Date()
            )

        case .openrouter:
            guard let url = URL(string: "https://openrouter.ai/api/v1/credits") else { return nil }
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            if let (data, resp) = try? await pingSession.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let d = obj["data"] as? [String: Any] {
                let total = Self.findDouble(in: d, keys: ["total_credits"]) ?? 0
                let used = Self.findDouble(in: d, keys: ["total_usage"]) ?? 0
                let remUsd = max(0, total - used)
                let remRub = remUsd * rubPerUsd
                return ProviderBalanceInfo(
                    provider: .openrouter,
                    headline: "\(AetherModelInfo.formatRubPrice(remRub)) ($\(String(format: "%.2f", remUsd)))",
                    detail: "Потрачено: $\(String(format: "%.2f", used)) / $\(String(format: "%.2f", total))",
                    isSubscription: false,
                    ok: true,
                    checkedAt: Date()
                )
            }
            return nil

        default:
            return nil
        }
    }

    private static func fmtCompact(_ v: Double) -> String {
        if v >= 1000 { return String(format: "%.0f", v) }
        if v >= 10 { return String(format: "%.1f", v) }
        return String(format: "%.2f", v)
    }

    private static func findDouble(in dict: [String: Any], keys: [String]) -> Double? {
        for k in keys {
            if let v = dict[k] {
                if let d = v as? Double { return d }
                if let n = v as? NSNumber { return n.doubleValue }
                if let s = v as? String, let d = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return d }
            }
        }
        for (_, val) in dict {
            if let nested = val as? [String: Any], let found = findDouble(in: nested, keys: keys) {
                return found
            }
        }
        return nil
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
