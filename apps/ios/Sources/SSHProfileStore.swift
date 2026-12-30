import Foundation

enum SSHAuthKind: String, CaseIterable, Codable, Identifiable {
    case password = "password"
    case privateKey = "privateKey"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .password: return "Пароль"
        case .privateKey: return "SSH-ключ (Ed25519 / RSA)"
        }
    }
}

enum AgentApprovalMode: String, CaseIterable, Codable, Identifiable {
    case smart = "smart"
    case askAlways = "askAlways"
    case turbo = "turbo"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .smart: return "Умный"
        case .askAlways: return "Спрашивать"
        case .turbo: return "Турбо"
        }
    }

    var descriptionText: String {
        switch self {
        case .smart: return "Чтение и локальный Python запускает сам; запись/опасные команды и удалённый код спрашивает."
        case .askAlways: return "Спрашивает разрешение перед каждой SSH-командой, записью файла или Python-скриптом."
        case .turbo: return "Выполняет все команды SSH и Python автоматически без пауз (с кнопкой «Стоп»)."
        }
    }
}

struct SSHProfile: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var host: String
    var port: Int
    var username: String
    var authKind: SSHAuthKind
    var defaultWorkdir: String

    init(
        id: String = UUID().uuidString,
        name: String,
        host: String,
        port: Int = 22,
        username: String = "root",
        authKind: SSHAuthKind = .password,
        defaultWorkdir: String = "~"
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.username = username
        self.authKind = authKind
        self.defaultWorkdir = defaultWorkdir
    }

    var subtitle: String {
        "\(username)@\(host):\(port)"
    }
}

final class SSHProfileStore: ObservableObject {
    static let targetOff = ""
    static let targetLocalPython = "local_python"

    @Published var profiles: [SSHProfile] = []
    @Published var activeTargetId: String = SSHProfileStore.targetLocalPython
    @Published var approvalMode: AgentApprovalMode = .smart

    private let keyStore: KeychainStore
    private let profilesKey = "aether_ssh_profiles_v1"
    private let activeTargetKey = "aether_agent_target_v1"
    private let approvalModeKey = "aether_agent_approval_v1"

    init(keyStore: KeychainStore) {
        self.keyStore = keyStore
        load()
    }

    var activeSSHProfile: SSHProfile? {
        profiles.first(where: { $0.id == activeTargetId })
    }

    var isAgentToolsEnabled: Bool {
        activeTargetId != Self.targetOff
    }

    var isLocalPythonSelected: Bool {
        activeTargetId == Self.targetLocalPython
    }

    var activeTargetDisplayName: String {
        if activeTargetId == Self.targetOff { return "Выкл" }
        if activeTargetId == Self.targetLocalPython { return "Python (iPhone)" }
        if let p = activeSSHProfile { return "SSH · \(p.name)" }
        return "Python (iPhone)"
    }

    func saveProfile(_ profile: SSHProfile, password: String?, privateKey: String?, passphrase: String?) {
        var clean = profile
        clean.name = clean.name.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.host = clean.host.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.username = clean.username.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.defaultWorkdir = clean.defaultWorkdir.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.name.isEmpty { clean.name = clean.host }
        if clean.defaultWorkdir.isEmpty { clean.defaultWorkdir = "~" }
        if clean.port <= 0 || clean.port > 65535 { clean.port = 22 }

        if let idx = profiles.firstIndex(where: { $0.id == clean.id }) {
            profiles[idx] = clean
        } else {
            profiles.append(clean)
        }

        if let pw = password {
            keyStore.writeString(pw, account: secretAccount(profileId: clean.id, field: "pw"))
        }
        if let pk = privateKey {
            keyStore.writeString(pk, account: secretAccount(profileId: clean.id, field: "key"))
        }
        if let pp = passphrase {
            keyStore.writeString(pp, account: secretAccount(profileId: clean.id, field: "pass"))
        }

        persist()
    }

    func deleteProfile(_ id: String) {
        profiles.removeAll(where: { $0.id == id })
        keyStore.writeString("", account: secretAccount(profileId: id, field: "pw"))
        keyStore.writeString("", account: secretAccount(profileId: id, field: "key"))
        keyStore.writeString("", account: secretAccount(profileId: id, field: "pass"))
        if activeTargetId == id {
            activeTargetId = Self.targetLocalPython
        }
        persist()
    }

    func setActiveTarget(_ targetId: String) {
        activeTargetId = targetId
        persist()
    }

    func setApprovalMode(_ mode: AgentApprovalMode) {
        approvalMode = mode
        persist()
    }

    func password(for profileId: String) -> String {
        keyStore.readString(account: secretAccount(profileId: profileId, field: "pw"))
    }

    func privateKey(for profileId: String) -> String {
        keyStore.readString(account: secretAccount(profileId: profileId, field: "key"))
    }

    func passphrase(for profileId: String) -> String {
        keyStore.readString(account: secretAccount(profileId: profileId, field: "pass"))
    }

    private func secretAccount(profileId: String, field: String) -> String {
        "ssh.\(profileId).\(field)"
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: profilesKey),
           let decoded = try? JSONDecoder().decode([SSHProfile].self, from: data) {
            profiles = decoded
        }
        if let savedTarget = UserDefaults.standard.string(forKey: activeTargetKey) {
            if savedTarget == Self.targetOff || savedTarget == Self.targetLocalPython || profiles.contains(where: { $0.id == savedTarget }) {
                activeTargetId = savedTarget
            }
        }
        if let rawMode = UserDefaults.standard.string(forKey: approvalModeKey),
           let mode = AgentApprovalMode(rawValue: rawMode) {
            approvalMode = mode
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: profilesKey)
        }
        UserDefaults.standard.set(activeTargetId, forKey: activeTargetKey)
        UserDefaults.standard.set(approvalMode.rawValue, forKey: approvalModeKey)
    }
}
