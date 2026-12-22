import AppKit

/// 훅이 없는 대화형 앱(Claude 데스크톱, ChatGPT)은 앱이 켜져 있는지와 지금 보고 있는지만 본다.
/// 켜져 있으면 손님이 마을에 오고, 앞에 띄워 두면 광장에서 대화 중으로 보인다.
final class AppPresenceWatcher {
    private static let apps: [String: AgentKind] = {
        var m: [String: AgentKind] = ["com.anthropic.claudefordesktop": .claudeApp, "com.openai.chat": .chatgpt]
        // 시험용: 다른 앱을 ChatGPT 손님처럼 다룬다
        if let id = ProcessInfo.processInfo.environment["AGENTVILLAGE_PRESENCE_TEST"] { m[id] = .chatgpt }
        return m
    }()
    private let onEvent: (HookEvent) -> Void
    private var running: Set<String> = []
    private var observers: [NSObjectProtocol] = []

    init(onEvent: @escaping (HookEvent) -> Void) { self.onEvent = onEvent }

    func start() {
        for app in NSWorkspace.shared.runningApplications {
            if let id = app.bundleIdentifier { launched(id) }
        }
        if let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier { activated(front) }
        let nc = NSWorkspace.shared.notificationCenter
        func bundle(_ n: Notification) -> String? {
            (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
        }
        observers.append(nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let id = bundle(n) { self?.launched(id) }
        })
        observers.append(nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let id = bundle(n) { self?.terminated(id) }
        })
        observers.append(nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let id = bundle(n) { self?.activated(id) }
        })
    }

    func stop() {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers.removeAll()
        for id in running { send(id, "SessionEnd") }
        running.removeAll()
    }

    private func send(_ id: String, _ name: String) {
        guard let kind = Self.apps[id] else { return }
        var e = HookEvent(name: name, session: "app:" + id, cwd: "/" + kind.title)
        e.agent = kind
        e.place = SessionPlace(bundle: id)
        onEvent(e)
    }

    private func launched(_ id: String) {
        guard Self.apps[id] != nil, !running.contains(id) else { return }
        running.insert(id)
        send(id, "SessionStart")
    }

    private func terminated(_ id: String) {
        guard running.remove(id) != nil else { return }
        send(id, "SessionEnd")
    }

    private func activated(_ id: String) {
        // 앞으로 나온 앱의 손님은 대화 중, 나머지 손님은 쉬는 중
        for r in running { send(r, r == id ? "AppFocus" : "AppBlur") }
    }
}
