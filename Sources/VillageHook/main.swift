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
