import XCTest
@testable import AgentVillage

final class StoreTests: TempDirCase {
    private func store() -> Store { Store(persist: true, url: file("state.json")) }
    private func broken() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("state.broken-") }
    }

    func testRoundTrip() throws {
        let a = store()
        a.s.xp = 70; a.s.commits = 5; a.s.crates = ["image": 2]; a.s.cursor = EventCursor(file: 9, offset: 10)
        XCTAssertTrue(a.save())
        let b = store()
        XCTAssertEqual(b.s.xp, 70)
        XCTAssertEqual(b.s.commits, 5)
        XCTAssertEqual(b.s.crates, ["image": 2])
        XCTAssertEqual(b.s.cursor, EventCursor(file: 9, offset: 10))
    }

    func testReadsOldAndPartialFiles() throws {
        try write(#"{"xp":300,"tools":4,"turns":1,"downloads":2,"sessions":3,"crates":{},"stage":2}"#, "state.json")
        XCTAssertEqual(store().s.xp, 300)
        XCTAssertNil(store().s.cursor)
        try write(#"{"xp":12,"commits":-3,"stage":99,"새 항목":true}"#, "state.json")
        let s = store().s
        XCTAssertEqual(s.xp, 12)
        XCTAssertEqual(s.commits, 0)
        XCTAssertEqual(s.stage, 4)
        XCTAssertEqual(try broken(), [])
    }

    func testBrokenFileIsKeptAndBackupUsed() throws {
        let a = store(); a.s.xp = 500; a.save()
        _ = store()   // 켤 때 백업을 남긴다
        try write(#"{"xp":50"#, "state.json")
        let b = store()
        XCTAssertEqual(b.s.xp, 500)
        b.save()
        XCTAssertEqual(try text(XCTUnwrap(broken().first)), #"{"xp":50"#)
        XCTAssertEqual(store().s.xp, 500)
    }

    func testBrokenWithoutBackupStartsFreshButKeepsOriginal() throws {
        try write("", "state.json")
        XCTAssertEqual(store().s.xp, 0)
        XCTAssertEqual(try broken().count, 1)
    }

    func testReadOnlyNeverTouchesFiles() throws {
        try write("깨짐", "state.json")
        let r = Store(persist: false, load: true, url: file("state.json"))
        XCTAssertFalse(r.save())
        XCTAssertEqual(try text("state.json"), "깨짐")
        XCTAssertEqual(try broken(), [])
    }
}
