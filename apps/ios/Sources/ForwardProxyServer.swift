import Foundation
import Network

final class ForwardProxyServer {
    let port: UInt16
    private let queue = DispatchQueue(label: "com.local.aether.proxy", qos: .userInitiated)
    private var listener: NWListener?
    private var tunnels: [UUID: ProxySession] = [:]

    var onStateChange: ((Bool, String) -> Void)?
    var onTunnelCountChange: ((Int) -> Void)?
    var onLog: ((String) -> Void)?

    init(port: UInt16 = 8081) {
        self.port = port
    }

    deinit {
        stop()
    }

    func start() {
        queue.async { [weak self] in
            guard let self = self, self.listener == nil else { return }
            guard let nwPort = NWEndpoint.Port(rawValue: self.port) else {
                self.notifyState(false, "Некорректный порт \(self.port)")
                return
            }
            do {
                let params = NWParameters.tcp
                params.allowLocalEndpointReuse = true
                params.includePeerToPeer = true
                let newListener = try NWListener(using: params, on: nwPort)
                self.listener = newListener
                self.notifyState(false, "Запуск прокси...")

                newListener.stateUpdateHandler = { [weak self] state in
                    guard let self = self, self.listener === newListener else { return }
                    switch state {
                    case .ready:
                        self.notifyState(true, "Прокси активен (:\(self.port))")
                        self.onLog?("HTTP/HTTPS прокси запущен (:\(self.port))")
                    case .waiting(let err):
                        self.notifyState(false, "Прокси ждёт сеть: \(err.localizedDescription)")
                    case .failed(let err):
                        newListener.cancel()
                        self.listener = nil
                        self.notifyState(false, "Ошибка прокси: \(err.localizedDescription)")
                    case .cancelled:
                        self.listener = nil
                        self.notifyState(false, "Прокси остановлен")
                    default:
                        break
                    }
                }

                newListener.newConnectionHandler = { [weak self] conn in
                    self?.accept(conn)
                }

                newListener.start(queue: self.queue)
            } catch {
                self.notifyState(false, "Ошибка запуска: \(error.localizedDescription)")
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let cur = self.listener
            self.listener = nil
            cur?.cancel()

            let active = Array(self.tunnels.values)
            self.tunnels.removeAll()
            for session in active { session.close() }
            self.notifyCount(0)
            self.notifyState(false, "Прокси остановлен")
        }
    }

    private func accept(_ client: NWConnection) {
        let id = UUID()
        let session = ProxySession(client: client, queue: queue) { [weak self] in
            guard let self = self else { return }
            self.tunnels.removeValue(forKey: id)
            self.notifyCount(self.tunnels.count)
        }
        tunnels[id] = session
        notifyCount(tunnels.count)
        session.start()
    }

    private func notifyState(_ running: Bool, _ status: String) {
        DispatchQueue.main.async { [weak self] in
            self?.onStateChange?(running, status)
        }
    }

    private func notifyCount(_ count: Int) {
        DispatchQueue.main.async { [weak self] in
            self?.onTunnelCountChange?(count)
        }
    }
}

private final class ProxySession {
    private static let sep = Data([0x0D, 0x0A, 0x0D, 0x0A])

    private let client: NWConnection
    private let queue: DispatchQueue
    private let onFinished: () -> Void
    private var remote: NWConnection?
    private var headerBuf = Data()
    private var closed = false
    private var halfClosedCount = 0
    private var setupTimer: DispatchWorkItem?
    private var drainTimer: DispatchWorkItem?

    init(client: NWConnection, queue: DispatchQueue, onFinished: @escaping () -> Void) {
        self.client = client
        self.queue = queue
        self.onFinished = onFinished
    }

