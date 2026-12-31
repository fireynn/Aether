import Foundation
import Citadel
import Crypto
import NIO

struct AgentGeneratedFile: Codable, Identifiable, Hashable {
    let id: String
    let fileName: String
    let relativePath: String
    let mimeType: String
    let sizeBytes: Int

    init(
        id: String = UUID().uuidString,
        fileName: String,
        relativePath: String,
        mimeType: String,
        sizeBytes: Int
    ) {
        self.id = id
        self.fileName = fileName
        self.relativePath = relativePath
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
    }

    var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return docs.appendingPathComponent(relativePath)
    }

    var formattedSize: String {
        if sizeBytes >= 1_048_576 {
            return String(format: "%.1f МБ", Double(sizeBytes) / 1_048_576.0)
        }
        if sizeBytes >= 1024 {
            return String(format: "%.1f КБ", Double(sizeBytes) / 1024.0)
        }
        return "\(sizeBytes) Б"
    }
}

struct AgentHTMLArtifact: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let html: String

    init(id: String = UUID().uuidString, title: String, html: String) {
        self.id = id
        self.title = title
        self.html = html
    }
}

struct AgentExecResult {
    let output: String
    let exitCode: Int
    let durationMs: Int
    let generatedImages: [String]
    let generatedFiles: [AgentGeneratedFile]
    let generatedArtifacts: [AgentHTMLArtifact]

    init(
        output: String,
        exitCode: Int,
        durationMs: Int,
        generatedImages: [String],
        generatedFiles: [AgentGeneratedFile] = [],
        generatedArtifacts: [AgentHTMLArtifact] = []
    ) {
        self.output = output
        self.exitCode = exitCode
        self.durationMs = durationMs
        self.generatedImages = generatedImages
        self.generatedFiles = generatedFiles
        self.generatedArtifacts = generatedArtifacts
    }
}

enum SSHEngineError: LocalizedError {
    case missingHostOrUser
    case missingCredentials(String)
    case unsupportedKeyFormat(String)

    var errorDescription: String? {
        switch self {
        case .missingHostOrUser:
            return "Не указан хост или имя пользователя SSH."
        case .missingCredentials(let detail):
            return detail
        case .unsupportedKeyFormat(let detail):
            return "Не удалось разобрать SSH-ключ: \(detail)"
        }
    }
}

enum SSHClientEngine {
    private static let exitMarker = "__AETHER_EXIT__:"
    private static let imageBeginMarker = "__AETHER_IMG_BEGIN__"
    private static let imageEndMarker = "__AETHER_IMG_END__"

    // MARK: - Build Auth Method (Password / Ed25519 / RSA)

    private static func makeAuthMethod(profile: SSHProfile, store: SSHProfileStore) throws -> SSHAuthenticationMethod {
        let user = profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !profile.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !user.isEmpty else {
            throw SSHEngineError.missingHostOrUser
        }

        switch profile.authKind {
        case .password:
            let pw = store.password(for: profile.id)
            guard !pw.isEmpty else {
                throw SSHEngineError.missingCredentials("Не задан пароль для \(profile.subtitle).")
            }
            return .passwordBased(username: user, password: pw)

        case .privateKey:
            let rawKey = store.privateKey(for: profile.id).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawKey.isEmpty else {
                throw SSHEngineError.missingCredentials("Не вставлен приватный SSH-ключ для \(profile.subtitle).")
            }
            let pass = store.passphrase(for: profile.id)
            let passData: Data? = pass.isEmpty ? nil : Data(pass.utf8)

            // Try Ed25519 first, then RSA
            if let edKey = try? Curve25519.Signing.PrivateKey(sshEd25519: rawKey, decryptionKey: passData) {
                return .ed25519(username: user, privateKey: edKey)
            }
            if let rsaKey = try? Insecure.RSA.PrivateKey(sshRsa: rawKey, decryptionKey: passData) {
                return .rsa(username: user, privateKey: rsaKey)
            }
            throw SSHEngineError.unsupportedKeyFormat("Поддерживаются OpenSSH ключи Ed25519 и RSA (-----BEGIN OPENSSH PRIVATE KEY-----). Проверьте формат и passphrase.")
        }
    }

