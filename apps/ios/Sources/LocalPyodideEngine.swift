import Foundation
import WebKit

/// Runs real Python 3 scripts locally right on the iPhone using Pyodide (WebAssembly) inside a
/// sandboxed invisible WKWebView — captures stdout, stderr, and matplotlib PNG charts with zero server!
@MainActor
final class LocalPyodideEngine: NSObject, WKScriptMessageHandler {
    static let shared = LocalPyodideEngine()

    private var webView: WKWebView?
    private var isBooted = false
    private var pendingContinuation: CheckedContinuation<AgentExecResult, Never>?
    private var startTime: CFAbsoluteTime = 0

    private override init() {
        super.init()
    }

    func runPython(code: String) async -> AgentExecResult {
        startTime = CFAbsoluteTimeGetCurrent()
        ensureWebView()

        let payloadDict: [String: String] = ["code": code]
        guard let data = try? JSONSerialization.data(withJSONObject: payloadDict),
              let jsonStr = String(data: data, encoding: .utf8) else {
            return AgentExecResult(output: "Не удалось закодировать Python-код.", exitCode: 1, durationMs: 0, generatedImages: [])
        }

        return await withCheckedContinuation { continuation in
            self.pendingContinuation?.resume(returning: AgentExecResult(output: "Прервано новым запуском.", exitCode: 1, durationMs: 0, generatedImages: []))
            self.pendingContinuation = continuation

            let js = "window.__aetherRunPython && window.__aetherRunPython(\(jsonStr));"
            if isBooted {
                self.webView?.evaluateJavaScript(js, completionHandler: nil)
            } else {
                // Wait briefly for HTML shell to finish initial load, then queue execution inside JS
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                    self?.webView?.evaluateJavaScript(js, completionHandler: nil)
                }
            }

            // Safety timeout (45s so first-time Pyodide WASM download has plenty of room)
            DispatchQueue.main.asyncAfter(deadline: .now() + 45.0) { [weak self] in
                guard let self = self, let cont = self.pendingContinuation else { return }
                self.pendingContinuation = nil
                let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - self.startTime) * 1000.0).rounded()))
                cont.resume(returning: AgentExecResult(
                    output: "Таймаут локального Python (Pyodide). Проверьте интернет для первой загрузки WASM-ядра или подключите SSH-сервер.",
                    exitCode: 124,
                    durationMs: ms,
                    generatedImages: []
                ))
            }
        }
    }

    private func ensureWebView() {
        guard webView == nil else { return }
        let config = WKWebViewConfiguration()
        let ucc = WKUserContentController()
        ucc.add(self, name: "aetherPyResult")
        ucc.add(self, name: "aetherPyReady")
        config.userContentController = ucc

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 10, height: 10), configuration: config)
        self.webView = wv
        wv.loadHTMLString(Self.pyodideHTML, baseURL: URL(string: "https://cdn.jsdelivr.net/"))
    }

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        Task { @MainActor in
            if message.name == "aetherPyReady" {
                self.isBooted = true
                return
            }
            if message.name == "aetherPyResult", let body = message.body as? [String: Any] {
                guard let cont = self.pendingContinuation else { return }
                self.pendingContinuation = nil
                let out = (body["output"] as? String) ?? ""
                let code = (body["exitCode"] as? Int) ?? 0
                let imgs = (body["images"] as? [String]) ?? []
                let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - self.startTime) * 1000.0).rounded()))
                cont.resume(returning: AgentExecResult(output: out, exitCode: code, durationMs: ms, generatedImages: imgs))
            }
        }
    }

    private static let pyodideHTML = """
    <!DOCTYPE html>
    <html>
    <head>
      <meta charset="utf-8" />
      <script src="https://cdn.jsdelivr.net/pyodide/v0.26.4/full/pyodide.js"></script>
    </head>
    <body>
    <script>
      let pyodideReadyPromise = null;
      async function getPyodide() {
        if (!pyodideReadyPromise) {
          pyodideReadyPromise = loadPyodide({
            indexURL: "https://cdn.jsdelivr.net/pyodide/v0.26.4/full/"
          });
        }
        return await pyodideReadyPromise;
      }

      window.__aetherRunPython = async function(payload) {
        const userCode = (payload && payload.code) ? payload.code : "";
        try {
          const py = await getPyodide();
          try { await py.loadPackagesFromImports(userCode); } catch (e) {}
          py.globals.set("__aether_user_code__", userCode);
          const runner = `
    import io, sys, base64, traceback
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
    try:
        exec(compile(__aether_user_code__, "<aether>", "exec"), {"__name__": "__main__"})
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
            output: "Ошибка Pyodide: " + (err && err.message ? err.message : String(err)),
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
