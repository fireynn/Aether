import Foundation
import SwiftUI
import UIKit
import WebKit

enum MobileAccountService: String, CaseIterable, Identifiable, Codable {
    case gemini
    case chatgpt
    case claude
    case deepseek
    case perplexity

    var id: String { rawValue }

    var providerKey: String { "account:\(rawValue)" }

    var displayName: String {
        switch self {
        case .gemini: return "Google (Gemini)"
        case .chatgpt: return "ChatGPT"
        case .claude: return "Claude"
        case .deepseek: return "DeepSeek"
        case .perplexity: return "Perplexity"
        }
    }

    var shortName: String {
        switch self {
        case .gemini: return "Google"
        case .chatgpt: return "ChatGPT"
        case .claude: return "Claude"
        case .deepseek: return "DeepSeek"
        case .perplexity: return "Perplexity"
        }
    }

    var iconName: String {
        switch self {
        case .gemini: return "sparkles"
        case .chatgpt: return "bubble.left.and.exclamationmark.bubble.right"
        case .claude: return "brain"
        case .deepseek: return "cpu"
        case .perplexity: return "magnifyingglass.circle"
        }
    }

    var loginURL: URL {
        let str: String
        switch self {
        case .gemini:
            str = "https://accounts.google.com/ServiceLogin?hl=ru&continue=https%3A%2F%2Fgemini.google.com%2Fapp"
        case .chatgpt:
            str = "https://chatgpt.com/auth/login"
        case .claude:
            str = "https://claude.ai/login"
        case .deepseek:
            str = "https://chat.deepseek.com/sign_in"
        case .perplexity:
            str = "https://www.perplexity.ai/"
        }
        return URL(string: str)!
    }

    var chatURL: URL {
        let str: String
        switch self {
        case .gemini: str = "https://gemini.google.com/app"
        case .chatgpt: str = "https://chatgpt.com/"
        case .claude: str = "https://claude.ai/new"
        case .deepseek: str = "https://chat.deepseek.com/"
        case .perplexity: str = "https://www.perplexity.ai/"
        }
        return URL(string: str)!
    }

    var defaultModels: [String] {
        switch self {
        case .gemini:
            return ["Auto (текущая)", "Gemini 2.5 Pro", "Gemini 2.5 Flash", "Gemini 2.0 Flash Thinking", "Deep Research"]
        case .chatgpt:
            return ["Auto (текущая)", "GPT-4o", "o3", "o4-mini", "GPT-4.5"]
        case .claude:
            return ["Auto (текущая)", "Claude Sonnet 4.6", "Claude Opus 4.6", "Claude Haiku 4.5"]
        case .deepseek:
            return ["Auto (текущая)", "DeepSeek R1", "DeepSeek V3"]
        case .perplexity:
            return ["Auto (текущая)", "Pro Search", "Sonar Reasoning", "Deep Research"]
        }
    }

    var authCookieNames: [String] {
        switch self {
        case .gemini:
            return ["SID", "__Secure-1PSID", "__Secure-3PSID", "SAPISID", "SSID"]
        case .chatgpt:
            return ["__Secure-next-auth.session-token", "__Secure-next-auth.session-token.0", "_puid"]
        case .claude:
            return ["sessionKey", "lastActiveOrg"]
        case .deepseek:
            return ["ds_session_id", "userToken", "HWSID"]
        case .perplexity:
            return ["__Secure-next-auth.session-token", "pplx.session-id"]
        }
    }

    var authCookieDomainFragments: [String] {
        switch self {
        case .gemini: return ["google.com"]
        case .chatgpt: return ["chatgpt.com", "openai.com"]
        case .claude: return ["claude.ai", "anthropic.com"]
        case .deepseek: return ["deepseek.com"]
        case .perplexity: return ["perplexity.ai"]
        }
    }

    var authHostPatterns: [String] {
        switch self {
        case .gemini: return ["accounts.google.com"]
        case .chatgpt: return ["auth.openai.com", "auth0.openai.com", "/auth/login"]
        case .claude: return ["/login", "accounts.google.com"]
        case .deepseek: return ["/sign_in", "/login"]
        case .perplexity: return ["/login"]
        }
    }