    private static func connectClient(profile: SSHProfile, store: SSHProfileStore) async throws -> SSHClient {
        let auth = try makeAuthMethod(profile: profile, store: store)
        return try await SSHClient.connect(
            host: profile.host,
            port: profile.port,
            authenticationMethod: auth,
            hostKeyValidator: .acceptAnything(),
            reconnect: .never,
            algorithms: .all,
            connectTimeout: .seconds(20)
        )
    }

    // MARK: - Test Connection

    static func testConnection(profile: SSHProfile, store: SSHProfileStore) async -> (ok: Bool, detail: String, latencyMs: Int) {
        let start = CFAbsoluteTimeGetCurrent()
        do {
            let client = try await connectClient(profile: profile, store: store)
            defer { Task { try? await client.close() } }
            let buf = try await client.executeCommand("uname -snm; python3 --version 2>&1 || python --version 2>&1 || true", maxResponseSize: 16_384)
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            let info = String(buffer: buf)
                .replacingOccurrences(of: "\r", with: "")
                .split(separator: "\n")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            return (true, info.isEmpty ? "Подключено" : info, ms)
        } catch {
            let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
            return (false, error.localizedDescription, ms)
        }
    }

    // MARK: - Execute Shell Command (safe base64 wrapper capturing stdout + stderr + exit code)

