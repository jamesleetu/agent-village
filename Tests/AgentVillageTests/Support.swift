import XCTest

/// 시험마다 빈 임시 폴더를 쓴다. 실제 설정과 마을 기록은 건드리지 않는다.
class TempDirCase: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("agentvillage-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: dir) }

    func file(_ name: String) -> URL { dir.appendingPathComponent(name) }
    func write(_ s: String, _ name: String) throws { try s.write(to: file(name), atomically: false, encoding: .utf8) }
    func text(_ name: String) throws -> String { try String(contentsOf: file(name), encoding: .utf8) }
    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: file(name).path) }
    func append(_ s: String, _ name: String) throws {
        let h = try FileHandle(forWritingTo: file(name))
        try h.seekToEnd()
        try h.write(contentsOf: Data(s.utf8))
        try h.close()
    }
    func chmod(_ mode: Int, _ name: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file(name).path)
    }
}
