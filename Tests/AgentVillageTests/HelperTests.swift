import XCTest
@testable import AgentVillage
@testable import village_hook

final class HelperTests: TempDirCase {
    private func made(_ cmd: String, event: String = "PostToolUse", out: String = "") -> Bool {
        madeCommit(["hook_event_name": event, "tool_input": ["command": cmd], "tool_response": ["stdout": out]])
    }

    func testCommitDetection() {
        for yes in ["git commit -m x", "git add . && git commit -qm x && git push", "cd a; git -C b commit", "git -c user.name=x commit -m y",
                    "A=1 git commit", "git add .\ngit commit -F - <<'E'\n제목\nE", "bash -lc 'git commit -m x'", "git --no-pager commit"] {
            XCTAssertTrue(made(yes), yes)
        }
        for no in ["git commit --amend", "git commit --dry-run", "git commit-tree x", "echo git commit", "git log --grep commit", "git show commit"] {
            XCTAssertFalse(made(no), no)
        }
        XCTAssertFalse(made("git commit -m x", event: "PostToolUseFailure"))
        XCTAssertFalse(made("git commit -m x || true", out: "nothing to commit, working tree clean"))
    }

    /// 실제 도우미를 임시 HOME으로 실행하고 남긴 줄을 돌려준다.
    private func run(_ json: [String: Any]) throws -> [[String: Any]] {
        let bin = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("village-hook")
        let p = Process(), input = Pipe()
        p.executableURL = bin
        p.arguments = ["claude"]
        p.environment = ["HOME": dir.path]
        p.standardInput = input
        try p.run()
        try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: json))
        try input.fileHandleForWriting.close()
        p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
        let log = "Library/Application Support/AgentVillage/events.jsonl"
        guard exists(log) else { return [] }
        return try text(log).split(separator: "\n").map { try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]) }
    }

    func testKeepsOnlyCommitsWhileVillageIsOff() throws {
        let prompt: [String: Any] = ["hook_event_name": "UserPromptSubmit", "session_id": "s", "cwd": "/secret", "prompt": "비밀 요청"]
        let commit: [String: Any] = ["hook_event_name": "PostToolUse", "session_id": "s", "cwd": "/secret", "tool_name": "Bash",
                                     "tool_input": ["command": "git commit -m 비밀"]]
        XCTAssertEqual(try run(prompt).count, 0)
        let off = try run(commit)
        XCTAssertEqual(off.count, 1)
        XCTAssertEqual(Set(off[0].keys), ["agent", "hook_event_name", "session_id", "commit"])
        XCTAssertNotNil(HookEvent(json: off[0]))

        // 켜져 있으면 전처럼 남긴다
        let lockURL = file("Library/Application Support/AgentVillage/app.lock")
        let lock = try XCTUnwrap(InstanceLock(url: lockURL))
        let on = try run(prompt)
        XCTAssertEqual(on.last?["prompt"] as? String, "비밀 요청")
        XCTAssertNotNil(on.last?["agent_pid"])
        lock.release()
        XCTAssertEqual(try run(prompt).count, on.count)
    }
}
