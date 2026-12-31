import SwiftUI
import UniformTypeIdentifiers

// MARK: - Inline Antigravity / Claude Code-Style Agent Terminal Card

struct AgentToolCardView: View {
    let record: AgentToolRecord
    let onApprove: () -> Void
    let onApproveTurbo: () -> Void
    let onDeny: () -> Void

    @State private var expandedOutput = true
    @State private var copied = false

    private var statusColor: Color {
        switch record.status {
        case .pendingApproval: return .orange
        case .running: return Color(red: 0.14, green: 0.86, blue: 0.44)
        case .completed: return Color(red: 0.14, green: 0.86, blue: 0.44)
        case .denied: return .secondary
        case .failed: return .red
        }
    }

    private var statusText: String {
        switch record.status {
        case .pendingApproval: return "Ждёт разрешения"
        case .running: return "Выполняется…"
        case .completed:
            if let ms = record.durationMs {
                return "✓ 0 · \(ms) мс"
            }
            return "✓ Готово"
        case .denied: return "Отменено"
        case .failed:
            if let code = record.exitCode {
                return "✗ exit \(code)"
            }
            return "✗ Ошибка"
        }
    }

    private var iconName: String {
        switch record.toolName {
        case "run_python": return "chevron.left.forwardslash.chevron.right"
        case "plot_chart": return "chart.xyaxis.line"
        case "calc": return "function"
        case "get_time": return "clock"
        case "web_search": return "globe"
        case "fetch_url", "http_request": return "network"
        case "create_pdf": return "doc.richtext"
        case "create_file": return "doc.badge.plus"
        case "render_artifact": return "sparkles.rectangle.stack"
        case "generate_image": return "photo.badge.plus"
        case "get_weather": return "cloud.sun"
        case "convert_currency": return "dollarsign.circle"
        case "youtube_transcript": return "play.rectangle"
        case "generate_qr": return "qrcode"
        case "ocr_image": return "text.viewfinder"
        case "schedule_notification": return "bell.badge"
        case "run_shortcut": return "bolt.square"
        case "clipboard_read", "clipboard_write": return "doc.on.clipboard"
        case "save_memory": return "brain"
        case "open_url": return "arrow.up.forward.app"
        case "ssh_list_dir": return "folder"
        case "ssh_grep": return "magnifyingglass"
        case "ssh_read_file", "ssh_write_file", "ssh_fetch_file", "ssh_upload_attachment": return "doc.text"
        default: return "terminal.fill"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Card Header
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(statusColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(record.summary)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white)
                    Text(record.targetLabel)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if record.status == .running {
                    ProgressView().scaleEffect(0.65)
                }
                Text(statusText)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(statusColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(statusColor.opacity(0.16))
                    .clipShape(Capsule())
            }

            // Command / Python Code Preview
            if !record.commandOrCode.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(record.toolName == "ssh_exec" ? "$ \(record.commandOrCode)" : record.commandOrCode)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Color(red: 0.86, green: 0.92, blue: 1.0))
                        .textSelection(.enabled)
                        .lineLimit(10)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            // Inline Approval Buttons (when waiting for user confirmation)
            if record.status == .pendingApproval {
                HStack(spacing: 8) {
                    Button(action: onApprove) {
                        Label("Выполнить", systemImage: "play.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.14, green: 0.86, blue: 0.44))
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)

                    Button(action: onApproveTurbo) {
                        Label("Турбо", systemImage: "bolt.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.yellow)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDeny) {
                        Text("Отмена")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }

            // Terminal Output (collapsible)
            if !record.output.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) { expandedOutput.toggle() }
                        } label: {
                            HStack(spacing: 4) {
                                Text("Вывод (\(record.output.count) симв.)")
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(.secondary)
                                Image(systemName: expandedOutput ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            UIPasteboard.general.string = record.output
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { copied = false }
                        } label: {
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                .font(.caption2)
                                .foregroundColor(copied ? .green : .secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    if expandedOutput {
                        ScrollView(.horizontal, showsIndicators: true) {
                            Text(record.output)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(.white.opacity(0.88))
                                .textSelection(.enabled)
                                .lineLimit(18)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.42))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
        .padding(11)
        .background(Color(red: 0.04, green: 0.06, blue: 0.045))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(statusColor.opacity(record.status == .pendingApproval ? 0.65 : 0.26), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

// MARK: - SSH Servers & Python Agent Management Sheet

struct SSHServersSheet: View {
    @ObservedObject var sshStore: SSHProfileStore
    @ObservedObject var pyodide: LocalPyodideEngine
    @Environment(\.dismiss) private var dismiss

    @State private var editingProfile: SSHProfile? = nil
    @State private var showAddNew = false
    @State private var testingId: String? = nil
    @State private var testResults: [String: (ok: Bool, detail: String, latencyMs: Int)] = [:]
    @State private var pyodideWarmResult: String? = nil
    @State private var customPyodideURLDraft: String = ""

    var body: some View {
        NavigationStack {
            Form {
                targetSection
                approvalSection
                savedServersSection
            }
            .navigationTitle("SSH и Python-агент")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        pyodide.setCustomPyodideBaseURL(customPyodideURLDraft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                customPyodideURLDraft = pyodide.customPyodideBaseURL
            }
            .sheet(isPresented: $showAddNew) {
                SSHProfileEditorSheet(sshStore: sshStore, existing: nil)
            }
            .sheet(item: $editingProfile) { prof in
                SSHProfileEditorSheet(sshStore: sshStore, existing: prof)
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var targetSection: some View {
        Section(
            header: Text("Среда выполнения агента"),
            footer: Text("Выберите SSH-сервер (VPS / ПК / CloudCompute GPU) или встроенный Python на iPhone (Pyodide WASM), чтобы нейронка могла сама запускать код и команды.")
        ) {
            targetRow(
                id: SSHProfileStore.targetLocalPython,
                title: "Локальный Python (iPhone · Pyodide)",
                subtitle: pyodide.statusMessage,
                icon: "cpu"
            )

            HStack(spacing: 8) {
                if pyodide.isPrewarming {
                    ProgressView().scaleEffect(0.75)
                    Text(pyodide.statusMessage)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("Сброс") {
                        pyodide.resetWebView()
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.orange)
                    .buttonStyle(.borderless)
                } else {
                    Button {
                        pyodide.setCustomPyodideBaseURL(customPyodideURLDraft)
                        pyodideWarmResult = nil
                        Task {
                            let res = await pyodide.prewarm()
                            await MainActor.run {
                                pyodideWarmResult = res.ok ? "✓ \(res.detail)" : "✗ \(res.detail)"
                            }
                        }
                    } label: {
                        Label(
                            pyodide.isPyodideLoaded ? "Python загружен и готов" : "Предзагрузить Python (WASM)",
                            systemImage: pyodide.isPyodideLoaded ? "checkmark.circle.fill" : "arrow.down.circle.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Color(red: 0.14, green: 0.86, blue: 0.44))
                    }
                    .buttonStyle(.borderless)
                    Spacer()
                    Button {
                        pyodide.resetWebView()
                        pyodideWarmResult = nil
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    TextField("Свой Pyodide URL (напр. https://fireyn.space/pyodide/)", text: $customPyodideURLDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(.URL)
                        .font(.system(.caption, design: .monospaced))
                    if customPyodideURLDraft.trimmingCharacters(in: .whitespacesAndNewlines) != pyodide.customPyodideBaseURL {
                        Button("OK") {
                            pyodide.setCustomPyodideBaseURL(customPyodideURLDraft)
                            customPyodideURLDraft = pyodide.customPyodideBaseURL
                        }
                        .font(.caption2.weight(.bold))
                        .foregroundColor(Color(red: 0.14, green: 0.86, blue: 0.44))
                        .buttonStyle(.borderless)
                    }
                }
                Text("Оставьте пустым для стандартных CDN (jsdelivr → unpkg). Если указать своё зеркало, оно грузится первым.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            if let warmRes = pyodideWarmResult {
                Text(warmRes)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(warmRes.hasPrefix("✓") ? .green : .red)
                    .lineLimit(3)
            }

            ForEach(sshStore.profiles) { p in
                targetRow(
                    id: p.id,
                    title: p.name,
                    subtitle: "\(p.subtitle) · \(p.authKind == .privateKey ? "SSH-ключ" : "Пароль")",
                    icon: "terminal.fill"
                )
            }

            targetRow(
                id: SSHProfileStore.targetOff,
                title: "Инструменты выключены",
                subtitle: "Обычный чат без запуска кода и SSH",
                icon: "nosign"
            )
        }
    }

    @ViewBuilder
    private var approvalSection: some View {
        let modeBinding = Binding<AgentApprovalMode>(
            get: { sshStore.approvalMode },
            set: { sshStore.setApprovalMode($0) }
        )
        Section(
            header: Text("Режим подтверждения команд"),
            footer: Text(sshStore.approvalMode.descriptionText)
        ) {
            Picker("Режим", selection: modeBinding) {
                ForEach(AgentApprovalMode.allCases) { mode in
                    Text(mode.shortLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder
    private var savedServersSection: some View {
        Section(header: Text("Сохранённые SSH-серверы (Keychain)")) {
            if sshStore.profiles.isEmpty {
                Text("Пока нет SSH-серверов. Добавьте VPS, CloudCompute GPU или домашний ПК с OpenSSH.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(sshStore.profiles) { profile in
                    serverRow(profile)
                }
            }

            Button {
                showAddNew = true
            } label: {
                Label("Добавить SSH-сервер", systemImage: "plus.circle.fill")
            }
        }
    }

    @ViewBuilder
    private func serverRow(_ profile: SSHProfile) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .font(.subheadline.weight(.semibold))
                    Text("\(profile.subtitle) · \(profile.defaultWorkdir)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                Spacer()

                Button {
                    runTest(for: profile)
                } label: {
                    if testingId == profile.id {
                        ProgressView().scaleEffect(0.65)
                    } else {
                        Text("Тест")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(Color(red: 0.45, green: 0.68, blue: 1.0))
                    }
                }
                .buttonStyle(.borderless)

                Button {
                    editingProfile = profile
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption)
                }
                .buttonStyle(.borderless)

                Button(role: .destructive) {
                    sshStore.deleteProfile(profile.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            if let tr = testResults[profile.id] {
                Text(tr.ok ? "✓ \(tr.latencyMs) мс · \(tr.detail)" : "✗ \(tr.detail)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(tr.ok ? .green : .red)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, 2)
    }

    private func runTest(for profile: SSHProfile) {
        testingId = profile.id
        Task {
            let res = await SSHClientEngine.testConnection(profile: profile, store: sshStore)
            await MainActor.run {
                testResults[profile.id] = res
                if testingId == profile.id { testingId = nil }
            }
        }
    }

    private func targetRow(id: String, title: String, subtitle: String, icon: String) -> some View {
        let selected = sshStore.activeTargetId == id
        return Button {
            sshStore.setActiveTarget(id)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundColor(selected ? Color(red: 0.14, green: 0.86, blue: 0.44) : .secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(Color(red: 0.14, green: 0.86, blue: 0.44))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Add / Edit SSH Server Profile Sheet

struct SSHProfileEditorSheet: View {
    @ObservedObject var sshStore: SSHProfileStore
    let existing: SSHProfile?
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var host = ""
    @State private var portText = "22"
    @State private var username = "root"
    @State private var workdir = "~"
    @State private var authKind: SSHAuthKind = .password
    @State private var password = ""
    @State private var privateKey = ""
    @State private var passphrase = ""
    @State private var showKeyImporter = false
    @State private var importError: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                serverSection
                authSection
            }
            .navigationTitle(existing == nil ? "Новый SSH-сервер" : "Изменить SSH")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { saveAndDismiss() }
                        .fontWeight(.semibold)
                        .disabled(isSaveDisabled)
                }
            }
            .onAppear { loadExisting() }
            .fileImporter(
                isPresented: $showKeyImporter,
                allowedContentTypes: [.data, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleKeyImport(result)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var isSaveDisabled: Bool {
        host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var serverSection: some View {
        Section("Сервер") {
            TextField("Название (напр. Мой VPS)", text: $name)
            TextField("Хост или IP (напр. 185.x.x.x)", text: $host)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .font(.system(.subheadline, design: .monospaced))
            HStack {
                Text("Порт")
                Spacer()
                TextField("22", text: $portText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.system(.subheadline, design: .monospaced))
                    .frame(width: 80)
            }
            TextField("Пользователь (напр. root / ubuntu)", text: $username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .font(.system(.subheadline, design: .monospaced))
            TextField("Рабочая папка (напр. ~ или /root/app)", text: $workdir)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .font(.system(.caption, design: .monospaced))
        }
    }

    @ViewBuilder
    private var authSection: some View {
        Section(
            header: Text("Аутентификация (хранится в Keychain)"),
            footer: Text("Для SSH-ключей поддерживаются OpenSSH Ed25519 и RSA (-----BEGIN OPENSSH PRIVATE KEY-----).")
        ) {
            Picker("Способ входа", selection: $authKind) {
                ForEach(SSHAuthKind.allCases) { k in
                    Text(k.label).tag(k)
                }
            }

            if authKind == .password {
                SecureField("Пароль SSH", text: $password)
            } else {
                Button {
                    showKeyImporter = true
                } label: {
                    Label("Импортировать файл ключа (id_ed25519 / id_rsa)", systemImage: "doc.badge.plus")
                        .font(.caption.weight(.semibold))
                }
                if let err = importError {
                    Text(err).font(.caption2).foregroundColor(.red)
                }
                TextField("Вставьте приватный ключ (-----BEGIN OPENSSH PRIVATE KEY-----)...", text: $privateKey, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(.system(.caption2, design: .monospaced))
                    .lineLimit(4...10)
                SecureField("Passphrase ключа (если зашифрован)", text: $passphrase)
            }
        }
    }

    private func loadExisting() {
        guard let p = existing else { return }
        name = p.name
        host = p.host
        portText = "\(p.port)"
        username = p.username
        workdir = p.defaultWorkdir
        authKind = p.authKind
        password = sshStore.password(for: p.id)
        privateKey = sshStore.privateKey(for: p.id)
        passphrase = sshStore.passphrase(for: p.id)
    }

    private func saveAndDismiss() {
        let portNum = Int(portText.trimmingCharacters(in: .whitespaces)) ?? 22
        let profile = SSHProfile(
            id: existing?.id ?? UUID().uuidString,
            name: name.isEmpty ? host : name,
            host: host,
            port: portNum,
            username: username,
            authKind: authKind,
            defaultWorkdir: workdir
        )
        sshStore.saveProfile(
            profile,
            password: authKind == .password ? password : nil,
            privateKey: authKind == .privateKey ? privateKey : nil,
            passphrase: authKind == .privateKey ? passphrase : nil
        )
        if existing == nil {
            sshStore.setActiveTarget(profile.id)
        }
        dismiss()
    }

    private func handleKeyImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                privateKey = text
                importError = nil
            } else {
                importError = "Не удалось прочитать файл ключа."
            }
        case .failure(let err):
            importError = err.localizedDescription
        }
    }
}
