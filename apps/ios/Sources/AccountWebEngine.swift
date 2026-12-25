import Foundation
import SwiftUI
import UIKit
import WebKit

struct AccountAttachmentPayload {
    let fileName: String
    let mimeType: String
    let base64: String
}

struct AccountDiagnosticEntry: Identifiable {
    let id = UUID()
    let time: String
    let service: MobileAccountService
    let ok: Bool
    let layer: String
    let ttftMs: Int?
    let summary: String
    let steps: [String]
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
                "rich-textarea .ql-editor[contenteditable='true']",
                "rich-textarea div[contenteditable='true']",
                "div.ql-editor[contenteditable='true']",
                "div[role='textbox'][contenteditable='true']",
                "[aria-label*='Спросить'][contenteditable='true']",
                "[aria-label*='Ask'][contenteditable='true']",
                "[aria-label*='Введите'][contenteditable='true']",
                "[contenteditable='true']",
                "textarea"
            ]
        case .chatgpt:
            return [
                "#prompt-textarea",
                "div.ProseMirror[contenteditable='true']",
                "[contenteditable='true']",
                "textarea"
            ]
        case .claude:
            return [
                "div.ProseMirror[contenteditable='true']",
                "[data-testid='chat-input']",
                "[contenteditable='true']",
                "textarea"
            ]
        case .deepseek:
            return [
                "textarea#chat-input",
                "textarea[placeholder]",
                "textarea",
                "[contenteditable='true']"
            ]
        case .perplexity:
            return ["textarea", "[contenteditable='true']"]
        }
    }

    var sendSelectors: [String] {
        switch self {
        case .gemini:
            return [
                "button.send-button",
                "button[aria-label*='Отправить']",
                "button[aria-label*='Send']",
                "button[mattooltip*='Отправить']",
                "button[mattooltip*='Send']",
                ".send-button-container button",
                "button[data-test-id='send-button']"
            ]
        case .chatgpt:
            return [
                "button[data-testid='send-button']",
                "button[aria-label*='Send']",
                "button[aria-label*='Отправить']",
                "form button[type='submit']"
            ]
        case .claude:
            return [
                "button[aria-label*='Send']",
                "button[aria-label*='Отправить']",
                "button[type='submit']"
            ]
        case .deepseek:
            return [
                "div[role='button'][aria-disabled='false']",
                "button[type='submit']",
                "button[aria-label*='Send']"
            ]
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
                "model-response message-content",
                "model-response",
                "message-content"
            ]
        case .chatgpt:
            return [
                "[data-message-author-role='assistant'] .markdown",
                "[data-message-author-role='assistant']"
            ]
        case .claude:
            return [
                ".font-claude-message",
                ".font-claude-response",
                "[data-testid='chat-message-content']",
                "[data-is-streaming]"
            ]
        case .deepseek:
            return [".ds-markdown", ".markdown-body"]
        case .perplexity:
            return [".prose", "article"]
        }
    }

    var stopSelectors: [String] {
        switch self {
        case .gemini:
            return [
                "button[aria-label*='Stop']",
                "button[aria-label*='Остановить']",
                "button.stop-button",
                ".stop-icon",
                "[data-test-id='stop-button']"
            ]
        case .chatgpt:
            return ["button[data-testid='stop-button']", "button[aria-label*='Stop']"]
        case .claude:
            return ["button[aria-label*='Stop']", "button[aria-label*='Остановить']"]
        case .deepseek:
            return ["button[aria-label*='Stop']", ".ds-stop-button"]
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
    case captchaRequired(MobileAccountService)
    case inputNotFound(MobileAccountService, String)
    case insertVerifyFailed(MobileAccountService, String)
    case sendFailed(MobileAccountService, String)
    case emptyResponse(MobileAccountService, String)
    case busy

    var errorDescription: String? {
        switch self {
        case .notSignedIn(let s):
            return "Нужен вход в \(s.displayName): откройте Настройки → Аккаунты → \(s.shortName) и войдите."
        case .captchaRequired(let s):
            return "На странице \(s.shortName) появилась проверка безопасности (CAPTCHA). Откройте Настройки → Аккаунты → \(s.shortName) → «Открыть» и пройдите её вручную."
        case .inputNotFound(let s, let detail):
            let extra = detail.isEmpty ? "" : " (\(detail))"
            return "Не найдено поле ввода \(s.shortName)\(extra). Откройте Настройки → Аккаунты → \(s.shortName) → «Открыть» и убедитесь, что чат загружен."
        case .insertVerifyFailed(let s, let detail):
            return "Не удалось вставить текст в поле \(s.shortName) (\(detail)). Откройте Настройки → Аккаунты → \(s.shortName) → «Открыть»."
        case .sendFailed(let s, let detail):
            return "Текст вставлен, но кнопка отправки \(s.shortName) не сработала (\(detail))."
        case .emptyResponse(let s, let detail):
            let extra = detail.isEmpty ? "" : " (\(detail))"
            return "\(s.shortName) не вернул ответ за 45 сек\(extra). Проверьте VPN или нажмите «Открыть» в Настройках → Аккаунты."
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
    @Published var diagnosticLog: [AccountDiagnosticEntry] = []

    fileprivate weak var hostContainerView: UIView?
    fileprivate var interactiveLoginService: MobileAccountService?
    private var sharedWebViews: [MobileAccountService: WKWebView] = [:]
    private var remoteThreadURLs: [String: String] = [:]

    // Active Layer 2 (Network SSE/XHR) + Layer 3 (MutationObserver) stream state
    private var activeStreamService: MobileAccountService?
    private var activeStreamNetStarted: Bool = false
    private var activeStreamText: String = ""
    private var activeStreamReasoning: String = ""
    private var activeStreamDone: Bool = false
    private var activeStreamSource: String = ""
    private var activeStreamFirstTokenAt: Date?
    private var activeStreamCallback: ((String) -> Void)?
    private var activeReasoningCallback: ((String) -> Void)?

    private static let clockFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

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

    func prewarmSignedInAccounts() {
        Task {
            await refreshSignInStatuses()
            for svc in signedInList {
                guard interactiveLoginService != svc else { continue }
                let wv = sharedWebView(for: svc, forInteractiveLogin: false)
                let cur = wv.url?.absoluteString ?? ""
                if cur.isEmpty || cur == "about:blank" {
                    wv.load(URLRequest(url: svc.chatURL))
                }
            }
        }
    }

    func reloadPage(for service: MobileAccountService) {
        let wv = sharedWebView(for: service, forInteractiveLogin: false)
        wv.load(URLRequest(url: service.chatURL))
    }

    func exportDiagnosticLogText() -> String {
        guard !diagnosticLog.isEmpty else { return "Лог диагностики аккаунтов пуст." }
        return diagnosticLog.prefix(20).map { entry in
            let status = entry.ok ? "OK" : "FAIL"
            let ttft = entry.ttftMs.map { " TTFT=\($0)ms" } ?? ""
            let stepsText = entry.steps.joined(separator: " | ")
            return "[\(entry.time)] \(entry.service.shortName) [\(status)] layer=\(entry.layer)\(ttft): \(entry.summary)\n  \(stepsText)"
        }.joined(separator: "\n\n")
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
        lastDiagnosticByService.removeValue(forKey: service)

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
        if forInteractiveLogin {
            interactiveLoginService = service
        }

        if let existing = sharedWebViews[service] {
            if forInteractiveLogin {
                existing.alpha = 1.0
                existing.isUserInteractionEnabled = true
                let cur = existing.url?.absoluteString ?? ""
                if cur.isEmpty || cur == "about:blank" {
                    existing.load(URLRequest(url: isSignedIn(service) ? service.chatURL : service.loginURL))
                }
            } else if interactiveLoginService != service {
                attachToHostIfNeeded(existing)
            }
            return existing
        }

        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.allowsInlineMediaPlayback = true

        // Inject unified Aether v4 Bridge (Layer 2 fetch + XHR stream interceptor for Gemini, ChatGPT, DeepSeek, Claude!)
        let ucc = WKUserContentController()
        ucc.add(WeakScriptMessageHandler(target: self), name: "aetherStream")
        let interceptorScript = WKUserScript(
            source: Self.buildAetherBridgeJS(service: service),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        ucc.addUserScript(interceptorScript)
        cfg.userContentController = ucc

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        wv.customUserAgent = Self.safariMobileUA
        wv.allowsBackForwardNavigationGestures = true
        wv.isOpaque = true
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
        if interactiveLoginService == service {
            interactiveLoginService = nil
        }
        guard let wv = sharedWebViews[service] else { return }
        wv.navigationDelegate = self
        wv.uiDelegate = self
        attachToHostIfNeeded(wv)
    }

    // Receive live Layer 2 (Network fetch/XHR) & Layer 3 (MutationObserver) events from aether-bridge.js!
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
        case "net_start":
            activeStreamNetStarted = true
        case "delta":
            if let text = body["text"] as? String, !text.isEmpty {
                if activeStreamFirstTokenAt == nil { activeStreamFirstTokenAt = Date() }
                if activeStreamSource.isEmpty { activeStreamSource = "Слой 2 (SSE)" }
                activeStreamText += text
                activeStreamCallback?(text)
            }
        case "full":
            if let full = body["text"] as? String, !full.isEmpty {
                if activeStreamFirstTokenAt == nil { activeStreamFirstTokenAt = Date() }
                if activeStreamSource.isEmpty { activeStreamSource = "Слой 2 (Stream)" }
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

    // Step-by-step diagnostic test from Settings -> Accounts (per plan section 5!)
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
            if let last = diagnosticLog.first(where: { $0.service == service }) {
                let ttftText = last.ttftMs.map { " · \($0) мс" } ?? ""
                let msg = "✅ \(last.layer)\(ttftText) · ответ: «\(short)»\n\(last.steps.joined(separator: " → "))"
                lastDiagnosticByService[service] = msg
                return msg
            }
            let msg = "✅ Работает · ответ: «\(short)»"
            lastDiagnosticByService[service] = msg
            return msg
        } catch {
            if let last = diagnosticLog.first(where: { $0.service == service }) {
                let msg = "❌ \(error.localizedDescription)\n\(last.steps.joined(separator: " → "))"
                lastDiagnosticByService[service] = msg
                return msg
            }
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
        try await executeChatTurn(
            service: service,
            model: model,
            conversationId: conversationId,
            prompt: prompt,
            attachments: attachments,
            allowRefusalRetry: true,
            onMeta: onMeta,
            onReasoning: onReasoning,
            onToken: onToken
        )
    }

    private func executeChatTurn(
        service: MobileAccountService,
        model: String,
        conversationId: String,
        prompt: String,
        attachments: [AccountAttachmentPayload],
        allowRefusalRetry: Bool,
        onMeta: @escaping (String, String) -> Void,
        onReasoning: ((String) -> Void)?,
        onToken: @escaping (String) -> Void
    ) async throws -> String {
        guard !isBusy else { throw AccountEngineError.busy }
        isBusy = true
        let turnStart = Date()
        var steps: [String] = []
        var capturedLayer = "—"
        var capturedTtft: Int? = nil

        func recordDiag(ok: Bool, summary: String) {
            let entry = AccountDiagnosticEntry(
                time: Self.clockFmt.string(from: Date()),
                service: service,
                ok: ok,
                layer: capturedLayer,
                ttftMs: capturedTtft,
                summary: summary,
                steps: steps
            )
            diagnosticLog.insert(entry, at: 0)
            if diagnosticLog.count > 25 {
                diagnosticLog.removeLast(diagnosticLog.count - 25)
            }
            let prefix = ok ? "✅" : "❌"
            let ttftStr = capturedTtft.map { " · \($0) мс" } ?? ""
            lastDiagnosticByService[service] = "\(prefix) \(summary)\(ttftStr)\n\(steps.joined(separator: " → "))"
        }

        defer {
            isBusy = false
            activeStreamService = nil
            activeStreamCallback = nil
            activeReasoningCallback = nil
        }

        // Step 1: Verify cookies / sign-in
        if !isSignedIn(service) {
            await refreshSignInStatuses()
        }
        guard isSignedIn(service) else {
            steps.append("1. Вход ❌")
            recordDiag(ok: false, summary: "Нет авторизации")
            throw AccountEngineError.notSignedIn(service)
        }
        steps.append("1. Вход ✅")

        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let isAuto = cleanModel.isEmpty || cleanModel.lowercased().hasPrefix("auto") || cleanModel.lowercased().hasPrefix("авто")
        let displayModel = isAuto ? "Авто" : cleanModel
        onMeta(service.shortName, displayModel)

        // Step 2: Load / reuse 1-to-1 thread URL
        let wv = sharedWebView(for: service, forInteractiveLogin: false)
        attachToHostIfNeeded(wv)
        let threadKey = "\(conversationId)::\(service.rawValue)"
        let savedThreadURL = remoteThreadURLs[threadKey]
        let curURL = wv.url?.absoluteString ?? ""

        if let saved = savedThreadURL, let target = URL(string: saved) {
            if Self.normalizeURL(curURL) != Self.normalizeURL(saved) {
                wv.load(URLRequest(url: target))
                try await waitUntilLoaded(wv, maxSeconds: 15)
            }
        } else {
            let onOldThread = service.isConcreteThreadURL(curURL)
            let onAuth = service.authHostPatterns.contains(where: { curURL.lowercased().contains($0) })
            if curURL.isEmpty || curURL == "about:blank" || onOldThread || onAuth {
                wv.load(URLRequest(url: service.chatURL))
                try await waitUntilLoaded(wv, maxSeconds: 15)
            }
        }

        let loadedURL = (wv.url?.absoluteString ?? "").lowercased()
        if service.authHostPatterns.contains(where: { loadedURL.contains($0) }) {
            await refreshSignInStatuses()
            steps.append("2. Страница ❌ (редирект на вход)")
            recordDiag(ok: false, summary: "Редирект на вход")
            throw AccountEngineError.notSignedIn(service)
        }

        // Check for CAPTCHA / Cloudflare challenge immediately (never hang!)
        if let challenge = try? await detectCaptchaOrBlock(wv), !challenge.isEmpty {
            steps.append("2. Страница ❌ (CAPTCHA)")
            recordDiag(ok: false, summary: "CAPTCHA: \(challenge)")
            throw AccountEngineError.captchaRequired(service)
        }
        steps.append("2. Страница ✅")

        // Step 3: Wait for real interactive editor (up to 12s)
        let editorInfo = try await waitForInputReady(wv, selectors: service.inputSelectors, maxSeconds: 12)
        if !editorInfo.found {
            steps.append("3. Поле ❌ (\(editorInfo.diag))")
            recordDiag(ok: false, summary: "Поле ввода не найдено")
            throw AccountEngineError.inputNotFound(service, editorInfo.diag)
        }
        steps.append("3. Поле ✅ (\(editorInfo.tag))")

        // For Gemini: enforce "Чат" mode (NOT "Задача" which causes false refusals!)
        if service == .gemini {
            _ = try? await ensureGeminiChatMode(wv)
            try? await Task.sleep(nanoseconds: 200_000_000)
        }

        // Optional subscription model switch
        if !isAuto && !service.modelButtonSelectors.isEmpty {
            _ = try? await switchWebModel(wv, service: service, targetModel: cleanModel)
            try? await Task.sleep(nanoseconds: 350_000_000)
        }

        // Upload photos / PDFs / documents via DataTransfer BEFORE typing & sending
        if !attachments.isEmpty {
            let attached = (try? await attachFilesToPage(wv, attachments: attachments, inputSelectors: service.inputSelectors)) ?? false
            steps.append(attached ? "Файлы ✅ (\(attachments.count))" : "Файлы ⚠️")
            // Wait up to 4.5s for preview thumbnail / upload completion
            try? await waitForAttachmentReady(wv, maxSeconds: 4.5)
        }

        // Snapshot BEFORE sending (both count AND last text so old turns are NEVER mistaken for new!)
        let beforeSnap = (try? await readLatestResponseMarkdown(
            wv,
            responseSelectors: service.responseSelectors,
            stopSelectors: service.stopSelectors,
            beforeCount: 0,
            beforeLastText: ""
        )) ?? (text: "", count: 0, isGenerating: false)
        let beforeCount = beforeSnap.count
        let beforeLastText = beforeSnap.text

        // Arm Layer 2 (Network fetch + XHR) stream interceptor right before inserting & sending
        activeStreamService = service
        activeStreamNetStarted = false
        activeStreamText = ""
        activeStreamReasoning = ""
        activeStreamDone = false
        activeStreamSource = ""
        activeStreamFirstTokenAt = nil
        activeStreamCallback = onToken
        activeReasoningCallback = onReasoning

        let effectivePrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Посмотри на прикреплённый файл и помоги."
            : prompt

        // Step 4: Native Range-scoped insertText + Readback verification (up to 2 attempts!)
        var insertedOK = false
        var insertDetail = ""
        for attempt in 1...2 {
            let res = try await insertTextAndVerify(
                wv,
                prompt: effectivePrompt,
                inputSelectors: service.inputSelectors
            )
            if res.ok {
                insertedOK = true
                insertDetail = res.detail
                break
            }
            insertDetail = "попытка \(attempt): \(res.detail)"
            try? await Task.sleep(nanoseconds: 350_000_000)
        }
        guard insertedOK else {
            steps.append("4. Вставка ❌ (\(insertDetail))")
            recordDiag(ok: false, summary: "Ошибка вставки текста")
            throw AccountEngineError.insertVerifyFailed(service, insertDetail)
        }
        steps.append("4. Вставка ✅")

        // Step 5: Awaited Send button click + Enter fallback + verification that submission actually triggered!
        let sendRes = try await clickSendAndVerify(
            wv,
            inputSelectors: service.inputSelectors,
            sendSelectors: service.sendSelectors,
            stopSelectors: service.stopSelectors,
            beforeCount: beforeCount,
            responseSelectors: service.responseSelectors
        )
        if !sendRes.sent && !activeStreamNetStarted {
            steps.append("5. Отправка ❌ (\(sendRes.detail))")
            recordDiag(ok: false, summary: "Отправка не сработала")
            throw AccountEngineError.sendFailed(service, sendRes.detail)
        }
        steps.append("5. Отправка ✅ (\(sendRes.detail))")

        // Step 6: Stream response via Layer 2 (fetch/XHR SSE) with automatic Layer 3 (HTML -> Markdown DOM) safety net!
        var lastDomText = ""
        var stableTicks = 0
        var emptyTicks = 0
        var threadSaved = savedThreadURL != nil
        let maxTicks = 220 // ~60s max

        for _ in 0..<maxTicks {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: 260_000_000)

            if !threadSaved, let liveURL = wv.url?.absoluteString, service.isConcreteThreadURL(liveURL) {
                remoteThreadURLs[threadKey] = liveURL
                saveCachedThreadURLs()
                threadSaved = true
            }

            // Layer 2 (Network Stream Interceptor) active!
            if !activeStreamText.isEmpty {
                emptyTicks = 0
                if capturedLayer == "—" {
                    capturedLayer = activeStreamSource.isEmpty ? "Слой 2 (SSE)" : activeStreamSource
                }
                if capturedTtft == nil, let t = activeStreamFirstTokenAt {
                    capturedTtft = Int(t.timeIntervalSince(turnStart) * 1000)
                }
                if activeStreamDone {
                    stableTicks += 1
                    if stableTicks >= 2 { break }
                } else {
                    stableTicks = 0
                }
                continue
            }

            // Layer 3 (Smart HTML -> Markdown DOM fallback)
            let snap = try await readLatestResponseMarkdown(
                wv,
                responseSelectors: service.responseSelectors,
                stopSelectors: service.stopSelectors,
                beforeCount: beforeCount,
                beforeLastText: beforeLastText
            )

            if snap.text.isEmpty {
                emptyTicks += 1
                // After ~45 seconds with no text and not generating, bail cleanly with diagnostic info
                if emptyTicks >= 165 && !snap.isGenerating {
                    break
                }
                continue
            }

            emptyTicks = 0
            if capturedLayer == "—" {
                capturedLayer = "Слой 3 (DOM MD)"
            }
            if capturedTtft == nil {
                capturedTtft = Int(Date().timeIntervalSince(turnStart) * 1000)
            }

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
                if !snap.isGenerating && stableTicks >= 5 {
                    break
                }
                if snap.isGenerating && stableTicks >= 38 {
                    break
                }
            }
        }

        if !threadSaved, let finalURL = wv.url?.absoluteString, service.isConcreteThreadURL(finalURL) {
            remoteThreadURLs[threadKey] = finalURL
            saveCachedThreadURLs()
        }

        let finalAnswer = !activeStreamText.isEmpty ? activeStreamText : lastDomText
        let trimmedAnswer = finalAnswer.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedAnswer.isEmpty {
            let pageDiag = (try? await evalJS(wv, "location.pathname + ' | ' + document.title")) as? String ?? ""
            steps.append("6. Поток ❌ (net=\(activeStreamNetStarted))")
            recordDiag(ok: false, summary: "Пустой ответ (\(pageDiag))")
            throw AccountEngineError.emptyResponse(service, pageDiag)
        }

        // Plan Section 3: Auto-retry ONCE on Gemini false refusal ("я просто языковая модель") in a clean new chat!
        if service == .gemini && allowRefusalRetry && Self.looksLikeFalseRefusal(answer: trimmedAnswer, prompt: effectivePrompt) {
            steps.append("6. Ложный отказ → авто-повтор в новом чате")
            remoteThreadURLs.removeValue(forKey: threadKey)
            saveCachedThreadURLs()
            isBusy = false
            onToken("\n\n---\n\n")
            wv.load(URLRequest(url: service.chatURL))
            try? await waitUntilLoaded(wv, maxSeconds: 12)
            return try await executeChatTurn(
                service: service,
                model: model,
                conversationId: conversationId,
                prompt: prompt,
                attachments: attachments,
                allowRefusalRetry: false,
                onMeta: onMeta,
                onReasoning: onReasoning,
                onToken: onToken
            )
        }

        steps.append("6. Поток ✅ (\(capturedLayer))")
        steps.append("7. Ответ ✅ (\(trimmedAnswer.count) симв.)")
        recordDiag(ok: true, summary: "\(capturedLayer) · OK")
        return finalAnswer
    }

    private static func looksLikeFalseRefusal(answer: String, prompt: String) -> Bool {
        guard answer.count < 180, prompt.count < 240 else { return false }
        let low = answer.lowercased()
        let patterns = [
            "просто языковая модель",
            "я не могу помочь вам с этим",
            "не могу помочь с этим",
            "i'm just a language model",
            "i cannot help with that",
            "i can't help with that"
        ]
        return patterns.contains(where: { low.contains($0) })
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
        // CRITICAL iOS WebKit fix: ALWAYS keep alpha = 1.0 (never 0.01 * 0.01!),
        // placed behind the opaque TabView so WebKit never suspends JS, focus(), or execCommand!
        webView.alpha = 1.0
        webView.isUserInteractionEnabled = false
        webView.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        if webView.superview !== host {
            host.addSubview(webView)
        }
    }

    fileprivate func reattachAllRunners() {
        for (svc, wv) in sharedWebViews {
            if interactiveLoginService != svc {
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
        try await Task.sleep(nanoseconds: 450_000_000)
        for _ in 0..<steps {
            try Task.checkCancellation()
            if !wv.isLoading {
                try await Task.sleep(nanoseconds: 700_000_000)
                return
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
    }

    // Layer 2: Unified Aether v4 Network Stream Interceptor (hooks BOTH fetch() AND XMLHttpRequest for Gemini, ChatGPT, DeepSeek, Claude!)
    private static func buildAetherBridgeJS(service: MobileAccountService) -> String {
        let svc = service.rawValue
        return """
        (() => {
          if (window.__aetherV4Hooked) return;
          window.__aetherV4Hooked = true;
          const SVC = '\(svc)';
          const post = (payload) => {
            try { window.webkit?.messageHandlers?.aetherStream?.postMessage(Object.assign({ service: SVC }, payload)); } catch (_) {}
          };

          function matchesEndpoint(url, method) {
            if (!url || method !== 'POST') return null;
            if (SVC === 'gemini' && /StreamGenerate|BardFrontendService/i.test(url)) return 'gemini';
            if (SVC === 'chatgpt' && /backend-api\\/(?:f\\/)?conversation/i.test(url)) return 'chatgpt';
            if (SVC === 'deepseek' && /chat\\/completion/i.test(url)) return 'deepseek';
            if (SVC === 'claude' && /\\/completion/i.test(url)) return 'claude';
            return null;
          }

          // Parse Google Gemini StreamGenerate wrb.fr frames cleanly
          function parseGeminiChunk(rawText, state) {
            const lines = rawText.split(/\\r?\\n/);
            for (const line of lines) {
              const t = line.trim();
              if (!t || t.startsWith(')]') || /^\\d+$/.test(t)) continue;
              let outer;
              try { outer = JSON.parse(t); } catch (_) { continue; }
              if (!Array.isArray(outer)) continue;
              for (const frame of outer) {
                if (!Array.isArray(frame) || frame[0] !== 'wrb.fr' || typeof frame[2] !== 'string') continue;
                let inner;
                try { inner = JSON.parse(frame[2]); } catch (_) { continue; }
                if (!Array.isArray(inner)) continue;
                // Candidates array lives at inner[4] in Bard/Gemini StreamGenerate payloads
                const cands = inner[4];
                if (Array.isArray(cands) && cands.length > 0 && Array.isArray(cands[0])) {
                  const cand = cands[0];
                  // Text parts at cand[1] (array of strings)
                  if (Array.isArray(cand[1]) && typeof cand[1][0] === 'string') {
                    const fullText = cand[1][0];
                    if (fullText && fullText.length > state.bestLen) {
                      state.bestLen = fullText.length;
                      state.gotAny = true;
                      post({ kind: 'full', text: fullText });
                    }
                  }
                }
              }
            }
          }

          // Parse ChatGPT (both legacy message.content.parts AND 2025/2026 delta_encoding patch frames!)
          function parseChatGPTLine(obj, state) {
            // Classic format
            const parts = obj?.message?.content?.parts;
            const role = obj?.message?.author?.role;
            if (role === 'assistant' && Array.isArray(parts)) {
              const joined = parts.filter(p => typeof p === 'string').join('');
              if (joined) { state.gotAny = true; post({ kind: 'full', text: joined }); return; }
            }
            // New delta_encoding v1: { v: "chunk" } or { o: "append", p: "/message/content/parts/0", v: "chunk" }
            if (typeof obj?.v === 'string' && obj.v.length > 0) {
              const p = obj.p || '';
              if (!p || p.includes('/content/parts/0') || p === '') {
                if (!obj.o || obj.o === 'append' || obj.o === 'add') {
                  state.gotAny = true;
                  post({ kind: 'delta', text: obj.v });
                  return;
                }
              }
            }
            // Batch patch array: { o: "patch", v: [ { p: "/message/content/parts/0", o: "append", v: "text" }, ... ] }
            if (Array.isArray(obj?.v)) {
              for (const item of obj.v) {
                if (item && typeof item.v === 'string' && item.v.length > 0) {
                  const p = item.p || '';
                  if (!p || p.includes('/content/parts/0')) {
                    if (!item.o || item.o === 'append' || item.o === 'add') {
                      state.gotAny = true;
                      post({ kind: 'delta', text: item.v });
                    }
                  }
                }
              }
            }
            // Nested message inside v: { v: { message: { author: { role: "assistant" }, content: { parts: [...] } } } }
            const nestedParts = obj?.v?.message?.content?.parts;
            if (obj?.v?.message?.author?.role === 'assistant' && Array.isArray(nestedParts)) {
              const joined = nestedParts.filter(p => typeof p === 'string').join('');
              if (joined) { state.gotAny = true; post({ kind: 'full', text: joined }); }
            }
          }

          function parseDeepSeekLine(obj, state) {
            const delta = obj?.choices?.[0]?.delta;
            if (delta?.reasoning_content) { state.gotAny = true; post({ kind: 'reasoning', text: delta.reasoning_content }); }
            if (delta?.content) { state.gotAny = true; post({ kind: 'delta', text: delta.content }); return; }
            if (typeof obj?.v === 'string' && obj.v.length > 0) {
              const p = obj.p || '';
              if (p.includes('thinking')) { state.gotAny = true; post({ kind: 'reasoning', text: obj.v }); }
              else if (!p || p.includes('content')) { state.gotAny = true; post({ kind: 'delta', text: obj.v }); }
            }
            if (Array.isArray(obj?.v)) {
              for (const item of obj.v) {
                if (item && typeof item.v === 'string' && item.v.length > 0) {
                  const p = item.p || '';
                  if (p.includes('thinking')) { state.gotAny = true; post({ kind: 'reasoning', text: item.v }); }
                  else if (p.includes('content')) { state.gotAny = true; post({ kind: 'delta', text: item.v }); }
                }
              }
            }
          }

          function parseClaudeLine(obj, state) {
            if (obj?.type === 'content_block_delta' && obj?.delta?.type === 'text_delta' && obj?.delta?.text) {
              state.gotAny = true; post({ kind: 'delta', text: obj.delta.text });
            } else if (obj?.type === 'content_block_delta' && obj?.delta?.type === 'thinking_delta' && obj?.delta?.thinking) {
              state.gotAny = true; post({ kind: 'reasoning', text: obj.delta.thinking });
            } else if (typeof obj?.completion === 'string' && obj.completion) {
              state.gotAny = true; post({ kind: 'delta', text: obj.completion });
            }
          }

          // Hook 1: window.fetch
          const origFetch = window.fetch;
          if (typeof origFetch === 'function') {
            window.fetch = async function(...args) {
              const req = args[0];
              const url = typeof req === 'string' ? req : (req && req.url ? req.url : '');
              const method = (args[1] && args[1].method ? args[1].method : (req && req.method ? req.method : 'GET')).toUpperCase();
              const kind = matchesEndpoint(url, method);
              if (kind) post({ kind: 'net_start' });

              const resp = await origFetch.apply(this, args);
              if (!kind || !resp || !resp.ok || !resp.body) return resp;

              try {
                const cloned = resp.clone();
                (async () => {
                  const reader = cloned.body.getReader();
                  const dec = new TextDecoder('utf-8');
                  let buf = '';
                  const state = { gotAny: false, bestLen: 0 };
                  try {
                    while (true) {
                      const { value, done } = await reader.read();
                      if (done) break;
                      const chunk = dec.decode(value, { stream: true });
                      buf += chunk;
                      if (kind === 'gemini') {
                        parseGeminiChunk(buf, state);
                        const lastNl = buf.lastIndexOf('\\n');
                        if (lastNl > 0) buf = buf.slice(lastNl + 1);
                      } else {
                        const lines = buf.split(/\\r?\\n/);
                        buf = lines.pop() || '';
                        for (const raw of lines) {
                          const line = raw.trim();
                          if (!line.startsWith('data:')) continue;
                          const dataStr = line.slice(5).trim();
                          if (!dataStr || dataStr === '[DONE]') continue;
                          let obj;
                          try { obj = JSON.parse(dataStr); } catch (_) { continue; }
                          if (kind === 'chatgpt') parseChatGPTLine(obj, state);
                          else if (kind === 'deepseek') parseDeepSeekLine(obj, state);
                          else if (kind === 'claude') parseClaudeLine(obj, state);
                        }
                      }
                    }
                    if (kind === 'gemini' && buf.trim()) parseGeminiChunk(buf, state);
                  } catch (_) {}
                  if (state.gotAny) post({ kind: 'done' });
                })();
              } catch (_) {}
              return resp;
            };
          }

          // Hook 2: XMLHttpRequest (Gemini StreamGenerate frequently uses XHR!)
          const OrigXHR = window.XMLHttpRequest;
          if (OrigXHR && OrigXHR.prototype) {
            const origOpen = OrigXHR.prototype.open;
            const origSend = OrigXHR.prototype.send;
            OrigXHR.prototype.open = function(method, url, ...rest) {
              this.__aetherMethod = (method || 'GET').toUpperCase();
              this.__aetherUrl = typeof url === 'string' ? url : String(url || '');
              return origOpen.apply(this, [method, url, ...rest]);
            };
            OrigXHR.prototype.send = function(...args) {
              const kind = matchesEndpoint(this.__aetherUrl, this.__aetherMethod);
              if (kind) {
                post({ kind: 'net_start' });
                const state = { gotAny: false, bestLen: 0, cursor: 0 };
                this.addEventListener('progress', () => {
                  try {
                    const txt = this.responseText || '';
                    if (txt.length <= state.cursor) return;
                    const delta = txt.slice(state.cursor);
                    state.cursor = txt.length;
                    if (kind === 'gemini') parseGeminiChunk(delta, state);
                  } catch (_) {}
                });
                this.addEventListener('load', () => {
                  try {
                    const txt = this.responseText || '';
                    if (txt.length > state.cursor && kind === 'gemini') {
                      parseGeminiChunk(txt.slice(state.cursor), state);
                    }
                    if (state.gotAny) post({ kind: 'done' });
                  } catch (_) {}
                });
              }
              return origSend.apply(this, args);
            };
          }
        })();
        """
    }

    // Fast primary querySelectorAll + lazy Shadow DOM fallback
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
            if (r.width > 12 && r.height > 10) return el;
          }
        }
      }
      const all = fastQueryAll('textarea, [contenteditable="true"], [contenteditable=""], [role="textbox"]');
      let best = null;
      let bestScore = -1;
      for (const el of all) {
        if (el.disabled || el.getAttribute('aria-disabled') === 'true') continue;
        const editable = el.isContentEditable || el.tagName === 'TEXTAREA' || el.getAttribute('role') === 'textbox';
        if (!editable) continue;
        const r = el.getBoundingClientRect();
        if (r.width < 24 || r.height < 12) continue;
        const score = r.top + r.width * 0.25;
        if (score > bestScore) { bestScore = score; best = el; }
      }
      if (best) return best;
      for (const el of all) {
        if (!el.disabled && (el.isContentEditable || el.tagName === 'TEXTAREA')) return el;
      }
      return null;
    }
    function isButtonEnabled(b) {
      if (!b) return false;
      if (b.disabled) return false;
      if (b.getAttribute('aria-disabled') === 'true') return false;
      const cls = (b.className && typeof b.className === 'string') ? b.className.toLowerCase() : '';
      if (cls.includes('disabled')) return false;
      const style = window.getComputedStyle(b);
      if (style.display === 'none' || style.visibility === 'hidden' || style.pointerEvents === 'none') return false;
      const r = b.getBoundingClientRect();
      return r.width > 10 && r.height > 10;
    }
    function simulateRealClick(el) {
      if (!el) return;
      const r = el.getBoundingClientRect();
      const opts = { bubbles: true, cancelable: true, view: window, clientX: r.left + r.width / 2, clientY: r.top + r.height / 2 };
      try { el.dispatchEvent(new PointerEvent('pointerdown', opts)); } catch (_) {}
      try { el.dispatchEvent(new MouseEvent('mousedown', opts)); } catch (_) {}
      try { el.dispatchEvent(new PointerEvent('pointerup', opts)); } catch (_) {}
      try { el.dispatchEvent(new MouseEvent('mouseup', opts)); } catch (_) {}
      try { el.click(); } catch (_) {}
    }
    """

    private func detectCaptchaOrBlock(_ wv: WKWebView) async throws -> String {
        let script = """
        (() => {
          const title = (document.title || '').toLowerCase();
          const body = (document.body ? (document.body.innerText || '') : '').slice(0, 600).toLowerCase();
          if (title.includes('just a moment') || body.includes('verify you are human') || body.includes('checking your browser') || document.querySelector('iframe[src*="challenges.cloudflare.com"], iframe[src*="recaptcha"]')) {
            return document.title || 'Challenge';
          }
          return '';
        })();
        """
        return ((try? await evalJS(wv, script)) as? String) ?? ""
    }

    private func ensureGeminiChatMode(_ wv: WKWebView) async throws -> Bool {
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const btns = fastQueryAll('button, [role="tab"], [role="button"]');
          for (const b of btns) {
            const t = (b.innerText || b.textContent || '').trim().toLowerCase();
            if (t === 'чат' || t === 'chat') {
              const r = b.getBoundingClientRect();
              if (r.width > 28 && r.height > 18 && r.top > 100) {
                const selected = b.getAttribute('aria-selected') === 'true' || b.getAttribute('aria-pressed') === 'true';
                if (!selected) simulateRealClick(b);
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

          // Strategy 2: Paste / Drop DataTransfer directly onto the editor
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

    private func waitForAttachmentReady(_ wv: WKWebView, maxSeconds: Double) async throws {
        let steps = Int(maxSeconds / 0.35)
        let checkScript = """
        (() => {
          const preview = document.querySelector('img[src^="blob:"], img[src^="data:"], [data-test-id*="file-preview"], [data-testid*="attachment"], .file-preview, [aria-label*="Remove"], [aria-label*="Удалить"]');
          const spinner = document.querySelector('[role="progressbar"], .loading-spinner, mat-spinner');
          return Boolean(preview) && !Boolean(spinner);
        })();
        """
        try await Task.sleep(nanoseconds: 650_000_000)
        for _ in 0..<steps {
            try Task.checkCancellation()
            if ((try? await evalJS(wv, checkScript)) as? Bool) == true {
                return
            }
            try await Task.sleep(nanoseconds: 350_000_000)
        }
    }

    private func waitForInputReady(_ wv: WKWebView, selectors: [String], maxSeconds: Double) async throws -> (found: Bool, tag: String, diag: String) {
        let jsSels = Self.jsonLiteral(selectors)
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const sels = \(jsSels);
          const editor = findBestEditor(sels);
          if (editor) {
            return JSON.stringify({ found: true, tag: editor.tagName + (editor.id ? '#' + editor.id : ''), diag: location.pathname });
          }
          const pills = fastQueryAll('rich-textarea, input-area-v2, [data-placeholder], [placeholder], [aria-label*="Спросить"], [aria-label*="Ask"], [aria-label*="Введите"]');
          for (const p of pills) {
            const r = p.getBoundingClientRect();
            if (r.width > 40 && r.height > 16) {
              simulateRealClick(p);
              break;
            }
          }
          return JSON.stringify({ found: false, tag: '', diag: location.pathname + ' · ' + (document.title || '').slice(0, 30) });
        })();
        """
        let steps = Int(maxSeconds / 0.45)
        var lastDiag = ""
        for _ in 0..<steps {
            try Task.checkCancellation()
            if let jsonStr = (try? await evalJS(wv, script)) as? String,
               let data = jsonStr.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let found = (obj["found"] as? Bool) ?? false
                let tag = (obj["tag"] as? String) ?? ""
                lastDiag = (obj["diag"] as? String) ?? ""
                if found {
                    return (true, tag, lastDiag)
                }
            }
            try await Task.sleep(nanoseconds: 450_000_000)
        }
        return (false, "", lastDiag)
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
          simulateRealClick(btn);
          setTimeout(() => {
            const items = fastQueryAll('[role="menuitem"], [role="option"], [role="menuitemradio"], .mat-mdc-menu-item, [role="menu"] button');
            for (const it of items) {
              const txt = (it.innerText || '').trim().toLowerCase();
              if (txt && parts.some(p => txt.includes(p))) {
                simulateRealClick(it);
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

    // Layer 1a: Strictly Range-scoped native insertText (works natively in Quill/ProseMirror/React!) + readback verification
    private func insertTextAndVerify(_ wv: WKWebView, prompt: String, inputSelectors: [String]) async throws -> (ok: Bool, detail: String) {
        let jsPrompt = Self.jsonLiteral(prompt)
        let jsInputs = Self.jsonLiteral(inputSelectors)
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const prompt = \(jsPrompt);
          const inSels = \(jsInputs);
          const el = findBestEditor(inSels);
          if (!el) return JSON.stringify({ ok: false, detail: 'no_editor' });

          simulateRealClick(el);
          el.focus();

          function readVal() {
            return (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT')
              ? (el.value || '').trim()
              : (el.innerText || el.textContent || '').replace(/[\\u200B\\u00A0]/g, ' ').trim();
          }

          const probe = prompt.trim().slice(0, Math.min(12, prompt.trim().length));

          if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
            // Reset React 18 _valueTracker so React always notices the change and enables Send!
            const tracker = el._valueTracker;
            if (tracker && typeof tracker.setValue === 'function') {
              tracker.setValue('__aether_prev__');
            }
            const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
            const setter = Object.getOwnPropertyDescriptor(proto, 'value')?.set;
            if (setter) setter.call(el, prompt); else el.value = prompt;
            el.dispatchEvent(new InputEvent('input', { bubbles: true, data: prompt, inputType: 'insertText' }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
          } else {
            // Strictly scope selection to INSIDE `el` (NEVER document-wide selectAll!)
            const sel = window.getSelection();
            if (sel) {
              const range = document.createRange();
              range.selectNodeContents(el);
              sel.removeAllRanges();
              sel.addRange(range);
            }
            // Native execCommand('insertText') fires real browser input events that Quill (Gemini) & ProseMirror (ChatGPT/Claude) natively accept!
            let usedExec = false;
            try {
              usedExec = document.execCommand('insertText', false, prompt);
            } catch (_) {}

            if (!usedExec || (probe.length > 0 && !readVal().includes(probe))) {
              // Fallback: clear only inside el + <p> nodes + input event
              el.innerHTML = '';
              for (const line of prompt.split('\\n')) {
                const p = document.createElement('p');
                p.textContent = line || '\\u200B';
                el.appendChild(p);
              }
              el.dispatchEvent(new InputEvent('beforeinput', { bubbles: true, cancelable: true, data: prompt, inputType: 'insertText' }));
              el.dispatchEvent(new InputEvent('input', { bubbles: true, data: prompt, inputType: 'insertText' }));
              el.dispatchEvent(new Event('change', { bubbles: true }));
            }
          }

          const after = readVal();
          const matched = probe.length === 0 || after.includes(probe);
          return JSON.stringify({
            ok: matched,
            detail: matched ? (el.tagName + ':' + after.length) : ('readback="' + after.slice(0, 24) + '"')
          });
        })();
        """
        guard let jsonStr = (try? await evalJS(wv, script)) as? String,
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (false, "js_parse_err")
        }
        return ((obj["ok"] as? Bool) ?? false, (obj["detail"] as? String) ?? "")
    }

    // Layer 1b: Awaited Send button click (polls until enabled!) + Enter fallback + submission check
    private func clickSendAndVerify(
        _ wv: WKWebView,
        inputSelectors: [String],
        sendSelectors: [String],
        stopSelectors: [String],
        beforeCount: Int,
        responseSelectors: [String]
    ) async throws -> (sent: Bool, detail: String) {
        let jsInputs = Self.jsonLiteral(inputSelectors)
        let jsSends = Self.jsonLiteral(sendSelectors)
        let jsStops = Self.jsonLiteral(stopSelectors)
        let jsResps = Self.jsonLiteral(responseSelectors)

        let clickScript = """
        (() => {
          \(Self.deepQueryHelperJS)
          const sendSels = \(jsSends);
          for (const s of sendSels) {
            const btns = fastQueryAll(s);
            for (const b of btns) {
              if (isButtonEnabled(b)) {
                simulateRealClick(b);
                return 'btn:' + s;
              }
            }
          }
          const allBtns = fastQueryAll('button, [role="button"]');
          for (const b of allBtns) {
            if (!isButtonEnabled(b)) continue;
            const r = b.getBoundingClientRect();
            const label = ((b.getAttribute('aria-label') || '') + ' ' + (b.getAttribute('mattooltip') || '') + ' ' + (b.getAttribute('data-testid') || '') + ' ' + (b.innerText || '')).toLowerCase();
            if (r.top > 200 && /send|отправ|submit|arrow_upward/i.test(label) && !/voice|голос|mic|микрофон|attach|прикреп|plus|добав/i.test(label)) {
              simulateRealClick(b);
              return 'heur:' + label.slice(0, 18).trim();
            }
          }
          return 'waiting';
        })();
        """

        let enterScript = """
        (() => {
          \(Self.deepQueryHelperJS)
          const el = findBestEditor(\(jsInputs));
          if (!el) return false;
          el.focus();
          const evInit = { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true };
          el.dispatchEvent(new KeyboardEvent('keydown', evInit));
          el.dispatchEvent(new KeyboardEvent('keypress', evInit));
          el.dispatchEvent(new KeyboardEvent('keyup', evInit));
          return true;
        })();
        """

        let verifySentScript = """
        (() => {
          \(Self.deepQueryHelperJS)
          const el = findBestEditor(\(jsInputs));
          const val = !el ? '' : (
            (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT')
              ? (el.value || '').trim()
              : (el.innerText || el.textContent || '').replace(/[\\u200B\\u00A0]/g, ' ').trim()
          );
          let hasStop = false;
          for (const s of \(jsStops)) {
            if (fastQueryAll(s).length > 0) { hasStop = true; break; }
          }
          let respCount = 0;
          for (const s of \(jsResps)) {
            const n = fastQueryAll(s);
            if (n.length > 0) { respCount = n.length; break; }
          }
          return JSON.stringify({ cleared: val.length === 0, hasStop, respCount });
        })();
        """

        var clickMethod = "none"
        // Poll up to 2.5s for Send button to become enabled and click it
        for _ in 0..<14 {
            try Task.checkCancellation()
            let res = ((try? await evalJS(wv, clickScript)) as? String) ?? "waiting"
            if res != "waiting" {
                clickMethod = res
                break
            }
            try await Task.sleep(nanoseconds: 180_000_000)
        }

        // Wait 450ms and verify submission; if editor still holds text and no network/stop, trigger Enter!
        try await Task.sleep(nanoseconds: 450_000_000)
        if activeStreamNetStarted {
            return (true, clickMethod)
        }

        if let jsonStr = (try? await evalJS(wv, verifySentScript)) as? String,
           let data = jsonStr.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let cleared = (obj["cleared"] as? Bool) ?? false
            let hasStop = (obj["hasStop"] as? Bool) ?? false
            let respCount = (obj["respCount"] as? Int) ?? 0
            if cleared || hasStop || respCount > beforeCount {
                return (true, clickMethod)
            }
        }

        // Fallback: fire Enter key + one more click attempt
        _ = try? await evalJS(wv, enterScript)
        try await Task.sleep(nanoseconds: 500_000_000)
        if activeStreamNetStarted {
            return (true, "enter")
        }
        if let jsonStr = (try? await evalJS(wv, verifySentScript)) as? String,
           let data = jsonStr.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let cleared = (obj["cleared"] as? Bool) ?? false
            let hasStop = (obj["hasStop"] as? Bool) ?? false
            let respCount = (obj["respCount"] as? Int) ?? 0
            if cleared || hasStop || respCount > beforeCount {
                return (true, clickMethod == "none" ? "enter" : "\(clickMethod)+enter")
            }
        }

        return (clickMethod != "none", clickMethod == "none" ? "send_disabled" : "\(clickMethod)?")
    }

    // Layer 3: Smart HTML -> Markdown converter (preserves headings, code fences, lists, tables, and KaTeX formulas!)
    private func readLatestResponseMarkdown(
        _ wv: WKWebView,
        responseSelectors: [String],
        stopSelectors: [String],
        beforeCount: Int,
        beforeLastText: String
    ) async throws -> (text: String, count: Int, isGenerating: Bool) {
        let jsResps = Self.jsonLiteral(responseSelectors)
        let jsStops = Self.jsonLiteral(stopSelectors)
        let jsBeforeLast = Self.jsonLiteral(beforeLastText)
        let script = """
        (() => {
          \(Self.deepQueryHelperJS)
          const rSels = \(jsResps);
          const sSels = \(jsStops);
          const beforeLast = \(jsBeforeLast);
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
          if (nodes.length > 0) {
            const last = nodes[nodes.length - 1];
            const md = nodeToMd(last).replace(/\\n{3,}/g, '\\n\\n').trim();
            const candidate = md || (last.innerText || last.textContent || '').trim();
            if (nodes.length > \(beforeCount) || (beforeLast.length > 0 && candidate !== beforeLast) || (\(beforeCount) === 0 && beforeLast.length === 0)) {
              text = candidate;
            }
          }
          return JSON.stringify({ text, count: nodes.length, isGen });
        })();
        """
        guard let jsonStr = try await evalJS(wv, script) as? String,
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ("", 0, false)
        }
        return (
            (obj["text"] as? String) ?? "",
            (obj["count"] as? Int) ?? 0,
            (obj["isGen"] as? Bool) ?? false
        )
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

// MARK: - Full-Alpha Background Host View (Placed behind opaque TabView so iOS WebKit NEVER suspends WKWebViews!)

struct AccountWebHostView: UIViewRepresentable {
    @ObservedObject var engine: AccountWebEngine

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        v.isUserInteractionEnabled = false
        v.alpha = 1.0
        v.backgroundColor = .black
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