    static func execCommand(
        profile: SSHProfile,
        store: SSHProfileStore,
        command: String,
        workdir: String? = nil
    ) async throws -> AgentExecResult {
        let start = CFAbsoluteTimeGetCurrent()
        let client = try await connectClient(profile: profile, store: store)
        defer { Task { try? await client.close() } }

        let targetDir = (workdir?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? profile.defaultWorkdir
        let fullScript: String
        if targetDir.isEmpty || targetDir == "~" {
            fullScript = command
        } else {
            let escapedDir = targetDir.replacingOccurrences(of: "'", with: "'\\''")
            fullScript = "cd '\(escapedDir)' 2>/dev/null || true\n\(command)"
        }

        let b64 = Data(fullScript.utf8).base64EncodedString()
        let wrapper = "sh -c \"$(printf '%s' '\(b64)' | base64 -d)\" 2>&1; printf '\\n\(exitMarker)%d\\n' \"$?\""

        let rawBuf = try await client.executeCommand(wrapper, maxResponseSize: 6_000_000)
        let ms = max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded()))
        let parsed = parseWrappedOutput(String(buffer: rawBuf))
        return AgentExecResult(output: parsed.output, exitCode: parsed.exitCode, durationMs: ms, generatedImages: parsed.images)
    }

    // MARK: - Run Remote Python3 with Auto-Chart Capture (matplotlib / AETHER_OUT_DIR)

    static func runRemotePython(
        profile: SSHProfile,
        store: SSHProfileStore,
        code: String,
        workdir: String? = nil
    ) async throws -> AgentExecResult {
        let runId = UUID().uuidString.prefix(8)
        let outDir = "/tmp/aether_py_\(runId)"
        let scriptPath = "\(outDir)/main.py"

        let prelude = """
        import os, sys, glob
        os.environ["MPLBACKEND"] = "Agg"
        os.environ["AETHER_OUT_DIR"] = "\(outDir)"
        try:
            import matplotlib
            matplotlib.use("Agg")
            import matplotlib.pyplot as _plt
            _aether_fig_idx = [0]
            def _aether_show(*args, **kwargs):
                _aether_fig_idx[0] += 1
                _plt.savefig(os.path.join("\(outDir)", f"aether_plot_{_aether_fig_idx[0]}.png"), dpi=160, bbox_inches="tight")
                _plt.close("all")
            _plt.show = _aether_show
        except Exception:
            pass
        """

        let combinedPy = prelude + "\n" + code + "\n"
        let pyB64 = Data(combinedPy.utf8).base64EncodedString()

        let shellCmd = """
        mkdir -p '\(outDir)'
        printf '%s' '\(pyB64)' | base64 -d > '\(scriptPath)'
        if command -v python3 >/dev/null 2>&1; then
          python3 '\(scriptPath)'
        else
          python '\(scriptPath)'
        fi
        _PY_RC=$?
        for _f in '\(outDir)'/*.png '\(outDir)'/*.jpg '\(outDir)'/*.jpeg; do
          [ -f "$_f" ] || continue
          _sz=$(wc -c < "$_f" 2>/dev/null || echo 0)
          if [ "$_sz" -gt 0 ] && [ "$_sz" -lt 4500000 ]; then
            printf '\\n\(imageBeginMarker)\\n'
            base64 "$_f" | tr -d '\\r\\n'
            printf '\\n\(imageEndMarker)\\n'
          fi
        done
        rm -rf '\(outDir)'
        exit $_PY_RC
        """

        return try await execCommand(profile: profile, store: store, command: shellCmd, workdir: workdir)
    }

    // MARK: - Read / Write / Upload / Fetch Files over SSH

    static func readFile(profile: SSHProfile, store: SSHProfileStore, path: String) async throws -> AgentExecResult {
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        let cmd = "if [ -f '\(escaped)' ]; then head -c 65536 '\(escaped)'; else echo 'Файл не найден: \(escaped)'; exit 1; fi"
        return try await execCommand(profile: profile, store: store, command: cmd, workdir: profile.defaultWorkdir)
    }

    static func writeFile(profile: SSHProfile, store: SSHProfileStore, path: String, content: String) async throws -> AgentExecResult {
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        let b64 = Data(content.utf8).base64EncodedString()
        let cmd = """
        mkdir -p "$(dirname '\(escaped)')"
        printf '%s' '\(b64)' | base64 -d > '\(escaped)'
        echo "Записано: \(escaped) ($(wc -c < '\(escaped)') байт)"
        """
        return try await execCommand(profile: profile, store: store, command: cmd, workdir: profile.defaultWorkdir)
    }

    static func uploadAttachment(
        profile: SSHProfile,
        store: SSHProfileStore,
        remotePath: String,
        base64Data: String
    ) async throws -> AgentExecResult {
        let escaped = remotePath.replacingOccurrences(of: "'", with: "'\\''")
        let cleanB64 = base64Data.components(separatedBy: .whitespacesAndNewlines).joined()
        // Write via chunked python/printf to avoid ARG_MAX limits on large attachments
        let chunkSize = 32_000
        var lines: [String] = [
            "mkdir -p \"$(dirname '\(escaped)')\"",
            ": > '\(escaped).b64'"
        ]
        var idx = cleanB64.startIndex
        while idx < cleanB64.endIndex {
            let next = cleanB64.index(idx, offsetBy: chunkSize, limitedBy: cleanB64.endIndex) ?? cleanB64.endIndex
            let slice = String(cleanB64[idx..<next])
            lines.append("printf '%s' '\(slice)' >> '\(escaped).b64'")
            idx = next
        }
        lines.append("base64 -d '\(escaped).b64' > '\(escaped)' && rm -f '\(escaped).b64'")
        lines.append("echo \"Загружено на сервер: \(escaped) ($(wc -c < '\(escaped)') байт)\"")
        return try await execCommand(profile: profile, store: store, command: lines.joined(separator: "\n"), workdir: profile.defaultWorkdir)
    }

    static func fetchImageOrFile(profile: SSHProfile, store: SSHProfileStore, path: String) async throws -> AgentExecResult {
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        let low = path.lowercased()
        let isImg = low.hasSuffix(".png") || low.hasSuffix(".jpg") || low.hasSuffix(".jpeg") || low.hasSuffix(".webp")
        if isImg {
            let cmd = """
            if [ ! -f '\(escaped)' ]; then echo 'Файл не найден: \(escaped)'; exit 1; fi
            _sz=$(wc -c < '\(escaped)')
            if [ "$_sz" -gt 5000000 ]; then echo 'Изображение больше 5 МБ'; exit 1; fi
            printf '\(imageBeginMarker)\\n'
            base64 '\(escaped)' | tr -d '\\r\\n'
            printf '\\n\(imageEndMarker)\\n'
            echo "Изображение загружено в чат: \(escaped)"
            """
            return try await execCommand(profile: profile, store: store, command: cmd, workdir: profile.defaultWorkdir)
        } else {
            return try await readFile(profile: profile, store: store, path: path)
        }
    }

    static func listDir(profile: SSHProfile, store: SSHProfileStore, path: String) async throws -> AgentExecResult {
        let target = path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "." : path
        let escaped = target.replacingOccurrences(of: "'", with: "'\\''")
        let cmd = "ls -la '\(escaped)' 2>&1 | head -n 120"
        return try await execCommand(profile: profile, store: store, command: cmd, workdir: profile.defaultWorkdir)
    }

    static func grepFiles(profile: SSHProfile, store: SSHProfileStore, pattern: String, path: String) async throws -> AgentExecResult {
        let cleanPat = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPat.isEmpty else {
            return AgentExecResult(output: "Пустой шаблон поиска grep.", exitCode: 1, durationMs: 1, generatedImages: [])
        }
        let target = path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "." : path
        let escPat = cleanPat.replacingOccurrences(of: "'", with: "'\\''")
        let escPath = target.replacingOccurrences(of: "'", with: "'\\''")
        let cmd = "if command -v rg >/dev/null 2>&1; then rg -n --max-count 80 '\(escPat)' '\(escPath)' | head -n 120; else grep -rn --exclude-dir=.git --exclude-dir=node_modules '\(escPat)' '\(escPath)' | head -n 120; fi"
        return try await execCommand(profile: profile, store: store, command: cmd, workdir: profile.defaultWorkdir)
    }

    // MARK: - Output Parser

    private static func parseWrappedOutput(_ raw: String) -> (output: String, exitCode: Int, images: [String]) {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n")
        var exitCode = 0
        if let range = text.range(of: exitMarker, options: .backwards) {
            let after = String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if let code = Int(after.split(separator: "\n").first.map(String.init) ?? "") {
                exitCode = code
            }
            text = String(text[..<range.lowerBound])
        }

        var images: [String] = []
        while let bRange = text.range(of: imageBeginMarker),
              let eRange = text.range(of: imageEndMarker, range: bRange.upperBound..<text.endIndex) {
            let b64 = String(text[bRange.upperBound..<eRange.lowerBound])
                .components(separatedBy: .whitespacesAndNewlines)
                .joined()
            if !b64.isEmpty {
                images.append(b64)
            }
            text.removeSubrange(bRange.lowerBound..<eRange.upperBound)
        }

        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let truncated = cleanText.count > 16_000
            ? String(cleanText.prefix(16_000)) + "\n… [вывод обрезан до 16 КБ]"
            : cleanText
        return (truncated, exitCode, images)
    }

    // MARK: - Safety Classifier (for Smart Approval Mode)

    static func isReadOnlyCommand(_ command: String) -> Bool {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let dangerousOperators = [">", ">>", "| tee", ";", "&&", "||", "`", "$(", "rm ", "mv ", "cp ", "chmod", "chown", "sudo", "su ", "kill", "pkill", "reboot", "shutdown", "mkfs", "dd ", "apt ", "yum ", "dnf ", "pip ", "npm ", "curl ", "wget ", "git push", "git reset", "git checkout", "docker rm", "docker stop"]
        let low = " " + trimmed.lowercased() + " "
        for bad in dangerousOperators {
            if low.contains(bad) { return false }
        }
        let firstWord = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map { String($0).lowercased() } ?? ""
        let safeCommands: Set<String> = [
            "ls", "ll", "pwd", "whoami", "id", "uname", "hostname", "date", "uptime",
            "cat", "head", "tail", "wc", "grep", "rg", "find", "which", "whereis", "file", "stat",
            "df", "du", "free", "ps", "top", "env", "printenv", "echo", "tree", "nvidia-smi"
        ]
        if safeCommands.contains(firstWord) { return true }
        if firstWord == "git" {
            let sub = trimmed.split(separator: " ").dropFirst().first.map { String($0).lowercased() } ?? ""
            return ["status", "log", "diff", "branch", "show", "rev-parse"].contains(sub)
        }
        return false
    }
}
