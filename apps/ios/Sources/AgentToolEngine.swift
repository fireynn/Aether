import Foundation

enum AgentToolStatus: String, Codable {
    case pendingApproval
    case running
    case completed
    case denied
    case failed
}

struct AgentToolRecord: Codable, Identifiable {
    let id: String
    let toolName: String
    let targetLabel: String
    let summary: String
    let commandOrCode: String
    var output: String
    var exitCode: Int?
    var durationMs: Int?
    var status: AgentToolStatus

    init(
        id: String = UUID().uuidString,
        toolName: String,
        targetLabel: String,
        summary: String,
        commandOrCode: String,
        output: String = "",
        exitCode: Int? = nil,
        durationMs: Int? = nil,
        status: AgentToolStatus = .running
    ) {
        self.id = id
        self.toolName = toolName
        self.targetLabel = targetLabel
        self.summary = summary
        self.commandOrCode = commandOrCode
        self.output = output
        self.exitCode = exitCode
        self.durationMs = durationMs
        self.status = status
    }
}

struct ParsedAgentToolCall {
    let tool: String
    let command: String?
    let code: String?
    let target: String?
    let path: String?
    let content: String?
    let workdir: String?
    let remotePath: String?
    // Native & extended tool fields
    let query: String?
    let url: String?
    let method: String?
    let headers: [String: String]?
    let body: String?
    let expression: String?
    let expressions: [String]?
    let title: String?
    let xMin: Double?
    let xMax: Double?
    let labels: [String]?
    let values: [Double]?
    let chartType: String?
    let text: String?
    let fact: String?
    let pattern: String?
    // v7.4 Super-tools fields
    let filename: String?
    let html: String?
    let prompt: String?
    let city: String?
    let amount: Double?
    let fromCurrency: String?
    let toCurrency: String?
    let afterMinutes: Double?
    let afterSeconds: Double?
    let shortcutName: String?
    let input: String?

    var displayCommand: String {
        switch tool {
        case "ssh_exec": return command ?? ""
        case "run_python": return code ?? ""
        case "ssh_read_file": return "read \(path ?? "")"
        case "ssh_write_file": return "write \(path ?? "") (\(content?.count ?? 0) симв.)"
        case "ssh_fetch_file": return "fetch \(path ?? "")"
        case "ssh_upload_attachment": return "upload → \(remotePath ?? "")"
        case "ssh_list_dir": return "ls -la \(path ?? ".")"
        case "ssh_grep": return "grep '\(pattern ?? "")' \(path ?? ".")"
        case "get_time": return "Системное время устройства"
        case "calc": return expression ?? ""
        case "plot_chart":
            if let exprs = expressions, !exprs.isEmpty { return exprs.joined(separator: ", ") }
            if let expr = expression, !expr.isEmpty { return expr }
            return title ?? "График"
        case "web_search": return query ?? ""
        case "fetch_url": return url ?? ""
        case "http_request": return "\((method ?? "GET").uppercased()) \(url ?? "")"
        case "clipboard_read": return "Чтение буфера обмена"
        case "clipboard_write": return String((text ?? content ?? "").prefix(140))
        case "save_memory": return fact ?? text ?? content ?? ""
        case "open_url": return url ?? ""
        case "create_pdf": return filename ?? (title ?? "document.pdf")
        case "create_file": return "\(filename ?? "file.txt") (\((content ?? text ?? "").count) симв.)"
        case "render_artifact": return title ?? "Интерактивное приложение"
        case "generate_image": return String((prompt ?? text ?? "").prefix(140))
        case "get_weather": return city ?? query ?? ""
        case "convert_currency": return "\(amount ?? 1) \(fromCurrency ?? "USD") → \(toCurrency ?? "RUB")"
        case "youtube_transcript": return url ?? ""
        case "generate_qr": return String((text ?? url ?? "").prefix(120))
        case "ocr_image": return "Apple Vision OCR (RU + EN)"
        case "schedule_notification":
            let mins = afterMinutes ?? ((afterSeconds ?? 60) / 60.0)
            return "\(title ?? "Напоминание") (через \(String(format: "%.0f", max(1, mins))) мин)"
        case "run_shortcut": return shortcutName ?? title ?? ""
        default: return command ?? code ?? query ?? url ?? path ?? ""
        }
    }