    var inputSelectors: [String] {
        switch self {
        case .gemini:
            return ["rich-textarea div[contenteditable='true']", "div.ql-editor[contenteditable='true']", "div[contenteditable='true']", "textarea"]
        case .chatgpt:
            return ["#prompt-textarea", "div.ProseMirror[contenteditable='true']", "textarea"]
        case .claude:
            return ["div.ProseMirror[contenteditable='true']", "div[contenteditable='true']", "textarea"]
        case .deepseek:
            return ["textarea#chat-input", "textarea", "div[contenteditable='true']"]
        case .perplexity:
            return ["textarea", "div[contenteditable='true']"]
        }
    }

    var sendSelectors: [String] {
        switch self {
        case .gemini:
            return ["button.send-button", "button[aria-label*='Send']", "button[aria-label*='Отправить']", "button[mattooltip*='Send']"]
        case .chatgpt:
            return ["button[data-testid='send-button']", "button[aria-label*='Send']", "button[aria-label*='Отправить']"]
        case .claude:
            return ["button[aria-label*='Send']", "button[type='submit']"]
        case .deepseek:
            return ["div[role='button'][aria-disabled='false']", "button[type='submit']"]
        case .perplexity:
            return ["button[aria-label*='Submit']", "button[type='submit']"]
        }
    }

    var responseSelectors: [String] {
        switch self {
        case .gemini:
            return ["model-response .markdown", "message-content .markdown", "model-response"]
        case .chatgpt:
            return ["[data-message-author-role='assistant'] .markdown", "[data-message-author-role='assistant']"]
        case .claude:
            return [".font-claude-message", "[data-testid='chat-message-content']"]
        case .deepseek:
            return [".ds-markdown", ".markdown-body"]
        case .perplexity:
            return [".prose", "article"]
        }
    }

    var stopSelectors: [String] {
        switch self {
        case .gemini:
            return ["button[aria-label*='Stop']", "button[aria-label*='Остановить']", "button.stop-button"]
        case .chatgpt:
            return ["button[data-testid='stop-button']", "button[aria-label*='Stop']"]
        case .claude:
            return ["button[aria-label*='Stop']"]
        case .deepseek:
            return ["button[aria-label*='Stop']"]
        case .perplexity:
            return ["button[aria-label*='Stop']"]
        }
    }

    var modelButtonSelectors: [String] {
        switch self {
        case .gemini:
            return ["button[data-test-id='bard-mode-menu-button']", "button.gds-mode-switch-button", "bard-mode-switcher button"]
        case .chatgpt:
            return ["button[data-testid='model-switcher-dropdown-button']", "button[aria-label*='Model']"]
        case .claude:
            return ["button[data-testid='model-selector-dropdown']", "button[aria-haspopup='menu']"]
        case .deepseek:
            return ["div[role='button']"]
        case .perplexity:
            return []
        }
    }

    static func fromProviderRaw(_ raw: String) -> MobileAccountService? {
        guard raw.hasPrefix("account:") else { return nil }
        let suffix = String(raw.dropFirst("account:".count)).lowercased()
        return MobileAccountService(rawValue: suffix)
    }
}

enum AccountEngineError: LocalizedError {
    case notSignedIn(MobileAccountService)
    case inputNotFound(MobileAccountService)
    case emptyResponse(MobileAccountService)
    case busy

    var errorDescription: String? {
        switch self {
        case .notSignedIn(let s):
            return "Нужно войти в аккаунт \(s.displayName) в Настройках → Аккаунты."
        case .inputNotFound(let s):
            return "Не найдено поле ввода на странице \(s.shortName). Откройте Настройки → Аккаунты → \(s.shortName) и проверьте, что чат загрузился."
        case .emptyResponse(let s):
            return "\(s.shortName) не вернул ответ. Проверьте авторизацию или VPN."
        case .busy:
            return "Аккаунт уже обрабатывает другой запрос. Подождите пару секунд."
        }
    }
}

