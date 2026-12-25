import Foundation
import SwiftUI
import UIKit
import WebKit

struct AccountAttachmentPayload {
    let fileName: String
    let mimeType: String
    let base64: String
}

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
            return ["Авто", "Повседневные дела · Helium", "Глубокий анализ · Neon", "Код и сложные задачи · Carbon"]
        case .chatgpt:
            return ["Авто", "GPT-4o", "o3", "o4-mini", "GPT-4.5"]
        case .claude:
            return ["Авто", "Claude Sonnet 4.6", "Claude Opus 4.6", "Claude Haiku 4.5"]
        case .deepseek:
            return ["Авто", "DeepSeek V3", "DeepSeek R1"]
        case .perplexity:
            return ["Авто", "Pro Search", "Sonar Reasoning", "Deep Research"]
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
            return [
                "rich-textarea .ql-editor",
                "rich-textarea [contenteditable]",
                "div.ql-editor",
                "[role='textbox']",
                "[aria-label*='Спросить']",
                "[aria-label*='Ask']",
                "[aria-label*='Введите']",
                "[contenteditable]",
                "textarea"
            ]
        case .chatgpt:
            return ["#prompt-textarea", "div.ProseMirror", "[contenteditable]", "textarea"]
        case .claude:
            return ["div.ProseMirror", "[contenteditable]", "textarea"]
        case .deepseek:
            return ["textarea#chat-input", "textarea[placeholder]", "textarea", "[contenteditable]"]
        case .perplexity:
            return ["textarea", "[contenteditable]"]
        }
    }

    var sendSelectors: [String] {
        switch self {
        case .gemini:
            return [
                "button.send-button",
                "button[aria-label*='Отправить']",
                "button[aria-label*='Send']",
                "button[mattooltip*='Send']",
                "button[mattooltip*='Отправить']",
                ".send-button-container button"
            ]
        case .chatgpt:
            return ["button[data-testid='send-button']", "button[aria-label*='Send']", "button[aria-label*='Отправить']"]
        case .claude:
            return ["button[aria-label*='Send']", "button[aria-label*='Отправить']", "button[type='submit']"]
        case .deepseek:
            return ["div[role='button'][aria-disabled='false']", "button[type='submit']"]
        case .perplexity:
            return ["button[aria-label*='Submit']", "button[type='submit']"]
        }
    }

    var responseSelectors: [String] {
        switch self {
        case .gemini:
            return [
                "model-response .markdown",
                "message-content .markdown",
                "response-container .markdown",
                ".response-container-content .markdown",
                "model-response",
                "message-content"
            ]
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
            return ["button[aria-label*='Stop']", "button[aria-label*='Остановить']", "button.stop-button", ".stop-icon"]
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
            return [
                "button[data-test-id='bard-mode-menu-button']",
                "button.gds-mode-switch-button",
                "bard-mode-switcher button",
                "[data-test-id='logo-pill-btn']",
                "header button"
            ]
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

    func isConcreteThreadURL(_ rawURL: String) -> Bool {
        guard let u = URL(string: rawURL) else { return false }
        let p = u.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch self {
        case .gemini:
            if p.hasPrefix("app/") {
                let tail = String(p.dropFirst("app/".count))
                return tail.count >= 4
            }
            return false
        case .chatgpt:
            return p.hasPrefix("c/") && p.count > 5
        case .claude:
            return p.hasPrefix("chat/") && p.count > 8
        case .deepseek:
            return p.hasPrefix("a/chat/s/") && p.count > 12
        case .perplexity:
            return p.hasPrefix("search/") && p.count > 9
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
    case inputNotFound(MobileAccountService, String)
    case insertVerifyFailed(MobileAccountService)
    case emptyResponse(MobileAccountService)
    case busy

    var errorDescription: String? {
        switch self {
        case .notSignedIn(let s):
            return "Нужно войти в аккаунт \(s.displayName) в Настройках → Аккаунты."
        case .inputNotFound(let s, let detail):
            let extra = detail.isEmpty ? "" : " (\(detail))"
            return "Не найдено поле ввода на странице \(s.shortName)\(extra). Откройте Настройки → Аккаунты → \(s.shortName) и проверьте, что чат открыт."
        case .insertVerifyFailed(let s):
            return "Не удалось корректно вставить текст в поле \(s.shortName). Откройте Настройки → Аккаунты → \(s.shortName) и проверьте страницу."
        case .emptyResponse(let s):
            return "\(s.shortName) не вернул ответ. Проверьте авторизацию или VPN."
        case .busy:
            return "Аккаунт уже обрабатывает другой запрос. Подождите пару секунд."
        }
    }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(target: WKScriptMessageHandler) {
        self.target = target
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
final class AccountWebEngine: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    static let safariMobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1"

    @Published var signedInServices: Set<MobileAccountService> = []
    @Published var discoveredModels: [MobileAccountService: [String]] = [:]
    @Published var isBusy: Bool = false
    @Published var isDiscoveringModels: Bool = false
    @Published var lastDiagnosticByService: [MobileAccountService: String] = [:]

    fileprivate weak var hostContainerView: UIView?
    private var sharedWebViews: [MobileAccountService: WKWebView] = [:]
    private var remoteThreadURLs: [String: String] = [:]

    // Active network stream state pushed from WKUserScript (0ms latency original Markdown + Reasoning!)
    private var activeStreamService: MobileAccountService?
    private var activeStreamText: String = ""
    private var activeStreamReasoning: String = ""
    private var activeStreamDone: Bool = false
    private var activeStreamCallback: ((String) -> Void)?
    private var activeReasoningCallback: ((String) -> Void)?

    override init() {
        super.init()
        loadCachedAccountModels()
        loadCachedThreadURLs()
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
        if let live = discoveredModels[service], !live.isEmpty {
            return live
        }
        return service.defaultModels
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
        if found != signedInServices {
            signedInServices = found
        }
    }

    func signOut(_ service: MobileAccountService) async {
        if let wv = sharedWebViews.removeValue(forKey: service) {
            wv.removeFromSuperview()
        }
        let suffix = "::\(service.rawValue)"
        remoteThreadURLs = remoteThreadURLs.filter { !$0.key.hasSuffix(suffix) }
        saveCachedThreadURLs()
        discoveredModels.removeValue(forKey: service)
        saveCachedAccountModels()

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

    func sharedWebView(for service: MobileAccountService, forInteractiveLogin: Bool) -> WKWebView {
        if let existing = sharedWebViews[service] {
            if forInteractiveLogin {
                existing.alpha = 1.0
                existing.isUserInteractionEnabled = true
                let cur = existing.url?.absoluteString ?? ""
                if cur.isEmpty || cur == "about:blank" {
                    existing.load(URLRequest(url: isSignedIn(service) ? service.chatURL : service.loginURL))
                }
            } else {
                attachToHostIfNeeded(existing)
            }
            return existing
        }

        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.allowsInlineMediaPlayback = true

        // Inject Network Stream Interceptor BEFORE page scripts load (0ms clean Markdown + Reasoning!)
        let ucc = WKUserContentController()
        ucc.add(WeakScriptMessageHandler(target: self), name: "aetherStream")
        let interceptorScript = WKUserScript(
            source: Self.buildNetworkInterceptorJS(service: service),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        ucc.addUserScript(interceptorScript)
        cfg.userContentController = ucc

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        wv.customUserAgent = Self.safariMobileUA
        wv.allowsBackForwardNavigationGestures = true
        wv.isOpaque = false
        wv.backgroundColor = .black
        wv.navigationDelegate = self
        wv.uiDelegate = self
        sharedWebViews[service] = wv

        if forInteractiveLogin {
            wv.alpha = 1.0
            wv.isUserInteractionEnabled = true
            let targetURL = isSignedIn(service) ? service.chatURL : service.loginURL
            wv.load(URLRequest(url: targetURL))
        } else {
            attachToHostIfNeeded(wv)
        }
        return wv
    }

    func reclaimWebView(for service: MobileAccountService) {
        guard let wv = sharedWebViews[service] else { return }
        wv.navigationDelegate = self
        wv.uiDelegate = self
        attachToHostIfNeeded(wv)
    }

    // Receive live original Markdown & Reasoning tokens directly from fetch/SSE stream!
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "aetherStream",
              let body = message.body as? [String: Any],
              let svcRaw = body["service"] as? String,
              let svc = MobileAccountService(rawValue: svcRaw),
              svc == activeStreamService,
              let kind = body["kind"] as? String else {
            return
        }

        switch kind {
        case "delta":
            if let text = body["text"] as? String, !text.isEmpty {
                activeStreamText += text
                activeStreamCallback?(text)
            }
        case "full":
            if let full = body["text"] as? String, !full.isEmpty {
                if full.hasPrefix(activeStreamText) {
                    let delta = String(full.dropFirst(activeStreamText.count))
                    activeStreamText = full
                    if !delta.isEmpty { activeStreamCallback?(delta) }
                } else if full.count > activeStreamText.count {
                    let common = full.commonPrefix(with: activeStreamText)
                    let delta = String(full.dropFirst(common.count))
                    activeStreamText = full
                    if !delta.isEmpty { activeStreamCallback?(delta) }
                }
            }
        case "reasoning":
            if let delta = body["text"] as? String, !delta.isEmpty {
                activeStreamReasoning += delta
                activeReasoningCallback?(delta)
            }
        case "done":
            activeStreamDone = true
        default:
            break
        }
    }

    func discoverModels(for service: MobileAccountService) async {
        guard !isDiscoveringModels else { return }
        await refreshSignInStatuses()
        guard isSignedIn(service) else { return }

        isDiscoveringModels = true
        defer { isDiscoveringModels = false }

        let wv = sharedWebView(for: service, forInteractiveLogin: false)
        let curURL = (wv.url?.absoluteString ?? "").lowercased()
        if curURL.isEmpty || curURL == "about:blank" || service.authHostPatterns.contains(where: { curURL.contains($0) }) {
            wv.load(URLRequest(url: service.chatURL))
            try? await waitUntilLoaded(wv, maxSeconds: 12)
        }

        let jsBtnSels = Self.jsonLiteral(service.modelButtonSelectors)
        let isGemini = service == .gemini

        let openScript = """
        (() => {
          \(Self.deepQueryHelperJS)
          const sels = \(jsBtnSels);
          let btn = null;
          for (const s of sels) {
            const nodes = fastQueryAll(s);
            for (const n of nodes) {
              const r = n.getBoundingClientRect();
              if (r.width > 20 && r.height > 16 && r.top < 140) {
                const t = (n.innerText || n.textContent || '').trim();
                if (\(isGemini ? "true" : "false")) {
                  if (/gemini|helium|neon|carbon|flash|pro|авто/i.test(t)) { btn = n; break; }
                } else if (t.length > 0 && t.length < 40) {
                  btn = n; break;
                }
              }
            }
            if (btn) break;
          }
          if (!btn && \(isGemini ? "true" : "false")) {
            const allBtns = fastQueryAll('button, [role="button"]');
            for (const b of allBtns) {
              const r = b.getBoundingClientRect();
              const t = (b.innerText || b.textContent || '').trim();
              if (r.top < 120 && r.width > 40 && /gemini/i.test(t) && t.length < 40) {
                btn = b; break;
              }
            }
          }
          if (!btn) return false;
          btn.click();
          return true;
        })();
        """

        guard ((try? await evalJS(wv, openScript)) as? Bool) == true else {
            return
        }

        try? await Task.sleep(nanoseconds: 550_000_000)

        let readScript = """
        (() => {
          \(Self.deepQueryHelperJS)
          const candidates = fastQueryAll('[role="menuitem"], [role="option"], [role="menuitemradio"], .mat-mdc-menu-item, [data-test-id*="mode"] button, [role="menu"] button');
          const out = [];
          const seen = new Set();
          for (const el of candidates) {
            const r = el.getBoundingClientRect();
            if (r.width < 60 || r.height < 24) continue;
            const htmlLow = (el.innerHTML || '').toLowerCase();
            const isLocked = el.disabled || el.getAttribute('aria-disabled') === 'true' || htmlLow.includes('>lock<') || htmlLow.includes('lock_outline') || htmlLow.includes('data-mat-icon-name="lock"');
            const lines = (el.innerText || '').split('\\n').map(x => x.trim()).filter(Boolean);
            if (lines.length === 0) continue;
            const title = lines[0];
            if (title.length < 2 || title.length > 48) continue;
            if (/уровень рассуждений|upgrade|plus|pro plan|settings|настройки|выйти|log out|sign out|подписк/i.test(title)) continue;
            let label = title;
            if (lines.length >= 2 && lines[1].length >= 2 && lines[1].length <= 24 && !lines[1].includes('...')) {
              label = title + ' · ' + lines[1];
            }
            if (isLocked) continue;
            const key = label.toLowerCase();
            if (!seen.has(key)) {
              seen.add(key);
              out.push(label);
            }
          }
          document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true }));
          const backdrop = document.querySelector('.cdk-overlay-backdrop');
          if (backdrop) backdrop.click();
          return JSON.stringify(out);
        })();
        """

        if let jsonStr = (try? await evalJS(wv, readScript)) as? String,
           let data = jsonStr.data(using: .utf8),
           let list = try? JSONSerialization.jsonObject(with: data) as? [String],
           !list.isEmpty {
            discoveredModels[service] = list
            saveCachedAccountModels()
        }
    }

    // 1-tap diagnostic test from Settings -> Accounts
    func testAccount(_ service: MobileAccountService) async -> String {
        do {
            let reply = try await runChatTurn(
                service: service,
                model: "",
                conversationId: "diag_\(service.rawValue)_\(Int(Date().timeIntervalSince1970))",
                prompt: "Ответь одним словом: ок",
                attachments: [],
                onMeta: { _, _ in },
                onReasoning: nil,
                onToken: { _ in }
            )
            let short = String(reply.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
            let msg = "✅ Работает · ответ: «\(short)»"
            lastDiagnosticByService[service] = msg
            return msg
        } catch {
            let msg = "❌ \(error.localizedDescription)"
            lastDiagnosticByService[service] = msg
            return msg
        }
    }

    func runChatTurn(
        service: MobileAccountService,
        model: String,
        conversationId: String,
        prompt: String,
        attachments: [AccountAttachmentPayload] = [],
        onMeta: @escaping (String, String) -> Void,
        onReasoning: ((String) -> Void)? = nil,
        onToken: @escaping (String) -> Void
    ) async throws -> String {
        guard !isBusy else { throw AccountEngineError.busy }
        isBusy = true
        defer {
            isBusy = false
            activeStreamService = nil
            activeStreamCallback = nil
            activeReasoningCallback = nil
        }

        if !isSignedIn(service) {
            await refreshSignInStatuses()
        }
        guard isSignedIn(service) else {
            throw AccountEngineError.notSignedIn(service)
        }

        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let isAuto = cleanModel.isEmpty || cleanModel.lowercased().hasPrefix("auto") || cleanModel.lowercased().hasPrefix("авто")
        let displayModel = isAuto ? "Авто" : cleanModel
        onMeta(service.shortName, displayModel)

        let wv = sharedWebView(for: service, forInteractiveLogin: false)
        let threadKey = "\(conversationId)::\(service.rawValue)"
        let savedThreadURL = remoteThreadURLs[threadKey]
        let curURL = wv.url?.absoluteString ?? ""

        // 1-to-1 Persistent Thread URL Mapping (ZERO duplicate chat spam!)
        if let saved = savedThreadURL, let target = URL(string: saved) {
            if Self.normalizeURL(curURL) != Self.normalizeURL(saved) {
                wv.load(URLRequest(url: target))
                try await waitUntilLoaded(wv, maxSeconds: 14)
            }
        } else {
            let onOldThread = service.isConcreteThreadURL(curURL)
            let onAuth = service.authHostPatterns.contains(where: { curURL.lowercased().contains($0) })
            if curURL.isEmpty || curURL == "about:blank" || onOldThread || onAuth {
                wv.load(URLRequest(url: service.chatURL))
                try await waitUntilLoaded(wv, maxSeconds: 14)
            }
        }

        let loadedURL = (wv.url?.absoluteString ?? "").lowercased()
        if service.authHostPatterns.contains(where: { loadedURL.contains($0) }) {
            await refreshSignInStatuses()
            throw AccountEngineError.notSignedIn(service)
        }

        // Wait up to 10s for real editor
        let ready = try await waitForInputReady(wv, selectors: service.inputSelectors, maxSeconds: 10)
        if !ready {
            let diag = (try? await evalJS(wv, "location.pathname + ' · ' + document.title")) as? String ?? ""
            throw AccountEngineError.inputNotFound(service, diag)
        }

        // For Gemini: ensure "Чат" (Chat) mode is selected, NOT "Задача" (Task) which refuses normal prompts!
        if service == .gemini {
            _ = try? await ensureGeminiChatMode(wv)
            try? await Task.sleep(nanoseconds: 250_000_000)
        }

        // Optional subscription model switch
        if !isAuto && !service.modelButtonSelectors.isEmpty {
            _ = try? await switchWebModel(wv, service: service, targetModel: cleanModel)
            try? await Task.sleep(nanoseconds: 400_000_000)
        }

        // Upload photos / PDFs / documents via DataTransfer + File BEFORE typing & sending!
        if !attachments.isEmpty {
            _ = try? await attachFilesToPage(wv, attachments: attachments, inputSelectors: service.inputSelectors)
            try? await Task.sleep(nanoseconds: 1_300_000_000)
        }

        let beforeCount = (try? await countResponses(wv, selectors: service.responseSelectors)) ?? 0

        // Arm network stream listener right before sending!
        activeStreamService = service
        activeStreamText = ""
        activeStreamReasoning = ""
        activeStreamDone = false
        activeStreamCallback = onToken
        activeReasoningCallback = onReasoning

        let effectivePrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Посмотри на прикреплённый файл и помоги."
            : prompt

        // Safe Range-scoped insertion + readback verification (NEVER sends empty/corrupted text!)
        let insertResult = try await insertVerifyAndSend(
            wv,
            prompt: effectivePrompt,
            inputSelectors: service.inputSelectors,
            sendSelectors: service.sendSelectors
        )
        if insertResult == "no_editor" {
            let diag = (try? await evalJS(wv, "location.pathname")) as? String ?? ""
            throw AccountEngineError.inputNotFound(service, diag)
        }
        if insertResult == "verify_failed" {
            throw AccountEngineError.insertVerifyFailed(service)
        }

        var lastDomText = ""
        var stableTicks = 0
        var emptyTicks = 0
        var threadSaved = savedThreadURL != nil
        let maxTicks = 300

        for _ in 0..<maxTicks {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: 280_000_000)

            if !threadSaved, let liveURL = wv.url?.absoluteString, service.isConcreteThreadURL(liveURL) {
                remoteThreadURLs[threadKey] = liveURL
                saveCachedThreadURLs()
                threadSaved = true
            }

            // Layer 2 (Network Stream Interceptor) took over cleanly!
            if !activeStreamText.isEmpty {
                emptyTicks = 0
                if activeStreamDone {
                    stableTicks += 1
                    if stableTicks >= 2 { break }
                } else {
                    stableTicks = 0
                }
                continue
            }

            // Layer 3 (Smart HTML -> Markdown DOM fallback when site doesn't match SSE pattern)
            let snap = try await readLatestResponseMarkdown(
                wv,
                responseSelectors: service.responseSelectors,
                stopSelectors: service.stopSelectors,
                beforeCount: beforeCount
            )

            if snap.text.isEmpty {
                emptyTicks += 1
                if emptyTicks > 75 && !snap.isGenerating {
                    break
                }
                continue
            }

            emptyTicks = 0
            if snap.text != lastDomText {
                if snap.text.hasPrefix(lastDomText) {
                    let delta = String(snap.text.dropFirst(lastDomText.count))
                    if !delta.isEmpty { onToken(delta) }
                } else if lastDomText.isEmpty {
                    onToken(snap.text)
                } else {
                    let common = snap.text.commonPrefix(with: lastDomText)
                    let delta = String(snap.text.dropFirst(common.count))
                    if !delta.isEmpty { onToken(delta) }
                }
                lastDomText = snap.text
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

        if !threadSaved, let finalURL = wv.url?.absoluteString, service.isConcreteThreadURL(finalURL) {
            remoteThreadURLs[threadKey] = finalURL
            saveCachedThreadURLs()
        }

        let finalAnswer = !activeStreamText.isEmpty ? activeStreamText : lastDomText
        if finalAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AccountEngineError.emptyResponse(service)
        }
        return finalAnswer
    }

    // MARK: - Persistence

    private func cachedAccountModelsURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("aether_account_models.json")
    }

    private func cachedThreadURLsFileURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("aether_account_threads.json")
    }

    private func loadCachedAccountModels() {
        guard let data = try? Data(contentsOf: cachedAccountModelsURL()),
              let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            return
        }
        var mapped: [MobileAccountService: [String]] = [:]
        for (k, v) in decoded {
            if let svc = MobileAccountService(rawValue: k), !v.isEmpty {
                mapped[svc] = v
            }
        }
        discoveredModels = mapped
    }

    private func saveCachedAccountModels() {
        var raw: [String: [String]] = [:]
        for (svc, list) in discoveredModels where !list.isEmpty {
            raw[svc.rawValue] = list
        }
        if let data = try? JSONEncoder().encode(raw) {
            try? data.write(to: cachedAccountModelsURL(), options: .atomic)
        }
    }

    private func loadCachedThreadURLs() {
        guard let data = try? Data(contentsOf: cachedThreadURLsFileURL()),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            return
        }
        remoteThreadURLs = decoded
    }

    private func saveCachedThreadURLs() {
        if let data = try? JSONEncoder().encode(remoteThreadURLs) {
            try? data.write(to: cachedThreadURLsFileURL(), options: .atomic)
        }
    }

    private static func normalizeURL(_ raw: String) -> String {
        guard let u = URL(string: raw), let scheme = u.scheme, let host = u.host else {
            return raw.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        }
        let path = u.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(scheme)://\(host)/\(path)"
    }

    // MARK: - Private WebView Helpers

    fileprivate func attachToHostIfNeeded(_ webView: WKWebView) {
        guard let host = hostContainerView else { return }
        webView.alpha = 0.01
        webView.isUserInteractionEnabled = false
        webView.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        if webView.superview !== host {
            host.addSubview(webView)
        }
    }

    fileprivate func reattachAllRunners() {
        for wv in sharedWebViews.values {
            if wv.alpha < 0.5 {
                attachToHostIfNeeded(wv)
            }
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
                try await Task.sleep(nanoseconds: 800_000_000)
                return
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
    }

    // Layer 2: Non-invasive fetch() response.clone().body SSE interceptor for ChatGPT, DeepSeek, Claude
    private static func buildNetworkInterceptorJS(service: MobileAccountService) -> String {
        let svc = service.rawValue
        return """
        (() => {
          if (window.__aetherFetchHooked) return;
          window.__aetherFetchHooked = true;
          const SVC = '\(svc)';
          const post = (payload) => {
            try { window.webkit?.messageHandlers?.aetherStream?.postMessage(Object.assign({ service: SVC }, payload)); } catch (_) {}
          };
          const origFetch = window.fetch;
          if (typeof origFetch !== 'function') return;

          window.fetch = async function(...args) {
            const resp = await origFetch.apply(this, args);
            try {
              const req = args[0];
              const url = typeof req === 'string' ? req : (req && req.url ? req.url : '');
              const method = (args[1] && args[1].method ? args[1].method : (req && req.method ? req.method : 'GET')).toUpperCase();
              if (method !== 'POST' || !resp || !resp.ok || !resp.body) return resp;

              const isChatGPT = SVC === 'chatgpt' && /backend-api\\/(?:f\\/)?conversation/i.test(url);
              const isDeepSeek = SVC === 'deepseek' && /chat\\/completion/i.test(url);
              const isClaude = SVC === 'claude' && /\\/completion/i.test(url);
              if (!isChatGPT && !isDeepSeek && !isClaude) return resp;

              const cloned = resp.clone();
              (async () => {
                const reader = cloned.body.getReader();
                const dec = new TextDecoder('utf-8');
                let buf = '';
                let gotAny = false;
                try {
                  while (true) {
                    const { value, done } = await reader.read();
                    if (done) break;
                    buf += dec.decode(value, { stream: true });
                    const lines = buf.split(/\\r?\\n/);
                    buf = lines.pop() || '';
                    for (const raw of lines) {
                      const line = raw.trim();
                      if (!line.startsWith('data:')) continue;
                      const dataStr = line.slice(5).trim();
                      if (!dataStr || dataStr === '[DONE]') continue;
                      let obj;
                      try { obj = JSON.parse(dataStr); } catch (_) { continue; }

                      if (isChatGPT) {
                        const parts = obj?.message?.content?.parts;
                        const role = obj?.message?.author?.role;
                        if (role === 'assistant' && Array.isArray(parts)) {
                          const joined = parts.filter(p => typeof p === 'string').join('');
                          if (joined) { gotAny = true; post({ kind: 'full', text: joined }); }
                        } else if (typeof obj?.v === 'string' && (!obj.o || obj.o === 'append')) {
                          gotAny = true; post({ kind: 'delta', text: obj.v });
                        }
                      } else if (isDeepSeek) {
                        const delta = obj?.choices?.[0]?.delta;
                        if (delta?.reasoning_content) { gotAny = true; post({ kind: 'reasoning', text: delta.reasoning_content }); }
                        if (delta?.content) { gotAny = true; post({ kind: 'delta', text: delta.content }); }
                        if (typeof obj?.v === 'string' && (!obj.p || obj.p === 'response/content')) {
                          gotAny = true; post({ kind: 'delta', text: obj.v });
                        }
                      } else if (isClaude) {
                        if (obj?.type === 'content_block_delta' && obj?.delta?.type === 'text_delta' && obj?.delta?.text) {
                          gotAny = true; post({ kind: 'delta', text: obj.delta.text });
                        } else if (obj?.type === 'content_block_delta' && obj?.delta?.type === 'thinking_delta' && obj?.delta?.thinking) {
                          gotAny = true; post({ kind: 'reasoning', text: obj.delta.thinking });
                        } else if (typeof obj?.completion === 'string' && obj.completion) {
                          gotAny = true; post({ kind: 'delta', text: obj.completion });
                        }
                      }
                    }
                  }
                } catch (_) {}
                if (gotAny) post({ kind: 'done' });
              })();
            } catch (_) {}
            return resp;
          };
        })();
        """
    }

    // Fast primary querySelectorAll + lazy Shadow DOM fallback (0 CPU thrash!)
    private static let deepQueryHelperJS = """
    function fastQueryAll(selector) {
      try {
        const direct = Array.from(document.querySelectorAll(selector));
        if (direct.length > 0) return direct;
      } catch (_) {}
      const results = [];
      const stack = [document];
      while (stack.length > 0) {
        const cur = stack.pop();
        if (!cur || !cur.querySelectorAll) continue;
        const elems = cur.querySelectorAll('*');
        for (const el of elems) {
          if (el.shadowRoot) {
            try { results.push(...el.shadowRoot.querySelectorAll(selector)); } catch (_) {}
            stack.push(el.shadowRoot);
          }
        }
      }
      return results;
    }
    function findBestEditor(inputSels) {
      for (const s of inputSels) {
        const nodes = fastQueryAll(s);
        for (const el of nodes) {
          if (el.disabled || el.getAttribute('aria-disabled') === 'true') continue;
          if (el.isContentEditable || el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
            const r = el.getBoundingClientRect();
            if (r.width > 10 && r.height > 8) return el;
          }
        }
      }
      const all = fastQueryAll('textarea, [contenteditable], [role="textbox"], input[type="text"], input:not([type])');
      let best = null;
      let bestScore = -1;
      for (const el of all) {
        if (el.disabled || el.getAttribute('aria-disabled') === 'true') continue;
        const editable = el.isContentEditable || el.tagName === 'TEXTAREA' || el.tagName === 'INPUT' || el.getAttribute('role') === 'textbox';
        if (!editable) continue;
        const r = el.getBoundingClientRect();
        if (r.width < 16 || r.height < 8) continue;
        const score = r.top + r.width * 0.25;
        if (score > bestScore) { bestScore = score; best = el; }
      }
      if (best) return best;
      for (const el of all) {
        if (!el.disabled && (el.isContentEditable || el.tagName === 'TEXTAREA')) return el;
      }
      return null;
    }
    """

    private func ensureGeminiChatMode(_ wv: WKWebView) async throws -> Bool {
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const btns = fastQueryAll('button, [role="tab"], [role="button"]');
          for (const b of btns) {
            const t = (b.innerText || b.textContent || '').trim().toLowerCase();
            if (t === 'чат' || t === 'chat') {
              const r = b.getBoundingClientRect();
              if (r.width > 30 && r.height > 20 && r.top > 120) {
                const pressed = b.getAttribute('aria-selected') === 'true' || b.getAttribute('aria-pressed') === 'true';
                if (!pressed) b.click();
                return true;
              }
            }
          }
          return false;
        })();
        """
        return ((try? await evalJS(wv, script)) as? Bool) ?? false
    }

    private func attachFilesToPage(_ wv: WKWebView, attachments: [AccountAttachmentPayload], inputSelectors: [String]) async throws -> Bool {
        let payloadArr: [[String: String]] = attachments.map {
            ["name": $0.fileName, "mime": $0.mimeType, "b64": $0.base64]
        }
        let jsFiles = Self.jsonLiteral(payloadArr)
        let jsInputs = Self.jsonLiteral(inputSelectors)

        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const filesData = \(jsFiles);
          const inSels = \(jsInputs);
          const dt = new DataTransfer();
          for (const item of filesData) {
            try {
              const bin = atob(item.b64);
              const bytes = new Uint8Array(bin.length);
              for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
              const blob = new Blob([bytes], { type: item.mime || 'application/octet-stream' });
              const file = new File([blob], item.name || 'attachment.jpg', { type: item.mime || 'application/octet-stream' });
              dt.items.add(file);
            } catch (_) {}
          }
          if (dt.files.length === 0) return false;

          // Strategy 1: direct <input type="file">
          const fileInputs = fastQueryAll('input[type="file"]');
          for (const inp of fileInputs) {
            try {
              inp.files = dt.files;
              inp.dispatchEvent(new Event('input', { bubbles: true }));
              inp.dispatchEvent(new Event('change', { bubbles: true }));
              return true;
            } catch (_) {}
          }

          // Strategy 2: ClipboardEvent('paste') + DragEvent('drop') onto the editor
          const editor = findBestEditor(inSels);
          if (editor) {
            editor.focus();
            try {
              const pasteEv = new ClipboardEvent('paste', { bubbles: true, cancelable: true, clipboardData: dt });
              editor.dispatchEvent(pasteEv);
              return true;
            } catch (_) {}
            try {
              const dropEv = new DragEvent('drop', { bubbles: true, cancelable: true, dataTransfer: dt });
              editor.dispatchEvent(dropEv);
              return true;
            } catch (_) {}
          }
          return false;
        })();
        """
        return ((try? await evalJS(wv, script)) as? Bool) ?? false
    }

    private func waitForInputReady(_ wv: WKWebView, selectors: [String], maxSeconds: Double) async throws -> Bool {
        let jsSels = Self.jsonLiteral(selectors)
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const sels = \(jsSels);
          const editor = findBestEditor(sels);
          if (editor) return true;

          const pills = fastQueryAll('rich-textarea, input-area-v2, [data-placeholder], [placeholder], [aria-label*="Спросить"], [aria-label*="Ask"], [aria-label*="Введите"]');
          for (const p of pills) {
            const r = p.getBoundingClientRect();
            if (r.width > 40 && r.height > 16) {
              p.click();
              break;
            }
          }
          return false;
        })();
        """
        let steps = Int(maxSeconds / 0.45)
        for _ in 0..<steps {
            try Task.checkCancellation()
            if let ok = (try? await evalJS(wv, script)) as? Bool, ok {
                return true
            }
            try await Task.sleep(nanoseconds: 450_000_000)
        }
        return false
    }

    private func switchWebModel(_ wv: WKWebView, service: MobileAccountService, targetModel: String) async throws -> Bool {
        let jsSels = Self.jsonLiteral(service.modelButtonSelectors)
        let parts = targetModel.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty }
        let jsParts = Self.jsonLiteral(parts)
        let isGemini = service == .gemini

        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const sels = \(jsSels);
          const parts = \(jsParts);
          let btn = null;
          for (const s of sels) {
            const nodes = fastQueryAll(s);
            for (const n of nodes) {
              const r = n.getBoundingClientRect();
              const t = (n.innerText || n.textContent || '').trim();
              if (r.width > 20 && r.height > 16 && r.top < 140) {
                if (\(isGemini ? "true" : "false")) {
                  if (/gemini|helium|neon|carbon|flash|pro|авто/i.test(t)) { btn = n; break; }
                } else if (t.length > 0 && t.length < 40) {
                  btn = n; break;
                }
              }
            }
            if (btn) break;
          }
          if (!btn) return false;
          const btnLow = (btn.innerText || '').toLowerCase();
          if (parts.some(p => p.length > 2 && btnLow.includes(p))) return true;
          btn.click();
          setTimeout(() => {
            const items = fastQueryAll('[role="menuitem"], [role="option"], [role="menuitemradio"], .mat-mdc-menu-item, [role="menu"] button');
            for (const it of items) {
              const txt = (it.innerText || '').trim().toLowerCase();
              if (txt && parts.some(p => txt.includes(p))) {
                it.click();
                return;
              }
            }
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true }));
          }, 320);
          return true;
        })();
        """
        return ((try? await evalJS(wv, script)) as? Bool) ?? false
    }

    private func countResponses(_ wv: WKWebView, selectors: [String]) async throws -> Int {
        let jsSels = Self.jsonLiteral(selectors)
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const sels = \(jsSels);
          for (const s of sels) {
            const nodes = fastQueryAll(s);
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

    // Layer 1: Range-scoped safe text insertion + readback verification (NEVER uses global selectAll!)
    private func insertVerifyAndSend(_ wv: WKWebView, prompt: String, inputSelectors: [String], sendSelectors: [String]) async throws -> String {
        let jsPrompt = Self.jsonLiteral(prompt)
        let jsInputs = Self.jsonLiteral(inputSelectors)
        let jsSends = Self.jsonLiteral(sendSelectors)
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const prompt = \(jsPrompt);
          const inSels = \(jsInputs);
          const sendSels = \(jsSends);

          const el = findBestEditor(inSels);
          if (!el) return 'no_editor';
          el.click();
          el.focus();

          function readVal() {
            return (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT')
              ? (el.value || '').trim()
              : (el.innerText || el.textContent || '').trim();
          }

          if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
            const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
            const setter = Object.getOwnPropertyDescriptor(proto, 'value')?.set;
            if (setter) setter.call(el, prompt); else el.value = prompt;
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
          } else {
            // Strictly scope selection to the editor element itself (never document-wide selectAll!)
            const sel = window.getSelection();
            const range = document.createRange();
            range.selectNodeContents(el);
            range.deleteContents();
            el.innerHTML = '';

            // Insert lines cleanly as <p> nodes for Quill/ProseMirror/rich-textarea compatibility
            const lines = prompt.split('\\n');
            for (const line of lines) {
              const p = document.createElement('p');
              p.textContent = line || '\\u200B';
              el.appendChild(p);
            }
            if (sel) {
              const endRange = document.createRange();
              endRange.selectNodeContents(el);
              endRange.collapse(false);
              sel.removeAllRanges();
              sel.addRange(endRange);
            }
            el.dispatchEvent(new InputEvent('input', { bubbles: true, data: prompt, inputType: 'insertText' }));
            el.dispatchEvent(new Event('change', { bubbles: true }));

            // Verify readback; if Quill cleared it, fall back to direct textNode + execCommand strictly inside el
            if (!readVal().includes(prompt.trim().slice(0, Math.min(12, prompt.trim().length)))) {
              el.textContent = prompt;
              el.dispatchEvent(new InputEvent('input', { bubbles: true, data: prompt, inputType: 'insertText' }));
            }
          }

          const verified = readVal();
          const probe = prompt.trim().slice(0, Math.min(10, prompt.trim().length));
          if (probe.length > 0 && !verified.includes(probe)) {
            return 'verify_failed';
          }

          function clickSend() {
            for (const s of sendSels) {
              const btns = fastQueryAll(s);
              for (const b of btns) {
                const r = b.getBoundingClientRect();
                if (r.width > 12 && r.height > 12 && !b.disabled && b.getAttribute('aria-disabled') !== 'true') {
                  b.click();
                  return true;
                }
              }
            }
            const allBtns = fastQueryAll('button, [role="button"]');
            for (const b of allBtns) {
              const r = b.getBoundingClientRect();
              const label = ((b.getAttribute('aria-label') || '') + ' ' + (b.getAttribute('mattooltip') || '') + ' ' + (b.innerText || '')).toLowerCase();
              if (r.top > 250 && r.width > 16 && !b.disabled && b.getAttribute('aria-disabled') !== 'true' && /send|отправ|submit|arrow_upward/i.test(label)) {
                b.click();
                return true;
              }
            }
            el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
            return true;
          }

          setTimeout(() => {
            clickSend();
            setTimeout(() => {
              if (readVal().length > 0) {
                el.focus();
                el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
              }
            }, 450);
          }, 260);
          return 'ok';
        })();
        """
        return ((try? await evalJS(wv, script)) as? String) ?? "no_editor"
    }

    // Layer 3: Smart HTML -> Markdown converter (preserves headings, code fences, lists, tables, and KaTeX formulas!)
    private func readLatestResponseMarkdown(
        _ wv: WKWebView,
        responseSelectors: [String],
        stopSelectors: [String],
        beforeCount: Int
    ) async throws -> (text: String, isGenerating: Bool) {
        let jsResps = Self.jsonLiteral(responseSelectors)
        let jsStops = Self.jsonLiteral(stopSelectors)
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const rSels = \(jsResps);
          const sSels = \(jsStops);
          let isGen = false;
          for (const s of sSels) {
            const btns = fastQueryAll(s);
            for (const b of btns) {
              const r = b.getBoundingClientRect();
              if (r.width > 8 && r.height > 8) { isGen = true; break; }
            }
            if (isGen) break;
          }
          let nodes = [];
          for (const s of rSels) {
            const found = fastQueryAll(s);
            if (found.length > 0) { nodes = found; break; }
          }

          function nodeToMd(node) {
            if (!node) return '';
            if (node.nodeType === 3) return node.nodeValue || '';
            if (node.nodeType !== 1) return '';
            const tag = node.tagName;
            if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'BUTTON' || tag === 'SVG') return '';
            // KaTeX math recovery!
            if (node.classList && (node.classList.contains('katex') || node.classList.contains('math-inline') || node.classList.contains('math-block'))) {
              const ann = node.querySelector('annotation[encoding="application/x-tex"]');
              if (ann && ann.textContent) {
                const isBlock = node.classList.contains('katex-display') || node.classList.contains('math-block');
                return isBlock ? ('\\n$$\\n' + ann.textContent.trim() + '\\n$$\\n') : ('$' + ann.textContent.trim() + '$');
              }
            }
            if (tag === 'PRE') {
              const codeEl = node.querySelector('code');
              const cls = (codeEl && codeEl.className) || '';
              const m = cls.match(/language-([a-zA-Z0-9_+-]+)/);
              const lang = m ? m[1] : '';
              const codeText = (codeEl ? codeEl.innerText : node.innerText) || '';
              return '\\n```' + lang + '\\n' + codeText.replace(/\\n$/, '') + '\\n```\\n';
            }
            if (tag === 'CODE') {
              return '`' + (node.textContent || '') + '`';
            }
            if (tag === 'BR') return '\\n';
            if (tag === 'HR') return '\\n---\\n';
            const inner = Array.from(node.childNodes).map(nodeToMd).join('');
            if (tag === 'H1') return '\\n# ' + inner.trim() + '\\n';
            if (tag === 'H2') return '\\n## ' + inner.trim() + '\\n';
            if (tag === 'H3') return '\\n### ' + inner.trim() + '\\n';
            if (tag === 'H4') return '\\n#### ' + inner.trim() + '\\n';
            if (tag === 'STRONG' || tag === 'B') return inner.trim() ? ('**' + inner.trim() + '**') : '';
            if (tag === 'EM' || tag === 'I') return inner.trim() ? ('*' + inner.trim() + '*') : '';
            if (tag === 'LI') return '- ' + inner.trim() + '\\n';
            if (tag === 'P' || tag === 'DIV') return inner + (inner.endsWith('\\n') ? '' : '\\n');
            if (tag === 'TABLE') {
              const rows = Array.from(node.querySelectorAll('tr')).map(tr =>
                Array.from(tr.querySelectorAll('th,td')).map(td => (td.innerText || '').replace(/\\n+/g, ' ').trim())
              ).filter(r => r.length > 0);
              if (rows.length === 0) return '';
              const hdr = '| ' + rows[0].join(' | ') + ' |';
              const sep = '| ' + rows[0].map(() => '---').join(' | ') + ' |';
              const body = rows.slice(1).map(r => '| ' + r.join(' | ') + ' |').join('\\n');
              return '\\n' + hdr + '\\n' + sep + (body ? '\\n' + body : '') + '\\n';
            }
            return inner;
          }

          let text = '';
          if (nodes.length > \(beforeCount) || (nodes.length > 0 && \(beforeCount) === 0)) {
            const last = nodes[nodes.length - 1];
            const md = nodeToMd(last).replace(/\\n{3,}/g, '\\n\\n').trim();
            text = md || (last.innerText || last.textContent || '').trim();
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

// MARK: - Full-Viewport Offscreen Host View keeping background WKWebViews alive & uncollapsed on iOS

struct AccountWebHostView: UIViewRepresentable {
    @ObservedObject var engine: AccountWebEngine

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        v.isUserInteractionEnabled = false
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

// MARK: - Interactive Account Sign-In Sheet (Shares the exact same WKWebView!)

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
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(isSigned ? .green : .white)
                }
            }
            .onAppear {
                isSigned = engine.isSignedIn(service)
                if webView == nil {
                    webView = engine.sharedWebView(for: service, forInteractiveLogin: true)
                }
            }
            .onDisappear {
                engine.reclaimWebView(for: service)
                Task {
                    await engine.refreshSignInStatuses()
                    if engine.isSignedIn(service) {
                        await engine.discoverModels(for: service)
                    }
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
        webView.removeFromSuperview()
        webView.alpha = 1.0
        webView.isUserInteractionEnabled = true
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
