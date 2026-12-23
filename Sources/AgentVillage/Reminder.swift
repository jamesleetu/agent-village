import AppKit
import os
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
    private let log = Logger(subsystem: "com.jamesleetu.agentvillage", category: "reminder")
    /// 시스템 설정에서 알림이 막혀 있는가 (메뉴에 알려 준다)
    private(set) var blocked = false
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
        if scene.villagers.values.contains(where: { $0.state == .waiting }) { scene.dismissGone() }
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
        whenAllowed {}
    }

    /// 권한을 확인하고, 아직 묻지 않았으면 묻는다. 답을 기다리던 알림도 허용하면 이어서 간다.
    private func whenAllowed(_ go: @escaping () -> Void) {
        center?.requestAuthorization(options: [.alert, .sound]) { [weak self] ok, error in
            DispatchQueue.main.async {
                self?.log.notice("권한 \(ok) \(error?.localizedDescription ?? "", privacy: .public)")
                self?.blocked = !ok
                if ok { go() }
            }
        }
    }

    /// 설정에서 바꾼 권한을 다시 읽는다. 묻지는 않는다.
    func refreshBlocked() {
        center?.getNotificationSettings { [weak self] st in
            let off = st.authorizationStatus == .denied
            DispatchQueue.main.async { self?.blocked = off }
        }
    }

    static func openSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") { NSWorkspace.shared.open(u) }
    }

    private func notify(_ v: Villager, waited: TimeInterval) {
        let id = v.id, place = v.place
        send(id: id, title: "\(v.displayName) 주민이 승인을 기다려요",
             body: "\(max(1, Int(waited / 60)))분째 기다리고 있어요. 누르면 그 창으로 가요.", place: place) { [weak self] in
            // 권한을 묻는 사이에 승인했으면 보내지 않는다
            self?.scene.villagers[id]?.state == .waiting
        }
    }

    /// 메뉴에서 알림이 잘 오는지 시험한다. 누르면 가장 최근 세션으로 간다.
    func sendTest() {
        let v = scene.villagers.values.filter { !$0.place.isEmpty && !$0.agent.isChatApp }.max { $0.lastEvent < $1.lastEvent }
        send(id: "test", title: "승인 대기 알림 시험",
             body: v.map { "누르면 \($0.displayName) 주민의 창으로 가요." } ?? "알림이 잘 와요.", place: v?.place ?? SessionPlace()) { true }
    }

    private func send(id: String, title: String, body: String, place: SessionPlace, still: @escaping () -> Bool) {
        whenAllowed { [weak self] in
            guard let self, still() else { return }
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = body
            c.sound = .default
            // 앱을 다시 켜거나 주민이 떠난 뒤에 눌러도 갈 수 있게 자리를 함께 담는다
            c.userInfo = place.json
            self.center?.add(UNNotificationRequest(identifier: id, content: c, trigger: nil)) { [log = self.log] error in
                log.notice("알림 보냄 \(error?.localizedDescription ?? "성공", privacy: .public)")
            }
        }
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
        let q = r.notification.request
        DispatchQueue.main.async { [weak self] in
            let now = self?.scene.villagers[q.identifier]?.place
            let saved = SessionPlace(json: q.content.userInfo as? [String: Any] ?? [:])
            let ok = Jump.to(now ?? saved)
            self?.log.notice("알림 누름, 창 찾음 \(ok)")
            done()
        }
    }
}