@MainActor
final class AccountWebEngine: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    static let safariMobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1"

    @Published var signedInServices: Set<MobileAccountService> = []
    @Published var discoveredModels: [MobileAccountService: [String]] = [:]
    @Published var isBusy: Bool = false

    fileprivate weak var hostContainerView: UIView?
    private var runnerWebViews: [MobileAccountService: WKWebView] = [:]
    private var lastConversationByService: [MobileAccountService: String] = [:]

    override init() {
        super.init()
        Task {
            await refreshSignInStatuses()
        }
    }

    func isSignedIn(_ service: MobileAccountService) -> Bool {
        signedInServices.contains(service)
    }

    var signedInList: [MobileAccountService] {
        MobileAccountService.allCases.filter { signedInServices.contains($0) }
    }

    func models(for service: MobileAccountService) -> [String] {
        var result = service.defaultModels
        if let extra = discoveredModels[service] {
            for item in extra {
                if !item.isEmpty && !result.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) {
                    result.append(item)
                }
            }
        }
        return result
    }

    func refreshSignInStatuses() async {
        let cookies = await fetchAllCookies()
        var found: Set<MobileAccountService> = []

        for service in MobileAccountService.allCases {
            let serviceCookies = cookies.filter { cookie in
                let domain = cookie.domain.lowercased()
                return service.authCookieDomainFragments.contains(where: { domain.contains($0) })
            }
            let names = Set(serviceCookies.map(\.name))
            let hasAuth = service.authCookieNames.contains { expected in
                names.contains(expected) || names.contains(where: { $0.hasPrefix(expected) })
            }
            if hasAuth {
                found.insert(service)
            }
        }
        signedInServices = found
    }

    func signOut(_ service: MobileAccountService) async {
        if let wv = runnerWebViews.removeValue(forKey: service) {
            wv.removeFromSuperview()
        }
        lastConversationByService.removeValue(forKey: service)
        discoveredModels.removeValue(forKey: service)

        let store = WKWebsiteDataStore.default()
        let cookies = await fetchAllCookies()
        for cookie in cookies {
            let domain = cookie.domain.lowercased()
            if service.authCookieDomainFragments.contains(where: { domain.contains($0) }) {
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    store.httpCookieStore.delete(cookie) {
                        cont.resume()
                    }
                }
            }
        }

        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records: [WKWebsiteDataRecord] = await withCheckedContinuation { cont in
            store.fetchDataRecords(ofTypes: types) { recs in
                cont.resume(returning: recs)
            }
        }
        let matching = records.filter { rec in
            let name = rec.displayName.lowercased()
            return service.authCookieDomainFragments.contains(where: { name.contains($0) || $0.contains(name) })
        }
        if !matching.isEmpty {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                store.removeData(ofTypes: types, for: matching) {
                    cont.resume()
                }
            }
        }
        await refreshSignInStatuses()
    }

    func exportAccountsPayload() -> [[String: Any]] {
        MobileAccountService.allCases.map { service in
            [
                "id": service.rawValue,
                "service": service.rawValue,
                "label": service.displayName,
                "url": service.chatURL.absoluteString,
                "partition": "ios_default",
                "usePhoneProxy": false,
                "domBridgeEnabled": true,
                "signedIn": signedInServices.contains(service),
                "availableModels": models(for: service)
            ]
        }
    }

    func makeInteractiveLoginWebView(for service: MobileAccountService) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.allowsInlineMediaPlayback = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.customUserAgent = Self.safariMobileUA
        wv.allowsBackForwardNavigationGestures = true
        wv.isOpaque = false
        wv.backgroundColor = .black
        let targetURL = isSignedIn(service) ? service.chatURL : service.loginURL
        wv.load(URLRequest(url: targetURL))
        return wv
    }

    func runChatTurn(
        service: MobileAccountService,
        model: String,
        conversationId: String,
        prompt: String,
        onMeta: @escaping (String, String) -> Void,
        onToken: @escaping (String) -> Void
    ) async throws -> String {
        guard !isBusy else { throw AccountEngineError.busy }
        isBusy = true
        defer { isBusy = false }

        await refreshSignInStatuses()
        guard isSignedIn(service) else {
            throw AccountEngineError.notSignedIn(service)
        }

        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayModel = (cleanModel.isEmpty || cleanModel.lowercased().hasPrefix("auto")) ? "Auto" : cleanModel
        onMeta(service.shortName, displayModel)

        let wv = ensureRunnerWebView(for: service)
        let prevConv = lastConversationByService[service]
        let curURL = wv.url?.absoluteString ?? ""
        let needsReload = curURL.isEmpty
            || curURL == "about:blank"
            || (prevConv != nil && prevConv != conversationId)
            || service.authHostPatterns.contains(where: { curURL.lowercased().contains($0) })

        if needsReload {
            wv.load(URLRequest(url: service.chatURL))
            try await waitUntilLoaded(wv, maxSeconds: 14)
        }
        lastConversationByService[service] = conversationId

        // Verify we did not land on a login screen
        let loadedURL = (wv.url?.absoluteString ?? "").lowercased()
        if service.authHostPatterns.contains(where: { loadedURL.contains($0) }) {
            await refreshSignInStatuses()
            throw AccountEngineError.notSignedIn(service)
        }

        // Wait up to 8s for the chat input box to mount in the SPA
        let ready = try await waitForInputReady(wv, selectors: service.inputSelectors, maxSeconds: 8)
        if !ready {
            throw AccountEngineError.inputNotFound(service)
        }

        // Best-effort model switcher selection if user picked a specific subscription model
        if !cleanModel.isEmpty && !cleanModel.lowercased().hasPrefix("auto") && !service.modelButtonSelectors.isEmpty {
            _ = try? await switchWebModel(wv, selectors: service.modelButtonSelectors, targetModel: cleanModel)
            try? await Task.sleep(nanoseconds: 350_000_000)
        }

        // Snapshot existing response count before sending
        let beforeCount = (try? await countResponses(wv, selectors: service.responseSelectors)) ?? 0

        // Inject prompt and click Send
        let sent = try await injectAndSend(wv, prompt: prompt, inputSelectors: service.inputSelectors, sendSelectors: service.sendSelectors)
        if !sent {
            throw AccountEngineError.inputNotFound(service)
        }

        // Poll for streaming answer deltas
        var lastText = ""
        var stableTicks = 0
        var emptyTicks = 0
        let maxTicks = 280 // ~90s at 320ms

        for _ in 0..<maxTicks {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: 320_000_000)

            let snap = try await readLatestResponse(
                wv,
                responseSelectors: service.responseSelectors,
                stopSelectors: service.stopSelectors,
                beforeCount: beforeCount
            )

            if snap.text.isEmpty {
                emptyTicks += 1
                if emptyTicks > 50 && !snap.isGenerating {
                    break
                }
                continue
            }

            emptyTicks = 0
            if snap.text != lastText {
                if snap.text.hasPrefix(lastText) {
                    let delta = String(snap.text.dropFirst(lastText.count))
                    if !delta.isEmpty { onToken(delta) }
                } else if lastText.isEmpty {
                    onToken(snap.text)
                } else {
                    // Replace/append diff gracefully
                    let common = snap.text.commonPrefix(with: lastText)
                    let delta = String(snap.text.dropFirst(common.count))
                    if !delta.isEmpty { onToken(delta) }
                }
                lastText = snap.text
                stableTicks = 0
            } else {
                stableTicks += 1
                if !snap.isGenerating && stableTicks >= 6 {
                    break
                }
                if snap.isGenerating && stableTicks >= 35 {
                    break
                }
            }
        }

        if lastText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AccountEngineError.emptyResponse(service)
        }
        return lastText
    }

    // MARK: - Private WebView Helpers

    private func ensureRunnerWebView(for service: MobileAccountService) -> WKWebView {
        if let existing = runnerWebViews[service] {
            attachToHostIfNeeded(existing)
            return existing
        }
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.allowsInlineMediaPlayback = true
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        wv.customUserAgent = Self.safariMobileUA
        wv.navigationDelegate = self
        wv.uiDelegate = self
        wv.isOpaque = false
        wv.alpha = 0.01
        wv.isUserInteractionEnabled = false
        attachToHostIfNeeded(wv)
        runnerWebViews[service] = wv
        return wv
    }

    fileprivate func attachToHostIfNeeded(_ webView: WKWebView) {
        guard let host = hostContainerView else { return }
        if webView.superview !== host {
            webView.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            host.addSubview(webView)
        }
    }

    fileprivate func reattachAllRunners() {
        for wv in runnerWebViews.values {
            attachToHostIfNeeded(wv)
        }
    }

    private func fetchAllCookies() async -> [HTTPCookie] {
        await withCheckedContinuation { cont in
            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
                cont.resume(returning: cookies)
            }
        }
    }

    private func waitUntilLoaded(_ wv: WKWebView, maxSeconds: Double) async throws {
        let steps = Int(maxSeconds / 0.25)
        try await Task.sleep(nanoseconds: 500_000_000)
        for _ in 0..<steps {
            try Task.checkCancellation()
            if !wv.isLoading {
                try await Task.sleep(nanoseconds: 700_000_000)
                return
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
    }

    private func waitForInputReady(_ wv: WKWebView, selectors: [String], maxSeconds: Double) async throws -> Bool {
        let jsSels = Self.jsonLiteral(selectors)
        let script = """
        (() => {
          const sels = \(jsSels);
          for (const s of sels) {
            const el = document.querySelector(s);
            if (el) return true;
          }
          return false;
        })();
        """
        let steps = Int(maxSeconds / 0.35)
        for _ in 0..<steps {
            try Task.checkCancellation()
            if let ok = (try? await evalJS(wv, script)) as? Bool, ok {
                return true
            }
            try await Task.sleep(nanoseconds: 350_000_000)
        }
        return false
    }

    private func switchWebModel(_ wv: WKWebView, selectors: [String], targetModel: String) async throws -> Bool {
        let jsSels = Self.jsonLiteral(selectors)
        let jsTarget = Self.jsonLiteral(targetModel.lowercased())
        let script = """
        (() => {
          const sels = \(jsSels);
          const target = \(jsTarget);
          let btn = null;
          for (const s of sels) {
            const el = document.querySelector(s);
            if (el) { btn = el; break; }
          }
          if (!btn) return false;
          if ((btn.innerText || '').toLowerCase().includes(target)) return true;
          btn.click();
          setTimeout(() => {
            const items = Array.from(document.querySelectorAll('[role="menuitem"], [role="option"], [role="menuitemradio"], button'));
            for (const it of items) {
              const txt = (it.innerText || '').trim().toLowerCase();
              if (txt && txt.includes(target)) { it.click(); break; }
            }
          }, 260);
          return true;
        })();
        """
        return ((try? await evalJS(wv, script)) as? Bool) ?? false
    }

    private func countResponses(_ wv: WKWebView, selectors: [String]) async throws -> Int {
        let jsSels = Self.jsonLiteral(selectors)
        let script = """
        (() => {
          const sels = \(jsSels);
          for (const s of sels) {
            const nodes = document.querySelectorAll(s);
            if (nodes.length > 0) return nodes.length;
          }
          return 0;
        })();
        """
        let val = try await evalJS(wv, script)
        if let n = val as? Int { return n }
        if let n = val as? NSNumber { return n.intValue }
        return 0
    }

    private func injectAndSend(_ wv: WKWebView, prompt: String, inputSelectors: [String], sendSelectors: [String]) async throws -> Bool {
        let jsPrompt = Self.jsonLiteral(prompt)
        let jsInputs = Self.jsonLiteral(inputSelectors)
        let jsSends = Self.jsonLiteral(sendSelectors)
        let script = """
        (() => {
          const prompt = \(jsPrompt);
          const inSels = \(jsInputs);
          const sendSels = \(jsSends);
          let el = null;
          for (const s of inSels) {
            const cand = document.querySelector(s);
            if (cand) { el = cand; break; }
          }
          if (!el) return false;
          el.focus();
          if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
            const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
            const setter = Object.getOwnPropertyDescriptor(proto, 'value')?.set;
            if (setter) setter.call(el, prompt); else el.value = prompt;
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
          } else {
            el.innerHTML = '';
            try {
              document.execCommand('insertText', false, prompt);
            } catch (_) {
              el.innerText = prompt;
            }
            if (!(el.innerText || '').trim()) {
              el.innerText = prompt;
            }
            el.dispatchEvent(new InputEvent('input', { bubbles: true, data: prompt, inputType: 'insertText' }));
          }
          setTimeout(() => {
            for (const s of sendSels) {
              const b = document.querySelector(s);
              if (b && !b.disabled && b.getAttribute('aria-disabled') !== 'true') {
                b.click();
                return;
              }
            }
            el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
          }, 220);
          return true;
        })();
        """
        return ((try? await evalJS(wv, script)) as? Bool) ?? false
    }

    private func readLatestResponse(
        _ wv: WKWebView,
        responseSelectors: [String],
        stopSelectors: [String],
        beforeCount: Int
    ) async throws -> (text: String, isGenerating: Bool) {
        let jsResps = Self.jsonLiteral(responseSelectors)
        let jsStops = Self.jsonLiteral(stopSelectors)
        let script = """
        (() => {
          const rSels = \(jsResps);
          const sSels = \(jsStops);
          let isGen = false;
          for (const s of sSels) {
            const b = document.querySelector(s);
            if (b && b.offsetParent !== null) { isGen = true; break; }
          }
          let nodes = [];
          for (const s of rSels) {
            const found = Array.from(document.querySelectorAll(s));
            if (found.length > 0) { nodes = found; break; }
          }
          let text = '';
          if (nodes.length > \(beforeCount)) {
            const last = nodes[nodes.length - 1];
            text = (last.innerText || last.textContent || '').trim();
          } else if (nodes.length > 0 && \(beforeCount) === 0) {
            const last = nodes[nodes.length - 1];
            text = (last.innerText || last.textContent || '').trim();
          }
          return JSON.stringify({ text, isGen });
        })();
        """
        guard let jsonStr = try await evalJS(wv, script) as? String,
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ("", false)
        }
        return ((obj["text"] as? String) ?? "", (obj["isGen"] as? Bool) ?? false)
    }

    private func evalJS(_ wv: WKWebView, _ script: String) async throws -> Any? {
        try await withCheckedThrowingContinuation { cont in
            wv.evaluateJavaScript(script) { value, error in
                if let error = error {
                    cont.resume(throwing: error)
                } else {
                    cont.resume(returning: value)
                }
            }
        }
    }

    private static func jsonLiteral(_ obj: Any) -> String {
        if let str = obj as? String {
            if let data = try? JSONSerialization.data(withJSONObject: [str]),
               let arrStr = String(data: data, encoding: .utf8),
               arrStr.count >= 2 {
                return String(arrStr.dropFirst().dropLast())
            }
            return "\"\""
        }
        if let data = try? JSONSerialization.data(withJSONObject: obj),
           let s = String(data: data, encoding: .utf8) {
            return s
        }
        return "[]"
    }

    // Handle OAuth popups (e.g. "Continue with Google") cleanly in the same WebView
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}

