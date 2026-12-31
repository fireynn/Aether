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

    var displayCommand: String {
        switch tool {
        case "ssh_exec": return command ?? ""
        case "run_python": return code ?? ""
        case "ssh_read_file": return "read \(path ?? "")"
        case "ssh_write_file": return "write \(path ?? "") (\(content?.count ?? 0) симв.)"
        case "ssh_fetch_file": return "fetch \(path ?? "")"
        case "ssh_upload_attachment": return "upload → \(remotePath ?? "")"
        default: return command ?? code ?? path ?? ""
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
        default: return tool
        }
    }
}

enum AgentToolEngine {
    /// Builds the compact agent-tool system prompt block so ANY LLM can call SSH & Python reliably.
    static func buildToolsSystemPrompt(
        sshStore: SSHProfileStore,
        hasUserAttachment: Bool,
        attachmentFileName: String?
    ) -> String {
        guard sshStore.isAgentToolsEnabled else { return "" }

        var lines: [String] = []
        lines.append("\n[АГЕНТ-ИНСТРУМЕНТЫ AETHER]")
        lines.append("Чтобы выполнить код или команду, выведи РОВНО ОДИН валидный JSON внутри тега <aether_tool>{...}</aether_tool> и сразу остановись, дождавшись результата. ЗАПРЕЩЕНО использовать DSML (<|DSML|...>), <tool_call> или другие XML-теги — только <aether_tool>{...}</aether_tool>. Не выдумывай вывод команд.")

        if let profile = sshStore.activeSSHProfile {
            lines.append("Активный SSH-сервер: \(profile.name) (\(profile.username)@\(profile.host):\(profile.port), workdir: \(profile.defaultWorkdir)).")
            lines.append("Инструменты:")
            lines.append(#"1. {"tool":"ssh_exec","command":"<shell-команда>","workdir":"<опц. путь>"} — выполнить команду на SSH-сервере."#)
            lines.append(#"2. {"tool":"run_python","code":"<python3-код>","target":"ssh"} — запустить Python 3 на SSH-сервере (графики matplotlib.pyplot.show() и PNG в $AETHER_OUT_DIR автоматически попадут в чат). Для локального запуска на iPhone укажи "target":"local"."#)
            lines.append(#"3. {"tool":"ssh_read_file","path":"<путь>"} — прочитать текстовый файл на сервере."#)
            lines.append(#"4. {"tool":"ssh_write_file","path":"<путь>","content":"<текст файла>"} — создать или перезаписать файл на сервере."#)
            lines.append(#"5. {"tool":"ssh_fetch_file","path":"<путь>"} — прислать картинку/файл с сервера прямо в чат."#)
            if hasUserAttachment {
                let fname = attachmentFileName ?? "attachment.bin"
                lines.append(#"6. {"tool":"ssh_upload_attachment","remote_path":"/tmp/\#(fname)"} — загрузить прикреплённый пользователем файл («\#(fname)») на SSH-сервер."#)
            }
            lines.append(#"Пример вызова: <aether_tool>{"tool":"run_python","code":"print(2+2)","target":"ssh"}</aether_tool>"#)
        } else if sshStore.isLocalPythonSelected {
            lines.append("Активная среда: Локальный Python 3 (Pyodide WebAssembly на iPhone, без SSH-сервера).")
            lines.append("Инструмент:")
            lines.append(#"1. {"tool":"run_python","code":"<python3-код>","target":"local"} — выполнить Python-скрипт локально на iPhone (поддерживаются стандартная библиотека, numpy, sympy, matplotlib; plt.show() автоматически прикрепит график в чат)."#)
            lines.append(#"Пример вызова: <aether_tool>{"tool":"run_python","code":"import math\nprint(math.sin(1))","target":"local"}</aether_tool>"#)
        }
        lines.append("Вызывай инструмент только когда реально нужен запуск кода, графика или команды. На обычные вопросы отвечай текстом без тегов.")
        return lines.joined(separator: "\n")
    }

    // MARK: - Live Streaming Markup Sanitizer (prevents partial "<aether_tool" or "< | DSML" leaks!)

    private static let partialTagPrefixes: [String] = [
        "<aether_tool>",
        "<tool_call>",
        "<function_call>",
        "< | DSML | calls>",
        "< | DSML | function_calls>",
        "< | DSML | invoke",
        "<|DSML|calls>",
        "<|DSML|function_calls>",
        "<|DSML|invoke",
        "<｜DSML｜calls>",
        "<｜DSML｜function_calls>",
        "<｜DSML｜invoke",
        "< ｜ DSML ｜ calls>",
        "< ｜ DSML ｜ function_calls>",
        "< ｜ DSML ｜ invoke"
    ]

    /// Removes complete tool-call blocks AND any unclosed/partial tool-tag prefix at the tail of streaming text.
    static func stripToolMarkup(from raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        var text = raw

        // 1. Remove complete blocks (<aether_tool>, <tool_call>, <function_call>, DeepSeek DSML)
        let completePatterns = [
            #"(?s)<aether_tool>.*?</aether_tool>"#,
            #"(?s)<tool_call>.*?</tool_call>"#,
            #"(?s)<function_call>.*?</function_call>"#,
            #"(?s)<\s*[|｜]\s*DSML\s*[|｜]\s*(?:function_)?calls\s*>.*?</\s*[|｜]\s*DSML\s*[|｜]\s*(?:function_)?calls\s*>"#,
            #"(?s)<\s*[|｜]\s*DSML\s*[|｜]\s*invoke\b.*?</\s*[|｜]\s*DSML\s*[|｜]\s*invoke\s*>"#
        ]
        for pat in completePatterns {
            if let rx = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) {
                text = rx.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
            }
        }

        // 2. Truncate from any unclosed opening tag to the end of the string (while streaming tool args)
        let unclosedPatterns = [
            #"(?s)<aether_tool\b.*$"#,
            #"(?s)<tool_call\b.*$"#,
            #"(?s)<function_call\b.*$"#,
            #"(?s)<\s*[|｜]\s*DSML\b.*$"#
        ]
        for pat in unclosedPatterns {
            if let rx = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) {
                text = rx.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
            }
        }

        // 3. Hold back any incomplete opening-tag prefix right at the tail (e.g. "<", "<aether", "<aether_tool", "< | D")
        if let lastLt = text.lastIndex(of: "<") {
            let tail = String(text[lastLt...])
            if tail.count <= 32 {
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

    // MARK: - Universal Tool Call Parser (Aether JSON + DeepSeek DSML + Generic <tool_call>)

    /// Parses the first tool invocation from assistant output, supporting:
    /// 1) `<aether_tool>{...}</aether_tool>`
    /// 2) DeepSeek native DSML (`< | DSML | calls> ... < | DSML | invoke name="..."> < | DSML | parameter name="...">...`)
    /// 3) `<tool_call>{...}</tool_call>` / `<function_call>{...}</function_call>`
    static func extractToolCall(from text: String) -> (call: ParsedAgentToolCall, proseBefore: String)? {
        // 1. Native <aether_tool>{...}</aether_tool>
        if let openRange = text.range(of: "<aether_tool>", options: .caseInsensitive),
           let closeRange = text.range(of: "</aether_tool>", options: .caseInsensitive, range: openRange.upperBound..<text.endIndex) {
            let inner = String(text[openRange.upperBound..<closeRange.lowerBound])
            if let call = parseJSONToolPayload(inner) {
                var prose = text
                prose.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
                return (call, stripToolMarkup(from: prose).trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        // 2. DeepSeek DSML format:
        // < | DSML | calls>
        // < | DSML | invoke name="run_python">
        // < | DSML | parameter name="code" string="true">...</ | DSML | parameter>
        // </ | DSML | invoke>
        // </ | DSML | calls>
        if let dsmlResult = extractDSMLToolCall(from: text) {
            return dsmlResult
        }

        // 3. Fallback <tool_call>{...}</tool_call> or <function_call>{...}</function_call>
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

        // Strip accidental ```json fences inside tag
        if jsonRaw.hasPrefix("```") {
            let lines = jsonRaw.components(separatedBy: "\n")
            if lines.count >= 2 {
                let dropTail = lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true ? 1 : 0
                jsonRaw = lines.dropFirst().dropLast(dropTail).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // Trim any stray text before '{' or after '}'
        if let firstBrace = jsonRaw.firstIndex(of: "{"),
           let lastBrace = jsonRaw.lastIndex(of: "}"),
           firstBrace < lastBrace {
            jsonRaw = String(jsonRaw[firstBrace...lastBrace])
        }

        if let data = jsonRaw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return buildCall(from: obj)
        }

        // Lenient fallback: escape raw unescaped newlines inside JSON strings (common LLM mistake)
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

    private static func buildCall(from obj: [String: Any]) -> ParsedAgentToolCall? {
        let rawTool = (obj["tool"] as? String)
            ?? (obj["name"] as? String)
            ?? (obj["function"] as? String)
            ?? ""
        let tool = rawTool.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !tool.isEmpty else { return nil }

        // Support nested "arguments" or "parameters" dictionary (standard <tool_call> format)
        let args = (obj["arguments"] as? [String: Any]) ?? (obj["parameters"] as? [String: Any]) ?? obj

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
                ?? (obj["path"] as? String)
        )
    }

    private static func extractDSMLToolCall(from text: String) -> (call: ParsedAgentToolCall, proseBefore: String)? {
        let invokePattern = #"(?s)<\s*[|｜]\s*DSML\s*[|｜]\s*invoke\s+name\s*=\s*"([^"]+)"[^>]*>(.*?)</\s*[|｜]\s*DSML\s*[|｜]\s*invoke\s*>"#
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

        var params: [String: String] = [:]
        let paramPattern = #"(?s)<\s*[|｜]\s*DSML\s*[|｜]\s*parameter\s+name\s*=\s*"([^"]+)"[^>]*>(.*?)</\s*[|｜]\s*DSML\s*[|｜]\s*parameter\s*>"#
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

        let call = ParsedAgentToolCall(
            tool: toolName,
            command: params["command"],
            code: params["code"],
            target: params["target"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            path: params["path"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            content: params["content"],
            workdir: params["workdir"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            remotePath: (params["remote_path"] ?? params["path"])?.trimmingCharacters(in: .whitespacesAndNewlines)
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
            case "ssh_read_file", "ssh_fetch_file":
                return false
            case "run_python":
                // Local sandboxed Python on iPhone is safe to auto-run; remote SSH Python asks in Smart mode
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

    /// Executes the parsed tool call against SSHClientEngine or LocalPyodideEngine.
    static func execute(
        call: ParsedAgentToolCall,
        sshStore: SSHProfileStore,
        stagedAttachmentBase64: String?,
        onStatus: ((String) -> Void)? = nil
    ) async -> AgentExecResult {
        let activeProfile = sshStore.activeSSHProfile

        if call.tool == "run_python" {
            let code = call.code ?? ""
            guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return AgentExecResult(output: "Пустой Python-код.", exitCode: 1, durationMs: 0, generatedImages: [])
            }
            let useLocal = (call.target == "local") || (activeProfile == nil)
            if useLocal {
                return await LocalPyodideEngine.shared.runPython(code: code, onStatus: onStatus)
            } else if let profile = activeProfile {
                onStatus?("Выполняю Python на \(profile.name)…")
                do {
                    return try await SSHClientEngine.runRemotePython(profile: profile, store: sshStore, code: code, workdir: call.workdir)
                } catch {
                    return AgentExecResult(output: "SSH ошибка: \(error.localizedDescription)", exitCode: 1, durationMs: 0, generatedImages: [])
                }
            }
        }

        guard let profile = activeProfile else {
            return AgentExecResult(
                output: "SSH-сервер не выбран. Добавьте сервер в Настройках → SSH-серверы или выберите «Локальный Python».",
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