    var shortTitle: String {
        switch tool {
        case "ssh_exec": return "SSH Команда"
        case "run_python": return (target == "local") ? "Python (iPhone)" : "Python"
        case "ssh_read_file": return "Чтение файла"
        case "ssh_write_file": return "Запись файла"
        case "ssh_fetch_file": return "Загрузка файла"
        case "ssh_upload_attachment": return "Отправка файла"
        case "ssh_list_dir": return "Список файлов"
        case "ssh_grep": return "Поиск по коду"
        case "get_time": return "Время"
        case "calc": return "Калькулятор"
        case "plot_chart": return "График (iPhone)"
        case "web_search": return "Поиск в сети"
        case "fetch_url": return "Чтение сайта"
        case "http_request": return "HTTP Запрос"
        case "clipboard_read": return "Буфер обмена"
        case "clipboard_write": return "Копировать в буфер"
        case "save_memory": return "Память Aether"
        case "open_url": return "Открыть ссылку"
        case "create_pdf": return "Генерация PDF"
        case "create_file": return "Создание файла"
        case "render_artifact": return "Интерактивный виджет"
        case "generate_image": return "Генерация картинки"
        case "get_weather": return "Погода"
        case "convert_currency": return "Курс валют"
        case "youtube_transcript": return "Субтитры YouTube"
        case "generate_qr": return "QR-код"
        case "ocr_image": return "OCR текста с фото"
        case "schedule_notification": return "Напоминание iPhone"
        case "run_shortcut": return "Команда Apple"
        default: return tool
        }
    }
}