// MARK: - Invisible Host View keeping hidden background WKWebViews alive on iOS

struct AccountWebHostView: UIViewRepresentable {
    @ObservedObject var engine: AccountWebEngine

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        v.isUserInteractionEnabled = false
        v.clipsToBounds = true
        v.alpha = 0.01
        engine.hostContainerView = v
        engine.reattachAllRunners()
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        engine.hostContainerView = uiView
        engine.reattachAllRunners()
    }
}

// MARK: - Interactive Account Sign-In Sheet (Settings -> Accounts)

struct AccountLoginSheet: View {
    @ObservedObject var engine: AccountWebEngine
    let service: MobileAccountService
    @Environment(\.dismiss) private var dismiss

    @State private var webView: WKWebView?
    @State private var isSigned = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let wv = webView {
                    AccountLoginWebViewRepresentable(webView: wv) {
                        Task {
                            await engine.refreshSignInStatuses()
                            isSigned = engine.isSignedIn(service)
                        }
                    }
                } else {
                    ProgressView("Загрузка \(service.shortName)...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                }
            }
            .navigationTitle(service.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .cancellationAction) {
                    Button {
                        if webView?.canGoBack == true { webView?.goBack() }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    Button {
                        webView?.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSigned ? "Готово ✓" : "Готово") {
                        Task {
                            await engine.refreshSignInStatuses()
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(isSigned ? .green : .white)
                }
            }
            .onAppear {
                isSigned = engine.isSignedIn(service)
                if webView == nil {
                    webView = engine.makeInteractiveLoginWebView(for: service)
                }
            }
            .onDisappear {
                Task {
                    await engine.refreshSignInStatuses()
                }
            }
        }
    }
}

private struct AccountLoginWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView
    let onNavigationFinished: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onNavigationFinished: onNavigationFinished)
    }

    func makeUIView(context: Context) -> WKWebView {
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let onNavigationFinished: () -> Void
        init(onNavigationFinished: @escaping () -> Void) {
            self.onNavigationFinished = onNavigationFinished
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            onNavigationFinished()
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}
