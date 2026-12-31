import Combine
import Foundation
import UIKit
import WebKit

/// Runs real Python 3.12 scripts locally right on the iPhone using Pyodide (WebAssembly) inside an
/// invisible window-attached WKWebView — with:
/// 1) Top-level `await` support (`eval_code_async`),
/// 2) Native Swift HTTP bridge (`await aether_http.get/post/render(...)` — ZERO CORS, real HTTPS + JS page renderer!),
/// 3) Auto-installed scientific & parsing packages (numpy, pandas, bs4, lxml, sympy, scipy, matplotlib, pillow, regex),
/// 4) Auto-export of `/out/*` files and `matplotlib` charts directly into chat cards!
@MainActor
final class LocalPyodideEngine: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    static let shared = LocalPyodideEngine()

    private static let customURLDefaultsKey = "aether_custom_pyodide_url_v1"

    @Published private(set) var isPyodideLoaded = false
    @Published private(set) var isPrewarming = false
    @Published private(set) var statusMessage: String = "Не загружен (скачается при первом запуске)"
    @Published private(set) var customPyodideBaseURL: String = ""

    private var webView: WKWebView?
    private var isShellReady = false
    private var pendingRunJS: String?
    private var pendingPrewarm = false
    private var activeRunId: Int = 0
    private var pendingContinuation: CheckedContinuation<AgentExecResult, Never>?
    private var activeStatusHandler: ((String) -> Void)?
    private var startTime: CFAbsoluteTime = 0
    private var lastSubmittedCode: String?
    private var didRetryAfterTerminate = false

    private override init() {
        super.init()
        let saved = UserDefaults.standard.string(forKey: Self.customURLDefaultsKey) ?? ""
        self.customPyodideBaseURL = Self.normalizeBaseURL(saved)
    }

    static func normalizeBaseURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
            s = "https://" + s
        }
        if s.lowercased().hasSuffix("/pyodide.js") {
            s = String(s.dropLast("pyodide.js".count))
        }
        if !s.hasSuffix("/") {
            s += "/"
        }
        return s
    }

    func setCustomPyodideBaseURL(_ raw: String) {
        let normalized = Self.normalizeBaseURL(raw)
        guard normalized != customPyodideBaseURL else { return }
        customPyodideBaseURL = normalized
        UserDefaults.standard.set(normalized, forKey: Self.customURLDefaultsKey)
        resetWebView()
    }

    func resetWebView() {
        let activeCont = pendingContinuation
        pendingContinuation = nil
        activeRunId += 1
        activeStatusHandler = nil
        lastSubmittedCode = nil
        didRetryAfterTerminate = false

        webView?.stopLoading()
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyResult")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyReady")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyStatus")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyPrewarmDone")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyHttp")
        webView?.removeFromSuperview()
        webView = nil
        isShellReady = false
        isPyodideLoaded = false
        isPrewarming = false
        pendingRunJS = nil
        pendingPrewarm = false
        statusMessage = customPyodideBaseURL.isEmpty
            ? "Ядро сброшено (CDN по умолчанию)"
            : "Ядро сброшено (свой URL)"

        activeCont?.resume(returning: AgentExecResult(
            output: "Ядро Python было перезапущено.",
            exitCode: 1,
            durationMs: elapsedMs(),
            generatedImages: []
        ))
    }

    func prewarmInBackground() {
        guard !isPyodideLoaded && !isPrewarming && pendingContinuation == nil else { return }
        ensureWebView()
        attachWebViewToActiveWindow()
        isPrewarming = true
        statusMessage = "Прогреваю ядро Python 3.12…"
        if isShellReady {
            webView?.evaluateJavaScript("if (window.__aetherPrewarm) { window.__aetherPrewarm(); } true;", completionHandler: nil)
        } else {
            pendingPrewarm = true
        }
    }

    func prewarm() async -> (ok: Bool, detail: String) {
        if isPyodideLoaded {
            return (true, "Python 3.12 (Pyodide) уже готов")
        }
        isPrewarming = true
        statusMessage = "Загружаю ядро Python 3.12…"
        let res = await runPython(code: "import sys\nprint('Python', sys.version.split()[0])") { [weak self] st in
            Task { @MainActor in
                self?.statusMessage = st
            }
        }
        isPrewarming = false
        if res.exitCode == 0 {
            isPyodideLoaded = true
            let ver = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            statusMessage = ver.isEmpty ? "Готов (Pyodide · кэш)" : "Готов · \(ver)"
            return (true, statusMessage)
        } else {
            statusMessage = "Ошибка загрузки"
            return (false, res.output)
        }
    }

    func runPython(code: String, onStatus: ((String) -> Void)? = nil) async -> AgentExecResult {
        startTime = CFAbsoluteTimeGetCurrent()
        lastSubmittedCode = code
        didRetryAfterTerminate = false
        ensureWebView()
        attachWebViewToActiveWindow()

        let payloadDict: [String: String] = ["code": code]
        guard let data = try? JSONSerialization.data(withJSONObject: payloadDict),
              let jsonStr = String(data: data, encoding: .utf8) else {
            return AgentExecResult(output: "Не удалось закодировать Python-код.", exitCode: 1, durationMs: 0, generatedImages: [])
        }

        let thisRunId = activeRunId + 1
        activeRunId = thisRunId
        activeStatusHandler = onStatus
        onStatus?(isPyodideLoaded ? "Выполняю Python на iPhone…" : "Загружаю ядро Python (Pyodide WASM)…")

        let needsHeavyPkg = code.contains("numpy") || code.contains("matplotlib") || code.contains("scipy")
            || code.contains("sympy") || code.contains("pandas") || code.contains("PIL")
            || code.contains("bs4") || code.contains("lxml") || code.contains("sklearn")

        return await withCheckedContinuation { continuation in
            if let prev = self.pendingContinuation {
                self.pendingContinuation = nil
                prev.resume(returning: AgentExecResult(output: "Прервано новым запуском.", exitCode: 1, durationMs: 0, generatedImages: []))
            }
            self.pendingContinuation = continuation

            let js = "if (window.__aetherRunPython) { window.__aetherRunPython(\(jsonStr)); } true;"
            self.pendingPrewarm = false
            if self.isShellReady {
                self.webView?.evaluateJavaScript(js) { [weak self] _, err in
                    if let err = err {
                        Task { @MainActor in
                            self?.finishRun(
                                runId: thisRunId,
                                result: AgentExecResult(
                                    output: "Ошибка JS WebKit: \(err.localizedDescription)",
                                    exitCode: 1,
                                    durationMs: self?.elapsedMs() ?? 0,
                                    generatedImages: []
                                )
                            )
                        }
                    }
                }
            } else {
                self.pendingRunJS = js
                // Guard against silent WKWebView shell stall: recreate once if shell doesn't fire ready within 6s
                DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [weak self] in
                    guard let self = self,
                          self.activeRunId == thisRunId,
                          !self.isShellReady,
                          self.pendingContinuation != nil else { return }
                    self.recreateWebViewShell(keepingRunJS: js)
                }
            }

            let timeoutSec: Double = (!self.isPyodideLoaded || needsHeavyPkg) ? 95.0 : 65.0
            DispatchQueue.main.asyncAfter(deadline: .now() + timeoutSec) { [weak self] in
                guard let self = self, self.activeRunId == thisRunId else { return }
                // Hard reset hung WebView so next call starts completely clean
                self.teardownWebViewOnly()
                self.finishRun(
                    runId: thisRunId,
                    result: AgentExecResult(
                        output: "Таймаут локального Python (Pyodide, \(Int(timeoutSec))с). Ядро сброшено автоматически — попробуйте ещё раз, проверьте интернет/VPN или укажите своё зеркало Pyodide в настройках.",
                        exitCode: 124,
                        durationMs: self.elapsedMs(),
                        generatedImages: []
                    )
                )
            }
        }
    }

    private func teardownWebViewOnly() {
        webView?.stopLoading()
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyResult")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyReady")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyStatus")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyPrewarmDone")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "aetherPyHttp")
        webView?.removeFromSuperview()
        webView = nil
        isShellReady = false
        isPyodideLoaded = false
        isPrewarming = false
    }

    private func recreateWebViewShell(keepingRunJS js: String?) {
        teardownWebViewOnly()
        pendingRunJS = js
        ensureWebView()
        attachWebViewToActiveWindow()
    }

    private func elapsedMs() -> Int {
        max(1, Int(((CFAbsoluteTimeGetCurrent() - startTime) * 1000.0).rounded()))
    }

    private func finishRun(runId: Int, result: AgentExecResult) {
        guard activeRunId == runId, let cont = pendingContinuation else { return }
        pendingContinuation = nil
        pendingRunJS = nil
        activeStatusHandler = nil
        if result.exitCode == 0 {
            isPyodideLoaded = true
            statusMessage = "Готов (Pyodide WASM · кэш)"
        }
        cont.resume(returning: result)
    }

    private func ensureWebView() {
        guard webView == nil else { return }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let ucc = WKUserContentController()
        ucc.add(self, name: "aetherPyResult")
        ucc.add(self, name: "aetherPyReady")
        ucc.add(self, name: "aetherPyStatus")
        ucc.add(self, name: "aetherPyPrewarmDone")
        ucc.add(self, name: "aetherPyHttp")
        config.userContentController = ucc

        // Keep frame inside visible window bounds (1x1, alpha 0.01, non-interactive) so iOS 17/18 WebKit
        // NEVER throttles or suspends WebAssembly compilation (`loadPyodide`) as an occluded offscreen view!
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
        wv.navigationDelegate = self
        wv.alpha = 0.01
        wv.isHidden = false
        wv.isUserInteractionEnabled = false
        wv.isOpaque = false
        wv.backgroundColor = .clear
        self.webView = wv
        attachWebViewToActiveWindow()

        let base = URL(string: customPyodideBaseURL) ?? URL(string: "https://cdn.jsdelivr.net/")
        let html = Self.buildPyodideHTML(customBaseURL: customPyodideBaseURL)
        wv.loadHTMLString(html, baseURL: base)
    }

    private func attachWebViewToActiveWindow() {
        guard let wv = webView, wv.superview == nil else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first
        if let win = window {
            wv.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            win.addSubview(wv)
        }
    }

    // MARK: - Native Swift HTTP & Hidden JS-Renderer Bridge for Python (ZERO CORS!)

    private final class OffscreenPageRenderer: NSObject, WKNavigationDelegate {
        private var wv: WKWebView?
        private var continuation: CheckedContinuation<(Int, String, String), Never>?
        private var waitSeconds: Double = 2.0

        @MainActor
        func render(url: URL, waitSeconds: Double) async -> (Int, String, String) {
            self.waitSeconds = min(max(waitSeconds, 0.5), 8.0)
            let cfg = WKWebViewConfiguration()
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
            view.navigationDelegate = self
            view.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
            view.alpha = 0.01
            view.isUserInteractionEnabled = false
            self.wv = view

            if let win = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow }) {
                win.addSubview(view)
            }

            let res: (Int, String, String) = await withCheckedContinuation { cont in
                self.continuation = cont
                var req = URLRequest(url: url)
                req.timeoutInterval = 18
                view.load(req)
                DispatchQueue.main.asyncAfter(deadline: .now() + 18.0) { [weak self] in
                    self?.finish((408, url.absoluteString, ""))
                }
            }
            view.stopLoading()
            view.removeFromSuperview()
            self.wv = nil
            return res
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.asyncAfter(deadline: .now() + waitSeconds) { [weak self] in
                guard let self = self, self.continuation != nil else { return }
                let finalURL = webView.url?.absoluteString ?? ""
                webView.evaluateJavaScript("document.documentElement ? document.documentElement.outerHTML : ''") { [weak self] val, _ in
                    let html = (val as? String) ?? ""
                    self?.finish((200, finalURL, String(html.prefix(400_000))))
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            finish((500, webView.url?.absoluteString ?? "", "Render error: \(error.localizedDescription)"))
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            finish((500, webView.url?.absoluteString ?? "", "Load error: \(error.localizedDescription)"))
        }

        private func finish(_ res: (Int, String, String)) {
            guard let cont = continuation else { return }
            continuation = nil
            cont.resume(returning: res)
        }
    }

    private func handlePythonHttpBridge(_ body: [String: Any]) {
        guard let reqId = body["id"] as? String else { return }
        let mode = (body["mode"] as? String) ?? "http"
        var urlStr = ((body["url"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !urlStr.lowercased().hasPrefix("http://") && !urlStr.lowercased().hasPrefix("https://") {
            urlStr = "https://" + urlStr
        }
        let method = ((body["method"] as? String) ?? "GET").uppercased()
        let headers = (body["headers"] as? [String: String]) ?? [:]
        let reqBody = body["body"] as? String
        let waitSec = (body["wait"] as? Double) ?? 2.2

        Task {
            var responseDict: [String: Any] = ["id": reqId, "status": 0, "url": urlStr, "text": "", "error": ""]
            guard let url = URL(string: urlStr) else {
                responseDict["error"] = "Invalid URL: \(urlStr)"
                await self.deliverHttpBridgeResult(responseDict)
                return
            }

            if mode == "render" {
                await MainActor.run { self.activeStatusHandler?("Рендер JS-страницы: \(url.host ?? urlStr)…") }
                let renderer = OffscreenPageRenderer()
                let (status, finalURL, html) = await renderer.render(url: url, waitSeconds: waitSec)
                responseDict["status"] = status
                responseDict["url"] = finalURL
                responseDict["text"] = html
                await self.deliverHttpBridgeResult(responseDict)
                return
            }

            await MainActor.run { self.activeStatusHandler?("HTTP \(method) \(url.host ?? "")…") }
            var req = URLRequest(url: url)
            req.httpMethod = method
            req.timeoutInterval = 22
            if headers["User-Agent"] == nil && headers["user-agent"] == nil {
                req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
            }
            if headers["Accept-Language"] == nil {
                req.setValue("ru-RU,ru;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")
            }
            for (k, v) in headers {
                req.setValue(v, forHTTPHeaderField: k)
            }
            if let rb = reqBody, !rb.isEmpty, method != "GET", method != "HEAD" {
                req.httpBody = rb.data(using: .utf8)
            }
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                let http = resp as? HTTPURLResponse
                responseDict["status"] = http?.statusCode ?? 200
                responseDict["url"] = resp.url?.absoluteString ?? urlStr
                let text = String(data: data.prefix(450_000), encoding: .utf8)
                    ?? String(data: data.prefix(450_000), encoding: .windowsCP1251)
                    ?? data.prefix(450_000).base64EncodedString()
                responseDict["text"] = text
            } catch {
                responseDict["error"] = error.localizedDescription
            }
            await self.deliverHttpBridgeResult(responseDict)
        }
    }

    private func deliverHttpBridgeResult(_ dict: [String: Any]) async {
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let jsonStr = String(data: data, encoding: .utf8) else { return }
        await MainActor.run {
            let js = "if (window.__aetherResolveHttp) { window.__aetherResolveHttp(\(jsonStr)); } true;"
            self.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func saveExportedFiles(_ rawFiles: [[String: Any]]) -> (files: [AgentGeneratedFile], extraImages: [String]) {
        guard !rawFiles.isEmpty else { return ([], []) }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("AetherFiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var files: [AgentGeneratedFile] = []
        var images: [String] = []
        for item in rawFiles {
            guard let name = item["name"] as? String, !name.isEmpty,
                  let b64 = item["base64"] as? String, !b64.isEmpty,
                  let data = Data(base64Encoded: b64) else { continue }
            let low = name.lowercased()
            if low.hasSuffix(".png") || low.hasSuffix(".jpg") || low.hasSuffix(".jpeg") || low.hasSuffix(".webp") {
                images.append(b64)
                continue
            }
            let safeName = name.replacingOccurrences(of: "/", with: "_")
            let unique = "\(Int(Date().timeIntervalSince1970))_\(safeName)"
            let dest = dir.appendingPathComponent(unique)
            if (try? data.write(to: dest, options: .atomic)) != nil {
                let mime: String = {
                    if low.hasSuffix(".pdf") { return "application/pdf" }
                    if low.hasSuffix(".csv") { return "text/csv" }
                    if low.hasSuffix(".json") { return "application/json" }
                    if low.hasSuffix(".html") { return "text/html" }
                    if low.hasSuffix(".xlsx") { return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" }
                    return "text/plain"
                }()
                files.append(AgentGeneratedFile(
                    fileName: safeName,
                    relativePath: "AetherFiles/\(unique)",
                    mimeType: mime,
                    sizeBytes: data.count
                ))
            }
        }
        return (files, images)
    }

    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        Task { @MainActor in
            let hadPending = (self.pendingContinuation != nil)
            let codeToRetry = self.lastSubmittedCode
            let currentRun = self.activeRunId
            self.teardownWebViewOnly()
            self.statusMessage = "Ядро Python перезапускается…"

            if hadPending, !self.didRetryAfterTerminate, let code = codeToRetry,
               let data = try? JSONSerialization.data(withJSONObject: ["code": code]),
               let jsonStr = String(data: data, encoding: .utf8) {
                self.didRetryAfterTerminate = true
                self.activeStatusHandler?("Перезапускаю ядро Python после сброса памяти iOS…")
                let js = "if (window.__aetherRunPython) { window.__aetherRunPython(\(jsonStr)); } true;"
                self.recreateWebViewShell(keepingRunJS: js)
            } else if hadPending {
                self.finishRun(
                    runId: currentRun,
                    result: AgentExecResult(
                        output: "WebKit перезапустил процесс Python из-за нехватки памяти iOS. Попробуйте запустить скрипт проще или подключите SSH-сервер.",
                        exitCode: 1,
                        durationMs: self.elapsedMs(),
                        generatedImages: []
                    )
                )
            }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            self.finishRun(
                runId: self.activeRunId,
                result: AgentExecResult(output: "WebKit ошибка навигации: \(error.localizedDescription)", exitCode: 1, durationMs: self.elapsedMs(), generatedImages: [])
            )
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            self.finishRun(
                runId: self.activeRunId,
                result: AgentExecResult(output: "WebKit ошибка загрузки: \(error.localizedDescription)", exitCode: 1, durationMs: self.elapsedMs(), generatedImages: [])
            )
        }
    }

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        Task { @MainActor in
            if message.name == "aetherPyReady" {
                self.isShellReady = true
                if let queued = self.pendingRunJS {
                    self.pendingRunJS = nil
                    self.webView?.evaluateJavaScript(queued, completionHandler: nil)
                } else if self.pendingPrewarm {
                    self.pendingPrewarm = false
                    self.webView?.evaluateJavaScript("if (window.__aetherPrewarm) { window.__aetherPrewarm(); } true;", completionHandler: nil)
                }
                return
            }
            if message.name == "aetherPyHttp", let body = message.body as? [String: Any] {
                self.handlePythonHttpBridge(body)
                return
            }
            if message.name == "aetherPyPrewarmDone", let body = message.body as? [String: Any] {
                self.isPrewarming = false
                let ok = (body["ok"] as? Bool) ?? false
                let detail = (body["detail"] as? String) ?? ""
                if ok {
                    self.isPyodideLoaded = true
                    self.statusMessage = detail.isEmpty ? "Готов (Pyodide · кэш)" : detail
                }
                return
            }
            if message.name == "aetherPyStatus", let status = message.body as? String, !status.isEmpty {
                self.statusMessage = status
                self.activeStatusHandler?(status)
                return
            }
            if message.name == "aetherPyResult", let body = message.body as? [String: Any] {
                let out = (body["output"] as? String) ?? ""
                let code = (body["exitCode"] as? Int) ?? 0
                var imgs = (body["images"] as? [String]) ?? []
                let rawFiles = (body["files"] as? [[String: Any]]) ?? []
                let exported = self.saveExportedFiles(rawFiles)
                imgs.append(contentsOf: exported.extraImages)
                let res = AgentExecResult(
                    output: out,
                    exitCode: code,
                    durationMs: self.elapsedMs(),
                    generatedImages: imgs,
                    generatedFiles: exported.files
                )
                self.finishRun(runId: self.activeRunId, result: res)
            }
        }
    }

    private static func buildPyodideHTML(customBaseURL: String) -> String {
        var cdns: [String] = []
        if !customBaseURL.isEmpty {
            cdns.append(customBaseURL)
        }
        cdns.append("https://cdn.jsdelivr.net/pyodide/v0.26.4/full/")
        cdns.append("https://unpkg.com/pyodide@0.26.4/")

        let cdnsJSON: String = {
            if let data = try? JSONSerialization.data(withJSONObject: cdns),
               let s = String(data: data, encoding: .utf8) {
                return s
            }
            return #"["https://cdn.jsdelivr.net/pyodide/v0.26.4/full/","https://unpkg.com/pyodide@0.26.4/"]"#
        }()

        return pyodideHTMLTemplate.replacingOccurrences(of: "__PYODIDE_CDNS_JSON__", with: cdnsJSON)
    }

    private static let pyodideHTMLTemplate = """
    <!DOCTYPE html>
    <html>
    <head>
      <meta charset="utf-8" />
    </head>
    <body>
    <script>
      const PYODIDE_CDNS = __PYODIDE_CDNS_JSON__;

      let pyodideReadyPromise = null;
      let activeIndexURL = null;
      let execQueue = Promise.resolve();
      const loadedPackagesCache = new Set();
      const pendingHttpMap = new Map();
      let httpSeq = 0;

      function withTimeout(promise, ms, label) {
        let timer = null;
        return Promise.race([
          promise,
          new Promise((_, reject) => {
            timer = setTimeout(() => reject(new Error("Таймаут (" + Math.round(ms / 1000) + "с): " + label)), ms);
          })
        ]).finally(() => {
          if (timer) clearTimeout(timer);
        });
      }

      // Swift Native HTTP & JS-Renderer Bridge (ZERO CORS!)
      window.__aetherNativeHttp = function(mode, method, url, headersObj, bodyStr, waitSec) {
        return new Promise((resolve, reject) => {
          const id = "h_" + (++httpSeq) + "_" + Date.now();
          pendingHttpMap.set(id, { resolve, reject });
          setTimeout(() => {
            if (pendingHttpMap.has(id)) {
              pendingHttpMap.delete(id);
              resolve({ status: 408, url: String(url || ""), text: "", error: "HTTP bridge timeout" });
            }
          }, 26000);
          window.webkit.messageHandlers.aetherPyHttp.postMessage({
            id: id,
            mode: mode || "http",
            method: method || "GET",
            url: String(url || ""),
            headers: headersObj || {},
            body: bodyStr || "",
            wait: Number(waitSec || 2.2)
          });
        });
      };

      window.__aetherResolveHttp = function(res) {
        const entry = pendingHttpMap.get(res.id);
        if (!entry) return;
        pendingHttpMap.delete(res.id);
        entry.resolve(res);
      };

      function postStatus(msg) {
        try {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.aetherPyStatus) {
            window.webkit.messageHandlers.aetherPyStatus.postMessage(String(msg));
          }
        } catch (e) {}
      }

      function loadScriptWithTimeout(url, timeoutMs) {
        return new Promise((resolve, reject) => {
          const s = document.createElement("script");
          let settled = false;
          const timer = setTimeout(() => {
            if (!settled) {
              settled = true;
              s.remove();
              reject(new Error("Таймаут загрузки " + url));
            }
          }, timeoutMs);
          s.src = url;
          s.async = true;
          s.onload = () => {
            if (!settled) {
              settled = true;
              clearTimeout(timer);
              resolve();
            }
          };
          s.onerror = () => {
            if (!settled) {
              settled = true;
              clearTimeout(timer);
              s.remove();
              reject(new Error("Не удалось загрузить " + url));
            }
          };
          document.head.appendChild(s);
        });
      }

      async function initPyodideFromCDNs() {
        let lastErr = null;
        for (let i = 0; i < PYODIDE_CDNS.length; i++) {
          const base = PYODIDE_CDNS[i];
          let hostLabel = "CDN";
          try { hostLabel = new URL(base).host; } catch (e) {}
          postStatus(i === 0 ? ("Загружаю Pyodide (" + hostLabel + ")…") : ("Пробую резерв (" + hostLabel + ")…"));
          try {
            // Reset previous loader if retrying a different mirror
            if (activeIndexURL !== base) {
              try { delete window.loadPyodide; } catch (e) { window.loadPyodide = undefined; }
              await loadScriptWithTimeout(base + "pyodide.js", 12000);
            }
            if (typeof window.loadPyodide !== "function") {
              throw new Error("pyodide.js не экспортировал loadPyodide");
            }
            postStatus("Инициализирую ядро Python 3.12 (" + hostLabel + ")…");
            const py = await withTimeout(
              window.loadPyodide({ indexURL: base }),
              28000,
              "инициализация WASM (" + hostLabel + ")"
            );
            activeIndexURL = base;
            postStatus("Ядро Python 3.12 готово");
            return py;
          } catch (e) {
            lastErr = e;
            activeIndexURL = null;
          }
        }
        throw lastErr || new Error("Не удалось загрузить Pyodide ни с одного CDN. Проверьте интернет, VPN или укажите свой Pyodide URL в настройках.");
      }

      async function getPyodide() {
        if (!pyodideReadyPromise) {
          pyodideReadyPromise = initPyodideFromCDNs().catch((e) => {
            pyodideReadyPromise = null;
            throw e;
          });
        }
        return await pyodideReadyPromise;
      }

      const PKG_MAP = {
        "numpy": "numpy",
        "matplotlib": "matplotlib",
        "sympy": "sympy",
        "scipy": "scipy",
        "pandas": "pandas",
        "PIL": "pillow",
        "bs4": "beautifulsoup4",
        "BeautifulSoup": "beautifulsoup4",
        "lxml": "lxml",
        "sklearn": "scikit-learn",
        "networkx": "networkx",
        "regex": "regex",
        "html5lib": "html5lib"
      };

      async function ensurePackagesForCode(py, code) {
        const toLoad = [];
        for (const [impName, pkgName] of Object.entries(PKG_MAP)) {
          if (new RegExp("\\\\b" + impName + "\\\\b").test(code) && !loadedPackagesCache.has(pkgName)) {
            if (!toLoad.includes(pkgName)) toLoad.push(pkgName);
          }
        }
        if (toLoad.length > 0) {
          postStatus("Загружаю пакеты (" + toLoad.join(", ") + ")…");
          try {
            await withTimeout(py.loadPackage(toLoad), 32000, "загрузка пакетов " + toLoad.join(", "));
            toLoad.forEach((p) => loadedPackagesCache.add(p));
          } catch (e) {
            try { await withTimeout(py.loadPackagesFromImports(code), 20000, "импорт пакетов"); } catch (e2) {}
          }
        }
      }

      // Lightweight background prewarm: initialize ONLY core Python 3.12 (no heavy numpy/bs4 RAM spikes on launch)
      window.__aetherPrewarm = async function() {
        try {
          await getPyodide();
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.aetherPyPrewarmDone) {
            window.webkit.messageHandlers.aetherPyPrewarmDone.postMessage({ ok: true, detail: "Готов · Python 3.12 (WASM)" });
          }
        } catch (e) {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.aetherPyPrewarmDone) {
            window.webkit.messageHandlers.aetherPyPrewarmDone.postMessage({ ok: false, detail: (e && e.message) ? e.message : "" });
          }
        }
      };

      window.__aetherRunPython = function(payload) {
        execQueue = execQueue.then(() => runPythonInternal(payload)).catch(() => {});
      };

      async function runPythonInternal(payload) {
        const userCode = (payload && payload.code) ? payload.code : "";
        try {
          const py = await getPyodide();
          await ensurePackagesForCode(py, userCode);
          postStatus("Выполняю скрипт Python…");
          py.globals.set("__aether_user_code__", userCode);
          const runner = `
    import io, os, sys, json, types, base64, traceback
    import js
    from pyodide.code import eval_code_async
    from pyodide.ffi import to_js

    # Install native Swift HTTP & JS-Renderer bridge module (`aether_http`) with ZERO CORS!
    _http_mod = types.ModuleType("aether_http")
    async def _aether_req(mode, method, url, headers=None, body=None, wait=2.2):
        h_js = to_js(headers or {}, dict_converter=js.Object.fromEntries)
        b_str = json.dumps(body, ensure_ascii=False) if isinstance(body, (dict, list)) else ("" if body is None else str(body))
        raw = await js.window.__aetherNativeHttp(mode, method, str(url), h_js, b_str, float(wait))
        res = raw.to_py()
        if res.get("error"):
            raise RuntimeError(res["error"])
        return res
    async def _get(url, headers=None):
        return await _aether_req("http", "GET", url, headers=headers)
    async def _post(url, body=None, headers=None):
        return await _aether_req("http", "POST", url, headers=headers, body=body)
    async def _render(url, wait=2.2):
        return await _aether_req("render", "GET", url, wait=wait)
    _http_mod.get = _get
    _http_mod.post = _post
    _http_mod.render = _render
    _http_mod.request = lambda method, url, headers=None, body=None: _aether_req("http", method, url, headers=headers, body=body)
    sys.modules["aether_http"] = _http_mod

    # Clean /out directory so files written by the script auto-attach to the chat!
    os.makedirs("/out", exist_ok=True)
    for _fn in os.listdir("/out"):
        try: os.remove(os.path.join("/out", _fn))
        except Exception: pass

    _buf = io.StringIO()
    _imgs = []
    _old_out, _old_err = sys.stdout, sys.stderr
    sys.stdout = _buf
    sys.stderr = _buf
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as _plt
        def _aether_show(*args, **kwargs):
            _b = io.BytesIO()
            _plt.savefig(_b, format="png", dpi=150, bbox_inches="tight")
            _imgs.append(base64.b64encode(_b.getvalue()).decode("ascii"))
            _plt.close("all")
        _plt.show = _aether_show
    except Exception:
        pass
    _rc = 0
    _ns = {"__name__": "__main__", "aether_http": _http_mod}
    try:
        await eval_code_async(__aether_user_code__, globals=_ns, filename="<aether>")
    except Exception:
        _rc = 1
        traceback.print_exc()
    finally:
        sys.stdout = _old_out
        sys.stderr = _old_err

    _exported = []
    try:
        for _fn in sorted(os.listdir("/out"))[:10]:
            _fp = os.path.join("/out", _fn)
            if os.path.isfile(_fp) and os.path.getsize(_fp) <= 8_000_000:
                with open(_fp, "rb") as _f:
                    _exported.append({"name": _fn, "base64": base64.b64encode(_f.read()).decode("ascii")})
    except Exception:
        pass
    (_buf.getvalue(), _rc, _imgs, _exported)
    `;
          const resProxy = await py.runPythonAsync(runner);
          const arr = resProxy.toJs({ dict_converter: Object.fromEntries });
          resProxy.destroy();
          const output = String(arr[0] || "").slice(0, 16000);
          const exitCode = Number(arr[1] || 0);
          const images = Array.from(arr[2] || []);
          const files = Array.from(arr[3] || []);
          window.webkit.messageHandlers.aetherPyResult.postMessage({ output, exitCode, images, files });
        } catch (err) {
          window.webkit.messageHandlers.aetherPyResult.postMessage({
            output: "Ошибка локального Python (Pyodide): " + (err && err.message ? err.message : String(err)),
            exitCode: 1,
            images: [],
            files: []
          });
        }
      };

      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.aetherPyReady) {
        window.webkit.messageHandlers.aetherPyReady.postMessage("ready");
      }
    </script>
    </body>
    </html>
    """
}
