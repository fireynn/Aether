import Combine
import Foundation
import UIKit
import WebKit

/// Runs real Python 3 scripts locally right on the iPhone using Pyodide (WebAssembly) inside an
/// invisible window-attached WKWebView — supports top-level `await`, captures stdout/stderr,
/// caches loaded packages (numpy/matplotlib/sympy), and auto-captures matplotlib PNG charts!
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
        webView?.stopLoading()
        webView?.removeFromSuperview()
        webView = nil
        isShellReady = false
        isPyodideLoaded = false
        isPrewarming = false
        pendingRunJS = nil
        pendingPrewarm = false
        statusMessage = customPyodideBaseURL.isEmpty
            ? "Не загружен (CDN по умолчанию)"
            : "Не загружен (свой URL)"
    }

    /// Quiet background prewarm at app launch — runs inside JS without touching user continuations!
    func prewarmInBackground() {
        guard !isPyodideLoaded && !isPrewarming else { return }
        ensureWebView()
        attachWebViewToActiveWindow()
        isPrewarming = true
        statusMessage = "Прогреваю Python + numpy/matplotlib…"
        if isShellReady {
            webView?.evaluateJavaScript("if (window.__aetherPrewarm) { window.__aetherPrewarm(); } true;", completionHandler: nil)
        } else {
            pendingPrewarm = true
        }
    }

    /// Explicit prewarm triggered from Settings button.
    func prewarm() async -> (ok: Bool, detail: String) {
        if isPyodideLoaded {
            return (true, "Python 3.12 (Pyodide) уже готов")
        }
        isPrewarming = true
        statusMessage = "Прогреваю Python + numpy/matplotlib…"
        let res = await runPython(code: "import sys\nimport numpy\nprint('Python', sys.version.split()[0], 'numpy', numpy.__version__)") { [weak self] st in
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

        let needsHeavyPkg = code.contains("numpy") || code.contains("matplotlib") || code.contains("scipy") || code.contains("sympy") || code.contains("pandas") || code.contains("PIL")

        return await withCheckedContinuation { continuation in
            if let prev = self.pendingContinuation {
                self.pendingContinuation = nil
                prev.resume(returning: AgentExecResult(output: "Прервано новым запуском.", exitCode: 1, durationMs: 0, generatedImages: []))
            }
            self.pendingContinuation = continuation

            // Always return primitive `true;` so WKWebView never throws "unsupported type" on async Promise!
            let js = "if (window.__aetherRunPython) { window.__aetherRunPython(\(jsonStr)); } true;"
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
            }

            // Allow 120s when cold or downloading heavy scientific packages (numpy/matplotlib/scipy)
            let timeoutSec: Double = (!self.isPyodideLoaded || needsHeavyPkg) ? 120.0 : 60.0
            DispatchQueue.main.asyncAfter(deadline: .now() + timeoutSec) { [weak self] in
                guard let self = self, self.activeRunId == thisRunId else { return }
                self.finishRun(
                    runId: thisRunId,
                    result: AgentExecResult(
                        output: "Таймаут локального Python (Pyodide, \(Int(timeoutSec))с). Проверьте интернет/VPN, укажите свой Pyodide URL в настройках или подключите SSH-сервер.",
                        exitCode: 124,
                        durationMs: self.elapsedMs(),
                        generatedImages: []
                    )
                )
            }
        }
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
        config.userContentController = ucc

        let wv = WKWebView(frame: CGRect(x: -4, y: -4, width: 2, height: 2), configuration: config)
        wv.navigationDelegate = self
        wv.alpha = 0.01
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
            wv.frame = CGRect(x: -4, y: -4, width: 2, height: 2)
            win.addSubview(wv)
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
                let imgs = (body["images"] as? [String]) ?? []
                let res = AgentExecResult(output: out, exitCode: code, durationMs: self.elapsedMs(), generatedImages: imgs)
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
      const loadedPackagesCache = new Set();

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

      async function ensurePyodideScript() {
        if (typeof loadPyodide === "function" && activeIndexURL) {
          return activeIndexURL;
        }
        let lastErr = null;
        for (let i = 0; i < PYODIDE_CDNS.length; i++) {
          const base = PYODIDE_CDNS[i];
          let hostLabel = "CDN";
          try { hostLabel = new URL(base).host; } catch (e) {}
          postStatus(i === 0 ? ("Загружаю Pyodide (" + hostLabel + ")…") : ("Пробую резерв (" + hostLabel + ")…"));
          try {
            await loadScriptWithTimeout(base + "pyodide.js", 18000);
            if (typeof loadPyodide === "function") {
              activeIndexURL = base;
              return base;
            }
          } catch (e) {
            lastErr = e;
          }
        }
        throw lastErr || new Error("Не удалось подключиться к CDN Pyodide. Проверьте интернет, VPN или свой Pyodide URL.");
      }

      async function getPyodide() {
        if (!pyodideReadyPromise) {
          pyodideReadyPromise = (async () => {
            try {
              const idxUrl = await ensurePyodideScript();
              postStatus("Инициализирую ядро Python 3.12…");
              const py = await loadPyodide({ indexURL: idxUrl });
              return py;
            } catch (e) {
              pyodideReadyPromise = null;
              throw e;
            }
          })();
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
        "networkx": "networkx"
      };

      async function ensurePackagesForCode(py, code) {
        const toLoad = [];
        for (const [impName, pkgName] of Object.entries(PKG_MAP)) {
          if (new RegExp("\\\\b" + impName + "\\\\b").test(code) && !loadedPackagesCache.has(pkgName)) {
            toLoad.push(pkgName);
          }
        }
        if (toLoad.length > 0) {
          postStatus("Загружаю пакеты (" + toLoad.join(", ") + ")…");
          try {
            await py.loadPackage(toLoad);
            toLoad.forEach((p) => loadedPackagesCache.add(p));
          } catch (e) {
            try { await py.loadPackagesFromImports(code); } catch (e2) {}
          }
        }
      }

      window.__aetherPrewarm = async function() {
        try {
          const py = await getPyodide();
          if (!loadedPackagesCache.has("numpy")) {
            await py.loadPackage(["numpy"]);
            loadedPackagesCache.add("numpy");
          }
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.aetherPyPrewarmDone) {
            window.webkit.messageHandlers.aetherPyPrewarmDone.postMessage({ ok: true, detail: "Готов · Python 3.12 + numpy" });
          }
        } catch (e) {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.aetherPyPrewarmDone) {
            window.webkit.messageHandlers.aetherPyPrewarmDone.postMessage({ ok: false, detail: "" });
          }
        }
      };

      window.__aetherRunPython = async function(payload) {
        const userCode = (payload && payload.code) ? payload.code : "";
        try {
          const py = await getPyodide();
          await ensurePackagesForCode(py, userCode);
          postStatus("Выполняю скрипт Python…");
          py.globals.set("__aether_user_code__", userCode);
          // Supports BOTH synchronous Python AND top-level `await` (e.g. `await pyfetch(...)`)!
          const runner = `
    import io, sys, base64, traceback
    from pyodide.code import eval_code_async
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
    _ns = {"__name__": "__main__"}
    try:
        await eval_code_async(__aether_user_code__, globals=_ns, filename="<aether>")
    except Exception:
        _rc = 1
        traceback.print_exc()
    finally:
        sys.stdout = _old_out
        sys.stderr = _old_err
    (_buf.getvalue(), _rc, _imgs)
    `;
          const resProxy = await py.runPythonAsync(runner);
          const arr = resProxy.toJs();
          resProxy.destroy();
          const output = String(arr[0] || "").slice(0, 16000);
          const exitCode = Number(arr[1] || 0);
          const images = Array.from(arr[2] || []);
          window.webkit.messageHandlers.aetherPyResult.postMessage({ output, exitCode, images });
        } catch (err) {
          window.webkit.messageHandlers.aetherPyResult.postMessage({
            output: "Ошибка локального Python (Pyodide): " + (err && err.message ? err.message : String(err)),
            exitCode: 1,
            images: []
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
