import Foundation
import UIKit

/// Fast, zero-dependency native iOS tools executed directly in Swift (~0-50 ms, no Pyodide/SSH wait):
/// - get_time: instant device date, time, weekday & timezone
/// - calc: safe recursive scientific math evaluator
/// - plot_chart: Retina PNG math function & bar/line chart renderer (~35 ms via CoreGraphics!)
/// - web_search: autonomous live web search via WebSearchService
/// - fetch_url: fetches & cleans HTML/JSON web pages
/// - http_request: general REST/HTTP API caller
/// - clipboard_read / clipboard_write: iPhone UIPasteboard integration
/// - open_url: opens URLs / app deep links on iPhone
enum NativeAgentTools {

    // MARK: - 1. Device Time (0 ms)

    static func currentTimeSummary() -> String {
        let now = Date()
        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.timeZone = TimeZone.current
        df.dateFormat = "yyyy-MM-dd HH:mm:ss (EEEE)"
        let localStr = df.string(from: now)

        let utcDf = DateFormatter()
        utcDf.locale = Locale(identifier: "en_US_POSIX")
        utcDf.timeZone = TimeZone(secondsFromGMT: 0)
        utcDf.dateFormat = "yyyy-MM-dd HH:mm:ss 'UTC'"
        let utcStr = utcDf.string(from: now)

        let tz = TimeZone.current
        let offsetHours = Double(tz.secondsFromGMT(for: now)) / 3600.0
        let sign = offsetHours >= 0 ? "+" : ""
        let offsetStr = offsetHours.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "UTC%@%.0f", sign, offsetHours)
            : String(format: "UTC%@%.1f", sign, offsetHours)

