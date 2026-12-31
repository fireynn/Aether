import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit
import UserNotifications
import Vision
import WebKit

/// 11 high-impact native iOS tools that let ANY AI model handle almost any user request:
/// - create_pdf (real A4 PDF via WKWebView.createPDF -> Share/Open card in chat)
/// - create_file (CSV, TXT, HTML, JSON, code -> Share/Open card in chat)
/// - render_artifact (interactive HTML/CSS/JS mini-app/game/slides inside chat)
/// - generate_image (auto-delegates to best connected image model from any text chat)
/// - get_weather (Open-Meteo zero-key live weather & 3-day forecast)
/// - convert_currency (live fiat + crypto exchange rates)
/// - youtube_transcript (extracts video title & captions/transcript for instant summaries)
/// - generate_qr (offline CoreImage crisp PNG QR code)
/// - ocr_image (offline Apple Vision text recognition in RU + EN)
/// - schedule_notification (local iOS timer/reminder push notification)
/// - run_shortcut (launches user Apple Shortcuts automation)
enum SuperAgentTools {

    // MARK: - Files Directory Helper

    private static func filesDirectory() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("AetherFiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func sanitizeFileName(_ raw: String, defaultExt: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var clean = trimmed.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        var name = String(clean).trimmingCharacters(in: CharacterSet(charactersIn: "._"))
        if name.isEmpty {
            let stamp = Int(Date().timeIntervalSince1970)
            name = "aether_\(stamp).\(defaultExt)"
        }
        if !name.contains(".") {
            name += ".\(defaultExt)"
        }
        return name
    }

    // MARK: - 1. Real A4 PDF Generator (WKWebView.createPDF)

    @MainActor
    private final class OffscreenPDFRenderer: NSObject, WKNavigationDelegate {
        private var webView: WKWebView?
        private var continuation: CheckedContinuation<Data?, Never>?

        func renderPDF(html: String) async -> Data? {
            let config = WKWebViewConfiguration()
            let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 595, height: 842), configuration: config)
            wv.navigationDelegate = self
            wv.alpha = 0.01
            wv.isUserInteractionEnabled = false
            self.webView = wv

