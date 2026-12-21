import Foundation

/// 에이전트 도구의 훅 설정 파일에 마을 훅을 넣고 뺀다. 다른 훅과 설정은 건드리지 않는다.
enum HookTarget: String, CaseIterable {
    case claude, codex

    var title: String { self == .claude ? "Claude Code" : "Codex" }

    var settingsURL: URL {
        let env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .claude:
            // 시험용으로 다른 파일을 가리킬 수 있다
            if let p = env["AGENTVILLAGE_SETTINGS"] { return URL(fileURLWithPath: p) }
            return home.appendingPathComponent(".claude/settings.json")
        case .codex:
            if let p = env["AGENTVILLAGE_CODEX_HOOKS"] { return URL(fileURLWithPath: p) }
            let base = env["CODEX_HOME"].map { URL(fileURLWithPath: $0) } ?? home.appendingPathComponent(".codex")
            return base.appendingPathComponent("hooks.json")
        }
    }

    var displayPath: String {
        settingsURL.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
    }

    /// 훅 입력 JSON을 한 줄로 만들어 이벤트 파일 끝에 덧붙인다. 실패해도 에이전트를 막지 않는다.
    /// Codex 이벤트는 어느 에이전트인지 알 수 있게 {"agent":"codex","e":…} 로 감싼다.
    var command: String {
        let head = #"d="$HOME/Library/Application Support/AgentVillage"; mkdir -p "$d"; l=$(tr -d '\n\r'); "#
        switch self {
        case .claude: return head + #"printf '%s\n' "$l" >> "$d/events.jsonl"; true "# + HookInstaller.mark
        case .codex: return head + #"printf '{"agent":"codex","e":%s}\n' "$l" >> "$d/events.jsonl"; true "# + HookInstaller.mark
        }
    }

    var events: [String] {
        switch self {
        case .claude:
            ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
             "PermissionRequest", "Notification", "Stop", "SubagentStop", "SessionEnd"]
        case .codex:
            ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
             "Stop", "Interrupt", "SubagentStart", "SubagentStop", "SessionEnd"]
        }
    }

    /// Claude는 도구 이벤트에 "*" 매처가 필요하고, Codex는 매처를 비우면 전부 잡는다.
    var toolMatcher: String? { self == .claude ? "*" : nil }
    static let toolEvents: Set<String> = ["PreToolUse", "PostToolUse", "PostToolUseFailure", "PermissionRequest"]

    /// 이 도구를 쓰는 흔적이 있는가 (설정 폴더 존재).
    var isPresent: Bool { FileManager.default.fileExists(atPath: settingsURL.deletingLastPathComponent().path) }

    var isInstalled: Bool {
        guard let d = try? Data(contentsOf: settingsURL), let s = String(data: d, encoding: .utf8) else { return false }
        return s.contains(HookInstaller.mark)
    }

    func install() throws { try HookInstaller.rewrite(self, add: true) }
    func uninstall() throws { try HookInstaller.rewrite(self, add: false) }
}

enum HookInstaller {
    static let mark = "# agent-village"

    enum Failure: LocalizedError {
        case unreadable(String, String)
        var errorDescription: String? {
            switch self { case .unreadable(let path, let m): "\(path) 을 읽지 못했어요: \(m)" }
        }
    }

    // 예전 이름 유지 (Claude Code)
    static var isInstalled: Bool { HookTarget.claude.isInstalled }
    static func install() throws { try HookTarget.claude.install() }
    static func uninstall() throws { try HookTarget.claude.uninstall() }

    fileprivate static func rewrite(_ t: HookTarget, add: Bool) throws {
        let fm = FileManager.default
        let url = t.settingsURL
        var root: [String: Any] = [:]
        if let d = try? Data(contentsOf: url) {
            do {
                guard let obj = try JSONSerialization.jsonObject(with: d) as? [String: Any] else {
                    throw Failure.unreadable(t.displayPath, "최상위가 객체가 아니에요")
                }
                root = obj
            } catch let e as Failure { throw e } catch { throw Failure.unreadable(t.displayPath, error.localizedDescription) }
            let backup = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".bak-agentvillage")
            if !fm.fileExists(atPath: backup.path) { try? fm.copyItem(at: url, to: backup) }
        } else if !add {
            return
        }

        var hooks = root["hooks"] as? [String: Any] ?? [:]
        // 우리 훅만 걷어낸다
        for (ev, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept: [[String: Any]] = groups.compactMap { g in
                var g = g
                let hs = (g["hooks"] as? [[String: Any]] ?? []).filter { !(($0["command"] as? String) ?? "").contains(mark) }
                if hs.isEmpty { return nil }
                g["hooks"] = hs
                return g
            }
            hooks[ev] = kept.isEmpty ? nil : kept
        }
        if add {
            for ev in t.events {
                var g: [String: Any] = ["hooks": [["type": "command", "command": t.command, "timeout": 5]]]
                if HookTarget.toolEvents.contains(ev), let m = t.toolMatcher { g["matcher"] = m }
                var groups = hooks[ev] as? [[String: Any]] ?? []
                groups.append(g)
                hooks[ev] = groups
            }
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks

        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try (out + Data("\n".utf8)).write(to: url, options: .atomic)
    }
}
