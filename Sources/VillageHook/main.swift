import Foundation

// 에이전트 훅이 부르는 작은 도우미.
// 표준 입력의 훅 JSON에서 마을에 필요한 값만 골라 이벤트 파일에 한 줄로 덧붙인다.
// 코드·명령 결과(tool_input, tool_response 등)는 남기지 않는다. 무슨 일이 있어도 0으로 끝나 에이전트를 막지 않는다.
//   village-hook claude|codex

let agent = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "claude"
let input = FileHandle.standardInput.readDataToEndOfFile()
guard let obj = try? JSONSerialization.jsonObject(with: input) as? [String: Any] else { exit(0) }

func firstLine(_ s: String, max: Int) -> String {
    let line = s.split(whereSeparator: { $0.isNewline }).first.map(String.init) ?? ""
    return String(line.trimmingCharacters(in: .whitespaces).prefix(max))
}

var out: [String: Any] = ["agent": agent]
for key in ["hook_event_name", "session_id", "cwd", "tool_name"] {
    if let v = obj[key] as? String { out[key] = String(v.prefix(400)) }
}
/// 성공한 셸 명령이 새 git 커밋을 만들었는가. 명령은 여기서만 보고 남기지 않는다.
func madeCommit() -> Bool {
    guard obj["hook_event_name"] as? String == "PostToolUse", let ti = obj["tool_input"] as? [String: Any] else { return false }
    let cmd = (ti["command"] as? String) ?? (ti["command"] as? [String])?.joined(separator: " ") ?? ""
    guard cmd.contains("commit") else { return false }
    // 줄 처음이나 ; && | ( 뒤의 git [옵션] commit. commit-tree 같은 다른 명령은 빼고, 같은 명령의 끝까지 잡는다
    let pattern = #"(?:^|[\n;&|(]|\bthen\s|\bdo\s|\s-l?c\s+['"]?)\s*(?:\w+=\S*\s+)*git(?:\s+-[Cc]\s+(?:"[^"]*"|'[^']*'|\S+)|\s+--?[\w-]+(?:=\S+)?)*\s+commit(?=$|[\s;&|)])[^\n;&|]*"#
    guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
    let all = re.matches(in: cmd, range: NSRange(cmd.startIndex..., in: cmd)).compactMap { Range($0.range, in: cmd).map { String(cmd[$0]) } }
    guard all.contains(where: { c in !["--dry-run", "--amend", "--help"].contains { c.contains($0) } }) else { return false }
    // 뒤 명령이 성공해 전체가 성공으로 끝났어도, 커밋할 것이 없었으면 세지 않는다
    let r = obj["tool_response"]
    let said = (r as? String) ?? ["stdout", "stderr"].compactMap { (r as? [String: Any])?[$0] as? String }.joined(separator: "\n")
    return !["nothing to commit", "no changes added to commit", "nothing added to commit"].contains { said.contains($0) }
}
if madeCommit() { out["commit"] = true }

// 세션이 어느 창에 있는지: 부모 프로세스를 거슬러 올라가 에이전트, 터미널 장치, 맨 위 앱을 찾는다
func process(_ pid: pid_t) -> (parent: pid_t, tty: dev_t, name: String)? {
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
    let name = withUnsafePointer(to: &info.kp_proc.p_comm) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) { String(cString: $0) }
    }
    return (info.kp_eproc.e_ppid, info.kp_eproc.e_tdev, name)
}
var pid = getppid()
for _ in 0..<32 {
    guard pid > 1, let p = process(pid) else { break }
    if out["agent_pid"] == nil, !["sh", "bash", "zsh", "dash", "fish"].contains(p.name) { out["agent_pid"] = Int(pid) }
    if out["tty"] == nil, p.tty != -1, let c = devname(p.tty, S_IFCHR) { out["tty"] = "/dev/" + String(cString: c) }
    if p.parent == 1 { out["host_pid"] = Int(pid) }
    pid = p.parent
}
if let b = ProcessInfo.processInfo.environment["__CFBundleIdentifier"] { out["bundle"] = String(b.prefix(200)) }

if let p = obj["prompt"] as? String { out["prompt"] = firstLine(p, max: 120) }
if let m = obj["message"] as? String { out["message"] = firstLine(m, max: 200) }

let home = ProcessInfo.processInfo.environment["HOME"].map { URL(fileURLWithPath: $0) }
    ?? FileManager.default.homeDirectoryForCurrentUser
let dir = home.appendingPathComponent("Library/Application Support/AgentVillage", isDirectory: true)
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
guard var line = try? JSONSerialization.data(withJSONObject: out) else { exit(0) }
line.append(0x0A)

// 한 번의 write로 덧붙여 여러 세션이 동시에 써도 줄이 섞이지 않게 한다.
let fd = open(dir.appendingPathComponent("events.jsonl").path, O_WRONLY | O_APPEND | O_CREAT, 0o600)
if fd >= 0 {
    _ = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    close(fd)
}
exit(0)
