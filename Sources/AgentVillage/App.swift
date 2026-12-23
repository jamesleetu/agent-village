import AppKit
import SpriteKit

struct LaunchOptions {
    var demo = false
    var snapshot: String?
    var snapDelay: Double = 8
    var scene = SceneOptions()
    var background = false
    var noHarbor = false
    var awayAfter: Double?
    var hoverTest = false      // 시험용: 커서가 부르는 주민 위에 있는 것처럼 하고 누른다
    var remindAfter: Double?   // 시험용: 승인 대기 알림까지 초
    var quiet = false   // 실제 이벤트를 받지 않는다 (측정용)
    var fps: Int?      // 지정하면 메뉴 설정 대신 이 값을 쓴다 (측정용)
    var paused = false
    var vsync = false   // 측정용: 예전처럼 화면 주사율 루프로 그린다
    var simulateAway: (Double, Double)?
    var stage: Int?          // 홍보·시험용: 이 단계까지 자란 마을로 시작
    var commits: Int?        // 홍보·시험용: 이만큼 커밋한 성벽으로 시작
    var buildWall: (Double, Double)?   // 홍보용: 시작 초, 간격 초로 커밋해 성벽을 완성한다
    var promo = false        // 홍보용 데모: Claude·Codex·대화 앱 손님이 섞여 나온다
    var record: String?      // 이 폴더에 프레임 PNG를 연속 저장하고 끝낸다
    var recordSecs: Double = 20
    var recordFPS: Double = 24

    static func parse(_ args: [String]) -> LaunchOptions {
        var o = LaunchOptions()
        var it = args.dropFirst().makeIterator()
        while let a = it.next() {
            switch a {
            case "--demo": o.demo = true
            case "--promo": o.demo = true; o.promo = true; o.scene.noRain = true
            case "--stage": o.stage = Int(it.next() ?? "")
            case "--build-wall":
                let parts = (it.next() ?? "").split(separator: ",").compactMap { Double($0) }
                if parts.count == 2, parts[1] > 0 { o.buildWall = (parts[0], parts[1]) }
            case "--commits": o.commits = Int(it.next() ?? "")
            case "--record": o.record = it.next()
            case "--record-secs": o.recordSecs = Double(it.next() ?? "") ?? 20
            case "--record-fps": o.recordFPS = Double(it.next() ?? "") ?? 24
            case "--snapshot": o.snapshot = it.next()
            case "--snap-delay": o.snapDelay = Double(it.next() ?? "") ?? 8
            case "--hour": o.scene.hour = Double(it.next() ?? "")
            case "--month": o.scene.month = Int(it.next() ?? "")
            case "--bg": o.background = true
            case "--no-harbor": o.noHarbor = true
            case "--no-persist": o.scene.persist = false
            case "--quiet": o.quiet = true; o.noHarbor = true; o.scene.persist = false
            case "--fps": o.fps = Int(it.next() ?? "")
            case "--paused": o.paused = true
            case "--vsync": o.vsync = true
            case "--away-after": o.awayAfter = Double(it.next() ?? "")
            case "--hover-test": o.hoverTest = true
            case "--remind-after": o.remindAfter = Double(it.next() ?? "")
            case "--simulate-away":
                let parts = (it.next() ?? "").split(separator: ",").compactMap { Double($0) }
                if parts.count == 2 { o.simulateAway = (parts[0], parts[1]) }
            default: break
            }
        }
        if o.demo { o.scene.persist = false }
        if let r = o.record, o.snapshot == nil { o.snapshot = r }   // 녹화도 스냅샷 경로(화면 주사율 그리기)를 탄다
        return o
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let opts: LaunchOptions
    let store: Store
    private var lock: InstanceLock?
    var panel: NSPanel!
    var skView: VillageView!
    var reminder: WaitReminder?
    var hover: HoverGate!
    var scene: VillageScene!
    var feed: EventFeed?
    var harbor: DownloadsWatcher?
    var menu: MenuBarController!
    var demo: Demo?
    var away: AwayWatcher?
    var presence: AppPresenceWatcher?
    var updater: Updater!
    var chatGuests: Bool {
        get { UserDefaults.standard.object(forKey: "chatGuests") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "chatGuests")
            if newValue { startPresence() } else { presence?.stop(); presence = nil }
        }
    }

