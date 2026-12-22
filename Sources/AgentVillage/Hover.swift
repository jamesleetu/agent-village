import AppKit
import SpriteKit

/// 앱을 앞으로 가져오지 않고도 첫 클릭을 받는 마을 화면.
final class VillageView: SKView {
    var onClick: (() -> Void)?
    var onMove: (() -> Void)?
    var onOther: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func rightMouseDown(with event: NSEvent) { onOther?() }
    override func otherMouseDown(with event: NSEvent) { onOther?() }
    override func scrollWheel(with event: NSEvent) { onOther?() }
    override func mouseMoved(with event: NSEvent) { onMove?() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
}

/// 마을은 평소 모든 클릭을 아래 창으로 통과시킨다.
/// 부르는 주민(🙋, ✅) 위에 커서를 잠깐 멈췄을 때만 클릭을 받고, 누를 수 있다는 표시를 한다.
/// 지나가다 누른 클릭, 드래그, 스크롤은 가로채지 않는다.
final class HoverGate {
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "villageClicks") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "villageClicks") }
    }
    private static let dwell: TimeInterval = 0.4
    private static let slack: CGFloat = 4   // 이만큼까지는 멈춘 것으로 본다

    private unowned let panel: NSPanel
    private unowned let view: VillageView
    private unowned let scene: VillageScene
    private let onJump: (String) -> Void
    private var target: String?
    private var anchor = NSPoint.zero
    private var since = Date()
    private var dismissed = false
    private(set) var armed = false
    var mouse: () -> NSPoint = { NSEvent.mouseLocation }   // 시험용으로 바꿀 수 있다

    init(panel: NSPanel, view: VillageView, scene: VillageScene, onJump: @escaping (String) -> Void) {
        self.panel = panel; self.view = view; self.scene = scene; self.onJump = onJump
        BackgroundCursor.allow()
        view.onMove = { [weak self] in self?.update() }
        view.onOther = { [weak self] in self?.dismiss() }
        view.onClick = { [weak self] in
            guard let self, self.armed, let id = self.target else { return }
            self.dismiss()
            self.onJump(id)
        }
    }

    func update() {
        let m = mouse()
        guard Self.enabled, panel.isVisible, panel.frame.contains(m), let id = caller(at: m) else {
            release()
            target = nil
            dismissed = false
            return
        }
        if id != target {
            release()
            target = id
            dismissed = false
            anchor = m
            since = Date()
        }
        if armed { NSCursor.pointingHand.set(); return }
        // 누른 채 지나가는 중(드래그)이거나 아직 움직이면 다시 센다
        if NSEvent.pressedMouseButtons != 0 || hypot(m.x - anchor.x, m.y - anchor.y) > Self.slack {
            anchor = m
            since = Date()
        }
        guard !dismissed, Date().timeIntervalSince(since) >= Self.dwell, !isCovered(m) else { return }
        armed = true
        panel.ignoresMouseEvents = false
        scene.hovered = id
        NSCursor.pointingHand.set()
    }

    /// 클릭을 다시 아래 창으로 통과시킨다.
    func release() {
        guard armed else { return }
        armed = false
        panel.ignoresMouseEvents = true
        scene.hovered = nil
        NSCursor.arrow.set()
    }

    /// 커서가 이 주민을 벗어날 때까지 다시 받지 않는다.
    private func dismiss() {
        release()
        dismissed = true
    }

    private func caller(at m: NSPoint) -> String? {
        let p = view.convert(panel.convertPoint(fromScreen: m), from: nil)
        return scene.callingVillager(at: view.convert(p, to: scene))?.id
    }

    /// "다른 창 위에 항상 표시"를 껐을 때, 그 자리가 다른 창에 가려져 있는가.
    private func isCovered(_ m: NSPoint) -> Bool {
        guard panel.level.rawValue < 0, let main = NSScreen.screens.first else { return false }
        let q = CGPoint(x: m.x, y: main.frame.maxY - m.y)   // 창 목록은 왼쪽 위가 원점이다
        let list = CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow, .excludeDesktopElements],
                                              CGWindowID(panel.windowNumber)) as? [[String: Any]] ?? []
        return list.contains { w in
            guard w[kCGWindowLayer as String] as? Int == 0,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b) else { return false }
            return r.contains(q)
        }
    }
}

/// 앞에 있지 않은 앱은 커서를 바꿀 수 없어서, 창 서버에 허용을 청한다.
/// 공개 API가 없어 이름으로 찾아 쓰고, 없으면 커서만 그대로 둔다 (이름표 강조는 그대로 보인다).
private enum BackgroundCursor {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    static func allow() {
        let h = dlopen(nil, RTLD_NOW)
        guard let c = dlsym(h, "CGSMainConnectionID"), let s = dlsym(h, "CGSSetConnectionProperty") else { return }
        let id = unsafeBitCast(c, to: MainConnection.self)()
        _ = unsafeBitCast(s, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}
