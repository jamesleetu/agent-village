import Foundation

/// 성공한 셸 명령이 새 git 커밋을 만들었는가. 명령은 여기서만 보고 남기지 않는다.
func madeCommit(_ obj: [String: Any]) -> Bool {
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

/// 마을이 켜져 있는가. 앱이 잡고 있는 잠금을 건드리지 않고 묻기만 한다.
func villageIsRunning(in dir: URL) -> Bool {
    let fd = open(dir.appendingPathComponent("app.lock").path, O_RDWR | O_CLOEXEC)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    var l = flock()
    l.l_type = Int16(F_WRLCK)
    l.l_whence = Int16(SEEK_SET)
    return fcntl(fd, F_GETLK, &l) == 0 && l.l_type != Int16(F_UNLCK)
}
