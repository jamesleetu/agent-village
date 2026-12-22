import Foundation
import Sparkle

/// Sparkle 자동 업데이트. 설치된 앱(.app)에서만 켠다 (터미널 실행·데모·촬영 땐 끈다).
final class Updater {
    private let controller: SPUStandardUpdaterController?

    init(enabled: Bool) {
        controller = enabled
            ? SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
            : nil
    }

    var isAvailable: Bool { controller != nil }
    var canCheck: Bool { controller?.updater.canCheckForUpdates ?? false }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    func checkNow() { controller?.checkForUpdates(nil) }
}