enum AgentToolEngine {
    /// Builds a super-compact tool catalog so ANY LLM can fulfill practically any user request automatically.
    static func buildToolsSystemPrompt(
        modeId: String,
        sshStore: SSHProfileStore?,
        hasUserAttachment: Bool,
        attachmentFileName: String?
    ) -> String {
        if modeId == "chat" { return "" }

        var lines: [String] = []
        lines.append("\n[АГЕНТ-ИНСТРУМЕНТЫ AETHER]")
        if modeId == "code" {
            lines.append("Режим КОД: ты инженер-агент. Пиши чистый код, проверяй его запуском, создавай файлы/виджеты и работай с SSH.")
        } else {
            lines.append("Режим УНИВЕРСАЛЬНЫЙ: выбирай самый БЫСТРЫЙ и точный способ! Обычный вопрос → текст сразу; график → мгновенный plot_chart (0.05с); PDF/файл → create_pdf/create_file; картинка → generate_image; погода/валюта/YouTube → спец-инструмент; игра/калькулятор/презентация → render_artifact.")
        }
        lines.append("Вызов: выведи РОВНО ОДИН валидный JSON в <aether_tool>{...}</aether_tool> и остановись. ЗАПРЕЩЕНО использовать DSML (<|DSML|...>).")

        lines.append("Встроенные инструменты iPhone:")
        lines.append(#"- {"tool":"get_time"} | {"tool":"calc","expression":"..."} | {"tool":"plot_chart","title":"...","expressions":["sin(x)"],"x_min":-6.28,"x_max":6.28} (или "labels":[...],"values":[...],"chart_type":"bar"|"line")"#)
        lines.append(#"- {"tool":"create_pdf","title":"...","filename":"doc.pdf","html":"<h1>...</h1><p>...</p>"} — создаёт настоящий A4 PDF-файл в чат!"#)
        lines.append(#"- {"tool":"create_file","filename":"data.csv","content":"..."} — создаёт файл (.csv/.txt/.html/.py/.json) в чат."#)
        lines.append(#"- {"tool":"render_artifact","title":"...","html":"<!DOCTYPE html>..."} — интерактивное HTML/JS мини-приложение, игра или слайды прямо в чате."#)
        lines.append(#"- {"tool":"generate_image","prompt":"detailed English image prompt"} — сгенерировать картинку через подключённую image-модель."#)
        lines.append(#"- {"tool":"web_search","query":"..."} | {"tool":"fetch_url","url":"https://..."} | {"tool":"http_request","method":"GET","url":"...","body":"<опц.>"}"#)
        lines.append(#"- {"tool":"get_weather","city":"Москва"} | {"tool":"convert_currency","amount":100,"from":"USD","to":"RUB"} (фиат и крипта BTC/ETH/TON/USDT) | {"tool":"youtube_transcript","url":"https://youtu.be/..."}"#)
        lines.append(#"- {"tool":"generate_qr","text":"..."} | {"tool":"ocr_image"} (распознать текст с фото) | {"tool":"clipboard_read"} | {"tool":"clipboard_write","text":"..."}"#)
        lines.append(#"- {"tool":"save_memory","fact":"..."} | {"tool":"schedule_notification","title":"...","body":"...","after_minutes":10} | {"tool":"open_url","url":"..."} | {"tool":"run_shortcut","name":"...","input":"<опц.>"}"#)

        if let sshStore = sshStore, sshStore.isAgentToolsEnabled {
            if let profile = sshStore.activeSSHProfile {
                lines.append("SSH (\(profile.name), \(profile.username)@\(profile.host):\(profile.port), workdir: \(profile.defaultWorkdir)):")
                lines.append(#"- {"tool":"ssh_exec","command":"..."} | {"tool":"ssh_list_dir","path":"."} | {"tool":"ssh_grep","pattern":"...","path":"."} | {"tool":"ssh_read_file","path":"..."} | {"tool":"ssh_write_file","path":"...","content":"..."} | {"tool":"ssh_fetch_file","path":"..."} | {"tool":"run_python","code":"...","target":"ssh"}"#)
                if hasUserAttachment {
                    let fname = attachmentFileName ?? "attachment.bin"
                    lines.append(#"- {"tool":"ssh_upload_attachment","remote_path":"/tmp/\#(fname)"}"#)
                }
            } else if sshStore.isLocalPythonSelected {
                lines.append(#"Локальный Python (iPhone Pyodide): {"tool":"run_python","code":"...","target":"local"} — доступны numpy, pandas, bs4 (BeautifulSoup), lxml, sympy, matplotlib, pillow; для сети/парсинга БЕЗ CORS используй `await aether_http.get(url, headers={})` / `await aether_http.post(url, body=...)` / `await aether_http.render(url)` (JS-рендер страниц), НЕ используй urllib/ssl! Любые файлы, сохранённые в `/out/имя.csv` (или .json/.txt/.html/.png), автоматически прикрепятся карточками в чат."#)
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Live Streaming Markup Sanitizer

    private static let partialTagPrefixes: [String] = [
        "<aether_tool>",
        "<tool_call>",
        "<function_call>",
        "< | DSML | calls>",
        "< | | DSML | | calls>",
        "< | DSML | function_calls>",
        "< | | DSML | | function_calls>",
        "< | DSML | invoke",
        "< | | DSML | | invoke",
        "<|DSML|calls>",
        "<||DSML||calls>",
        "<|DSML|function_calls>",
        "<|DSML|invoke",
        "<||DSML||invoke",
        "<｜DSML｜calls>",
        "<｜DSML｜function_calls>",
        "<｜DSML｜invoke",
        "< ｜ DSML ｜ calls>",
        "< ｜ ｜ DSML ｜ ｜ calls>",
        "< ｜ DSML ｜ function_calls>",
        "< ｜ DSML ｜ invoke"
    ]

    static func stripToolMarkup(from raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        var text = raw

        let completePatterns = [
            #"(?s)<aether_tool>.*?</aether_tool>"#,
            #"(?s)<tool_call>.*?</tool_call>"#,
            #"(?s)<function_call>.*?</function_call>"#,
            #"(?s)<\s*[|｜\s]+DSML[|｜\s]+(?:function_)?calls\s*>.*?</\s*[|｜\s]+DSML[|｜\s]+(?:function_)?calls\s*>"#,
            #"(?s)<\s*[|｜\s]+DSML[|｜\s]+invoke\b.*?</\s*[|｜\s]+DSML[|｜\s]+invoke\s*>"#,
            #"(?s)</?\s*[|｜\s]+DSML[|｜\s]+(?:function_)?(?:calls|invoke|parameter)[^>]*>"#
        ]
        for pat in completePatterns {
            if let rx = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) {
                text = rx.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
            }
        }

        let unclosedPatterns = [
            #"(?s)<aether_tool\b.*$"#,
            #"(?s)<tool_call\b.*$"#,
            #"(?s)<function_call\b.*$"#,
            #"(?s)<\s*[|｜\s]+DSML\b.*$"#
        ]
        for pat in unclosedPatterns {
            if let rx = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) {
                text = rx.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
            }
        }

        if let lastLt = text.lastIndex(of: "<") {
            let tail = String(text[lastLt...])
            if tail.count <= 36 {
                let lowTail = tail.lowercased()
                let matchesPartial = partialTagPrefixes.contains { prefix in
                    prefix.lowercased().hasPrefix(lowTail)
                }
                if matchesPartial {
                    text = String(text[..<lastLt])
                }
            }
        }

        return text
    }

    // MARK: - Universal Tool Call Parser

    static func extractToolCall(from text: String) -> (call: ParsedAgentToolCall, proseBefore: String)? {
        if let openRange = text.range(of: "<aether_tool>", options: .caseInsensitive),
           let closeRange = text.range(of: "</aether_tool>", options: .caseInsensitive, range: openRange.upperBound..<text.endIndex) {
            let inner = String(text[openRange.upperBound..<closeRange.lowerBound])
            if let call = parseJSONToolPayload(inner) {
                var prose = text
                prose.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
                return (call, stripToolMarkup(from: prose).trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        if let dsmlResult = extractDSMLToolCall(from: text) {
            return dsmlResult
        }

        for tag in ["tool_call", "function_call"] {
            if let openRange = text.range(of: "<\(tag)>", options: .caseInsensitive),
               let closeRange = text.range(of: "</\(tag)>", options: .caseInsensitive, range: openRange.upperBound..<text.endIndex) {
                let inner = String(text[openRange.upperBound..<closeRange.lowerBound])
                if let call = parseJSONToolPayload(inner) {
                    var prose = text
                    prose.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
                    return (call, stripToolMarkup(from: prose).trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        }

        return nil
    }

    private static func parseJSONToolPayload(_ raw: String) -> ParsedAgentToolCall? {
        var jsonRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if jsonRaw.hasPrefix("```") {
            let lines = jsonRaw.components(separatedBy: "\n")
            if lines.count >= 2 {
                let dropTail = lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true ? 1 : 0
                jsonRaw = lines.dropFirst().dropLast(dropTail).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if let firstBrace = jsonRaw.firstIndex(of: "{"),
           let lastBrace = jsonRaw.lastIndex(of: "}"),
           firstBrace < lastBrace {
            jsonRaw = String(jsonRaw[firstBrace...lastBrace])
        }

        if let data = jsonRaw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return buildCall(from: obj)
        }

        let repaired = repairRawNewlinesInJSON(jsonRaw)
        if let data = repaired.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return buildCall(from: obj)
        }

        return nil
    }

    private static func repairRawNewlinesInJSON(_ input: String) -> String {
        var out = ""
        out.reserveCapacity(input.count + 32)
        var inString = false
        var escaped = false
        for ch in input {
            if inString {
                if escaped {
                    out.append(ch)
                    escaped = false
                } else if ch == "\\" {
                    out.append(ch)
                    escaped = true
                } else if ch == "\"" {
                    out.append(ch)
                    inString = false
                } else if ch == "\n" {
                    out.append("\\n")
                } else if ch == "\r" {
                    continue
                } else if ch == "\t" {
                    out.append("\\t")
                } else {
                    out.append(ch)
                }
            } else {
                if ch == "\"" { inString = true }
                out.append(ch)
            }
        }
        return out
    }

    private static func parseDoubleVal(_ v: Any?) -> Double? {
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func parseDoubleArray(_ v: Any?) -> [Double]? {
        guard let arr = v as? [Any] else { return nil }
        let nums = arr.compactMap { parseDoubleVal($0) }
        return nums.isEmpty ? nil : nums
    }

    private static func parseStringArray(_ v: Any?) -> [String]? {
        if let arr = v as? [String] { return arr }
        if let arr = v as? [Any] {
            let strs = arr.map { "\($0)" }
            return strs.isEmpty ? nil : strs
        }
        if let s = v as? String, !s.isEmpty { return [s] }
        return nil
    }

    private static func buildCall(from obj: [String: Any]) -> ParsedAgentToolCall? {
        let rawTool = (obj["tool"] as? String)
            ?? (obj["name"] as? String)
            ?? (obj["function"] as? String)
            ?? ""
        let tool = rawTool.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !tool.isEmpty else { return nil }

        let args = (obj["arguments"] as? [String: Any]) ?? (obj["parameters"] as? [String: Any]) ?? obj
        let headersRaw = (args["headers"] as? [String: Any]) ?? (obj["headers"] as? [String: Any])
        var headersDict: [String: String]? = nil
        if let hr = headersRaw {
            var tmp: [String: String] = [:]
            for (k, v) in hr { tmp[k] = "\(v)" }
            headersDict = tmp
        }

        let bodyVal: String? = {
            if let s = (args["body"] as? String) ?? (obj["body"] as? String) { return s }
            if let anyObj = args["body"] ?? obj["body"],
               JSONSerialization.isValidJSONObject(anyObj),
               let d = try? JSONSerialization.data(withJSONObject: anyObj),
               let s = String(data: d, encoding: .utf8) {
                return s
            }
            return nil
        }()

        return ParsedAgentToolCall(
            tool: tool,
            command: (args["command"] as? String) ?? (obj["command"] as? String),
            code: (args["code"] as? String) ?? (obj["code"] as? String),
            target: ((args["target"] as? String) ?? (obj["target"] as? String))?.lowercased(),
            path: (args["path"] as? String) ?? (obj["path"] as? String),
            content: (args["content"] as? String) ?? (obj["content"] as? String),
            workdir: (args["workdir"] as? String) ?? (obj["workdir"] as? String),
            remotePath: (args["remote_path"] as? String)
                ?? (obj["remote_path"] as? String)
                ?? (args["path"] as? String)
                ?? (obj["path"] as? String),
            query: (args["query"] as? String) ?? (obj["query"] as? String),
            url: (args["url"] as? String) ?? (obj["url"] as? String),
            method: (args["method"] as? String) ?? (obj["method"] as? String),
            headers: headersDict,
            body: bodyVal,
            expression: (args["expression"] as? String) ?? (obj["expression"] as? String),
            expressions: parseStringArray(args["expressions"] ?? obj["expressions"]),
            title: (args["title"] as? String) ?? (obj["title"] as? String),
            xMin: parseDoubleVal(args["x_min"] ?? obj["x_min"] ?? args["xmin"] ?? obj["xmin"]),
            xMax: parseDoubleVal(args["x_max"] ?? obj["x_max"] ?? args["xmax"] ?? obj["xmax"]),
            labels: parseStringArray(args["labels"] ?? obj["labels"]),
            values: parseDoubleArray(args["values"] ?? obj["values"]),
            chartType: ((args["chart_type"] as? String) ?? (obj["chart_type"] as? String))?.lowercased(),
            text: (args["text"] as? String) ?? (obj["text"] as? String),
            fact: (args["fact"] as? String) ?? (obj["fact"] as? String),
            pattern: (args["pattern"] as? String) ?? (obj["pattern"] as? String),
            filename: (args["filename"] as? String) ?? (obj["filename"] as? String) ?? (args["file_name"] as? String),
            html: (args["html"] as? String) ?? (obj["html"] as? String),
            prompt: (args["prompt"] as? String) ?? (obj["prompt"] as? String),
            city: (args["city"] as? String) ?? (obj["city"] as? String),
            amount: parseDoubleVal(args["amount"] ?? obj["amount"]),
            fromCurrency: (args["from"] as? String) ?? (obj["from"] as? String),
            toCurrency: (args["to"] as? String) ?? (obj["to"] as? String),
            afterMinutes: parseDoubleVal(args["after_minutes"] ?? obj["after_minutes"] ?? args["minutes"] ?? obj["minutes"]),
            afterSeconds: parseDoubleVal(args["after_seconds"] ?? obj["after_seconds"] ?? args["seconds"] ?? obj["seconds"]),
            shortcutName: (args["name"] as? String) ?? (args["shortcut"] as? String) ?? (obj["shortcut"] as? String),
            input: (args["input"] as? String) ?? (obj["input"] as? String)
        )
    }

    private static func extractDSMLToolCall(from text: String) -> (call: ParsedAgentToolCall, proseBefore: String)? {
        // Supports single pipe (< | DSML | invoke>), double pipe (< | | DSML | | invoke>),
        // fullwidth pipes (<｜DSML｜invoke>), AND hybrid DeepSeek JSON inside `invoke name="aether_tool">`!
        let invokePattern = #"(?s)<\s*[|｜\s]+DSML[|｜\s]+invoke\s+name\s*=\s*"([^"]+)"[^>]*>(.*?)</\s*[|｜\s]+DSML[|｜\s]+invoke\s*>"#
        guard let invokeRx = try? NSRegularExpression(pattern: invokePattern, options: [.caseInsensitive]) else {
            return nil
        }
        let fullNSRange = NSRange(text.startIndex..., in: text)
        guard let match = invokeRx.firstMatch(in: text, range: fullNSRange),
              match.numberOfRanges >= 3,
              let nameRange = Range(match.range(at: 1), in: text),
              let bodyRange = Range(match.range(at: 2), in: text) else {
            return nil
        }

        let toolName = String(text[nameRange]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !toolName.isEmpty else { return nil }
        let body = String(text[bodyRange])

        // Hybrid case seen on DeepSeek V4: `< | | DSML | | invoke name="aether_tool">{"tool":"create_file",...}</ | | DSML | | parameter></ | | DSML | | invoke>`
        if toolName == "aether_tool" || toolName == "tool_call" || toolName == "function_call" {
            let strippedBody = stripToolMarkup(from: body)
            if let jsonCall = parseJSONToolPayload(strippedBody) {
                let cleanedProse = stripToolMarkup(from: text).trimmingCharacters(in: .whitespacesAndNewlines)
                return (jsonCall, cleanedProse)
            }
        }

        var params: [String: String] = [:]
        let paramPattern = #"(?s)<\s*[|｜\s]+DSML[|｜\s]+parameter\s+name\s*=\s*"([^"]+)"[^>]*>(.*?)</\s*[|｜\s]+DSML[|｜\s]+parameter\s*>"#
        if let paramRx = try? NSRegularExpression(pattern: paramPattern, options: [.caseInsensitive]) {
            let bodyNSRange = NSRange(body.startIndex..., in: body)
            for pm in paramRx.matches(in: body, range: bodyNSRange) where pm.numberOfRanges >= 3 {
                if let kRange = Range(pm.range(at: 1), in: body),
                   let vRange = Range(pm.range(at: 2), in: body) {
                    let key = String(body[kRange]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let val = String(body[vRange])
                    params[key] = val
                }
            }
        }

        // If no `<parameter>` tags were found, check if the invoke body itself is raw JSON!
        if params.isEmpty {
            let strippedBody = stripToolMarkup(from: body)
            if let jsonCall = parseJSONToolPayload(strippedBody) {
                let cleanedProse = stripToolMarkup(from: text).trimmingCharacters(in: .whitespacesAndNewlines)
                return (jsonCall, cleanedProse)
            }
        }

        var exprs: [String]? = nil
        if let rawExprs = params["expressions"]?.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: rawExprs) as? [String] {
            exprs = parsed
        }
        var lbls: [String]? = nil
        if let rawLbls = params["labels"]?.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: rawLbls) as? [String] {
            lbls = parsed
        }
        var vals: [Double]? = nil
        if let rawVals = params["values"]?.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: rawVals) as? [Any] {
            vals = parsed.compactMap { parseDoubleVal($0) }
        }

        let call = ParsedAgentToolCall(
            tool: toolName,
            command: params["command"],
            code: params["code"],
            target: params["target"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            path: params["path"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            content: params["content"],
            workdir: params["workdir"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            remotePath: (params["remote_path"] ?? params["path"])?.trimmingCharacters(in: .whitespacesAndNewlines),
            query: params["query"],
            url: params["url"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            method: params["method"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            headers: nil,
            body: params["body"],
            expression: params["expression"],
            expressions: exprs,
            title: params["title"],
            xMin: parseDoubleVal(params["x_min"] ?? params["xmin"]),
            xMax: parseDoubleVal(params["x_max"] ?? params["xmax"]),
            labels: lbls,
            values: vals,
            chartType: params["chart_type"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            text: params["text"],
            fact: params["fact"],
            pattern: params["pattern"],
            filename: params["filename"] ?? params["file_name"],
            html: params["html"],
            prompt: params["prompt"],
            city: params["city"],
            amount: parseDoubleVal(params["amount"]),
            fromCurrency: params["from"],
            toCurrency: params["to"],
            afterMinutes: parseDoubleVal(params["after_minutes"] ?? params["minutes"]),
            afterSeconds: parseDoubleVal(params["after_seconds"] ?? params["seconds"]),
            shortcutName: params["name"] ?? params["shortcut"],
            input: params["input"]
        )

        let cleanedProse = stripToolMarkup(from: text).trimmingCharacters(in: .whitespacesAndNewlines)
        return (call, cleanedProse)
    }

    /// Evaluates whether a tool call requires explicit user confirmation under the chosen approval mode.
    static func requiresApproval(call: ParsedAgentToolCall, mode: AgentApprovalMode, hasSSH: Bool) -> Bool {
        switch mode {
        case .turbo:
            return false
        case .askAlways:
            return true
        case .smart:
            switch call.tool {
            case "get_time", "calc", "plot_chart", "web_search", "fetch_url",
                 "clipboard_read", "clipboard_write", "save_memory",
                 "create_pdf", "create_file", "render_artifact", "generate_image",
                 "get_weather", "convert_currency", "youtube_transcript",
                 "generate_qr", "ocr_image", "schedule_notification",
                 "ssh_read_file", "ssh_fetch_file", "ssh_list_dir", "ssh_grep":
                return false
            case "http_request":
                let m = (call.method ?? "GET").uppercased()
                return m != "GET" && m != "HEAD"
            case "open_url", "run_shortcut":
                return true
            case "run_python":
                let isLocal = (call.target == "local") || !hasSSH
                return !isLocal
            case "ssh_exec":
                return !SSHClientEngine.isReadOnlyCommand(call.command ?? "")
            case "ssh_write_file", "ssh_upload_attachment":
                return true
            default:
                return true
            }
        }
    }

    /// Executes the parsed tool call against NativeAgentTools, SuperAgentTools, SSHClientEngine, or LocalPyodideEngine.
    static func execute(
        call: ParsedAgentToolCall,
        sshStore: SSHProfileStore?,
        router: ProviderRouter? = nil,
        modelsByProvider: [AetherProvider: [AetherModelInfo]] = [:],
        netHealth: NetworkHealthMonitor? = nil,
        autoRouter: AutoRouterConfig? = nil,
        stagedAttachmentBase64: String?,
        stagedImageBase64: String? = nil,
        onSaveMemory: ((String) -> Void)? = nil,
        onStatus: ((String) -> Void)? = nil
    ) async -> AgentExecResult {
        // 1. Instant Native & Super iPhone Tools
        switch call.tool {
        case "get_time":
            return NativeAgentTools.getTime()

        case "calc":
            return NativeAgentTools.calc(expression: call.expression ?? call.code ?? "")

        case "plot_chart":
            onStatus?("Рисую график…")
            var exprList = call.expressions ?? []
            if exprList.isEmpty, let single = call.expression, !single.isEmpty {
                exprList = [single]
            }
            return NativeAgentTools.plotChart(
                title: call.title ?? "",
                expressions: exprList,
                xMin: call.xMin ?? (-2.0 * Double.pi),
                xMax: call.xMax ?? (2.0 * Double.pi),
                labels: call.labels ?? [],
                values: call.values ?? [],
                chartType: call.chartType ?? "bar"
            )

        case "create_pdf":
            onStatus?("Создаю PDF A4…")
            return await SuperAgentTools.createPDF(
                title: call.title ?? "",
                htmlBody: call.html ?? call.content ?? call.text ?? "",
                filename: call.filename
            )

        case "create_file":
            onStatus?("Создаю файл…")
            return SuperAgentTools.createFile(
                filename: call.filename ?? call.path ?? "aether_file.txt",
                content: call.content ?? call.html ?? call.text ?? ""
            )

        case "render_artifact":
            return SuperAgentTools.renderArtifact(
                title: call.title ?? "Интерактивное приложение",
                html: call.html ?? call.content ?? call.code ?? ""
            )

        case "generate_image":
            onStatus?("Генерирую изображение…")
            return await SuperAgentTools.generateImage(
                prompt: call.prompt ?? call.text ?? call.query ?? "",
                router: router,
                modelsByProvider: modelsByProvider,
                netHealth: netHealth,
                autoRouter: autoRouter,
                onStatus: onStatus
            )

        case "get_weather":
            onStatus?("Проверяю погоду…")
            return await SuperAgentTools.getWeather(city: call.city ?? call.query ?? "")

        case "convert_currency":
            onStatus?("Получаю курс…")
            return await SuperAgentTools.convertCurrency(
                amount: call.amount ?? 1.0,
                from: call.fromCurrency ?? "USD",
                to: call.toCurrency ?? "RUB"
            )

        case "youtube_transcript":
            onStatus?("Загружаю субтитры YouTube…")
            return await SuperAgentTools.youtubeTranscript(urlString: call.url ?? call.query ?? "")

        case "generate_qr":
            return SuperAgentTools.generateQR(text: call.text ?? call.url ?? call.content ?? "")

        case "ocr_image":
            onStatus?("Распознаю текст с фото…")
            return await SuperAgentTools.ocrImage(base64: stagedImageBase64 ?? stagedAttachmentBase64)

        case "schedule_notification":
            let secs: Double = {
                if let s = call.afterSeconds, s > 0 { return s }
                if let m = call.afterMinutes, m > 0 { return m * 60.0 }
                return 60.0
            }()
            return await SuperAgentTools.scheduleNotification(
                title: call.title ?? "Напоминание Aether",
                body: call.body ?? call.text ?? call.title ?? "",
                afterSeconds: secs
            )

        case "run_shortcut":
            return await SuperAgentTools.runShortcut(
                name: call.shortcutName ?? call.title ?? "",
                input: call.input ?? call.text
            )

        case "web_search":
            onStatus?("Ищу в интернете…")
            return await NativeAgentTools.webSearch(query: call.query ?? call.text ?? "")

        case "fetch_url":
            onStatus?("Читаю страницу…")
            return await NativeAgentTools.fetchURL(urlString: call.url ?? "")

        case "http_request":
            onStatus?("Выполняю HTTP-запрос…")
            return await NativeAgentTools.httpRequest(
                method: call.method ?? "GET",
                urlString: call.url ?? "",
                headers: call.headers ?? [:],
                body: call.body
            )

        case "clipboard_read":
            return await NativeAgentTools.readClipboard()

        case "clipboard_write":
            return await NativeAgentTools.writeClipboard(text: call.text ?? call.content ?? "")

        case "save_memory":
            let fact = (call.fact ?? call.text ?? call.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !fact.isEmpty else {
                return AgentExecResult(output: "Пустой факт для сохранения в память.", exitCode: 1, durationMs: 1, generatedImages: [])
            }
            await MainActor.run {
                onSaveMemory?(fact)
            }
            return AgentExecResult(output: "Сохранено в память Aether: «\(fact)»", exitCode: 0, durationMs: 1, generatedImages: [])

        case "open_url":
            return await NativeAgentTools.openURL(call.url ?? "")

        default:
            break
        }

        // 2. Python Execution (Local Pyodide WASM or Remote SSH)
        let activeProfile = sshStore?.activeSSHProfile
        if call.tool == "run_python" {
            let code = call.code ?? ""
            guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return AgentExecResult(output: "Пустой Python-код.", exitCode: 1, durationMs: 0, generatedImages: [])
            }
            let useLocal = (call.target == "local") || (activeProfile == nil)
            if useLocal {
                return await LocalPyodideEngine.shared.runPython(code: code, onStatus: onStatus)
            } else if let profile = activeProfile, let sshStore = sshStore {
                onStatus?("Выполняю Python на \(profile.name)…")
                do {
                    return try await SSHClientEngine.runRemotePython(profile: profile, store: sshStore, code: code, workdir: call.workdir)
                } catch {
                    return AgentExecResult(output: "SSH ошибка: \(error.localizedDescription)", exitCode: 1, durationMs: 0, generatedImages: [])
                }
            }
        }

        // 3. Remote SSH Tools
        guard let sshStore = sshStore, let profile = activeProfile else {
            return AgentExecResult(
                output: "SSH-сервер не выбран. Добавьте сервер в Настройках → Эксперим. → SSH-серверы.",
                exitCode: 1,
                durationMs: 0,
                generatedImages: []
            )
        }

        do {
            switch call.tool {
            case "ssh_exec":
                let cmd = call.command ?? ""
                guard !cmd.isEmpty else {
                    return AgentExecResult(output: "Пустая SSH-команда.", exitCode: 1, durationMs: 0, generatedImages: [])
                }
                onStatus?("Выполняю команду на \(profile.name)…")
                return try await SSHClientEngine.execCommand(profile: profile, store: sshStore, command: cmd, workdir: call.workdir)

            case "ssh_list_dir":
                onStatus?("Читаю каталог на \(profile.name)…")
                return try await SSHClientEngine.listDir(profile: profile, store: sshStore, path: call.path ?? ".")

            case "ssh_grep":
                onStatus?("Ищу по файлам на \(profile.name)…")
                return try await SSHClientEngine.grepFiles(profile: profile, store: sshStore, pattern: call.pattern ?? call.query ?? "", path: call.path ?? ".")

            case "ssh_read_file":
                onStatus?("Читаю файл с \(profile.name)…")
                return try await SSHClientEngine.readFile(profile: profile, store: sshStore, path: call.path ?? "")

            case "ssh_write_file":
                onStatus?("Записываю файл на \(profile.name)…")
                return try await SSHClientEngine.writeFile(profile: profile, store: sshStore, path: call.path ?? "", content: call.content ?? "")

            case "ssh_fetch_file":
                onStatus?("Загружаю файл с \(profile.name)…")
                return try await SSHClientEngine.fetchImageOrFile(profile: profile, store: sshStore, path: call.path ?? "")

            case "ssh_upload_attachment":
                guard let b64 = stagedAttachmentBase64, !b64.isEmpty else {
                    return AgentExecResult(output: "Нет прикреплённого файла или фото в текущем сообщении.", exitCode: 1, durationMs: 0, generatedImages: [])
                }
                let targetPath = call.remotePath ?? "/tmp/aether_upload.bin"
                onStatus?("Отправляю файл на \(profile.name)…")
                return try await SSHClientEngine.uploadAttachment(profile: profile, store: sshStore, remotePath: targetPath, base64Data: b64)

            default:
                return AgentExecResult(output: "Неизвестный инструмент: \(call.tool)", exitCode: 1, durationMs: 0, generatedImages: [])
            }
        } catch {
            return AgentExecResult(output: "SSH ошибка: \(error.localizedDescription)", exitCode: 1, durationMs: 0, generatedImages: [])
        }
    }
}
