import XCTest
@testable import AgentVillage

final class EventFeedTests: TempDirCase {
    private let commit = #"{"agent":"claude","hook_event_name":"PostToolUse","session_id":"s","commit":true}"# + "\n"
    private let tool = #"{"agent":"codex","hook_event_name":"PreToolUse","session_id":"s","tool_name":"Bash"}"# + "\n"
    private var got: [HookEvent] = []

    /// 앱을 한 번 켠 것. 커밋을 받으면 앱처럼 센다.
    private func launch(persist: Bool = true) -> (feed: EventFeed, store: Store, missed: Int) {
        let store = Store(persist: persist, load: true, url: file("state.json"))
        let feed = EventFeed(url: file("events.jsonl"), store: store) { [weak self] e in
            self?.got.append(e)
            if e.commit { store.s.commits = (store.s.commits ?? 0) + 1 }
        }
        return (feed, store, feed.catchUp())
    }

    private func saved() -> Int { Store(persist: false, load: true, url: file("state.json")).s.commits ?? 0 }

    func testCountsCommitsMadeWhileOff() throws {
        launch().feed.finish()
        try write(commit + tool + commit, "events.jsonl")
        let b = launch()
        XCTAssertEqual(b.missed, 2)
        XCTAssertEqual(saved(), 2)
        XCTAssertFalse(exists("events.jsonl"))
        XCTAssertTrue(got.isEmpty)   // 지난 일은 주민으로 되살리지 않는다
        XCTAssertEqual(launch().missed, 0)
    }

    func testOldVersionLogIsNotCounted() throws {
        try write(#"{"xp":1,"commits":7}"#, "state.json")
        try write(commit, "events.jsonl")
        XCTAssertEqual(launch().missed, 0)
        XCTAssertEqual(saved(), 7)
        XCTAssertFalse(exists("events.jsonl"))
    }

    func testCrashNeitherLosesNorDoubleCounts() throws {
        let a = launch()
        try write(commit + commit, "events.jsonl")
        a.feed.poll()
        a.store.save()
        try append(commit, "events.jsonl")
        a.feed.poll()                       // 셌지만 저장하기 전에 죽었다
        try append(commit, "events.jsonl")  // 죽은 뒤에 또 커밋
        let b = launch()
        XCTAssertEqual(b.missed, 2)
        XCTAssertEqual(saved(), 4)
    }

    func testSaveInTheMiddleOfABatch() throws {
        _ = launch()
        let store = Store(persist: true, url: file("state.json"))
        let feed = EventFeed(url: file("events.jsonl"), store: store) { _ in
            store.s.commits = (store.s.commits ?? 0) + 1
            if store.s.commits == 1 { store.save() }   // 성벽이 완성되면 바로 저장한다
        }
        try write(commit + commit + commit, "events.jsonl")
        feed.poll()
        XCTAssertEqual(launch().missed, 2)
        XCTAssertEqual(saved(), 3)
    }

    func testCrashDuringRotation() throws {
        let a = launch()
        try write(commit, "events.jsonl")
        a.feed.poll()
        a.store.save()
        try append(commit, "events.jsonl")
        try FileManager.default.moveItem(at: file("events.jsonl"), to: file("events.reading.jsonl"))
        try write(commit, "events.jsonl")
        XCTAssertEqual(launch().missed, 2)
        XCTAssertEqual(saved(), 3)
        XCTAssertFalse(exists("events.reading.jsonl"))
    }

    func testPartialLineWaitsForTheRest() throws {
        let a = launch()
        try write(tool + String(commit.prefix(20)), "events.jsonl")
        a.feed.poll()
        XCTAssertEqual(got.count, 1)
        XCTAssertEqual(got.first?.agent, .codex)
        try append(String(commit.dropFirst(20)), "events.jsonl")
        a.feed.poll()
        XCTAssertEqual(got.count, 2)
        XCTAssertEqual(got.last?.commit, true)
    }

    func testRotatesBigLogAndClearsOnFinish() throws {
        let a = launch()
        try write(String(repeating: tool, count: 4000) + "깨진 줄\n" + commit, "events.jsonl")
        a.feed.poll()
        XCTAssertEqual(got.count, 4001)
        XCTAssertFalse(exists("events.jsonl"))
        try write(commit, "events.jsonl")
        a.feed.finish()
        XCTAssertEqual(saved(), 2)
        XCTAssertFalse(exists("events.jsonl"))
        XCTAssertFalse(exists("events.reading.jsonl"))
    }

    func testReadOnlyLaunchLeavesLogAlone() throws {
        try write(commit, "events.jsonl")
        let a = launch(persist: false)
        XCTAssertEqual(a.missed, 0)
        try append(commit, "events.jsonl")
        a.feed.poll()
        a.feed.finish()
        XCTAssertEqual(got.count, 1)
        XCTAssertEqual(try text("events.jsonl"), commit + commit)
    }
}