    func start() {
        let timer = DispatchWorkItem { [weak self] in self?.close() }
        setupTimer = timer
        queue.asyncAfter(deadline: .now() + 20, execute: timer)

        client.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.close() }
        }
        client.start(queue: queue)
        readRequestHeader()
    }

    func close() {
        guard !closed else { return }
        closed = true
        setupTimer?.cancel()
        drainTimer?.cancel()
        setupTimer = nil
        drainTimer = nil
        client.stateUpdateHandler = nil
        remote?.stateUpdateHandler = nil
        client.cancel()
        remote?.cancel()
        remote = nil
        onFinished()
    }

    private func readRequestHeader() {
        client.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self = self, !self.closed else { return }
            if let data = data, !data.isEmpty { self.headerBuf.append(data) }

            if let range = self.headerBuf.range(of: Self.sep) {
                let headerData = self.headerBuf.subdata(in: self.headerBuf.startIndex..<range.lowerBound)
                let leftover = self.headerBuf.subdata(in: range.upperBound..<self.headerBuf.endIndex)
                self.headerBuf.removeAll(keepingCapacity: false)
                let text = String(data: headerData, encoding: .utf8) ?? String(data: headerData, encoding: .isoLatin1) ?? ""
                self.dispatchRequest(header: text, leftover: leftover)
                return
            }

            if self.headerBuf.count > 65536 || error != nil || isComplete {
                self.close()
                return
            }
            self.readRequestHeader()
        }
    }

    private func dispatchRequest(header: String, leftover: Data) {
        let lines = header.components(separatedBy: "\r\n")
        guard let first = lines.first else { failClient("400 Bad Request"); return }
        let parts = first.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else { failClient("400 Bad Request"); return }

        let method = String(parts[0]).uppercased()
        let target = String(parts[1])
        let version = parts.count >= 3 ? String(parts[2]) : "HTTP/1.1"

        if method == "CONNECT" {
            guard let (host, port) = Self.splitHostPort(target, fallback: 443) else {
                failClient("400 Bad Request")
                return
            }
            openUpstream(host: host, port: port, connectMode: true, initialPayload: leftover)
            return
        }

        var host: String?
        var port: UInt16 = 80
        var path = target

        if let url = URL(string: target), let h = url.host, !h.isEmpty {
            host = h
            if let p = url.port, p > 0, p <= 65535 { port = UInt16(p) }
            let basePath = url.path.isEmpty ? "/" : url.path
            path = (url.query?.isEmpty == false) ? "\(basePath)?\(url.query!)" : basePath
        } else {
            for line in lines.dropFirst() where line.lowercased().hasPrefix("host:") {
                if let idx = line.firstIndex(of: ":") {
                    let val = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
                    if let parsed = Self.splitHostPort(val, fallback: 80) {
                        host = parsed.0
                        port = parsed.1
                    }
                }
                break
            }
        }

        guard let targetHost = host else { failClient("400 Bad Request"); return }

        var outLines = ["\(method) \(path) \(version)"]
        for line in lines.dropFirst() {
            let low = line.lowercased()
            if low.hasPrefix("proxy-connection:") || low.hasPrefix("proxy-authorization:") || low.hasPrefix("connection:") {
                continue
            }
            outLines.append(line)
        }
        outLines.append("Connection: close")

        var payload = Data((outLines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        payload.append(leftover)
        openUpstream(host: targetHost, port: port, connectMode: false, initialPayload: payload)
    }

    private func openUpstream(host: String, port: UInt16, connectMode: Bool, initialPayload: Data) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            failClient("400 Bad Request")
            return
        }
        let upstream = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        self.remote = upstream
        var established = false

        upstream.stateUpdateHandler = { [weak self] state in
            guard let self = self, !self.closed else { return }
            switch state {
            case .ready:
                guard !established else { return }
                established = true
                self.setupTimer?.cancel()
                self.setupTimer = nil

                if connectMode {
                    let ok = Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
                    self.client.send(content: ok, completion: .contentProcessed { [weak self] err in
                        guard let self = self, !self.closed else { return }
                        if err != nil { self.close(); return }
                        if !initialPayload.isEmpty {
                            upstream.send(content: initialPayload, completion: .contentProcessed { [weak self] sendErr in
                                guard let self = self, !self.closed else { return }
                                if sendErr != nil { self.close(); return }
                                self.pump(from: self.client, to: upstream)
                                self.pump(from: upstream, to: self.client)
                            })
                        } else {
                            self.pump(from: self.client, to: upstream)
                            self.pump(from: upstream, to: self.client)
                        }
                    })
                } else {
                    upstream.send(content: initialPayload, completion: .contentProcessed { [weak self] err in
                        guard let self = self, !self.closed else { return }
                        if err != nil { self.close(); return }
                        self.pump(from: self.client, to: upstream)
                        self.pump(from: upstream, to: self.client)
                    })
                }

            case .failed:
                if !established { self.failClient("502 Bad Gateway") } else { self.close() }
            case .cancelled:
                self.close()
            default:
                break
            }
        }
        upstream.start(queue: queue)
    }

    private func pump(from src: NWConnection, to dst: NWConnection) {
        src.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self, !self.closed else { return }

            if let data = data, !data.isEmpty {
                if isComplete {
                    dst.send(content: data, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in
                        self?.recordHalfClose()
                    })
                } else {
                    dst.send(content: data, completion: .contentProcessed { [weak self] err in
                        guard let self = self, !self.closed else { return }
                        if err != nil { self.close(); return }
                        self.pump(from: src, to: dst)
                    })
                }
                return
            }

            if error != nil {
                self.close()
                return
            }

            if isComplete {
                dst.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in
                    self?.recordHalfClose()
                })
                return
            }

            self.pump(from: src, to: dst)
        }
    }

    private func recordHalfClose() {
        guard !closed else { return }
        halfClosedCount += 1
        if halfClosedCount >= 2 {
            close()
        } else if drainTimer == nil {
            let item = DispatchWorkItem { [weak self] in self?.close() }
            drainTimer = item
            queue.asyncAfter(deadline: .now() + 5, execute: item)
        }
    }

    private func failClient(_ status: String) {
        guard !closed else { return }
        let msg = Data("HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
        client.send(content: msg, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in
            self?.close()
        })
    }

    private static func splitHostPort(_ raw: String, fallback: UInt16) -> (String, UInt16)? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("[") {
            guard let closeIdx = s.firstIndex(of: "]") else { return nil }
            let host = String(s[s.index(after: s.startIndex)..<closeIdx])
            let rest = s[s.index(after: closeIdx)...]
            if rest.hasPrefix(":"), let p = UInt16(rest.dropFirst()) { return (host, p) }
            return (host, fallback)
        }
        if let colon = s.lastIndex(of: ":"), let p = UInt16(s[s.index(after: colon)...]) {
            let host = String(s[..<colon])
            return host.isEmpty ? nil : (host, p)
        }
        return (s, fallback)
    }
}
