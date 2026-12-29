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
