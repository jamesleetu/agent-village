import AppKit
import UserNotifications

/// 승인을 오래 기다리는 주민이 있으면 macOS 알림을 한 번 보낸다. 알림을 누르면 그 세션으로 간다.
final class WaitReminder: NSObject, UNUserNotificationCenterDelegate {
    static let choices = [0, 1, 3, 5, 10]   // 분, 0은 끔
    static var minutes: Int {
        get { UserDefaults.standard.object(forKey: "waitReminderMinutes") as? Int ?? 3 }
        set { UserDefaults.standard.set(newValue, forKey: "waitReminderMinutes") }
    }

    private unowned let scene: VillageScene
    private let threshold: () -> TimeInterval
    private let center: UNUserNotificationCenter?
    private var asked = false
    private var timer: Timer?

    /// enabled가 false면 시스템 알림 없이 마을 말풍선만 띄운다 (번들 없이 실행하면 알림을 쓸 수 없다).
    init(scene: VillageScene, enabled: Bool, after secs: TimeInterval?) {
        self.scene = scene
        threshold = { secs ?? TimeInterval(Self.minutes * 60) }
        center = enabled ? UNUserNotificationCenter.current() : nil
        super.init()
        center?.delegate = self
        let t = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.check() }
        t.tolerance = 1
        timer = t
    }

    private func check() {
        let limit = threshold()
        guard limit > 0 else { return }
        for v in scene.villagers.values {
            guard v.state == .waiting, let since = v.waitingSince, !v.reminded else { continue }
            askOnce()
            guard Date().timeIntervalSince(since) >= limit else { continue }
            if AgentProcess.isRunningCommand(agent: v.place.agentPID, since: since) {
                scene.resumeWork(v)
                continue
            }
            v.reminded = true
            scene.say("\(v.displayName) 주민이 승인을 기다려요 🔔", over: v.actor.node, lift: 30, secs: 8)
            notify(v, waited: Date().timeIntervalSince(since))
        }
    }

    /// 알림 권한은 처음으로 승인 대기가 생겼을 때 묻는다.
    private func askOnce() {
        guard !asked else { return }
        asked = true
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notify(_ v: Villager, waited: TimeInterval) {
        guard let center else { return }
        let c = UNMutableNotificationContent()
        c.title = "\(v.displayName) 주민이 승인을 기다려요"
        c.body = "\(max(1, Int(waited / 60)))분째 기다리고 있어요. 누르면 그 창으로 가요."
        c.sound = .default
        center.add(UNNotificationRequest(identifier: v.id, content: c, trigger: nil))
    }

    /// 더 기다리지 않는 주민의 알림은 치운다.
    func clear(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        center?.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let id = r.notification.request.identifier
        DispatchQueue.main.async { [weak self] in
            if let v = self?.scene.villagers[id] { Jump.to(v.place) }
            done()
        }
    }
}
