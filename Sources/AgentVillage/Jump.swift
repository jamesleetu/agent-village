import AppKit
import Darwin

/// 세션이 돌고 있는 자리. village-hook이 부모 프로세스를 거슬러 올라가 알아낸다.
struct SessionPlace: Equatable {
    var tty = ""          // 예: /dev/ttys002
    var hostPID: pid_t = 0    // 터미널이나 편집기 앱
    var agentPID: pid_t = 0   // claude, codex
    var bundle = ""       // 앱 번들 ID (hostPID로 못 찾을 때)

    var isEmpty: Bool { hostPID == 0 && bundle.isEmpty }

    init() {}
    init(bundle: String) { self.bundle = bundle }
    init(json: [String: Any]) {
        // 파일에서 온 값이라 모양이 맞는 것만 쓴다
        if let t = json["tty"] as? String, t.range(of: #"^/dev/ttys[0-9]+$"#, options: .regularExpression) != nil { tty = t }
        hostPID = (json["host_pid"] as? Int).flatMap { pid_t(exactly: $0) } ?? 0
        agentPID = (json["agent_pid"] as? Int).flatMap { pid_t(exactly: $0) } ?? 0
        bundle = json["bundle"] as? String ?? ""
    }

    var json: [String: Any] {
        ["tty": tty, "host_pid": Int(hostPID), "agent_pid": Int(agentPID), "bundle": bundle]
    }

    var app: NSRunningApplication? {
        // 앱이 꺼지고 같은 번호를 다른 앱이 쓸 수 있어 번들 ID도 맞는지 본다 (편집기 안 터미널처럼 다르면 번호를 믿는다)
        if hostPID > 1, let a = NSRunningApplication(processIdentifier: hostPID), a.bundleURL != nil,
           bundle != "com.apple.Terminal" || a.bundleIdentifier == bundle { return a }
        return bundle.isEmpty ? nil : NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
    }
}

/// 세션이 있는 창을 앞으로 가져온다.
/// 기본 터미널은 tty로 정확한 탭을 고르고, 다른 앱은 앱만 앞으로 가져온다.
enum Jump {
    /// 찾을 앱이 없으면 false.
    @discardableResult
    static func to(_ place: SessionPlace) -> Bool {
        guard let app = place.app else { return false }
        if app.bundleIdentifier == "com.apple.Terminal", !place.tty.isEmpty {
            selectTerminalTab(tty: place.tty) { found in if !found { open(app) } }
        } else {
            open(app)
        }
        return true
    }

    private static func open(_ app: NSRunningApplication) {
        guard let url = app.bundleURL else { return }
        let c = NSWorkspace.OpenConfiguration()
        c.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: c)
    }

    private static let script = """
    on run argv
      set wanted to item 1 of argv
      tell application "Terminal"
        repeat with w in windows
          try
            repeat with t in tabs of w
              if tty of t is wanted then
                if miniaturized of w then set miniaturized of w to false
                set selected of t to true
                set index of w to 1
                activate
                return "found"
              end if
            end repeat
          end try
        end repeat
      end tell
      return "missing"
    end run
    """

    /// 처음 한 번 macOS가 터미널 제어 권한을 묻는다. 답을 기다리는 동안 마을이 멈추지 않게 따로 돌린다.
    private static func selectTerminalTab(tty: String, done: @escaping (Bool) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script, tty]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { _ in
            let s = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            DispatchQueue.main.async { done(s.contains("found")) }
        }
        do { try p.run() } catch { done(false) }
    }
}

enum AgentProcess {
    private static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish", "sandbox-exec"]

    /// 에이전트가 끝났는가. 같은 번호를 나중에 뜬 다른 프로세스가 쓰고 있어도 끝난 것으로 본다.
    static func hasExited(_ pid: pid_t, seen: Date) -> Bool {
        guard pid > 1 else { return false }
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return false }
        if size == 0 || Int32(info.kp_proc.p_stat) == SZOMB { return true }
        let tv = info.kp_proc.p_un.__p_starttime
        return Double(tv.tv_sec) > seen.timeIntervalSince1970 + 1
    }

    /// 승인을 받아 명령이 돌고 있는가.
    /// 승인 자체는 훅으로 오지 않아서, 기다리기 시작한 뒤에 에이전트가 띄운 셸이 있는지로 안다.
    /// 훅도 셸로 돌기 때문에 5초 넘게 산 것만 센다.
    static func isRunningCommand(agent pid: pid_t, since: Date) -> Bool {
        guard pid > 1 else { return false }
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return false }
        let stride = MemoryLayout<kinfo_proc>.stride
        // 세는 사이에 프로세스가 늘어도 담기게 넉넉히 잡는다
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
        size = procs.count * stride
        guard sysctl(&mib, 3, &procs, &size, nil, 0) == 0 else { return false }
        let now = Date()
        return procs.prefix(size / stride).contains { p in
            guard p.kp_eproc.e_ppid == pid else { return false }
            let tv = p.kp_proc.p_un.__p_starttime
            let started = Date(timeIntervalSince1970: Double(tv.tv_sec) + Double(tv.tv_usec) / 1e6)
            guard started > since, now.timeIntervalSince(started) > 5 else { return false }
            var comm = p.kp_proc.p_comm
            let name = withUnsafePointer(to: &comm) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) { String(cString: $0) }
            }
            return shells.contains(name)
        }
    }
}
