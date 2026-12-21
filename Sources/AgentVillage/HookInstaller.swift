import Foundation

/// ~/.claude/settings.json 에 마을 훅을 넣고 뺀다. 다른 훅과 설정은 건드리지 않는다.
enum HookInstaller {
    static let mark = "# agent-village"
    static var settingsURL: URL {
        // 시험용으로 다른 파일을 가리킬 수 있다
        if let p = ProcessInfo.processInfo.environment["AGENTVILLAGE_SETTINGS"] { return URL(fileURLWithPath: p) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }
    /// 훅 입력 JSON을 한 줄로 만들어 이벤트 파일 끝에 덧붙인다. 실패해도 Claude를 막지 않는다.
    static let command = #"d="$HOME/Library/Application Support/AgentVillage"; mkdir -p "$d"; l=$(tr -d '\n\r'); printf '%s\n' "$l" >> "$d/events.jsonl"; true "# + mark
    static let events = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
                         "PermissionRequest", "Notification", "Stop", "SubagentStop", "SessionEnd"]
    static let toolEvents: Set<String> = ["PreToolUse", "PostToolUse", "PostToolUseFailure", "PermissionRequest"]

    enum Failure: LocalizedError {
        case unreadable(String)
        var errorDescription: String? {
            switch self { case .unreadable(let m): "~/.claude/settings.json 을 읽지 못했어요: \(m)" }
        }
    }

    static var isClaudeInstalled: Bool {
        FileManager.default.fileExists(atPath: settingsURL.deletingLastPathComponent().path)
    }

    static var isInstalled: Bool {
        guard let d = try? Data(contentsOf: settingsURL), let s = String(data: d, encoding: .utf8) else { return false }
        return s.contains(mark)
    }

    static func install() throws { try rewrite(add: true) }
    static func uninstall() throws { try rewrite(add: false) }

    private static func rewrite(add: Bool) throws {
        let fm = FileManager.default
        var root: [String: Any] = [:]
        if let d = try? Data(contentsOf: settingsURL) {
            do {
                guard let obj = try JSONSerialization.jsonObject(with: d) as? [String: Any] else {
                    throw Failure.unreadable("최상위가 객체가 아니에요")
                }
                root = obj
            } catch let e as Failure { throw e } catch { throw Failure.unreadable(error.localizedDescription) }
            let backup = settingsURL.deletingLastPathComponent().appendingPathComponent("settings.json.bak-agentvillage")
            if !fm.fileExists(atPath: backup.path) { try? fm.copyItem(at: settingsURL, to: backup) }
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
            for ev in events {
                var g: [String: Any] = ["hooks": [["type": "command", "command": command, "timeout": 5]]]
                if toolEvents.contains(ev) { g["matcher"] = "*" }
                var groups = hooks[ev] as? [[String: Any]] ?? []
                groups.append(g)
                hooks[ev] = groups
            }
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks

        try fm.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try (out + Data("\n".utf8)).write(to: settingsURL, options: .atomic)
    }
}
