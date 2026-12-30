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
        lines.append("Ты можешь вызывать инструменты напрямую, выводя ровно один JSON-блок внутри тега <aether_tool>{...}</aether_tool> и ожидая результат. После результата ты можешь вызвать следующий инструмент или дать финальный ответ пользователю. Не выдумывай вывод команд — всегда запускай инструмент.")

        if let profile = sshStore.activeSSHProfile {
            lines.append("Активный SSH-сервер: \(profile.name) (\(profile.username)@\(profile.host):\(profile.port), workdir: \(profile.defaultWorkdir)).")
            lines.append("Доступные инструменты:")
            lines.append(#"1. {"tool":"ssh_exec","command":"<shell-команда>","workdir":"<опц. путь>"} — выполнить команду на SSH-сервере."#)
            lines.append(#"2. {"tool":"run_python","code":"<python3-код>","target":"ssh"} — запустить Python 3 на SSH-сервере (графики matplotlib.pyplot.show() и PNG в $AETHER_OUT_DIR автоматически попадут в чат). Для локального запуска на iPhone укажи "target":"local"."#)
            lines.append(#"3. {"tool":"ssh_read_file","path":"<путь>"} — прочитать текстовый файл на сервере."#)
            lines.append(#"4. {"tool":"ssh_write_file","path":"<путь>","content":"<текст файла>"} — создать или перезаписать файл на сервере."#)
            lines.append(#"5. {"tool":"ssh_fetch_file","path":"<путь>"} — прислать картинку/файл с сервера прямо в чат."#)
            if hasUserAttachment {
                let fname = attachmentFileName ?? "attachment.bin"
                lines.append(#"6. {"tool":"ssh_upload_attachment","remote_path":"/tmp/\#(fname)"} — загрузить прикреплённый пользователем файл («\#(fname)») на SSH-сервер для обработки."#)
            }
        } else if sshStore.isLocalPythonSelected {
            lines.append("Активная среда: Локальный Python 3 (Pyodide WebAssembly на iPhone, без SSH-сервера).")
            lines.append("Доступный инструмент:")
            lines.append(#"1. {"tool":"run_python","code":"<python3-код>","target":"local"} — выполнить Python-скрипт локально на iPhone (поддерживаются стандартная библиотека, numpy, sympy, matplotlib; plt.show() автоматически прикрепит график в чат)."#)
        }
        lines.append("Используй инструменты только когда действительно нужно выполнить код, расчёт, график или действие на сервере. На обычные текстовые вопросы отвечай сразу без <aether_tool>.")
        return lines.joined(separator: "\n")
    }

    /// Parses the first `<aether_tool>{...}</aether_tool>` block from assistant text and returns the call + cleaned prose.
    static func extractToolCall(from text: String) -> (call: ParsedAgentToolCall, proseBefore: String)? {
        guard let openRange = text.range(of: "<aether_tool>"),
              let closeRange = text.range(of: "</aether_tool>", range: openRange.upperBound..<text.endIndex) else {
            return nil
        }

        var jsonRaw = String(text[openRange.upperBound..<closeRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip accidental ```json fences inside <aether_tool>
        if jsonRaw.hasPrefix("```") {
            let lines = jsonRaw.components(separatedBy: "\n")
            if lines.count >= 2 {
                jsonRaw = lines.dropFirst().dropLast(lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true ? 1 : 0).joined(separator: "\n")
            }
        }

        guard let data = jsonRaw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tool = (obj["tool"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !tool.isEmpty else {
            return nil
        }

        let call = ParsedAgentToolCall(
            tool: tool,
            command: obj["command"] as? String,
            code: obj["code"] as? String,
            target: (obj["target"] as? String)?.lowercased(),
            path: obj["path"] as? String,
            content: obj["content"] as? String,
            workdir: obj["workdir"] as? String,
            remotePath: (obj["remote_path"] as? String) ?? (obj["path"] as? String)
        )

        var prose = text
        prose.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
        return (call, prose.trimmingCharacters(in: .whitespacesAndNewlines))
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
        stagedAttachmentBase64: String?
    ) async -> AgentExecResult {
        let activeProfile = sshStore.activeSSHProfile

        if call.tool == "run_python" {
            let code = call.code ?? ""
            guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return AgentExecResult(output: "Пустой Python-код.", exitCode: 1, durationMs: 0, generatedImages: [])
            }
            let useLocal = (call.target == "local") || (activeProfile == nil)
            if useLocal {
                return await LocalPyodideEngine.shared.runPython(code: code)
            } else if let profile = activeProfile {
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
                return try await SSHClientEngine.execCommand(profile: profile, store: sshStore, command: cmd, workdir: call.workdir)

            case "ssh_read_file":
                return try await SSHClientEngine.readFile(profile: profile, store: sshStore, path: call.path ?? "")

            case "ssh_write_file":
                return try await SSHClientEngine.writeFile(profile: profile, store: sshStore, path: call.path ?? "", content: call.content ?? "")

            case "ssh_fetch_file":
                return try await SSHClientEngine.fetchImageOrFile(profile: profile, store: sshStore, path: call.path ?? "")

            case "ssh_upload_attachment":
                guard let b64 = stagedAttachmentBase64, !b64.isEmpty else {
                    return AgentExecResult(output: "Нет прикреплённого файла или фото в текущем сообщении.", exitCode: 1, durationMs: 0, generatedImages: [])
                }
                let targetPath = call.remotePath ?? "/tmp/aether_upload.bin"
                return try await SSHClientEngine.uploadAttachment(profile: profile, store: sshStore, remotePath: targetPath, base64Data: b64)

            default:
                return AgentExecResult(output: "Неизвестный инструмент: \(call.tool)", exitCode: 1, durationMs: 0, generatedImages: [])
            }
        } catch {
            return AgentExecResult(output: "SSH ошибка: \(error.localizedDescription)", exitCode: 1, durationMs: 0, generatedImages: [])
        }
    }
}
