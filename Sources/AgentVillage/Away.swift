import AppKit

/// 키보드·마우스 입력이 한동안 없거나 화면이 잠기면 "자리 비움"으로 본다.
/// 입력 내용은 보지 않고 마지막 입력 뒤 지난 시간만 읽는다 (권한 불필요).
final class AwayWatcher {
    private let threshold: TimeInterval
    private let simulate: (Double, Double)?
    private let onAway: (Date) -> Void
    private let onBack: () -> Void
    private var awaySince: Date?
    private var locked = false
    private let launched = Date()
    private var timer: Timer?

    init(threshold: TimeInterval, simulate: (Double, Double)?, onAway: @escaping (Date) -> Void, onBack: @escaping () -> Void) {
        self.threshold = threshold
        self.simulate = simulate
        self.onAway = onAway
        self.onBack = onBack
    }

    func start() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = true; self?.check()
        }
        dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = false; self?.check()
        }
        let wnc = NSWorkspace.shared.notificationCenter
        wnc.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.locked = true; self?.check()
        }
        wnc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.locked = false; self?.check()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.check() }
    }

    private func idleSeconds() -> Double {
        if let (a, b) = simulate {
            let t = Date().timeIntervalSince(launched)
            return (t >= a && t < b) ? threshold + 1 : 0
        }
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    private func check() {
        let idle = idleSeconds()
        let away = locked || idle >= threshold
        if away, awaySince == nil {
            let since = locked ? Date() : Date().addingTimeInterval(-idle)
            awaySince = since
            onAway(since)
        } else if !away, awaySince != nil {
            awaySince = nil
            onBack()
        }
    }
}