    func startPresence() {
        guard presence == nil, !opts.demo else { return }
        presence = AppPresenceWatcher { [weak self] e in self?.scene.handle(e) }
        presence?.start()
    }
    let onboarding = OnboardingController()
    let stripHeight: CGFloat = 150

    init(opts: LaunchOptions) {
        self.opts = opts
        // 마을이 둘 떠 있으면 나중에 뜬 쪽은 기록을 건드리지 않는다. 업데이트로 다시 켜질 때를 위해 잠깐 기다려 본다.
        if opts.scene.persist && opts.snapshot == nil {
            for _ in 0..<10 {
                lock = InstanceLock(url: Paths.lock)
                if lock != nil { break }
                usleep(200_000)
            }
        }
        store = Store(persist: lock != nil, load: opts.scene.persist)
        if let st = opts.stage, Store.thresholds.indices.contains(st) {
            store.s.xp = Store.thresholds[st] + 10
            store.s.stage = st
            store.s.crates = ["image": 14, "doc": 9, "audio": 5, "video": 4, "app": 3]
        }
        if let n = opts.commits, !opts.scene.persist { store.s.commits = max(0, n) }
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let frame = stripFrame()
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        applyLevel()

        skView = VillageView(frame: NSRect(origin: .zero, size: frame.size))
        skView.allowsTransparency = true
        // 픽셀 마을은 초당 12장이면 충분하다. 늘 켜 두는 앱이라 전력을 아낀다.
        skView.preferredFramesPerSecond = opts.fps ?? 12
        skView.ignoresSiblingOrder = true
        panel.contentView = skView

        // 꺼져 있던 동안의 커밋은 마을을 그리기 전에 센다
        var missed = 0
        if !opts.demo && !opts.quiet {
            let logEvents = ProcessInfo.processInfo.environment["AGENTVILLAGE_EVENT_LOG"] != nil
            let started = Date()
            feed = EventFeed(store: store) { [weak self] e in
                if logEvents { fputs(String(format: "%.2f %@ %@\n", Date().timeIntervalSince(started), e.name, e.session), stderr) }
                self?.scene.handle(e)
            }
            missed = feed?.catchUp() ?? 0
        }

        scene = VillageScene(size: frame.size, store: store, opts: opts.scene)
        if opts.background { scene.backgroundColor = NSColor(calibratedRed: 0.55, green: 0.72, blue: 0.9, alpha: 1) }
        skView.presentScene(scene)
        hover = HoverGate(panel: panel, view: skView, scene: scene) { [weak self] id in self?.jump(to: id) }
        if opts.hoverTest { startHoverTest() }
        panel.orderFrontRegardless()
        if UserDefaults.standard.bool(forKey: "hidden") { panel.orderOut(nil) }

        // 마을이 가려지거나(전체 화면 앱, 화면 잠금, 다른 Space) 숨겨지면 그리기를 멈춘다
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: panel, queue: .main) { [weak self] _ in
            self?.updatePause()
        }
        power = PowerWatcher { [weak self] in self?.updatePause() }
        power?.start()
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.updatePause()
            }
        }
        updatePause()
        // 화면 주사율(최대 120Hz)로 깨어나는 디스플레이 링크 대신, 멈춰 둔 뷰를 우리 타이머로 한 장씩 그린다.
        if !opts.vsync && opts.snapshot == nil {
            scene.manualTick = true
            updatePause()
        }

        // 예전 방식(입력 통째 저장)이나 옛 경로의 훅을 새 도우미 방식으로 바꾼다. 설치된 앱에서만.
        if !opts.demo && opts.snapshot == nil && Bundle.main.bundlePath.hasSuffix(".app") {
            let upgraded = HookInstaller.upgradeIfNeeded()
            if !upgraded.isEmpty { NSLog("AgentVillage: 훅 갱신 %@", upgraded.map(\.title).joined(separator: ", ")) }
        }

        // 자동 업데이트: 설치된 .app으로 실행했을 때만 (데모·촬영 제외)
        updater = Updater(enabled: Bundle.main.bundlePath.hasSuffix(".app") && !opts.demo && opts.snapshot == nil)
        menu = MenuBarController(app: self)
        scene.onChange = { [weak self] in self?.menu.refreshTitle() }

        if !opts.demo && !opts.quiet {
            reminder = WaitReminder(scene: scene, enabled: Bundle.main.bundlePath.hasSuffix(".app"), after: opts.remindAfter)
            scene.onWaitOver = { [weak self] id in self?.reminder?.clear([id]) }
            feed?.start()
            if missed > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.scene.welcomeBack(commits: missed) }
            }
            if chatGuests { startPresence() }
        }
        if opts.demo {
            demo = Demo(scene: scene, promo: opts.promo, buildWall: opts.buildWall)
            demo?.start()
        } else if !opts.noHarbor {
            harbor = DownloadsWatcher { [weak self] c in self?.scene.receive(c) }
            harbor?.start()
        }

        let minutes = UserDefaults.standard.object(forKey: "awayMinutes") as? Double ?? 10
        away = AwayWatcher(threshold: opts.awayAfter ?? minutes * 60, simulate: opts.simulateAway,
                           onAway: { [weak self] since in self?.scene.beginAway(since: since) },
                           onBack: { [weak self] in self?.scene.endAway() })
        away?.start()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.relayout()
        }
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.store.save()
            self?.scene.dismissGone()
        }

        if opts.snapshot == nil && !opts.demo && !UserDefaults.standard.bool(forKey: "onboarded") {
            onboarding.show()
        }

        if let dir = opts.record {
            DispatchQueue.main.asyncAfter(deadline: .now() + opts.snapDelay) { [weak self] in self?.startRecording(into: dir) }
        } else if let path = opts.snapshot {
            DispatchQueue.main.asyncAfter(deadline: .now() + opts.snapDelay) { [weak self] in
                self?.writeSnapshot(to: path)
                exit(0)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 먼저 풀어서, 끝내는 사이에 온 훅이 요청 글귀를 남기지 않게 한다
        lock?.release()
        feed?.finish()
        store.save()
    }

    func stripFrame() -> NSRect {
        let screen = NSScreen.screens.first ?? NSScreen.main!
        let f = screen.frame, v = screen.visibleFrame
        return NSRect(x: f.minX, y: v.minY, width: f.width, height: stripHeight)
    }

    func relayout() {
        let f = stripFrame()
        panel.setFrame(f, display: true)
        skView.frame = NSRect(origin: .zero, size: f.size)
    }

    /// 실제 커서를 움직이지 않고 멈춤 → 표시 → 클릭 → 풀림을 차례로 돌려 본다.
    private func startHoverTest() {
        hover.mouse = { [weak self] in
            guard let self, let v = self.scene.villagers.values.first(where: { $0.state == .waiting }) else { return .zero }
            v.actor.node.position.x = v.actor.targetX   // 걸어가는 시간을 기다리지 않는다
            let p = self.skView.convert(CGPoint(x: v.actor.x * self.scene.S, y: 25), from: self.scene)
            return self.panel.convertPoint(toScreen: self.skView.convert(p, to: nil))
        }
        var was = false
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.hover.update()
            guard self.hover.armed != was else { return }
            was = self.hover.armed
            print("hover armed=\(was) passThrough=\(self.panel.ignoresMouseEvents)")
            guard was else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if let path = self.opts.snapshot { self.writeSnapshot(to: path + ".hover.png") }
                let at = self.panel.convertPoint(fromScreen: self.hover.mouse())
                if let e = NSEvent.mouseEvent(with: .leftMouseDown, location: at, modifierFlags: [], timestamp: 0, windowNumber: self.panel.windowNumber,
                                              context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { self.panel.sendEvent(e) }
            }
        }
    }

    func jump(to id: String) {
        if opts.hoverTest { print("jump \(id)") }
        guard let v = scene.villagers[id] else { return }
        if !Jump.to(v.place) { scene.say("창을 찾지 못했어요", over: v.actor.node, lift: 30) }
    }

    var alwaysOnTop: Bool {
        get { UserDefaults.standard.object(forKey: "alwaysOnTop") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "alwaysOnTop"); applyLevel() }
    }

    func applyLevel() {
        panel.level = alwaysOnTop ? .floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    var isHidden: Bool {
        get { !panel.isVisible }
        set {
            UserDefaults.standard.set(newValue, forKey: "hidden")
            if newValue { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
            updatePause()
        }
    }

    /// 마을이 보이는가 (숨김, 전체 화면 앱, 화면 잠금, 다른 Space면 아님).
    var shouldDraw: Bool { !opts.paused && panel.isVisible && panel.occlusionState.contains(.visible) }

    private var tick: Timer?
    var power: PowerWatcher?

    /// 지금 적용할 초당 장수 (움직임이 있을 때 기준)
    var effectivePreset: FramePreset {
        FramePreset.ecoOnBattery && PowerWatcher.onBattery ? .eco : FramePreset.saved
    }
    var currentFPS: Int { opts.fps ?? effectivePreset.busyFPS }

    func setPreset(_ p: FramePreset) { FramePreset.saved = p; updatePause() }
    func setEcoOnBattery(_ on: Bool) { FramePreset.ecoOnBattery = on; updatePause() }
    private var tickInterval: Double = 0
    private var oddFrame = false

    /// 그리기 타이머를 상황에 맞춘다.
    /// 보이면 초당 12번, 가려졌으면 1초에 한 번 다시 확인만 한다 (가려짐 알림을 놓쳐 멈춘 채 남지 않게).
    /// 사용자가 숨겼으면 타이머를 끈다.
    func updatePause() {
        guard opts.snapshot == nil else { return }
        guard scene?.manualTick == true else { skView.isPaused = !shouldDraw; return }
        let want: Double = (opts.paused || !panel.isVisible) ? 0 : (shouldDraw ? 1.0 / Double(currentFPS) : 1.0)
        if want != tickInterval {
            tick?.invalidate()
            tick = nil
            tickInterval = want
            if want > 0 {
                let t = Timer(timeInterval: want, repeats: true) { [weak self] _ in self?.onTick() }
                t.tolerance = want < 0.5 ? 0.02 : 0.3
                RunLoop.main.add(t, forMode: .common)
                tick = t
            }
        }
        if shouldDraw { skView.isPaused = false } else { skView.isPaused = true; hover.release() }
    }

    private func onTick() {
        // 보임 상태가 바뀌었는데 알림이 안 왔으면 여기서 맞춘다
        if shouldDraw != (tickInterval < 0.5) { updatePause(); return }
        guard shouldDraw else { return }
        hover.update()
        // 움직이는 게 있으면 초당 12장, 조용하면 그 절반
        oddFrame.toggle()
        if scene.busy || oddFrame { skView.isPaused = false }
    }

    /// 프레임을 일정 간격으로 PNG로 남긴다. 저장은 뒤 스레드에서 해서 그리기를 막지 않는다.
    func startRecording(into dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let q = DispatchQueue(label: "record", qos: .userInitiated)
        let total = Int(opts.recordSecs * opts.recordFPS)
        var n = 0
        Timer.scheduledTimer(withTimeInterval: 1 / opts.recordFPS, repeats: true) { [weak self] t in
            guard let self, let tex = self.skView.texture(from: self.scene) else { return }
            let img = tex.cgImage()
            let path = String(format: "%@/f%05d.png", dir, n)
            q.async {
                let url = URL(fileURLWithPath: path) as CFURL
                if let d = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) {
                    CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
                }
            }
            n += 1
            if n >= total {
                t.invalidate()
                q.async { DispatchQueue.main.async { print("recorded \(n) frames"); exit(0) } }
            }
        }
    }

    func writeSnapshot(to path: String) {
        guard let tex = skView.texture(from: scene) else { fputs("snapshot failed\n", stderr); return }
        let img = tex.cgImage()
        let url = URL(fileURLWithPath: path) as CFURL
        guard let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, img, nil)
        CGImageDestinationFinalize(dest)
        print("snapshot: \(path)")
    }
}