        return "Локальное время: \(localStr)\nЧасовой пояс: \(tz.identifier) (\(offsetStr))\nUTC: \(utcStr)\nUnix: \(Int(now.timeIntervalSince1970))"
    }

    static func compactContextDateStamp() -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.timeZone = TimeZone.current
        df.dateFormat = "yyyy-MM-dd HH:mm (EEEE, ZZZZZ)"
        return df.string(from: Date())
    }

    static func getTime() -> AgentExecResult {
        AgentExecResult(output: currentTimeSummary(), exitCode: 0, durationMs: 1, generatedImages: [])
    }

    // MARK: - 2. Safe Scientific Math Evaluator (0 ms, never crashes!)

    struct MathParser {
        private let chars: [Character]
        private var pos: Int = 0
        private let xValue: Double

        init(_ expr: String, x: Double = 0) {
            let cleaned = expr
                .replacingOccurrences(of: "−", with: "-")
                .replacingOccurrences(of: "×", with: "*")
                .replacingOccurrences(of: "÷", with: "/")
                .replacingOccurrences(of: "**", with: "^")
                .replacingOccurrences(of: "π", with: "pi")
            self.chars = Array(cleaned)
            self.xValue = x
        }

        mutating func evaluate() -> Double? {
            skipSpaces()
            guard let val = parseAddSub() else { return nil }
            skipSpaces()
            return pos == chars.count ? val : nil
        }

        private mutating func skipSpaces() {
            while pos < chars.count && chars[pos].isWhitespace { pos += 1 }
        }

        private mutating func peek() -> Character? {
            skipSpaces()
            return pos < chars.count ? chars[pos] : nil
        }

        private mutating func parseAddSub() -> Double? {
            guard var left = parseMulDiv() else { return nil }
            while let ch = peek(), ch == "+" || ch == "-" {
                pos += 1
                guard let right = parseMulDiv() else { return nil }
                left = (ch == "+") ? (left + right) : (left - right)
            }
            return left
        }

        private mutating func parseMulDiv() -> Double? {
            guard var left = parsePower() else { return nil }
            while let ch = peek() {
                if ch == "*" || ch == "/" || ch == "%" {
                    pos += 1
                    guard let right = parsePower() else { return nil }
                    if ch == "*" { left *= right }
                    else if ch == "/" { left = right == 0 ? Double.nan : (left / right) }
                    else { left = left.truncatingRemainder(dividingBy: right) }
                } else if ch == "(" || ch.isLetter {
                    // Implicit multiplication like 2x, 2pi, 3sin(x), (x+1)(x-1)
                    guard let right = parsePower() else { return nil }
                    left *= right
                } else {
                    break
                }
            }
            return left
        }

        private mutating func parsePower() -> Double? {
            guard let base = parseUnary() else { return nil }
            if peek() == "^" {
                pos += 1
                guard let exp = parsePower() else { return nil }
                return pow(base, exp)
            }
            return base
        }

        private mutating func parseUnary() -> Double? {
            if let ch = peek() {
                if ch == "+" {
                    pos += 1
                    return parseUnary()
                }
                if ch == "-" {
                    pos += 1
                    guard let v = parseUnary() else { return nil }
                    return -v
                }
            }
            return parsePrimary()
        }

        private mutating func parsePrimary() -> Double? {
            guard let ch = peek() else { return nil }
            if ch == "(" {
                pos += 1
                guard let val = parseAddSub(), peek() == ")" else { return nil }
                pos += 1
                return val
            }
            if ch.isNumber || ch == "." {
                let start = pos
                var hasDot = false
                while pos < chars.count {
                    let c = chars[pos]
                    if c.isNumber {
                        pos += 1
                    } else if c == "." && !hasDot {
                        hasDot = true
                        pos += 1
                    } else if (c == "e" || c == "E") && pos > start {
                        pos += 1
                        if pos < chars.count && (chars[pos] == "+" || chars[pos] == "-") {
                            pos += 1
                        }
                    } else {
                        break
                    }
                }
                let numStr = String(chars[start..<pos])
                return Double(numStr)
            }
            if ch.isLetter || ch == "_" {
                let start = pos
                while pos < chars.count && (chars[pos].isLetter || chars[pos].isNumber || chars[pos] == "_") {
                    pos += 1
                }
                let ident = String(chars[start..<pos]).lowercased()
                if peek() == "(" {
                    pos += 1
                    guard let arg = parseAddSub() else { return nil }
                    var secondArg: Double? = nil
                    if peek() == "," {
                        pos += 1
                        secondArg = parseAddSub()
                    }
                    guard peek() == ")" else { return nil }
                    pos += 1
                    return applyFunction(ident, arg, secondArg)
                }
                switch ident {
                case "x", "t": return xValue
                case "pi": return Double.pi
                case "e": return M_E
                case "tau": return Double.pi * 2.0
                default: return nil
                }
            }
            return nil
        }

        private func applyFunction(_ name: String, _ a: Double, _ b: Double?) -> Double? {
            switch name {
            case "sin": return sin(a)
            case "cos": return cos(a)
            case "tan", "tg": return tan(a)
            case "cot", "ctg": return 1.0 / tan(a)
            case "asin": return asin(a)
            case "acos": return acos(a)
            case "atan": return atan(a)
            case "sinh": return sinh(a)
            case "cosh": return cosh(a)
            case "tanh": return tanh(a)
            case "sqrt": return sqrt(a)
            case "cbrt": return cbrt(a)
            case "abs": return abs(a)
            case "ln": return log(a)
            case "log": return b != nil ? (log(a) / log(b!)) : log10(a)
            case "log10": return log10(a)
            case "log2": return log2(a)
            case "exp": return exp(a)
            case "floor": return floor(a)
            case "ceil": return ceil(a)
            case "round": return a.rounded()
            case "pow": return b != nil ? pow(a, b!) : nil
            case "min": return b != nil ? min(a, b!) : a
            case "max": return b != nil ? max(a, b!) : a
            case "deg": return a * 180.0 / Double.pi
            case "rad": return a * Double.pi / 180.0
            default: return nil
            }
        }
    }

    static func calc(expression: String) -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return AgentExecResult(output: "Пустое выражение.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        var parser = MathParser(trimmed)
        guard let result = parser.evaluate(), result.isFinite else {
            return AgentExecResult(output: "Не удалось вычислить «\(trimmed)». Используйте стандартный синтаксис (например: sin(pi/4)^2 + sqrt(16)).", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let formatted: String = {
            if abs(result.rounded() - result) < 1e-11 && abs(result) < 1e15 {
                return String(format: "%.0f", result.rounded())
            }
            return String(format: "%.10g", result)
        }()
        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        return AgentExecResult(output: "\(trimmed) = \(formatted)", exitCode: 0, durationMs: ms, generatedImages: [])
    }

    // MARK: - 3. Instant Native Retina Chart Renderer (~35 ms, Zero Python!)

    static func plotChart(
        title: String,
        expressions: [String],
        xMin: Double,
        xMax: Double,
        labels: [String],
        values: [Double],
        chartType: String
    ) -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let width: CGFloat = 1200
        let height: CGFloat = 720
        let padL: CGFloat = 88
        let padR: CGFloat = 46
        let padT: CGFloat = 82
        let padB: CGFloat = 76
        let plotRect = CGRect(x: padL, y: padT, width: width - padL - padR, height: height - padT - padB)

        let palette: [UIColor] = [
            UIColor(red: 0.16, green: 0.90, blue: 0.46, alpha: 1.0), // Matrix emerald
            UIColor(red: 0.24, green: 0.76, blue: 0.98, alpha: 1.0), // Cyan sky
            UIColor(red: 0.98, green: 0.80, blue: 0.24, alpha: 1.0), // Amber gold
            UIColor(red: 0.96, green: 0.44, blue: 0.72, alpha: 1.0), // Rose
            UIColor(red: 0.68, green: 0.56, blue: 0.98, alpha: 1.0)  // Violet
        ]

        let hasSeries = !values.isEmpty
        let hasExprs = !expressions.isEmpty
        guard hasSeries || hasExprs else {
            return AgentExecResult(output: "Укажите expressions (напр. [\"sin(x)\"]) или values для построения графика.", exitCode: 1, durationMs: 1, generatedImages: [])
        }

        // Precompute function curves if expression mode
        var sampledCurves: [(expr: String, points: [(Double, Double)])] = []
        var yMin = Double.infinity
        var yMax = -Double.infinity
        let actualXMin = min(xMin, xMax)
        let actualXMax = (abs(xMax - xMin) < 1e-9) ? (actualXMin + 10.0) : max(xMin, xMax)

        if hasExprs {
            let steps = 600
            for rawExpr in expressions {
                let expr = rawExpr
                    .replacingOccurrences(of: "y=", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: "y =", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: "f(x)=", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: "f(x) =", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                var pts: [(Double, Double)] = []
                for i in 0...steps {
                    let x = actualXMin + (actualXMax - actualXMin) * (Double(i) / Double(steps))
                    var p = MathParser(expr, x: x)
                    if let y = p.evaluate(), y.isFinite, abs(y) < 1e6 {
                        pts.append((x, y))
                        yMin = min(yMin, y)
                        yMax = max(yMax, y)
                    } else {
                        pts.append((x, Double.nan))
                    }
                }
                if pts.contains(where: { $0.1.isFinite }) {
                    sampledCurves.append((expr, pts))
                }
            }
            if sampledCurves.isEmpty {
                return AgentExecResult(output: "Не удалось распознать выражение графика: \(expressions.joined(separator: ", ")).", exitCode: 1, durationMs: 1, generatedImages: [])
            }
        } else {
            for v in values where v.isFinite {
                yMin = min(yMin, v)
                yMax = max(yMax, v)
            }
            if chartType == "bar" {
                yMin = min(0, yMin)
            }
        }

        if !yMin.isFinite || !yMax.isFinite {
            yMin = -1; yMax = 1
        }
        if abs(yMax - yMin) < 1e-9 {
            yMin -= 1; yMax += 1
        } else {
            let margin = (yMax - yMin) * 0.12
            yMin -= margin
            yMax += margin
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)

        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            // Deep Matrix Obsidian Canvas
            UIColor(red: 0.03, green: 0.045, blue: 0.035, alpha: 1.0).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: width, height: height))

            // Plot card area
            let cardPath = UIBezierPath(roundedRect: plotRect, cornerRadius: 12)
            UIColor(red: 0.05, green: 0.075, blue: 0.058, alpha: 1.0).setFill()
            cardPath.fill()
            UIColor(red: 0.18, green: 0.85, blue: 0.44, alpha: 0.22).setStroke()
            cardPath.lineWidth = 1.5
            cardPath.stroke()

            let labelFont = UIFont.monospacedSystemFont(ofSize: 18, weight: .medium)
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: labelFont,
                .foregroundColor: UIColor(red: 0.62, green: 0.74, blue: 0.66, alpha: 1.0)
            ]

            // Horizontal gridlines & Y ticks
            let yTicks = 6
            for i in 0...yTicks {
                let frac = CGFloat(i) / CGFloat(yTicks)
                let py = plotRect.maxY - frac * plotRect.height
                let yVal = yMin + Double(frac) * (yMax - yMin)
                cg.setStrokeColor(UIColor(red: 0.16, green: 0.72, blue: 0.38, alpha: 0.14).cgColor)
                cg.setLineWidth(1.0)
                cg.move(to: CGPoint(x: plotRect.minX, y: py))
                cg.addLine(to: CGPoint(x: plotRect.maxX, y: py))
                cg.strokePath()

                let tickStr = String(format: "%.3g", abs(yVal) < 1e-10 ? 0 : yVal) as NSString
                let sz = tickStr.size(withAttributes: labelAttrs)
                tickStr.draw(at: CGPoint(x: plotRect.minX - sz.width - 12, y: py - sz.height / 2), withAttributes: labelAttrs)
            }

            // Title
            let displayTitle = title.isEmpty ? (expressions.first ?? "График") : title
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 28, weight: .semibold),
                .foregroundColor: UIColor.white
            ]
            (displayTitle as NSString).draw(at: CGPoint(x: padL, y: 24), withAttributes: titleAttrs)

            if hasExprs {
                // Vertical gridlines & X ticks
                let xTicks = 8
                for i in 0...xTicks {
                    let frac = CGFloat(i) / CGFloat(xTicks)
                    let px = plotRect.minX + frac * plotRect.width
                    let xVal = actualXMin + Double(frac) * (actualXMax - actualXMin)
                    cg.setStrokeColor(UIColor(red: 0.16, green: 0.72, blue: 0.38, alpha: 0.14).cgColor)
                    cg.setLineWidth(1.0)
                    cg.move(to: CGPoint(x: px, y: plotRect.minY))
                    cg.addLine(to: CGPoint(x: px, y: plotRect.maxY))
                    cg.strokePath()

                    let tickStr = formatXTick(xVal) as NSString
                    let sz = tickStr.size(withAttributes: labelAttrs)
                    tickStr.draw(at: CGPoint(x: px - sz.width / 2, y: plotRect.maxY + 12), withAttributes: labelAttrs)
                }

                // Highlight X=0 and Y=0 axes if inside bounds
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.32).cgColor)
                cg.setLineWidth(1.6)
                if yMin <= 0 && yMax >= 0 {
                    let y0 = plotRect.maxY - CGFloat((0 - yMin) / (yMax - yMin)) * plotRect.height
                    cg.move(to: CGPoint(x: plotRect.minX, y: y0))
                    cg.addLine(to: CGPoint(x: plotRect.maxX, y: y0))
                    cg.strokePath()
                }
                if actualXMin <= 0 && actualXMax >= 0 {
                    let x0 = plotRect.minX + CGFloat((0 - actualXMin) / (actualXMax - actualXMin)) * plotRect.width
                    cg.move(to: CGPoint(x: x0, y: plotRect.minY))
                    cg.addLine(to: CGPoint(x: x0, y: plotRect.maxY))
                    cg.strokePath()
                }

                // Draw smooth antialiased function curves
                cg.saveGState()
                cg.clip(to: plotRect)
                for (cIdx, curve) in sampledCurves.enumerated() {
                    let color = palette[cIdx % palette.count]
                    let path = UIBezierPath()
                    var started = false
                    var prevPy: CGFloat = 0
                    for (x, y) in curve.points {
                        guard y.isFinite else {
                            started = false
                            continue
                        }
                        let px = plotRect.minX + CGFloat((x - actualXMin) / (actualXMax - actualXMin)) * plotRect.width
                        let py = plotRect.maxY - CGFloat((y - yMin) / (yMax - yMin)) * plotRect.height
                        if !started || abs(py - prevPy) > plotRect.height * 0.65 {
                            path.move(to: CGPoint(x: px, y: py))
                            started = true
                        } else {
                            path.addLine(to: CGPoint(x: px, y: py))
                        }
                        prevPy = py
                    }
                    // Subtle neon glow under curve
                    cg.saveGState()
                    cg.setShadow(offset: .zero, blur: 10, color: color.withAlphaComponent(0.55).cgColor)
                    color.setStroke()
                    path.lineWidth = 3.5
                    path.lineCapStyle = .round
                    path.lineJoinStyle = .round
                    path.stroke()
                    cg.restoreGState()
                }
                cg.restoreGState()

                // Legend (top right)
                var legendX = plotRect.maxX
                for (cIdx, curve) in sampledCurves.enumerated().reversed() {
                    let color = palette[cIdx % palette.count]
                    let legText = "y = \(curve.expr)" as NSString
                    let legAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.monospacedSystemFont(ofSize: 18, weight: .semibold),
                        .foregroundColor: color
                    ]
                    let sz = legText.size(withAttributes: legAttrs)
                    legendX -= sz.width + 24
                    legText.draw(at: CGPoint(x: legendX, y: 30), withAttributes: legAttrs)
                }
            } else {
                // Bar or Line series chart
                let n = values.count
                let slotW = plotRect.width / CGFloat(max(1, n))
                if chartType == "line" {
                    let path = UIBezierPath()
                    for i in 0..<n {
                        let px = plotRect.minX + slotW * (CGFloat(i) + 0.5)
                        let py = plotRect.maxY - CGFloat((values[i] - yMin) / (yMax - yMin)) * plotRect.height
                        if i == 0 { path.move(to: CGPoint(x: px, y: py)) }
                        else { path.addLine(to: CGPoint(x: px, y: py)) }
                    }
                    palette[0].setStroke()
                    path.lineWidth = 3.5
                    path.stroke()
                    for i in 0..<n {
                        let px = plotRect.minX + slotW * (CGFloat(i) + 0.5)
                        let py = plotRect.maxY - CGFloat((values[i] - yMin) / (yMax - yMin)) * plotRect.height
                        palette[0].setFill()
                        UIBezierPath(ovalIn: CGRect(x: px - 5.5, y: py - 5.5, width: 11, height: 11)).fill()
                    }
                } else {
                    let barW = min(64, slotW * 0.62)
                    let zeroY = plotRect.maxY - CGFloat((max(yMin, min(yMax, 0)) - yMin) / (yMax - yMin)) * plotRect.height
                    for i in 0..<n {
                        let px = plotRect.minX + slotW * (CGFloat(i) + 0.5) - barW / 2
                        let py = plotRect.maxY - CGFloat((values[i] - yMin) / (yMax - yMin)) * plotRect.height
                        let barRect = CGRect(x: px, y: min(py, zeroY), width: barW, height: max(3, abs(zeroY - py)))
                        let barPath = UIBezierPath(roundedRect: barRect, cornerRadius: 6)
                        palette[i % palette.count].setFill()
                        barPath.fill()
                    }
                }
                for i in 0..<n {
                    let lbl = (i < labels.count ? labels[i] : "\(i + 1)") as NSString
                    let px = plotRect.minX + slotW * (CGFloat(i) + 0.5)
                    let sz = lbl.size(withAttributes: labelAttrs)
                    lbl.draw(at: CGPoint(x: px - sz.width / 2, y: plotRect.maxY + 12), withAttributes: labelAttrs)
                }
            }
        }

        guard let pngData = image.pngData() else {
            return AgentExecResult(output: "Не удалось закодировать PNG-график.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let b64 = pngData.base64EncodedString()
        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        let desc = hasExprs ? expressions.joined(separator: ", ") : "\(values.count) знач."
        return AgentExecResult(
            output: "График построен мгновенно на iPhone (\(desc), \(ms) мс).",
            exitCode: 0,
            durationMs: ms,
            generatedImages: [b64]
        )
    }

    private static func formatXTick(_ v: Double) -> String {
        if abs(v) < 1e-9 { return "0" }
        let ratio = v / Double.pi
        let roundedHalf = (ratio * 2.0).rounded() / 2.0
        if abs(ratio - roundedHalf) < 0.03 && abs(roundedHalf) >= 0.5 && abs(roundedHalf) <= 8 {
            if roundedHalf == 1 { return "π" }
            if roundedHalf == -1 { return "-π" }
            if roundedHalf.truncatingRemainder(dividingBy: 1) == 0 {
                return String(format: "%.0fπ", roundedHalf)
            }
            return String(format: "%.1fπ", roundedHalf)
        }
        return String(format: "%.3g", v)
    }

    // MARK: - 4. Autonomous Web Search

    static func webSearch(query: String) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            return AgentExecResult(output: "Пустой поисковый запрос.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let hits = await WebSearchService.search(query: q, maxResults: 6)
        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        guard !hits.isEmpty else {
            return AgentExecResult(output: "Ничего не найдено по запросу «\(q)».", exitCode: 0, durationMs: ms, generatedImages: [])
        }
        let lines = hits.enumerated().map { idx, hit in
            "[\(idx + 1)] \(hit.title)\nURL: \(hit.url)\n\(hit.snippet)"
        }
        return AgentExecResult(output: lines.joined(separator: "\n\n"), exitCode: 0, durationMs: ms, generatedImages: [])
    }

    // MARK: - 5. Fetch & Clean Web Page / URL

    static func fetchURL(urlString: String) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        var normalized = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !normalized.lowercased().hasPrefix("http://") && !normalized.lowercased().hasPrefix("https://") {
            normalized = "https://" + normalized
        }
        guard let url = URL(string: normalized) else {
            return AgentExecResult(output: "Некорректный URL: \(urlString)", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 18
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 200
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            let raw = String(data: data.prefix(250_000), encoding: .utf8) ?? ""
            let cleaned = stripHTML(raw)
            let clipped = String(cleaned.prefix(12_000))
            return AgentExecResult(
                output: "HTTP \(code) · \(url.absoluteString)\n\n\(clipped)",
                exitCode: (200...399).contains(code) ? 0 : 1,
                durationMs: ms,
                generatedImages: []
            )
        } catch {
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            return AgentExecResult(output: "Ошибка загрузки URL: \(error.localizedDescription)", exitCode: 1, durationMs: ms, generatedImages: [])
        }
    }

    // MARK: - 6. Universal HTTP / REST API Request

    static func httpRequest(method: String, urlString: String, headers: [String: String], body: String?) async -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        var normalized = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !normalized.lowercased().hasPrefix("http://") && !normalized.lowercased().hasPrefix("https://") {
            normalized = "https://" + normalized
        }
        guard let url = URL(string: normalized) else {
            return AgentExecResult(output: "Некорректный URL: \(urlString)", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        var req = URLRequest(url: url)
        req.httpMethod = method.isEmpty ? "GET" : method.uppercased()
        req.timeoutInterval = 20
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let body = body, !body.isEmpty, req.httpMethod != "GET" {
            req.httpBody = body.data(using: .utf8)
            if req.value(forHTTPHeaderField: "Content-Type") == nil {
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 200
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            let raw = String(data: data.prefix(64_000), encoding: .utf8) ?? "(бинарные данные: \(data.count) байт)"
            let out = raw.lowercased().contains("<html") ? stripHTML(raw) : raw
            return AgentExecResult(
                output: "HTTP \(code) \(req.httpMethod ?? "GET") \(url.absoluteString)\n\n\(String(out.prefix(12_000)))",
                exitCode: (200...399).contains(code) ? 0 : 1,
                durationMs: ms,
                generatedImages: []
            )
        } catch {
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            return AgentExecResult(output: "HTTP ошибка: \(error.localizedDescription)", exitCode: 1, durationMs: ms, generatedImages: [])
        }
    }

    // MARK: - 7. iPhone Clipboard & Open URL

    static func readClipboard() async -> AgentExecResult {
        let text = await MainActor.run { UIPasteboard.general.string ?? "" }
        if text.isEmpty {
            return AgentExecResult(output: "Буфер обмена iPhone пуст.", exitCode: 0, durationMs: 1, generatedImages: [])
        }
        return AgentExecResult(output: String(text.prefix(12_000)), exitCode: 0, durationMs: 1, generatedImages: [])
    }

    static func writeClipboard(text: String) async -> AgentExecResult {
        await MainActor.run { UIPasteboard.general.string = text }
        return AgentExecResult(output: "Скопировано в буфер обмена iPhone (\(text.count) симв.).", exitCode: 0, durationMs: 1, generatedImages: [])
    }

    static func openURL(_ urlString: String) async -> AgentExecResult {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            return AgentExecResult(output: "Некорректная ссылка: \(urlString)", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let ok = await MainActor.run { () -> Bool in
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return true
        }
        return AgentExecResult(output: ok ? "Открыто: \(url.absoluteString)" : "Не удалось открыть ссылку.", exitCode: ok ? 0 : 1, durationMs: 5, generatedImages: [])
    }

    // MARK: - HTML Cleaner

    private static func stripHTML(_ html: String) -> String {
        var s = html
        let dropBlocks = [
            #"(?is)<script[^>]*>.*?</script>"#,
            #"(?is)<style[^>]*>.*?</style>"#,
            #"(?is)<noscript[^>]*>.*?</noscript>"#,
            #"(?is)<!--.*?-->"#
        ]
        for pat in dropBlocks {
            if let rx = try? NSRegularExpression(pattern: pat, options: []) {
                s = rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
            }
        }
        if let tagRx = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
            s = tagRx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        }
        s = s
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
        if let wsRx = try? NSRegularExpression(pattern: "[ \\t\\r\\n]+", options: []) {
            s = wsRx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