            if let win = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow }) {
                win.addSubview(wv)
            }

            let data: Data? = await withCheckedContinuation { cont in
                self.continuation = cont
                wv.loadHTMLString(html, baseURL: nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 12.0) { [weak self] in
                    self?.finish(with: nil)
                }
            }
            wv.removeFromSuperview()
            self.webView = nil
            return data
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Brief settle for CSS layout & fonts before capturing PDF
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                guard let self = self, self.continuation != nil else { return }
                let pdfConfig = WKPDFConfiguration()
                pdfConfig.rect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // Standard A4 portrait
                webView.createPDF(configuration: pdfConfig) { [weak self] result in
                    switch result {
                    case .success(let pdfData):
                        self?.finish(with: pdfData)
                    case .failure:
                        self?.finish(with: nil)
                    }
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            finish(with: nil)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            finish(with: nil)
        }

        private func finish(with data: Data?) {
            guard let cont = continuation else { return }
            continuation = nil
            cont.resume(returning: data)
        }
    }

    @MainActor
    private static func renderHTMLToPDF(_ html: String) async -> Data? {
        let renderer = OffscreenPDFRenderer()
        return await renderer.renderPDF(html: html)
    }

    static func createPDF(title: String, htmlBody: String, filename: String?) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let rawBody = htmlBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawBody.isEmpty else {
            return AgentExecResult(output: "Пустое содержимое для PDF.", exitCode: 1, durationMs: 1, generatedImages: [])
        }

        let low = rawBody.lowercased()
        let fullHTML: String
        if low.contains("<html") || low.contains("<!doctype") {
            fullHTML = rawBody
        } else {
            let safeTitle = title.isEmpty ? "Документ Aether" : title
            fullHTML = """
            <!DOCTYPE html>
            <html lang="ru">
            <head>
              <meta charset="utf-8" />
              <style>
                @page { size: A4; margin: 18mm 16mm; }
                * { box-sizing: border-box; }
                body {
                  font-family: -apple-system, BlinkMacSystemFont, "Helvetica Neue", Arial, sans-serif;
                  font-size: 11.5pt;
                  line-height: 1.5;
                  color: #111827;
                  margin: 0;
                  padding: 24px 28px;
                  background: #ffffff;
                }
                h1 { font-size: 20pt; color: #065f46; border-bottom: 2.5px solid #10b981; padding-bottom: 8px; margin-top: 0; }
                h2 { font-size: 14.5pt; color: #047857; margin-top: 18px; }
                h3 { font-size: 12pt; color: #1f2937; margin-top: 14px; }
                table { width: 100%; border-collapse: collapse; margin: 12px 0; font-size: 10.5pt; }
                th, td { border: 1px solid #d1d5db; padding: 7px 9px; text-align: left; }
                th { background: #ecfdf5; color: #065f46; font-weight: 600; }
                code, pre { font-family: Menlo, monospace; background: #f3f4f6; border-radius: 5px; }
                code { padding: 1px 4px; font-size: 10pt; }
                pre { padding: 10px 12px; overflow-x: auto; font-size: 9.5pt; }
                .box, blockquote { background: #f0fdf4; border-left: 4px solid #10b981; padding: 10px 14px; margin: 10px 0; border-radius: 4px; }
              </style>
            </head>
            <body>
              \(rawBody.contains("<h1") ? "" : "<h1>\(safeTitle)</h1>")
              \(rawBody)
            </body>
            </html>
            """
        }

        let pdfData = await renderHTMLToPDF(fullHTML)

        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        guard let data = pdfData, !data.isEmpty else {
            return AgentExecResult(output: "Не удалось отрендерить PDF-документ.", exitCode: 1, durationMs: ms, generatedImages: [])
        }

        let baseName = (filename?.isEmpty == false ? filename! : (title.isEmpty ? "document" : title))
        var cleanName = sanitizeFileName(baseName, defaultExt: "pdf")
        if !cleanName.lowercased().hasSuffix(".pdf") { cleanName += ".pdf" }
        let uniqueName = "\(Int(Date().timeIntervalSince1970))_\(cleanName)"
        let url = filesDirectory().appendingPathComponent(uniqueName)
        do {
            try data.write(to: url, options: .atomic)
            let genFile = AgentGeneratedFile(
                fileName: cleanName,
                relativePath: "AetherFiles/\(uniqueName)",
                mimeType: "application/pdf",
                sizeBytes: data.count
            )
            return AgentExecResult(
                output: "PDF создан и прикреплён в чат: \(cleanName) (\(genFile.formattedSize), \(ms) мс).",
                exitCode: 0,
                durationMs: ms,
                generatedImages: [],
                generatedFiles: [genFile]
            )
        } catch {
            return AgentExecResult(output: "Ошибка сохранения PDF: \(error.localizedDescription)", exitCode: 1, durationMs: ms, generatedImages: [])
        }
    }

    // MARK: - 2. Create Any File (CSV, TXT, HTML, JSON, Python, Swift)

    static func createFile(filename: String, content: String) -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let cleanName = sanitizeFileName(filename, defaultExt: "txt")
        guard let data = content.data(using: .utf8) else {
            return AgentExecResult(output: "Не удалось закодировать файл в UTF-8.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let uniqueName = "\(Int(Date().timeIntervalSince1970))_\(cleanName)"
        let url = filesDirectory().appendingPathComponent(uniqueName)
        let ext = (cleanName as NSString).pathExtension.lowercased()
        let mime: String = {
            switch ext {
            case "csv": return "text/csv"
            case "html", "htm": return "text/html"
            case "json": return "application/json"
            case "md": return "text/markdown"
            case "py": return "text/x-python"
            default: return "text/plain"
            }
        }()
        do {
            try data.write(to: url, options: .atomic)
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            let genFile = AgentGeneratedFile(
                fileName: cleanName,
                relativePath: "AetherFiles/\(uniqueName)",
                mimeType: mime,
                sizeBytes: data.count
            )
            return AgentExecResult(
                output: "Файл создан и прикреплён в чат: \(cleanName) (\(genFile.formattedSize)).",
                exitCode: 0,
                durationMs: ms,
                generatedImages: [],
                generatedFiles: [genFile]
            )
        } catch {
            return AgentExecResult(output: "Ошибка создания файла: \(error.localizedDescription)", exitCode: 1, durationMs: 1, generatedImages: [])
        }
    }

    // MARK: - 3. Interactive HTML/JS Mini-App Artifact

    static func renderArtifact(title: String, html: String) -> AgentExecResult {
        let clean = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            return AgentExecResult(output: "Пустой HTML для интерактивного виджета.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let safeTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Интерактивный виджет" : title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artifact = AgentHTMLArtifact(title: safeTitle, html: clean)
        return AgentExecResult(
            output: "Интерактивный виджет «\(safeTitle)» готов — пользователь может запустить его прямо в чате.",
            exitCode: 0,
            durationMs: 1,
            generatedImages: [],
            generatedArtifacts: [artifact]
        )
    }

    // MARK: - 4. Auto Image Generation from ANY Text Model (with multi-model 404 fallback!)

    static func generateImage(
        prompt: String,
        router: ProviderRouter?,
        modelsByProvider: [AetherProvider: [AetherModelInfo]],
        netHealth: NetworkHealthMonitor? = nil,
        autoRouter: AutoRouterConfig? = nil,
        onStatus: ((String) -> Void)? = nil
    ) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else {
            return AgentExecResult(output: "Пустой промпт для генерации изображения.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        guard let router = router else {
            return AgentExecResult(output: "API-роутер недоступен.", exitCode: 1, durationMs: 1, generatedImages: [])
        }

        // Build prioritized candidate list across ALL ready providers, skipping known-unavailable (404) models
        let defaultPriority: [AetherProvider] = [.sub2api, .sub2api2, .sub2api3, .cloudcompute, .openrouter, .gemini, .custom, .custom2]
        var orderedProviders: [AetherProvider] = []
        if let customOrder = autoRouter?.providerPriority {
            for raw in customOrder {
                if let p = AetherProvider(rawValue: raw), router.isReady(p), !orderedProviders.contains(p) {
                    orderedProviders.append(p)
                }
            }
        }
        for p in defaultPriority where router.isReady(p) && !orderedProviders.contains(p) {
            orderedProviders.append(p)
        }
        for p in AetherProvider.allCases where router.isReady(p) && !orderedProviders.contains(p) {
            orderedProviders.append(p)
        }

        let excludedSet = Set(autoRouter?.excludedModels ?? [])
        let probesSnapshot = await MainActor.run { netHealth?.modelProbes ?? [:] }

        struct ImgCandidate {
            let provider: AetherProvider
            let modelId: String
            let score: Int
        }

        var scored: [ImgCandidate] = []
        var seen = Set<String>()

        // 1. User's pinned imageGen model first (if configured & ready)
        if let pinnedKey = autoRouter?.taskPinnedModels[AutoTaskKind.imageGen.rawValue],
           let (pinP, pinM) = AutoRouterConfig.splitModelKey(pinnedKey),
           router.isReady(pinP),
           probesSnapshot[pinnedKey]?.isUnavailable != true {
            seen.insert(pinnedKey)
            scored.append(ImgCandidate(provider: pinP, modelId: pinM, score: 1000))
        }

        // 2. All other working image-generation models across ready providers
        for (pIdx, p) in orderedProviders.enumerated() {
            let list = (modelsByProvider[p]?.isEmpty == false ? modelsByProvider[p]! : router.fallbackModels(for: p))
            for m in list where m.isImageGeneration {
                let key = "\(p.rawValue)::\(m.id)"
                if seen.contains(key) || excludedSet.contains(key) { continue }
                if probesSnapshot[key]?.isUnavailable == true { continue }
                seen.insert(key)

                let low = m.id.lowercased()
                var sc = max(0, 120 - pIdx * 12)
                if probesSnapshot[key]?.ok == true { sc += 40 }
                if low.contains("nano-banana") || low.contains("nanobanana") { sc += 60 }
                else if low.contains("gpt-image") || low.contains("imagen-4") || low.contains("imagen-3") { sc += 50 }
                else if low.contains("gemini") && low.contains("image") { sc += 45 }
                else if low.contains("flux") { sc += 35 }
                scored.append(ImgCandidate(provider: p, modelId: m.id, score: sc))
            }
        }

        let candidates = scored.sorted { $0.score > $1.score }.prefix(5)
        guard !candidates.isEmpty else {
            return AgentExecResult(
                output: "Среди подключённых API не найдена рабочая модель генерации изображений (Nano Banana / Flux / GPT-Image / Imagen). Подключите sub2api или другой API с image-моделями.",
                exitCode: 1,
                durationMs: 1,
                generatedImages: []
            )
        }

        var errors: [String] = []
        for (idx, cand) in candidates.enumerated() {
            let shortName = cand.modelId.split(separator: "/").last.map(String.init) ?? cand.modelId
            onStatus?(idx == 0 ? "Рисую (\(shortName))…" : "Резерв: рисую (\(shortName))…")
            var collectedImages: [String] = []
            do {
                let wire = [WireChatMessage(role: "user", content: cleanPrompt, images: nil)]
                _ = try await router.streamCompletion(
                    providerRaw: cand.provider.rawValue,
                    model: cand.modelId,
                    systemPrompt: nil,
                    messages: wire,
                    temperature: nil,
                    reasoningEffort: nil,
                    enableWebSearch: false,
                    maxTokens: nil
                ) { ev in
                    if case .image(let b64, _) = ev.kind, !b64.isEmpty {
                        collectedImages.append(b64)
                    }
                }
                let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
                if !collectedImages.isEmpty {
                    return AgentExecResult(
                        output: "Изображение сгенерировано через \(cand.provider.displayName) (\(cand.modelId)) за \(ms) мс и прикреплено в чат.",
                        exitCode: 0,
                        durationMs: ms,
                        generatedImages: collectedImages
                    )
                }
                errors.append("\(cand.modelId): пустой ответ без картинки")
            } catch let rErr as RouterError {
                let msg = rErr.localizedDescription
                errors.append("\(cand.modelId): \(msg)")
                if case .httpStatus(let code, let detail) = rErr {
                    let low = detail.lowercased()
                    if code == 404 || code == 410 || low.contains("not found") || low.contains("does not exist") || low.contains("upstream request failed") {
                        netHealth?.markModelUnavailable(provider: cand.provider, modelId: cand.modelId, httpStatus: code, detail: "HTTP \(code)")
                    }
                }
            } catch {
                errors.append("\(cand.modelId): \(error.localizedDescription)")
            }
        }

        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        return AgentExecResult(
            output: "Не удалось сгенерировать картинку (проверено моделей: \(candidates.count)):\n• " + errors.joined(separator: "\n• "),
            exitCode: 1,
            durationMs: ms,
            generatedImages: []
        )
    }

    // MARK: - 5. Live Weather via Open-Meteo (Zero API Key!)

    static func getWeather(city: String) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let q = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty,
              let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let geoURL = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(enc)&count=1&language=ru&format=json") else {
            return AgentExecResult(output: "Укажите название города.", exitCode: 1, durationMs: 1, generatedImages: [])
        }

        do {
            let (geoData, _) = try await URLSession.shared.data(from: geoURL)
            guard let geoObj = try? JSONSerialization.jsonObject(with: geoData) as? [String: Any],
                  let results = geoObj["results"] as? [[String: Any]],
                  let place = results.first,
                  let lat = place["latitude"] as? Double,
                  let lon = place["longitude"] as? Double else {
                return AgentExecResult(output: "Город «\(q)» не найден.", exitCode: 1, durationMs: 100, generatedImages: [])
            }
            let placeName = [place["name"] as? String, place["country"] as? String].compactMap { $0 }.joined(separator: ", ")
            let wxURLStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=4"
            guard let wxURL = URL(string: wxURLStr) else {
                return AgentExecResult(output: "Некорректный URL прогноза.", exitCode: 1, durationMs: 100, generatedImages: [])
            }
            let (wxData, _) = try await URLSession.shared.data(from: wxURL)
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            guard let wxObj = try? JSONSerialization.jsonObject(with: wxData) as? [String: Any] else {
                return AgentExecResult(output: "Не удалось разобрать ответ погоды.", exitCode: 1, durationMs: ms, generatedImages: [])
            }

            var lines: [String] = ["Погода: \(placeName)"]
            if let cur = wxObj["current"] as? [String: Any] {
                let t = cur["temperature_2m"] as? Double ?? 0
                let feels = cur["apparent_temperature"] as? Double ?? t
                let hum = cur["relative_humidity_2m"] as? Double ?? 0
                let wind = cur["wind_speed_10m"] as? Double ?? 0
                let wcode = cur["weather_code"] as? Int ?? 0
                lines.append(String(format: "Сейчас: %.1f°C (ощущается %.1f°C), %@, влажность %.0f%%, ветер %.1f км/ч", t, feels, wmoDescription(wcode), hum, wind))
            }
            if let daily = wxObj["daily"] as? [String: Any],
               let dates = daily["time"] as? [String],
               let tMax = daily["temperature_2m_max"] as? [Double],
               let tMin = daily["temperature_2m_min"] as? [Double],
               let codes = daily["weather_code"] as? [Int] {
                let prec = daily["precipitation_probability_max"] as? [Int] ?? []
                lines.append("Прогноз:")
                let cnt = min(dates.count, min(tMax.count, min(tMin.count, codes.count)))
                for i in 0..<cnt {
                    let pStr = i < prec.count ? ", осадки \(prec[i])%" : ""
                    lines.append(String(format: "• %@: от %.0f° до %.0f°C, %@%@", dates[i], tMin[i], tMax[i], wmoDescription(codes[i]), pStr))
                }
            }
            return AgentExecResult(output: lines.joined(separator: "\n"), exitCode: 0, durationMs: ms, generatedImages: [])
        } catch {
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            return AgentExecResult(output: "Ошибка погоды: \(error.localizedDescription)", exitCode: 1, durationMs: ms, generatedImages: [])
        }
    }

    private static func wmoDescription(_ code: Int) -> String {
        switch code {
        case 0: return "ясно"
        case 1, 2: return "переменная облачность"
        case 3: return "пасмурно"
        case 45, 48: return "туман"
        case 51, 53, 55: return "морось"
        case 61, 63, 65: return "дождь"
        case 66, 67: return "ледяной дождь"
        case 71, 73, 75, 77: return "снег"
        case 80, 81, 82: return "ливень"
        case 85, 86: return "снегопад"
        case 95, 96, 99: return "гроза"
        default: return "облачно"
        }
    }

    // MARK: - 6. Live Currency & Crypto Converter

    private static let cryptoMap: [String: String] = [
        "BTC": "bitcoin",
        "ETH": "ethereum",
        "TON": "the-open-network",
        "SOL": "solana",
        "USDT": "tether",
        "USDC": "usd-coin",
        "BNB": "binancecoin",
        "XRP": "ripple",
        "DOGE": "dogecoin",
        "LTC": "litecoin"
    ]

    static func convertCurrency(amount: Double, from: String, to: String) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let src = from.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let dst = to.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !src.isEmpty, !dst.isEmpty else {
            return AgentExecResult(output: "Укажите валюты from и to (напр. USD → RUB или BTC → USD).", exitCode: 1, durationMs: 1, generatedImages: [])
        }

        // Handle Crypto via CoinGecko public API
        if let cgId = cryptoMap[src] {
            let vs = dst.lowercased()
            if let url = URL(string: "https://api.coingecko.com/api/v3/simple/price?ids=\(cgId)&vs_currencies=\(vs),usd"),
               let (data, _) = try? await URLSession.shared.data(from: url),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let coin = obj[cgId] as? [String: Any],
               let rate = coin[vs] as? Double {
                let converted = amount * rate
                let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
                return AgentExecResult(
                    output: String(format: "%.6g %@ = %.2f %@ (курс: 1 %@ = %.2f %@)", amount, src, converted, dst, src, rate, dst),
                    exitCode: 0,
                    durationMs: ms,
                    generatedImages: []
                )
            }
        }

        // Fiat via open.er-api.com (160+ world currencies, free, no API key)
        guard let url = URL(string: "https://open.er-api.com/v6/latest/\(src)") else {
            return AgentExecResult(output: "Некорректный код валюты: \(src)", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rates = obj["rates"] as? [String: Any],
                  let rate = (rates[dst] as? Double) ?? (rates[dst] as? NSNumber)?.doubleValue else {
                return AgentExecResult(output: "Не удалось найти курс \(src) → \(dst).", exitCode: 1, durationMs: ms, generatedImages: [])
            }
            let converted = amount * rate
            return AgentExecResult(
                output: String(format: "%.6g %@ = %.2f %@ (курс: 1 %@ = %.4f %@)", amount, src, converted, dst, src, rate, dst),
                exitCode: 0,
                durationMs: ms,
                generatedImages: []
            )
        } catch {
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            return AgentExecResult(output: "Ошибка конвертации: \(error.localizedDescription)", exitCode: 1, durationMs: ms, generatedImages: [])
        }
    }

    // MARK: - 7. YouTube Video Transcript Extractor

    static func youtubeTranscript(urlString: String) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        guard let videoId = extractYouTubeID(from: urlString) else {
            return AgentExecResult(output: "Не удалось извлечь ID видео YouTube из ссылки: \(urlString)", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        guard let watchURL = URL(string: "https://www.youtube.com/watch?v=\(videoId)&hl=ru") else {
            return AgentExecResult(output: "Некорректная ссылка YouTube.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        var req = URLRequest(url: watchURL)
        req.timeoutInterval = 18
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36", forHTTPHeaderField: "User-Agent")
        req.setValue("ru-RU,ru;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let html = String(data: data, encoding: .utf8) ?? ""

            var title = ""
            if let rx = try? NSRegularExpression(pattern: "(?is)<title>(.*?)</title>", options: []),
               let m = rx.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let r = Range(m.range(at: 1), in: html) {
                title = String(html[r]).replacingOccurrences(of: " - YouTube", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            }

            // Locate captionTracks JSON inside ytInitialPlayerResponse
            var captionURLStr: String? = nil
            if let rx = try? NSRegularExpression(pattern: #""captionTracks"\s*:\s*(\[[^\]]+\])"#, options: []),
               let m = rx.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let r = Range(m.range(at: 1), in: html) {
                let tracksRaw = String(html[r]).replacingOccurrences(of: "\\u0026", with: "&")
                if let tData = tracksRaw.data(using: .utf8),
                   let tracks = try? JSONSerialization.jsonObject(with: tData) as? [[String: Any]] {
                    let ruTrack = tracks.first(where: { (($0["languageCode"] as? String) ?? "").hasPrefix("ru") })
                    let enTrack = tracks.first(where: { (($0["languageCode"] as? String) ?? "").hasPrefix("en") })
                    captionURLStr = (ruTrack ?? enTrack ?? tracks.first)?["baseUrl"] as? String
                }
            }

            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            guard let capStr = captionURLStr, let capURL = URL(string: capStr) else {
                // Fallback: return video title + shortDescription if captions are disabled
                var desc = ""
                if let rx = try? NSRegularExpression(pattern: #""shortDescription"\s*:\s*"([^"]{1,2500})""#, options: []),
                   let m = rx.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                   let r = Range(m.range(at: 1), in: html) {
                    desc = String(html[r]).replacingOccurrences(of: "\\n", with: "\n")
                }
                return AgentExecResult(
                    output: "Видео: \(title.isEmpty ? videoId : title)\nСубтитры отключены автором или недоступны без VPN.\nОписание:\n\(desc)",
                    exitCode: 0,
                    durationMs: ms,
                    generatedImages: []
                )
            }

            let (xmlData, _) = try await URLSession.shared.data(from: capURL)
            let xml = String(data: xmlData, encoding: .utf8) ?? ""
            var segments: [String] = []
            if let rx = try? NSRegularExpression(pattern: "(?is)<text[^>]*>(.*?)</text>", options: []) {
                for m in rx.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)) {
                    if let r = Range(m.range(at: 1), in: xml) {
                        let s = String(xml[r])
                            .replacingOccurrences(of: "&amp;", with: "&")
                            .replacingOccurrences(of: "&#39;", with: "'")
                            .replacingOccurrences(of: "&quot;", with: "\"")
                            .replacingOccurrences(of: "\n", with: " ")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !s.isEmpty { segments.append(s) }
                    }
                }
            }
            let fullText = segments.joined(separator: " ")
            let clipped = String(fullText.prefix(14_000))
            let totalMs = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            return AgentExecResult(
                output: "YouTube: \(title.isEmpty ? videoId : title)\nСубтитры (\(fullText.count) симв.):\n\n\(clipped)",
                exitCode: 0,
                durationMs: totalMs,
                generatedImages: []
            )
        } catch {
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            return AgentExecResult(output: "Не удалось получить субтитры YouTube (возможно нужен VPN): \(error.localizedDescription)", exitCode: 1, durationMs: ms, generatedImages: [])
        }
    }

    private static func extractYouTubeID(from raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            #"(?:v=|youtu\.be/|shorts/|embed/)([A-Za-z0-9_-]{11})"#,
            #"^([A-Za-z0-9_-]{11})$"#
        ]
        for pat in patterns {
            if let rx = try? NSRegularExpression(pattern: pat, options: []),
               let m = rx.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
               let r = Range(m.range(at: 1), in: s) {
                return String(s[r])
            }
        }
        return nil
    }

    // MARK: - 8. Offline QR Code Generator (CoreImage)

    static func generateQR(text: String) -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let inputData = trimmed.data(using: .utf8) else {
            return AgentExecResult(output: "Пустой текст для QR-кода.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = inputData
        filter.correctionLevel = "M"
        guard let outputImg = filter.outputImage else {
            return AgentExecResult(output: "Не удалось сгенерировать QR-код.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let scaled = outputImg.transformed(by: CGAffineTransform(scaleX: 14, y: 14))
        let ciContext = CIContext()
        guard let cgImg = ciContext.createCGImage(scaled, from: scaled.extent) else {
            return AgentExecResult(output: "Ошибка рендера QR-кода.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let rawUI = UIImage(cgImage: cgImg)
        let pad: CGFloat = 36
        let outSize = CGSize(width: rawUI.size.width + pad * 2, height: rawUI.size.height + pad * 2)
        let renderer = UIGraphicsImageRenderer(size: outSize)
        let framed = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: outSize))
            rawUI.draw(in: CGRect(x: pad, y: pad, width: rawUI.size.width, height: rawUI.size.height))
        }
        guard let png = framed.pngData() else {
            return AgentExecResult(output: "Ошибка PNG кодирования QR.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        return AgentExecResult(
            output: "QR-код создан офлайн за \(ms) мс для: \(String(trimmed.prefix(120)))",
            exitCode: 0,
            durationMs: ms,
            generatedImages: [png.base64EncodedString()]
        )
    }

    // MARK: - 9. Offline OCR via Apple Vision (RU + EN)

    static func ocrImage(base64: String?) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        guard let b64 = base64, !b64.isEmpty,
              let data = Data(base64Encoded: b64),
              let uiImg = UIImage(data: data),
              let cgImg = uiImg.cgImage else {
            return AgentExecResult(output: "Нет прикреплённого фото в текущем сообщении для распознавания текста (OCR).", exitCode: 1, durationMs: 1, generatedImages: [])
        }

        let recognized: String = await withCheckedContinuation { cont in
            let request = VNRecognizeTextRequest { req, _ in
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                let lines = obs.compactMap { $0.topCandidates(1).first?.string }
                cont.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ru-RU", "en-US"]
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImg, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    cont.resume(returning: "")
                }
            }
        }

        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        if recognized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return AgentExecResult(output: "Текст на изображении не найден.", exitCode: 0, durationMs: ms, generatedImages: [])
        }
        return AgentExecResult(
            output: "Распознанный текст (Apple Vision, \(ms) мс):\n\n\(String(recognized.prefix(14_000)))",
            exitCode: 0,
            durationMs: ms,
            generatedImages: []
        )
    }

    // MARK: - 10. Local Notification / Timer Reminder on iPhone

    static func scheduleNotification(title: String, body: String, afterSeconds: Double) async -> AgentExecResult {
        let secs = max(5.0, min(afterSeconds, 86400.0 * 30.0))
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else {
                return AgentExecResult(output: "Разрешите уведомления для Aether в Настройках iOS.", exitCode: 1, durationMs: 10, generatedImages: [])
            }
            let content = UNMutableNotificationContent()
            content.title = title.isEmpty ? "Напоминание Aether" : title
            content.body = body.isEmpty ? title : body
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: secs, repeats: false)
            let req = UNNotificationRequest(identifier: "aether_notif_\(UUID().uuidString)", content: content, trigger: trigger)
            try await center.add(req)

            let fireDate = Date().addingTimeInterval(secs)
            let df = DateFormatter()
            df.locale = Locale(identifier: "ru_RU")
            df.dateFormat = "HH:mm:ss (dd.MM)"
            return AgentExecResult(
                output: "Уведомление поставлено на \(df.string(from: fireDate)): «\(content.title)»",
                exitCode: 0,
                durationMs: 10,
                generatedImages: []
            )
        } catch {
            return AgentExecResult(output: "Ошибка создания уведомления: \(error.localizedDescription)", exitCode: 1, durationMs: 10, generatedImages: [])
        }
    }

    // MARK: - 11. Run Apple Shortcut (shortcuts://run-shortcut)

    static func runShortcut(name: String, input: String?) async -> AgentExecResult {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty,
              let encName = cleanName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return AgentExecResult(output: "Укажите название Apple Команды.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        var urlStr = "shortcuts://run-shortcut?name=\(encName)"
        if let inp = input, !inp.isEmpty,
           let encInp = inp.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            urlStr += "&input=text&text=\(encInp)"
        }
        guard let url = URL(string: urlStr) else {
            return AgentExecResult(output: "Некорректная ссылка Команды.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        await MainActor.run {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        return AgentExecResult(output: "Запущена Команда Apple «\(cleanName)».", exitCode: 0, durationMs: 5, generatedImages: [])
    }
}