final class MenuBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private unowned let app: AppDelegate

    init(app: AppDelegate) {
        self.app = app
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refreshTitle()
    }

    func refreshTitle() {
        let r = app.scene.roster
        let waiting = r.filter { $0.state == .waiting }.count
        let done = r.filter { $0.state == .done }.count
        var t = "🏘"
        if waiting > 0 { t += " 🙋\(waiting)" }
        if done > 0 { t += " ✅\(done)" }
        item.button?.title = t
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = app.store.s
        let stage = min(s.stage, Store.stageNames.count - 1)
        let next = stage + 1 < Store.thresholds.count ? " · 다음 단계까지 \(Store.thresholds[stage + 1] - s.xp)" : ""
        menu.addItem(disabled("\(Store.stageNames[stage]) — 경험치 \(s.xp)\(next)"))
        menu.addItem(.separator())

        let roster = app.scene.roster
        if roster.isEmpty {
            menu.addItem(disabled("주민 없음 — Claude Code를 실행하면 나와요"))
        } else {
            for v in roster {
                let canJump = app.scene.villagers[v.id]?.place.isEmpty == false
                let item = NSMenuItem(title: "", action: canJump ? #selector(jumpTo(_:)) : nil, keyEquivalent: "")
                item.target = self
                item.representedObject = v.id
                let text = NSMutableAttributedString(
                    string: "\(v.icon) \(v.name)  ",
                    attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
                text.append(NSAttributedString(string: v.status, attributes: [.font: NSFont.systemFont(ofSize: 13)]))
                if !v.prompt.isEmpty {
                    let p = v.prompt.count > 48 ? String(v.prompt.prefix(47)) + "…" : v.prompt
                    text.append(NSAttributedString(string: "\n      “\(p)”", attributes: [
                        .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
                }
                item.attributedTitle = text
                item.image = swatch(v.shirt)
                item.isEnabled = canJump
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        if !app.scene.lastSummary.isEmpty {
            for (i, line) in app.scene.lastSummary.enumerated() {
                menu.addItem(disabled(i == 0 ? "🧓 " + line : "    " + line))
            }
            menu.addItem(.separator())
        }
        menu.addItem(disabled("도구 사용 \(s.tools) · 마친 일 \(s.turns) · 입항 화물 \(s.downloads)"))
        let crates = CargoKind.allCases.compactMap { k -> String? in
            guard let n = s.crates[k.rawValue], n > 0 else { return nil }
            return "\(k.icon)\(n)"
        }
        menu.addItem(disabled(app.scene.wall.commits == 0 ? "성벽: 커밋하면 한 칸씩 쌓여요" : "🧱 \(app.scene.wall.title) · 커밋 \(app.scene.wall.commits)개"))
        if !crates.isEmpty { menu.addItem(disabled("창고: " + crates.joined(separator: " "))) }
        menu.addItem(.separator())

        let frames = NSMenuItem(title: "화면 프레임: \(app.effectivePreset.title)", action: nil, keyEquivalent: "")
        let fsub = NSMenu()
        fsub.addItem(disabled("움직일 때 초당 장수 · 조용할 땐 절반"))
        for p in FramePreset.allCases {
            let i = NSMenuItem(title: "\(p.title) — \(p.detail)", action: #selector(pickPreset(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = p.rawValue
            i.state = FramePreset.saved == p ? .on : .off
            fsub.addItem(i)
        }
        fsub.addItem(.separator())
        let eco = NSMenuItem(title: "배터리 사용 중엔 절전", action: #selector(toggleEcoOnBattery), keyEquivalent: "")
        eco.target = self
        eco.state = FramePreset.ecoOnBattery ? .on : .off
        fsub.addItem(eco)
        if FramePreset.ecoOnBattery && PowerWatcher.onBattery {
            fsub.addItem(disabled("지금 배터리 사용 중이라 절전으로 그리는 중"))
        }
        frames.submenu = fsub
        menu.addItem(frames)

        let mins = WaitReminder.minutes
        let remind = NSMenuItem(title: "승인 대기 알림: \(mins == 0 ? "끔" : "\(mins)분 뒤")", action: nil, keyEquivalent: "")
        let rsub = NSMenu()
        for m in WaitReminder.choices {
            let i = NSMenuItem(title: m == 0 ? "끔" : "\(m)분 넘게 기다리면", action: #selector(pickReminder(_:)), keyEquivalent: "")
            i.target = self
            i.tag = m
            i.state = m == mins ? .on : .off
            rsub.addItem(i)
        }
        if let r = app.reminder {
            rsub.addItem(.separator())
            if r.blocked {
                let open = NSMenuItem(title: "알림이 막혀 있어요. 시스템 설정 열기…", action: #selector(openNotificationSettings), keyEquivalent: "")
                open.target = self
                rsub.addItem(open)
            } else {
                let t = NSMenuItem(title: "시험 알림 보내기", action: #selector(testReminder), keyEquivalent: "")
                t.target = self
                rsub.addItem(t)
            }
            r.refreshBlocked()
        }
        remind.submenu = rsub
        menu.addItem(remind)

        let clicks = NSMenuItem(title: "마을에서 주민 누르기", action: #selector(toggleClicks), keyEquivalent: "")
        clicks.target = self
        clicks.state = HoverGate.enabled ? .on : .off
        menu.addItem(clicks)

        let top = NSMenuItem(title: "다른 창 위에 항상 표시", action: #selector(toggleTop), keyEquivalent: "")
        top.target = self
        top.state = app.alwaysOnTop ? .on : .off
        menu.addItem(top)
        let hide = NSMenuItem(title: app.isHidden ? "마을 보이기" : "마을 숨기기", action: #selector(toggleHidden), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)

        for t in HookTarget.allCases where t.isPresent || t.isInstalled {
            let hooked = t.isInstalled
            let connect = NSMenuItem(title: hooked ? "\(t.title) 연결됨" : "\(t.title) 연결하기…", action: #selector(toggleHooks(_:)), keyEquivalent: "")
            connect.target = self
            connect.state = hooked ? .on : .off
            connect.representedObject = t.rawValue
            menu.addItem(connect)
        }
        let guests = NSMenuItem(title: "대화 앱 손님 (Claude 앱·ChatGPT)", action: #selector(toggleGuests), keyEquivalent: "")
        guests.target = self
        guests.state = app.chatGuests ? .on : .off
        menu.addItem(guests)
        let login = NSMenuItem(title: "로그인할 때 열기", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)
        let guide = NSMenuItem(title: "안내 보기", action: #selector(showGuide), keyEquivalent: "")
        guide.target = self
        menu.addItem(guide)

        let test = NSMenuItem(title: "구경하기", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (title, sel) in [("가짜 에이전트 불러오기", #selector(fakeAgent)), ("가짜 화물선 부르기", #selector(fakeShip)), ("축제 열기", #selector(party))] {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            i.target = self
            sub.addItem(i)
        }
        test.submenu = sub
        menu.addItem(test)
        menu.addItem(.separator())
        if app.updater.isAvailable {
            let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            let check = NSMenuItem(title: "업데이트 확인… (지금 \(v))", action: app.updater.canCheck ? #selector(checkUpdates) : nil, keyEquivalent: "")
            check.target = self
            menu.addItem(check)
            let auto = NSMenuItem(title: "자동으로 업데이트 확인", action: #selector(toggleAutoUpdate), keyEquivalent: "")
            auto.target = self
            auto.state = app.updater.automaticallyChecks ? .on : .off
            menu.addItem(auto)
        }
        let quit = NSMenuItem(title: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    /// 마을 속 주민의 옷 색과 같은 동그라미.
    private func swatch(_ c: UInt32) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
            NSColor(srgbRed: CGFloat((c >> 16) & 0xff) / 255, green: CGFloat((c >> 8) & 0xff) / 255,
                    blue: CGFloat(c & 0xff) / 255, alpha: 1).setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
    }

    private func disabled(_ t: String) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    @objc private func pickPreset(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let p = FramePreset(rawValue: raw) else { return }
        app.setPreset(p)
    }
    @objc private func jumpTo(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { app.jump(to: id) }
    }
    @objc private func pickReminder(_ sender: NSMenuItem) { WaitReminder.minutes = sender.tag }
    @objc private func testReminder() { app.reminder?.sendTest() }
    @objc private func openNotificationSettings() { WaitReminder.openSettings() }
    @objc private func toggleClicks() { HoverGate.enabled.toggle() }
    @objc private func checkUpdates() { app.updater.checkNow() }
    @objc private func toggleAutoUpdate() { app.updater.automaticallyChecks.toggle() }
    @objc private func toggleEcoOnBattery() { app.setEcoOnBattery(!FramePreset.ecoOnBattery) }
    @objc private func toggleGuests() { app.chatGuests.toggle() }
    @objc private func toggleHooks(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let t = HookTarget(rawValue: raw) else { return }
        do {
            if t.isInstalled {
                let a = NSAlert()
                a.messageText = "\(t.title) 연결을 끊을까요?"
                a.informativeText = "\(t.displayPath) 에서 마을 훅만 빼요. 다른 설정은 그대로예요."
                a.addButton(withTitle: "연결 끊기")
                a.addButton(withTitle: "취소")
                NSApp.activate(ignoringOtherApps: true)
                guard a.runModal() == .alertFirstButtonReturn else { return }
                try t.uninstall()
            } else {
                try t.install()
                if t == .codex {
                    let a = NSAlert()
                    a.messageText = "Codex에서 한 번 승인해 주세요"
                    a.informativeText = "Codex는 새 훅을 승인해야 실행해요. Codex를 열고 /hooks 에서 agent-village 훅을 승인하세요. (데스크톱 앱은 설정 > Hooks)"
                    NSApp.activate(ignoringOtherApps: true)
                    a.runModal()
                }
            }
        } catch {
            let a = NSAlert(error: error)
            NSApp.activate(ignoringOtherApps: true)
            a.runModal()
        }
    }
    @objc private func toggleLogin() { try? LoginItem.set(!LoginItem.isEnabled) }
    @objc private func showGuide() { app.onboarding.show() }
    @objc private func toggleTop() { app.alwaysOnTop.toggle() }
    @objc private func toggleHidden() { app.isHidden.toggle() }
    @objc private func fakeAgent() {
        if app.demo == nil { app.demo = Demo(scene: app.scene) }
        app.demo?.addSession()
    }
    @objc private func fakeShip() {
        let samples = ["여행사진.heic", "계약서_최종.pdf", "Xcode_27.xip", "playlist.mp3", "data.json"]
        app.scene.receive(Cargo(name: samples.randomElement()!, kind: .other).withKind())
    }
    @objc private func party() { app.scene.festival("오늘은 마을 축제! 🎉") }
}

extension Cargo {
    func withKind() -> Cargo { Cargo(name: name, kind: CargoKind.of(name)) }
}

/// 실제 Claude 없이 마을을 움직여 보는 가짜 에이전트들.
final class Demo {
    private unowned let scene: VillageScene
    private var timers: [Timer] = []
    private var count = 0
    private let promo: Bool
    private var names: [String] { promo ? ["shop-web", "api-server", "blog", "mobile-app", "shop-web"] : ["my-app", "my-app", "blog", "my-app", "pixel-game"] }
    private var agents: [AgentKind] { promo ? [.claude, .codex, .claude, .codex, .claude] : [.claude] }
    private let prompts = ["로그인 화면 버그 고쳐줘", "푸시 알림 설정 추가해 줘", "README 다듬어 줘", "테스트 실패 원인 찾아줘", "흔들다리 밸런스 조정"]
    private let tools = ["Bash", "Read", "Edit", "Grep", "WebSearch", "Write", "Bash", "Agent", "mcp__linear__get_issue", "Glob"]
    private let cargo = ["여름휴가.jpg", "회의록.pdf", "Figma.dmg", "lofi_beat.mp3", "openapi.yaml", "screen.mov", "report.xlsx"]

    private let buildWall: (Double, Double)?
    private var ids: [(id: String, cwd: String, agent: AgentKind)] = []

    init(scene: VillageScene, promo: Bool = false, buildWall: (Double, Double)? = nil) {
        self.scene = scene; self.promo = promo; self.buildWall = buildWall
    }

    /// 가장 오른쪽 주민이 이어서 커밋해, 지금 쌓는 성벽 단계를 완성한다.
    private func commitUntilComplete(every gap: Double) {
        let goal = (scene.wall.level + 1) * Wall.slots
        let x = { [scene] (id: String) in scene.villagers[id]?.actor.x ?? 0 }
        guard let who = ids.max(by: { x($0.id) < x($1.id) }) else { return }
        let t = Timer.scheduledTimer(withTimeInterval: gap, repeats: true) { [weak self] t in
            guard let self, self.scene.wall.commits < goal else {
                t.invalidate()
                self?.send(HookEvent(name: "Stop", session: who.id, cwd: who.cwd), who.agent)
                return
            }
            var e = HookEvent(name: "PostToolUse", session: who.id, cwd: who.cwd, tool: "Bash")
            e.commit = true
            self.send(e, who.agent)
        }
        timers.append(t)
    }

    private func send(_ e: HookEvent, _ agent: AgentKind) {
        var e = e
        e.agent = agent
        scene.handle(e)
    }

    func start() {
        for _ in 0..<4 { addSession() }
        if let (start, gap) = buildWall {
            DispatchQueue.main.asyncAfter(deadline: .now() + start) { [weak self] in self?.commitUntilComplete(every: gap) }
        }
        if promo {
            // 대화 앱 손님 둘
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.send(HookEvent(name: "SessionStart", session: "app:chatgpt", cwd: "/" + AgentKind.chatgpt.title), .chatgpt)
                self?.send(HookEvent(name: "AppFocus", session: "app:chatgpt", cwd: "/" + AgentKind.chatgpt.title), .chatgpt)
                self?.send(HookEvent(name: "SessionStart", session: "app:claude", cwd: "/" + AgentKind.claudeApp.title), .claudeApp)
            }
        }
        let t = Timer.scheduledTimer(withTimeInterval: 14, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.scene.receive(Cargo(name: self.cargo.randomElement()!, kind: .other).withKind())
        }
        timers.append(t)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self else { return }
            self.scene.receive(Cargo(name: "lofi_beat.mp3", kind: .audio))
            self.scene.receive(Cargo(name: "여름휴가.jpg", kind: .image))
        }
    }

    func addSession() {
        let id = "demo-\(count)"
        let cwd = "/Users/demo/\(names[count % names.count])"
        let prompt = prompts[count % prompts.count]
        let agent = agents[count % agents.count]
        count += 1
        ids.append((id, cwd, agent))
        var step = Int.random(in: 0..<6)
        send(HookEvent(name: "SessionStart", session: id, cwd: cwd), agent)
        send(HookEvent(name: "UserPromptSubmit", session: id, cwd: cwd, prompt: prompt), agent)
        // 첫 순간부터 다양한 모습이 보이도록 사람마다 다른 단계에서 시작
        // 성벽 촬영 때는 화면 안의 정해진 자리(대장간, 장터, 광장)에서 일한다
        let fixed = buildWall == nil ? nil : ["Bash", "mcp__linear__get_issue", "TodoWrite", "Bash"][(count - 1) % 4]
        let opening = fixed ?? ["Bash", "Read", "Edit"][(count - 1) % 3]
        send(HookEvent(name: "PreToolUse", session: id, cwd: cwd, tool: opening), agent)
        guard fixed == nil else { return }
        if count == 3 { send(HookEvent(name: "PermissionRequest", session: id, cwd: cwd, tool: "Bash"), agent) }
        let t = Timer.scheduledTimer(withTimeInterval: Double.random(in: 3.5...6), repeats: true) { [weak self] _ in
            guard let self else { return }
            step += 1
            let phase = step % 12
            if phase == 9 {
                self.send(HookEvent(name: "PermissionRequest", session: id, cwd: cwd, tool: "Bash"), agent)
            } else if phase == 10 {
                self.send(HookEvent(name: "Stop", session: id, cwd: cwd), agent)
            } else if phase == 11 {
                self.send(HookEvent(name: "UserPromptSubmit", session: id, cwd: cwd), agent)
            } else {
                let tool = self.tools.randomElement()!
                var done = HookEvent(name: "PostToolUse", session: id, cwd: cwd, tool: tool)
                done.commit = self.buildWall == nil && tool == "Bash" && Bool.random()
                self.send(done, agent)
                self.send(HookEvent(name: "PreToolUse", session: id, cwd: cwd, tool: tool), agent)
            }
        }
        timers.append(t)
    }
}
