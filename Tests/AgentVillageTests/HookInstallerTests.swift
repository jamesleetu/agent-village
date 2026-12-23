import XCTest
@testable import AgentVillage

final class HookInstallerTests: TempDirCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        setenv("AGENTVILLAGE_SETTINGS", file("settings.json").path, 1)
    }
    override func tearDownWithError() throws {
        unsetenv("AGENTVILLAGE_SETTINGS")
        try super.tearDownWithError()
    }

    private func root(_ name: String = "settings.json") throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file(name))) as? NSDictionary)
    }

    private let original = """
    {"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}],"PreToolUse":[{"matcher":"Bash","hooks":[]}],"Custom":"그대로"}}
    """

    func testInstallThenUninstallRestoresEverythingElse() throws {
        try write(original, "settings.json")
        let before = try root()
        try HookTarget.claude.install()
        XCTAssertTrue(HookTarget.claude.isInstalled)
        XCTAssertFalse(HookTarget.claude.isOutdated)
        try HookTarget.claude.install()   // 두 번 넣어도 겹치지 않는다
        XCTAssertFalse(HookTarget.claude.isOutdated)
        try HookTarget.claude.uninstall()
        XCTAssertEqual(try root(), before)
        XCTAssertEqual(try text("settings.json.bak-agentvillage"), original)
    }

    func testCreatesMissingAndFillsEmptyFile() throws {
        try HookTarget.claude.install()
        XCTAssertTrue(HookTarget.claude.isInstalled)
        try write("\n", "settings.json")
        try HookTarget.claude.install()
        XCTAssertTrue(HookTarget.claude.isInstalled)
    }

    func testUnreadableFileIsNotOverwritten() throws {
        try write(original, "settings.json")
        try chmod(0o000, "settings.json")
        XCTAssertThrowsError(try HookTarget.claude.install())
        try chmod(0o600, "settings.json")
        XCTAssertEqual(try text("settings.json"), original)
    }

    func testUnexpectedShapesAreNotOverwritten() throws {
        for bad in ["{ 깨짐", "[]", #"{"hooks":[1]}"#, #"{"hooks":{"Stop":"x"}}"#] {
            try write(bad, "settings.json")
            XCTAssertThrowsError(try HookTarget.claude.install(), bad)
            XCTAssertEqual(try text("settings.json"), bad)
        }
    }

    func testStopsWhenBackupFails() throws {
        try write(original, "settings.json")
        try chmod(0o500, "")
        defer { try? chmod(0o700, "") }
        XCTAssertThrowsError(try HookTarget.claude.install())
        XCTAssertEqual(try text("settings.json"), original)
    }

    func testSymlinkIsKeptAndModePreserved() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: file("dotfiles"), withIntermediateDirectories: true)
        try write(original, "dotfiles/claude.json")
        try chmod(0o640, "dotfiles/claude.json")
        // 상대 경로 링크를 두 번 거친다
        try fm.createSymbolicLink(atPath: file("dotfiles/link.json").path, withDestinationPath: "claude.json")
        try fm.createSymbolicLink(atPath: file("settings.json").path, withDestinationPath: "dotfiles/link.json")
        try HookTarget.claude.install()
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: file("settings.json").path), "dotfiles/link.json")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: file("dotfiles/link.json").path), "claude.json")
        XCTAssertTrue(try text("dotfiles/claude.json").contains(HookInstaller.mark))
        XCTAssertEqual(try fm.attributesOfItem(atPath: file("dotfiles/claude.json").path)[.posixPermissions] as? Int, 0o640)
        XCTAssertEqual(try text("settings.json.bak-agentvillage"), original)
    }

    func testLinkLoopFails() throws {
        try FileManager.default.createSymbolicLink(atPath: file("settings.json").path, withDestinationPath: "settings.json")
        XCTAssertThrowsError(try HookTarget.claude.install())
    }
}
