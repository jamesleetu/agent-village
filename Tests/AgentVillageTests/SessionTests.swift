import XCTest
@testable import AgentVillage

final class SessionTests: TempDirCase {
    private func sleeper() throws -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sleep")
        p.arguments = ["30"]
        try p.run()
        return p
    }

    func testHasExited() throws {
        let p = try sleeper()
        XCTAssertFalse(AgentProcess.hasExited(p.processIdentifier, seen: Date()))
        // 마지막으로 본 때보다 나중에 뜬 프로세스는 번호만 같은 다른 프로세스다
        XCTAssertTrue(AgentProcess.hasExited(p.processIdentifier, seen: Date(timeIntervalSinceNow: -60)))
        p.terminate(); p.waitUntilExit()
        XCTAssertTrue(AgentProcess.hasExited(p.processIdentifier, seen: Date()))
        XCTAssertFalse(AgentProcess.hasExited(0, seen: Date()))
    }

    func testOnlyVillagersOfEndedAgentsLeave() throws {
        let scene = VillageScene(size: CGSize(width: 1200, height: 150), store: Store(persist: false), opts: SceneOptions())
        let dead = try sleeper(), live = try sleeper()
        defer { live.terminate() }
        func send(_ id: String, _ name: String, _ pid: pid_t) throws {
            scene.handle(try XCTUnwrap(HookEvent(json: ["hook_event_name": name, "session_id": id, "cwd": "/x/\(id)",
                                                         "agent_pid": Int(pid), "host_pid": 1234])))
        }
        for name in ["UserPromptSubmit", "PermissionRequest"] {
            try send("dead", name, dead.processIdentifier)
            try send("live", name, live.processIdentifier)
        }
        try send("once", "PermissionRequest", dead.processIdentifier)   // 한 번만 본 번호는 믿지 않는다
        dead.terminate(); dead.waitUntilExit()
        scene.dismissGone()
        XCTAssertEqual(scene.villagers["dead"]?.state, .leaving)
        XCTAssertEqual(scene.villagers["live"]?.state, .waiting)
        XCTAssertEqual(scene.villagers["once"]?.state, .waiting)
    }

    func testWallLevels() {
        XCTAssertEqual(Wall(commits: 0).title, "나무 울타리 0/60")
        XCTAssertEqual(Wall(commits: 60).title, "돌담 0/60")
        XCTAssertEqual(Wall(commits: 179).title, "망루 성벽 59/60")
        XCTAssertTrue(Wall(commits: 180).isFinished)
        XCTAssertEqual(Wall(commits: 500).filled, 60)
    }
}
