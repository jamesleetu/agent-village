import SpriteKit

enum Station: String {
    case library, workshop, forge, market, square, gate

    var title: String {
        switch self {
        case .library: "도서관"; case .workshop: "목공소"; case .forge: "대장간"
        case .market: "장터"; case .square: "광장"; case .gate: "먼 길"
        }
    }

    static func of(tool: String) -> Station {
        if tool.hasPrefix("mcp__") { return .market }
        switch tool {
        case "Bash", "BashOutput", "KillShell", "KillBash", "Monitor", "exec_command", "shell", "local_shell", "write_stdin": return .forge
        case "Edit", "Write", "MultiEdit", "NotebookEdit", "apply_patch": return .workshop
        case "Read", "Grep", "Glob", "LS", "LSP", "Skill", "ToolSearch", "view_image", "read_file", "list_dir", "grep_files": return .library
        case "WebSearch", "WebFetch", "web_search": return .gate
        default: return .square
        }
    }
}

enum VState: Equatable {
    case idle, thinking, working(Station), waiting, done, away, leaving
}

/// 화면 위를 걸어 다니는 모든 사람 (에이전트, 짐꾼, 악사, 견습생).
final class Actor {
    let node = SKSpriteNode()
    var textures: [Pose: SKTexture] = [:]
    var targetX: CGFloat
    var speed: CGFloat = 30

    init(x: CGFloat, shirt: UInt32, hair: UInt32, skin: UInt32, hat: UInt32? = nil) {
        targetX = x
        for p in Pose.allCases { textures[p] = Sprites.villager(p, shirt: shirt, hair: hair, skin: skin, hat: hat) }
        node.texture = textures[.stand]
        node.size = CGSize(width: 7, height: 11)
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.position = CGPoint(x: x, y: 4)
        node.zPosition = 20
    }

    var x: CGFloat { node.position.x }
    var arrived: Bool { abs(targetX - x) < 0.6 }

    /// 목표로 한 걸음. 걷는 중이면 true.
    func walk(_ dt: CGFloat, _ t: TimeInterval) -> Bool {
        let dx = targetX - x
        guard abs(dx) >= 0.6 else { return false }
        let step = min(abs(dx), speed * dt)
        node.position.x += dx > 0 ? step : -step
        node.xScale = dx > 0 ? 1 : -1
        node.texture = textures[Int(t * 6) % 2 == 0 ? .walk1 : .walk2]
        return true
    }

    func face(_ toX: CGFloat) { node.xScale = toX >= x ? 1 : -1 }
}

final class Villager {
    let id: String
    var name: String
    let actor: Actor
    var state: VState = .idle
    var lastEvent = Date()
    var lastStation: Station = .square
    var lastTool = ""
    var homeX: CGFloat
    var wanderAt: TimeInterval = 0
    var cheerUntil: TimeInterval = 0
    var apprentices: [Actor] = []
    var tag = SKNode()
    let leader = SKSpriteNode()
    var tagKey = ""
    let shirt: UInt32
    var number = 1
    var prompt = ""
    var duplicate = false
    var place = SessionPlace()
    /// 같은 에이전트 번호를 두 번 이상 봤는가. 훅마다 잠깐 떴다 사라지는 프로세스를 에이전트로 잘못 알지 않게 한다.
    var agentConfirmed = false
    /// 승인을 기다리기 시작한 때와, 이번 기다림을 이미 알렸는지
    var waitingSince: Date?
    var reminded = false

    let agent: AgentKind

    init(id: String, name: String, homeX: CGFloat, shirt: UInt32, number: Int, agent: AgentKind) {
        self.id = id
        self.name = name
        self.homeX = homeX
        self.shirt = shirt
        self.number = number
        self.agent = agent
        let h = stableHash(id + name)
        // 어디서 왔는지 모자로 구분한다: Claude Code는 맨머리, Codex는 검은 베레, 대화 앱 손님은 여행자 두건
        let hat: UInt32?
        switch agent {
        case .claude: hat = nil
        case .codex: hat = 0x2d3436
        case .claudeApp: hat = 0xe17055
        case .chatgpt: hat = 0x00a884
        }
        actor = Actor(x: homeX, shirt: shirt,
                      hair: C.hairs[Int((h >> 8) % UInt64(C.hairs.count))],
                      skin: C.skins[Int((h >> 16) % UInt64(C.skins.count))], hat: hat)
    }

    /// 같은 이름이 둘 이상이면 ①②③ 번호를 붙인다.
    var displayName: String {
        let base = duplicate ? "\(name) \(circled(number))" : name
        return agent == .codex ? base + " · Codex" : base
    }

    /// 지금 하는 일을 한눈에 보여 주는 아이콘.
    var icon: String {
        switch state {
        case .idle: "😌"
        case .thinking: agent.isChatApp ? "💬" : "💭"
        case .working(let s):
            switch s {
            case .forge: "🔨"; case .workshop: "🪚"; case .library: "📖"
            case .market: "🛒"; case .gate: "🧭"; case .square: "📝"
            }
        case .waiting: "🙋"
        case .done: "✅"
        case .away: "🧭"
        case .leaving: "🏠"
        }
    }

    var statusText: String {
        switch state {
        case .idle: agent.isChatApp ? "앱 켜 둠 — 쉬는 중" : "광장에서 쉬는 중"
        case .thinking: agent.isChatApp ? "대화하는 중" : "궁리하는 중"
        case .working(let s): "\(s.title)에서 \(lastTool)"
        case .waiting: "승인 필요 — 누르면 그 창으로 가요"
        case .done: "일 마침 — 누르면 그 창으로 가요"
        case .away: "먼 길에서 \(lastTool)"
        case .leaving: "집으로 돌아가는 중"
        }
    }
}

func circled(_ n: Int) -> String {
    let marks = ["①", "②", "③", "④", "⑤", "⑥", "⑦", "⑧", "⑨", "⑩"]
    return n >= 1 && n <= marks.count ? marks[n - 1] : "#\(n)"
}

/// 이름표: 위는 옷 색 테두리의 이름 알약(상태 아이콘 포함), 아래는 마지막 요청 한 줄.
func makeTag(icon: String, name: String, shirt: UInt32, state: VState, caption: String, hovered: Bool = false) -> SKNode {
    let n = SKNode()
    let bg: SKColor, fg: SKColor
    var text = "\(icon) \(name)"
    switch state {
    case .waiting: bg = skColor(0xf39c12, 0.95); fg = .black; text += " · 승인 필요"
    case .done: bg = skColor(0x27ae60, 0.95); fg = .white; text += " · 완료"
    default: bg = SKColor(white: 0.1, alpha: 0.8); fg = .white
    }
    if hovered { text = "\(icon) \(name) · 눌러서 창으로 가기" }
    let label = SKLabelNode(text: text)
    label.fontName = "AppleSDGothicNeo-Bold"; label.fontSize = 11; label.fontColor = fg
    label.verticalAlignmentMode = .center; label.horizontalAlignmentMode = .center
    let w = label.frame.width + 14, h: CGFloat = 18
    let pill = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: h / 2)
    pill.fillColor = bg
    pill.strokeColor = hovered ? .white : skColor(shirt)
    pill.lineWidth = hovered ? 3 : 2
    let top = SKNode()
    top.position = CGPoint(x: 0, y: caption.isEmpty ? 9 : 22)
    top.addChild(pill); top.addChild(label)
    if hovered { top.setScale(1.12) }
    n.addChild(top)
    if !caption.isEmpty {
        for (dx, dy, color) in [(CGFloat(1), CGFloat(-1), SKColor(white: 0, alpha: 0.75)), (0, 0, SKColor(white: 1, alpha: 0.95))] {
            let c = SKLabelNode(text: caption)
            c.fontName = "AppleSDGothicNeo-Medium"; c.fontSize = 10; c.fontColor = color
            c.verticalAlignmentMode = .center; c.horizontalAlignmentMode = .center
            c.position = CGPoint(x: dx, y: 5 + dy)
            n.addChild(c)
        }
    }
    return n
}

func makePill(_ text: String, bg: SKColor, fg: SKColor = .white, size: CGFloat = 11) -> SKNode {
    let label = SKLabelNode(text: text)
    label.fontName = "AppleSDGothicNeo-Bold"; label.fontSize = size; label.fontColor = fg
    label.verticalAlignmentMode = .center; label.horizontalAlignmentMode = .center
    let w = label.frame.width + 12, h = size + 7
    let shape = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: h / 2)
    shape.fillColor = bg; shape.strokeColor = .clear
    let n = SKNode()
    n.addChild(shape); n.addChild(label)
    return n
}

final class Bubble {
    let node: SKNode
    weak var anchor: SKNode?
    var fixed: CGPoint?
    var lift: CGFloat
    var expires: TimeInterval
    init(node: SKNode, anchor: SKNode?, fixed: CGPoint?, lift: CGFloat, expires: TimeInterval) {
        self.node = node; self.anchor = anchor; self.fixed = fixed; self.lift = lift; self.expires = expires
    }
}

struct SceneOptions {
    var hour: Double?
    var month: Int?
    var persist = true
    var noRain = false   // 홍보 촬영용
}

final class VillageScene: SKScene {
    let S: CGFloat = 3
    let store: Store
    var opts: SceneOptions
    var onChange: (() -> Void)?
    /// true면 한 장 그린 뒤 스스로 멈춘다 (앱 타이머가 다시 깨운다).
    var manualTick = false
    /// 지금 움직이는 것이 있는가 (걷는 사람, 배, 축제, 말풍선). 없으면 앱이 프레임을 줄인다.
    private(set) var busy = true

    private let world = SKNode()
    private let statics = SKNode()
    private let actors = SKNode()
    private let fx = SKNode()
    private let ui = SKNode()

    private(set) var W: CGFloat = 400
    private var squareX: CGFloat = 0
    private var stationX: [Station: CGFloat] = [:]
    private var houseXs: [CGFloat] = []
    private var waterFrom: CGFloat = 0
    private var pierEnd: CGFloat = 0
    private var dockX: CGFloat = 0
    private var warehouseDoor: CGFloat = 0

    private(set) var villagers: [String: Villager] = [:]
    private var order: [String] = []

    private var fire: SKSpriteNode?
    private var water: SKSpriteNode?
    private var waterFrames: [SKTexture] = []
    private var lights: [SKSpriteNode] = []
    private var forgeGlow: SKSpriteNode?
    private var forgeSmoke: SKEmitterNode?
    private var stars: [SKSpriteNode] = []
    private var rain: SKEmitterNode?
    private var rainUntil = Date.distantPast
    private var nextWeatherRoll = Date()
    private let crateStack = SKNode()

    private enum ShipState { case away, arriving, docked, leaving }
    private let ship = SKSpriteNode(texture: Sprites.ship())
    private var shipState = ShipState.away
    private var manifest: [Cargo] = []
    private var cargoQueue: [Cargo] = []
    private var porter: Actor!
    private var elder: Actor!

    /// 사용자가 자리를 비운 동안 일어난 일.
    struct AwayLog {
        var since = Date()
        var done: [String] = []
        var asked: [String] = []
        var tools = 0
        var commits = 0
        var cargo = 0
        var grew: [String] = []
    }
    private(set) var awayLog: AwayLog?
    private(set) var lastSummary: [String] = []
    private var board: SKNode?
    /// 이장이 서 있는 자리: 집들 끝, 일터 이름표와 떨어진 곳.
    private var elderSpot: CGFloat { (houseXs.last ?? 20) + 13 }
    private var porterCarry: Cargo?
    private let carried = SKSpriteNode()
    private var minstrels: [(actor: Actor, playUntil: TimeInterval, leaving: Bool, notes: SKEmitterNode)] = []

    private var bubbles: [Bubble] = []
    private weak var wallBubble: Bubble?
    private var lastT: TimeInterval = 0
    private var now: TimeInterval = 0
    private var envClock: TimeInterval = -10
    private var builtSeason: Season?
    private var builtStage = -1
    private var wallNode: SKSpriteNode?

    init(size: CGSize, store: Store, opts: SceneOptions) {
        self.store = store
        self.opts = opts
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .resizeFill
        world.setScale(S)
        addChild(world)
        addChild(ui)
        ui.zPosition = 100
        world.addChild(statics)
        world.addChild(actors)
        world.addChild(fx)
        actors.zPosition = 20
        fx.zPosition = 40
        ship.anchorPoint = CGPoint(x: 0.5, y: 0)
        ship.zPosition = 5
        ship.isHidden = true
        world.addChild(ship)
        carried.anchorPoint = CGPoint(x: 0.5, y: 0)
        carried.position = CGPoint(x: 0, y: 11)
        carried.size = CGSize(width: 4, height: 4)
        carried.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: 시간과 계절

    var hour: Double {
        if let h = opts.hour { return h }
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
    }
    var season: Season { Season.of(month: opts.month ?? Calendar.current.component(.month, from: Date())) }

    /// 0 = 한낮, 1 = 한밤.
    var darkness: CGFloat {
        let h = hour
        switch h {
        case 7..<17: return 0
        case 17..<19: return CGFloat((h - 17) / 2)
        case 5..<7: return CGFloat(1 - (h - 5) / 2)
        default: return 1
        }
    }

    // MARK: 배치

    override func didChangeSize(_ oldSize: CGSize) {
        guard size.width > 10 else { return }
        layoutWorld()
    }

    func layoutWorld() {
        W = floor(size.width / S)
        let stage = store.s.stage
        let season = self.season
        let winter = season == .winter
        builtSeason = season
        builtStage = stage
        statics.removeAllChildren()
        lights.removeAll()
        stars.removeAll()
        forgeGlow = nil
        forgeSmoke = nil
        rain = nil

        waterFrom = W - 62
        squareX = floor(W * 0.56)
        let libraryX = floor(W * 0.36), workshopX = floor(W * 0.46), forgeX = floor(W * 0.70)
        let marketX = squareX + 30
        let warehouseX = waterFrom - 22
        warehouseDoor = warehouseX
        pierEnd = waterFrom + 32
        dockX = pierEnd + 9

        var occupied: [ClosedRange<CGFloat>] = []
        func place(_ tex: SKTexture, x: CGFloat, y: CGFloat = 4, z: CGFloat = 2, light: SKTexture? = nil) -> SKSpriteNode {
            let s = SKSpriteNode(texture: tex)
            s.anchorPoint = CGPoint(x: 0.5, y: 0)
            s.position = CGPoint(x: x, y: y)
            s.zPosition = z
            statics.addChild(s)
            if let light {
                let l = SKSpriteNode(texture: light)
                l.anchorPoint = s.anchorPoint
                l.zPosition = 0.1
                l.userData = ["light": true]
                l.alpha = 0
                s.addChild(l)
                lights.append(l)
            }
            occupied.append((x - tex.size().width / 2 - 2)...(x + tex.size().width / 2 + 2))
            return s
        }

        // 땅과 물
        let plaza = Int(squareX - 24)...Int(squareX + 24)
        let ground = SKSpriteNode(texture: Sprites.ground(width: Int(W), season: season, plaza: plaza, waterFrom: Int(waterFrom)))
        ground.anchorPoint = .zero
        ground.zPosition = -10
        statics.addChild(ground)
        waterFrames = (0..<3).map { Sprites.water(width: Int(W - waterFrom), frame: $0) }
        let w = SKSpriteNode(texture: waterFrames[0])
        w.anchorPoint = .zero
        w.position = CGPoint(x: waterFrom, y: 0)
        w.zPosition = 6
        statics.addChild(w)
        water = w
        let pier = SKSpriteNode(texture: Sprites.pier(width: Int(pierEnd - waterFrom + 2)))
        pier.anchorPoint = .zero
        pier.position = CGPoint(x: waterFrom - 2, y: -1)
        pier.zPosition = 7
        statics.addChild(pier)
        occupied.append(waterFrom - 4...W)

        wallNode = nil
        rebuildWall()

        // 마을 입구
        _ = place(Sprites.gate(), x: 5)

        // 집
        let houseCount = [2, 3, 5, 7, 9][min(stage, 4)]
        let roofs = [C.roofRed, C.roofGreen, C.roofBlue, C.roofDark]
        houseXs = (0..<houseCount).map { 22 + CGFloat($0) * 16 }
        for (i, hx) in houseXs.enumerated() {
            let (t, l) = Sprites.house(roof: roofs[i % roofs.count], winter: winter)
            _ = place(t, x: hx, light: l)
        }

        // 일터
        let (lt, ll) = Sprites.library(winter: winter)
        _ = place(lt, x: libraryX, light: ll)
        let (wt, wl) = Sprites.workshop(winter: winter)
        _ = place(wt, x: workshopX, light: wl)
        let (ft, fl) = Sprites.forge(winter: winter)
        let forge = place(ft, x: forgeX, light: fl)
        forgeGlow = lights.last
        _ = forge
        let smoke = makeEmitter(color: SKColor(white: 0.75, alpha: 1), rate: 0, life: 3.5, speed: 3, size: CGSize(width: 2, height: 2), range: 0.5)
        smoke.emissionAngle = .pi / 2
        smoke.emissionAngleRange = 0.4
        smoke.particleAlphaSpeed = -0.25
        smoke.xAcceleration = -0.6
        smoke.position = CGPoint(x: forgeX + 1, y: 4 + 13)
        smoke.zPosition = 3
        statics.addChild(smoke)
        forgeSmoke = smoke

        let fireNode = place(Sprites.campfire(0), x: squareX, z: 3)
        fireNode.userData = ["light": true]
        fire = fireNode

        _ = place(Sprites.warehouse(winter: winter), x: warehouseX)
        crateStack.removeFromParent()
        crateStack.position = CGPoint(x: warehouseX - 12, y: 4)
        crateStack.zPosition = 4
        statics.addChild(crateStack)
        occupied.append((warehouseX - 18)...(warehouseX - 7))
        rebuildCrates()

        if stage >= 1 { _ = place(Sprites.market(), x: marketX) }
        if stage >= 2 {
            let (t, l) = Sprites.lighthouse()
            _ = place(t, x: waterFrom - 7, light: l)
        }
        if stage >= 3 {
            let (t, l) = Sprites.tower(banner: stage >= 4 ? 0xd4af37 : C.roofRed, winter: winter)
            _ = place(t, x: floor(W * 0.80), light: l)
        }

        stationX = [
            .library: libraryX, .workshop: workshopX + 6, .forge: forgeX + 3,
            .market: stage >= 1 ? marketX : squareX + 12, .square: squareX, .gate: -14,
        ]

        // 빈자리에 나무
        var x: CGFloat = 12
        while x < waterFrom - 6 {
            let r = stableHash("tree\(Int(x))")
            let span = (x - 6)...(x + 6)
            let plazaRange = (squareX - 26)...(squareX + 26)
            let free = !occupied.contains { $0.overlaps(span) } && !plazaRange.overlaps(span)
            if free && r % 3 != 0 {
                let tex = r % 2 == 0 ? Sprites.pine(winter: winter, seed: r) : Sprites.oak(season: season, seed: r)
                let t = SKSpriteNode(texture: tex)
                t.anchorPoint = CGPoint(x: 0.5, y: 0)
                t.position = CGPoint(x: x, y: 3)
                t.zPosition = 1
                statics.addChild(t)
                occupied.append(span)
            }
            x += 7 + CGFloat(r % 5)
        }

        // 별
        for i in 0..<18 {
            let r = stableHash("star\(i)")
            let s = SKSpriteNode(texture: Sprites.dot)
            s.size = CGSize(width: 1, height: 1)
            s.position = CGPoint(x: CGFloat(r % UInt64(max(W, 1))), y: 24 + CGFloat((r >> 12) % UInt64(max(4, size.height / S - 26))))
            s.userData = ["light": true]
            s.color = skColor(0xfff6d5)
            s.colorBlendFactor = 1
            s.alpha = 0
            s.zPosition = -20
            statics.addChild(s)
            stars.append(s)
        }

        // 계절 날씨
        let top: CGFloat = floor(size.height / S)
        switch season {
        case .winter:
            let snow = makeEmitter(color: skColor(C.white), rate: W / 70, life: 6, speed: 5, size: CGSize(width: 1, height: 1), range: W)
            snow.xAcceleration = -0.3
            snow.position = CGPoint(x: W / 2, y: top)
            statics.addChild(snow)
        case .spring:
            let petals = makeEmitter(color: skColor(0xf5b7c8), rate: W / 160, life: 9, speed: 3, size: CGSize(width: 1, height: 1), range: W)
            petals.xAcceleration = -0.8
            petals.position = CGPoint(x: W / 2, y: top)
            statics.addChild(petals)
        case .autumn:
            let leaves = makeEmitter(color: skColor(0xd9822b), rate: W / 160, life: 8, speed: 3.5, size: CGSize(width: 1, height: 1), range: W)
            leaves.xAcceleration = -1
            leaves.position = CGPoint(x: W / 2, y: top)
            statics.addChild(leaves)
        case .summer:
            break
        }

        // 걷던 사람들은 새 자리로
        for v in villagers.values {
            v.homeX = houseXs[abs(order.firstIndex(of: v.id) ?? 0) % max(houseXs.count, 1)]
            retarget(v)
        }
        if porter == nil {
            porter = Actor(x: warehouseDoor, shirt: 0x5d4e37, hair: C.hairs[1], skin: C.skins[2], hat: 0x34495e)
            porter.speed = 22
            porter.node.addChild(carried)
            actors.addChild(porter.node)
        }
        porter.targetX = warehouseDoor
        porter.node.position.x = min(porter.x, pierEnd)
        if elder == nil {
            elder = Actor(x: elderSpot, shirt: 0x6c3483, hair: 0xdddddd, skin: C.skins[0], hat: 0x4a235a)
            elder.speed = 12
            actors.addChild(elder.node)
        }
        elder.targetX = awayLog == nil ? elderSpot : (houseXs.first ?? 20)
        elder.node.position.x = elder.targetX
        if shipState == .docked { ship.position.x = dockX }
        ship.position.y = 2
        envClock = -10
    }

    private func makeEmitter(color: SKColor, rate: CGFloat, life: CGFloat, speed: CGFloat, size: CGSize, range: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = Sprites.dot
        e.particleBirthRate = rate
        e.particleLifetime = life
        e.particleLifetimeRange = life * 0.3
        e.particleSpeed = speed
        e.particleSpeedRange = speed * 0.4
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = 0.25
        e.particlePositionRange = CGVector(dx: range, dy: 0)
        e.particleSize = size
        e.particleColor = color
        e.particleColorBlendFactor = 1
        e.particleAlpha = 0.95
        e.zPosition = 30
        e.userData = ["light": true]
        return e
    }

    // MARK: 에이전트 이벤트

    func handle(_ e: HookEvent) {
        if e.name == "SessionEnd" {
            if let v = villagers[e.session] { setState(v, .leaving) }
            return
        }
        let v = ensureVillager(e)
        v.lastEvent = Date()
        if !e.place.isEmpty {
            v.agentConfirmed = e.place.agentPID > 1 && e.place.agentPID == v.place.agentPID
            v.place = e.place
        }
        switch e.name {
        case "SessionStart":
            break
        case "AppFocus":
            setState(v, .thinking)
        case "AppBlur", "Interrupt":
            setState(v, .idle)
        case "SubagentStart":
            addApprentice(v)
        case "UserPromptSubmit":
            let p = e.prompt.split(whereSeparator: { $0.isNewline }).first.map(String.init) ?? ""
            let clean = p.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            if !clean.isEmpty { v.prompt = clean }
            setState(v, .thinking)
        case "PreToolUse":
            v.lastTool = e.tool
            awayLog?.tools += 1
            gain(1)
            store.s.tools += 1
            if e.agent == .claude && (e.tool == "Task" || e.tool == "Agent") { addApprentice(v) }
            if e.tool == "request_user_input" {
                awayLog?.asked.append(v.displayName)
                setState(v, .waiting)
                break
            }
            let st = Station.of(tool: e.tool)
            v.lastStation = st
            setState(v, st == .gate ? .away : .working(st))
        case "PostToolUse", "PostToolUseFailure":
            if e.agent == .claude && (e.tool == "Task" || e.tool == "Agent") { removeApprentice(v) }
            if e.commit { buildWall(by: v) }
            if v.state == .waiting || v.state == .away { setState(v, .working(v.lastStation == .gate ? .square : v.lastStation)) }
        case "PermissionRequest":
            awayLog?.asked.append(v.displayName)
            setState(v, .waiting)
        case "Notification":
            let m = e.message.lowercased()
            if m.contains("permission") || m.contains("approve") || m.contains("권한") || m.contains("승인") { setState(v, .waiting) }
        case "Stop":
            v.apprentices.forEach { $0.node.removeFromParent() }
            v.apprentices.removeAll()
            store.s.turns += 1
            awayLog?.done.append(v.displayName)
            gain(5)
            setState(v, .done)
            v.cheerUntil = now + 3
            confetti(at: CGPoint(x: v.actor.x, y: 16))
        case "SubagentStop":
            removeApprentice(v)
        default:
            break
        }
        onChange?()
    }

    private func ensureVillager(_ e: HookEvent) -> Villager {
        if let v = villagers[e.session] {
            if !e.cwd.isEmpty, projectName(e.cwd) != v.name {
                v.name = projectName(e.cwd)
                refreshDuplicates()
            }
            return v
        }
        let idx = order.count
        order.append(e.session)
        let home = houseXs.isEmpty ? 20 : houseXs[idx % houseXs.count]
        let name = projectName(e.cwd)
        let used = Set(villagers.values.map(\.shirt))
        let start = Int(stableHash(e.session) % UInt64(C.shirts.count))
        let shirt = (0..<C.shirts.count).map { C.shirts[(start + $0) % C.shirts.count] }.first { !used.contains($0) }
            ?? C.shirts[start]
        let taken = Set(villagers.values.filter { $0.name == name && $0.agent == e.agent }.map(\.number))
        let number = (1...).first { !taken.contains($0) }!
        let v = Villager(id: e.session, name: name, homeX: home, shirt: shirt, number: number, agent: e.agent)
        v.actor.node.alpha = 0
        v.actor.node.run(.fadeIn(withDuration: 0.6))
        actors.addChild(v.actor.node)
        v.leader.color = skColor(shirt)
        v.leader.alpha = 0.8
        ui.addChild(v.leader)
        ui.addChild(v.tag)
        villagers[e.session] = v
        store.s.sessions += 1
        refreshDuplicates()
        say(v.agent.isChatApp ? "\(v.displayName) 손님이 왔어요" : "\(v.displayName) 주민이 나왔어요", over: v.actor.node, lift: 30)
        return v
    }

    private func refreshDuplicates() {
        var counts: [String: Int] = [:]
        for v in villagers.values { counts[v.name + "|" + v.agent.rawValue, default: 0] += 1 }
        for v in villagers.values { v.duplicate = (counts[v.name + "|" + v.agent.rawValue] ?? 0) > 1 }
    }

    private func projectName(_ cwd: String) -> String {
        let n = (cwd as NSString).lastPathComponent
        return n.isEmpty ? "이름 없는 주민" : n
    }

    private func setState(_ v: Villager, _ s: VState) {
        if s != .waiting {
            if v.reminded { onWaitOver?(v.id) }
            v.waitingSince = nil
            v.reminded = false
        } else if v.waitingSince == nil {
            v.waitingSince = Date()
        }
        v.state = s
        retarget(v)
    }

    /// 커서가 머물러 누를 수 있게 된 주민.
    var hovered: String?

    /// 알림을 보낸 기다림이 끝났을 때.
    var onWaitOver: ((String) -> Void)?

    /// 승인을 받아 이미 일하고 있는 주민을 일터로 돌려보낸다.
    func resumeWork(_ v: Villager) {
        setState(v, v.lastStation == .gate ? .away : .working(v.lastStation))
        onChange?()
    }

    /// 이 자리에서 눌러 갈 수 있는 주민. 아래 창을 가리지 않게 부르는 주민(🙋, ✅)만 클릭을 받는다.
    func callingVillager(at p: CGPoint) -> Villager? {
        villagers.values
            .filter { ($0.state == .waiting || $0.state == .done) && !$0.place.isEmpty && !$0.tag.isHidden && !sleepy($0) }
            .sorted { $0.tag.zPosition > $1.tag.zPosition }
            .first { v in
                let body = CGRect(x: (v.actor.x - 4) * S, y: v.actor.node.position.y * S, width: 8 * S, height: 12 * S)
                // 요청 글귀는 빼고 이름 알약만 받는다
                let pill = v.tag.children.first?.calculateAccumulatedFrame().offsetBy(dx: v.tag.position.x, dy: v.tag.position.y)
                return body.contains(p) || pill?.contains(p) == true
            }
    }

    private func slotOffset(_ v: Villager, at station: Station) -> CGFloat {
        let same = order.compactMap { villagers[$0] }.filter { $0.state == v.state && $0.lastStation == station }
        let i = same.firstIndex { $0 === v } ?? 0
        if i == 0 { return 0 }
        return CGFloat((i + 1) / 2) * 6 * (i % 2 == 0 ? -1 : 1)
    }

    /// 자리 비움 중에 집에 들어가 자는 상태인가.
    func sleepy(_ v: Villager) -> Bool {
        guard awayLog != nil else { return false }
        switch v.state { case .idle, .done, .thinking: return true; default: return false }
    }

    private func retarget(_ v: Villager) {
        let a = v.actor
        if sleepy(v) { a.targetX = v.homeX; return }
        switch v.state {
        case .working(let st):
            a.targetX = (stationX[st] ?? squareX) + slotOffset(v, at: st)
            if st == .square { a.targetX = squareX + 10 + slotOffset(v, at: st) }
        case .away:
            a.targetX = -14
        case .leaving:
            a.targetX = v.homeX
        case .thinking, .done, .waiting:
            if case .waiting = v.state, v.lastStation != .gate, v.lastStation != .square { return }
            let i = CGFloat(order.firstIndex(of: v.id) ?? 0)
            a.targetX = squareX + (i.truncatingRemainder(dividingBy: 2) == 0 ? -1 : 1) * (9 + i * 3)
        case .idle:
            a.targetX = squareX + CGFloat.random(in: -22...22)
        }
    }

    private func addApprentice(_ v: Villager) {
        let a = Actor(x: v.actor.x, shirt: darken(0x9fc5e8, 0.9), hair: C.hairs[2], skin: C.skins[3])
        a.node.setScale(0.7)
        a.speed = 34
        actors.addChild(a.node)
        v.apprentices.append(a)
    }

    private func removeApprentice(_ v: Villager) {
        guard let a = v.apprentices.popLast() else { return }
        a.node.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
    }

    var wall: Wall { Wall(commits: store.s.commits ?? 0) }

    /// 집과 일터 뒤로 물가까지 이어지는 성벽.
    private func rebuildWall() {
        wallNode?.removeFromParent()
        wallNode = nil
        let width = Int(waterFrom) - 4
        guard wall.commits > 0, width > Wall.slots else { return }
        let n = SKSpriteNode(texture: wall.texture(width: width, winter: season == .winter))
        n.anchorPoint = .zero
        n.position = CGPoint(x: 0, y: 4)
        n.zPosition = -5
        statics.addChild(n)
        wallNode = n
        envClock = -10   // 밤이면 바로 어둡게 물들인다
    }

    /// 커밋 하나로 성벽 한 칸을 쌓는다.
    private func buildWall(by v: Villager) {
        awayLog?.commits += 1
        gain(3)
        let before = wall
        store.s.commits = before.commits + 1
        let after = wall
        guard !before.isFinished else {
            say("🧱 커밋 \(after.commits)개째!", over: v.actor.node, lift: 30)
            return
        }
        rebuildWall()
        // 커밋이 이어지면 앞 말풍선을 치우고 최신 것만 남긴다
        let replacing = wallBubble != nil
        if let old = wallBubble {
            old.node.removeFromParent()
            bubbles.removeAll { $0 === old }
        }
        // 쌓은 칸에서 먼지가 인다
        let slot = before.commits % Wall.slots
        confetti(at: CGPoint(x: Wall.center(of: slot, width: waterFrom - 4), y: 12))
        if slot == Wall.slots - 1 {
            store.save()
            festival("\(Wall.names[before.level]) 완성! 커밋 \(after.commits)개로 쌓았어요 🏰")
        } else {
            say("🧱 \(after.title)", over: v.actor.node, lift: 30)
            wallBubble = bubbles.last
            if replacing, let n = wallBubble?.node { n.removeAllActions(); n.alpha = 1 }
        }
    }

    private func gain(_ n: Int) {
        store.s.xp += n
        let st = store.computedStage
        if st > store.s.stage {
            store.s.stage = st
            store.save()
            layoutWorld()
            awayLog?.grew.append(Store.stageNames[st])
            festival("마을이 '\(Store.stageNames[st])'(으)로 자랐어요! 🎉")
        }
    }

    // MARK: 자리 비움

    func beginAway(since: Date) {
        guard awayLog == nil else { return }
        awayLog = AwayLog(since: since)
        board?.removeFromParent()
        board = nil
        for v in villagers.values { retarget(v) }
        elder.targetX = houseXs.first ?? 20
        onChange?()
    }

    func endAway() {
        guard let log = awayLog else { return }
        awayLog = nil
        let mins = max(1, Int(Date().timeIntervalSince(log.since) / 60))
        let dur = mins >= 60 ? "\(mins / 60)시간 \(mins % 60)분" : "\(mins)분"
        func names(_ xs: [String]) -> String {
            var seen: [String] = []
            for x in xs where !seen.contains(x) { seen.append(x) }
            return seen.count > 3 ? seen.prefix(3).joined(separator: ", ") + " 외 \(seen.count - 3)" : seen.joined(separator: ", ")
        }
        var lines = ["🧓 자리 비운 \(dur) 동안"]
        if !log.done.isEmpty { lines.append("✅ 완료 \(log.done.count)건 — \(names(log.done))") }
        let waitingNow = roster.filter { $0.state == .waiting }.map(\.name)
        if !waitingNow.isEmpty { lines.append("🙋 지금 승인 대기 — \(names(waitingNow))") }
        var misc: [String] = []
        if log.tools > 0 { misc.append("🔨 도구 \(log.tools)번") }
        if log.commits > 0 { misc.append("🧱 커밋 \(log.commits)개") }
        if log.cargo > 0 { misc.append("📦 화물 \(log.cargo)개") }
        if let g = log.grew.last { misc.append("🎉 '\(g)'(으)로 성장") }
        if !misc.isEmpty { lines.append(misc.joined(separator: " · ")) }
        if lines.count == 1 { lines.append("마을은 조용했어요 😴") }

        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        lastSummary = ["\(f.string(from: log.since))–\(f.string(from: Date())) 자리 비움"] + lines.dropFirst()
        for v in villagers.values { retarget(v) }
        elder.targetX = elderSpot
        showBoard(lines)
        onChange?()
    }

    private func showBoard(_ lines: [String]) {
        board?.removeFromParent()
        let n = SKNode()
        var labels: [SKLabelNode] = []
        for (i, t) in lines.enumerated() {
            let l = SKLabelNode(text: t)
            l.fontName = i == 0 ? "AppleSDGothicNeo-Bold" : "AppleSDGothicNeo-Medium"
            l.fontSize = i == 0 ? 12 : 11
            l.fontColor = .white
            l.horizontalAlignmentMode = .left
            l.verticalAlignmentMode = .center
            labels.append(l)
        }
        let lineH: CGFloat = 16
        let w = (labels.map(\.frame.width).max() ?? 100) + 20
        let h = CGFloat(labels.count) * lineH + 10
        let bg = SKShapeNode(rect: CGRect(x: -w / 2, y: 0, width: w, height: h), cornerRadius: 8)
        bg.fillColor = SKColor(white: 0.08, alpha: 0.85)
        bg.strokeColor = skColor(0x6c3483)
        bg.lineWidth = 2
        n.addChild(bg)
        for (i, l) in labels.enumerated() {
            l.position = CGPoint(x: -w / 2 + 10, y: h - 5 - lineH * (CGFloat(i) + 0.5))
            n.addChild(l)
        }
        // 이장 머리 위, 화면 안쪽에 놓는다
        let x = min(max(elder.x * S, w / 2 + 6), size.width - w / 2 - 6)
        n.position = CGPoint(x: x, y: min(15 * S + 8, size.height - h - 4))
        n.zPosition = 10
        n.alpha = 0
        n.run(.sequence([.fadeIn(withDuration: 0.3), .wait(forDuration: 20), .fadeOut(withDuration: 0.6), .removeFromParent()]))
        ui.addChild(n)
        board = n
    }

    // MARK: 다운로드 항구

    func receive(_ c: Cargo) {
        store.s.downloads += 1
        awayLog?.cargo += 1
        gain(3)
        if shipState == .arriving || shipState == .docked {
            manifest.append(c)
        } else {
            cargoQueue.append(c)
        }
        onChange?()
    }

    private func stepHarbor(_ dt: CGFloat) {
        switch shipState {
        case .away:
            guard !cargoQueue.isEmpty else { break }
            manifest = Array(cargoQueue.prefix(4))
            cargoQueue.removeFirst(manifest.count)
            ship.position = CGPoint(x: W + 12, y: 2)
            ship.isHidden = false
            shipState = .arriving
            let first = manifest[0]
            let more = manifest.count > 1 ? " 외 \(manifest.count - 1)개" : ""
            say("\(first.kind.icon) \(first.kind.title) 입항: \(short(first.name))\(more)", over: ship, lift: 50, secs: 6)
        case .arriving:
            ship.position.x = max(dockX, ship.position.x - 10 * dt)
            ship.position.y = 2 + (Int(now * 1.5) % 2 == 0 ? 0 : -0.0)
            if ship.position.x <= dockX { shipState = .docked; porter.targetX = pierEnd - 2 }
        case .docked:
            if manifest.isEmpty && porterCarry == nil && porter.arrived && abs(porter.x - warehouseDoor) < 1 {
                shipState = .leaving
            }
        case .leaving:
            ship.position.x += 10 * dt
            if ship.position.x > W + 14 { ship.isHidden = true; shipState = .away }
        }

        let walking = porter.walk(dt, now)
        if !walking {
            if abs(porter.x - (pierEnd - 2)) < 1 && shipState == .docked {
                if let c = manifest.first {
                    manifest.removeFirst()
                    if c.kind == .audio {
                        spawnMinstrel()
                        say("🎵 악사가 내렸어요", over: porter.node, lift: 26)
                    } else {
                        porterCarry = c
                        carried.texture = Sprites.crate(c.kind.color)
                        carried.isHidden = false
                        porter.targetX = warehouseDoor
                    }
                } else {
                    porter.targetX = warehouseDoor
                }
            } else if abs(porter.x - warehouseDoor) < 1 {
                if let c = porterCarry {
                    store.s.crates[c.kind.rawValue, default: 0] += 1
                    porterCarry = nil
                    carried.isHidden = true
                    rebuildCrates()
                    if shipState == .docked && !manifest.isEmpty { porter.targetX = pierEnd - 2 }
                } else if shipState == .docked && !manifest.isEmpty {
                    porter.targetX = pierEnd - 2
                }
                porter.node.texture = porter.textures[.stand]
            } else {
                porter.node.texture = porter.textures[.stand]
            }
        }
    }

    private func rebuildCrates() {
        crateStack.removeAllChildren()
        var colors: [UInt32] = []
        for k in CargoKind.allCases where k != .audio {
            colors += Array(repeating: k.color, count: min(store.s.crates[k.rawValue] ?? 0, 3))
        }
        let slots: [(CGFloat, CGFloat)] = [(0, 0), (4, 0), (8, 0), (2, 4), (6, 4), (4, 8)]
        for (i, c) in colors.prefix(slots.count).enumerated() {
            let s = SKSpriteNode(texture: Sprites.crate(c))
            s.anchorPoint = .zero
            s.position = CGPoint(x: slots[i].0, y: slots[i].1)
            crateStack.addChild(s)
        }
    }

    private func spawnMinstrel() {
        let a = Actor(x: pierEnd - 2, shirt: 0x8e44ad, hair: C.hairs[4], skin: C.skins[0], hat: 0xc0392b)
        a.speed = 20
        a.targetX = squareX - 16
        actors.addChild(a.node)
        let notes = SKEmitterNode()
        notes.particleTexture = Sprites.note
        notes.particleBirthRate = 0
        notes.particleLifetime = 2.5
        notes.particleSpeed = 4
        notes.emissionAngle = .pi / 2
        notes.emissionAngleRange = 0.8
        notes.particleAlphaSpeed = -0.4
        notes.particleColor = skColor(0x2c3e50)
        notes.particleColorBlendFactor = 1
        notes.particleSize = CGSize(width: 3, height: 4)
        notes.position = CGPoint(x: 0, y: 11)
        notes.userData = ["light": true]
        a.node.addChild(notes)
        minstrels.append((a, 0, false, notes))
    }

    private func stepMinstrels(_ dt: CGFloat) {
        for i in minstrels.indices.reversed() {
            let m = minstrels[i]
            if m.actor.walk(dt, now) { continue }
            if m.leaving {
                m.actor.node.removeFromParent()
                minstrels.remove(at: i)
            } else if m.playUntil == 0 {
                minstrels[i].playUntil = now + 30
                m.notes.particleBirthRate = 1.2
                m.actor.face(squareX)
                say("♪ 광장 공연 중", over: m.actor.node, lift: 26)
            } else if now > m.playUntil {
                m.notes.particleBirthRate = 0
                minstrels[i].leaving = true
                m.actor.targetX = -14
            } else {
                m.actor.node.texture = m.actor.textures[.play]
                m.actor.node.position.y = 4 + (Int(now * 2) % 2 == 0 ? 0 : 1)
            }
        }
    }

    // MARK: 말풍선과 축제

    func say(_ text: String, over anchor: SKNode?, at fixed: CGPoint? = nil, lift: CGFloat = 20, secs: TimeInterval = 4) {
        let n = makePill(text, bg: SKColor(white: 0.08, alpha: 0.78))
        n.alpha = 0
        n.run(.fadeIn(withDuration: 0.2))
        n.zPosition = 5   // 이름표에 가려지지 않게
        ui.addChild(n)
        bubbles.append(Bubble(node: n, anchor: anchor, fixed: fixed, lift: lift, expires: now + secs))
    }

    func festival(_ text: String) {
        say(text, over: fire, lift: 40, secs: 7)
        for i in 0..<8 {
            let wait = SKAction.wait(forDuration: Double(i) * 0.55)
            let burst = SKAction.run { [weak self] in
                guard let self else { return }
                let x = self.squareX + CGFloat.random(in: -40...40)
                self.firework(at: CGPoint(x: x, y: CGFloat.random(in: 22...30)))
            }
            fx.run(.sequence([wait, burst]))
        }
    }

    private func firework(at p: CGPoint) {
        let colors: [UInt32] = [0xff5e5e, 0xffd166, 0x06d6a0, 0x4cc9f0, 0xf72585]
        let e = SKEmitterNode()
        e.particleTexture = Sprites.dot
        e.particleBirthRate = 400
        e.numParticlesToEmit = 40
        e.particleLifetime = 1.3
        e.particleSpeed = 14
        e.particleSpeedRange = 5
        e.emissionAngleRange = .pi * 2
        e.yAcceleration = -8
        e.particleAlphaSpeed = -0.7
        e.particleSize = CGSize(width: 1, height: 1)
        e.particleColor = skColor(colors.randomElement()!)
        e.particleColorBlendFactor = 1
        e.position = p
        e.userData = ["light": true]
        fx.addChild(e)
        e.run(.sequence([.wait(forDuration: 2), .removeFromParent()]))
    }

    private func confetti(at p: CGPoint) {
        let e = SKEmitterNode()
        e.particleTexture = Sprites.dot
        e.particleBirthRate = 200
        e.numParticlesToEmit = 18
        e.particleLifetime = 1
        e.particleSpeed = 10
        e.emissionAngle = .pi / 2
        e.emissionAngleRange = 1.4
        e.yAcceleration = -14
        e.particleSize = CGSize(width: 1, height: 1)
        e.particleColorSequence = SKKeyframeSequence(
            keyframeValues: [skColor(0xffd166), skColor(0x06d6a0), skColor(0xf72585)], times: [0, 0.5, 1])
        e.particleColorBlendFactor = 1
        e.position = p
        e.userData = ["light": true]
        fx.addChild(e)
        e.run(.sequence([.wait(forDuration: 1.5), .removeFromParent()]))
    }

    private func short(_ s: String) -> String { s.count > 22 ? String(s.prefix(20)) + "…" : s }

    // MARK: 매 프레임

    private var frames = 0
    private var frameClock: TimeInterval = 0
    private let countFrames = ProcessInfo.processInfo.environment["AGENTVILLAGE_FPS_LOG"] != nil

    override func didFinishUpdate() {
        if countFrames {
            frames += 1
            if now - frameClock >= 5 { fputs("fps=\(Double(frames) / 5) busy=\(busy)\n", stderr); frames = 0; frameClock = now }
        }
        if manualTick { view?.isPaused = true }
    }

    override func update(_ t: TimeInterval) {
        let dt = CGFloat(lastT == 0 ? 0 : min(0.1, t - lastT))
        lastT = t
        now = t

        for v in villagers.values { stepVillager(v, dt) }
        stepHarbor(dt)
        stepMinstrels(dt)
        if let elder {
            let walking = elder.walk(dt, now)
            let home = abs(elder.x - (houseXs.first ?? 20)) < 1 && awayLog != nil
            elder.node.isHidden = home
            if !walking && !home {
                elder.node.texture = elder.textures[board != nil && board?.parent != nil ? .raise : .stand]
                elder.face(elder.x + 10)
            }
        }

        if let fire {
            let f = Sprites.campfireFrames[Int(t * 6) % 3]
            if fire.texture !== f { fire.texture = f }
        }
        if let water, !waterFrames.isEmpty {
            let f = waterFrames[Int(t * 1.6) % waterFrames.count]
            if water.texture !== f { water.texture = f }
        }

        let atForge = villagers.values.contains { $0.state == .working(.forge) && $0.actor.arrived }
        forgeSmoke?.particleBirthRate = atForge ? 2.5 : 0

        if t - envClock > 2 {
            envClock = t
            updateEnvironment(atForge: atForge)
            cleanupStale()
        }
        updateUI()

        let walking = villagers.values.contains { !$0.actor.arrived || !$0.apprentices.allSatisfy(\.arrived) }
            || !porter.arrived || minstrels.contains { !$0.actor.arrived } || (elder.map { !$0.arrived } ?? false)
        busy = walking || shipState == .arriving || shipState == .leaving || !fx.children.isEmpty
            || !bubbles.isEmpty || villagers.values.contains { $0.state == .done && now < $0.cheerUntil }
    }

    private func stepVillager(_ v: Villager, _ dt: CGFloat) {
        let a = v.actor
        // 견습생은 스승을 졸졸 따라다닌다
        for (i, ap) in v.apprentices.enumerated() {
            ap.targetX = a.x - a.node.xScale * CGFloat(6 + i * 5)
            if !ap.walk(dt * 1.0, now) {
                ap.node.texture = ap.textures[Int(now * 3 + Double(i)) % 2 == 0 ? .workA : .stand]
                ap.node.xScale = a.node.xScale * 0.7
            } else {
                ap.node.xScale *= 0.7
            }
        }

        let asleep = sleepy(v) && a.arrived
        if a.node.isHidden != asleep {
            a.node.isHidden = asleep
            v.apprentices.forEach { $0.node.isHidden = asleep }
        }
        if a.walk(dt, now) {
            a.node.position.y = 4
            return
        }
        a.node.position.y = 4
        if asleep { return }
        switch v.state {
        case .working(let st):
            if st == .forge { a.face(a.x + 5) } else if st == .library || st == .workshop { a.face(stationX[st]! - 3) }
            a.node.texture = a.textures[Int(now * 3.3) % 2 == 0 ? .workA : .workB]
        case .waiting:
            a.node.texture = a.textures[.raise]
        case .done:
            if now < v.cheerUntil {
                a.node.texture = a.textures[.cheer]
                a.node.position.y = 4 + abs(CGFloat(sin(now * 9))) * 3
            } else {
                a.node.texture = a.textures[.stand]
                a.face(squareX)
            }
        case .thinking:
            a.node.texture = a.textures[.stand]
            a.face(squareX)
        case .idle:
            a.node.texture = a.textures[.stand]
            if now > v.wanderAt && awayLog == nil {
                v.wanderAt = now + Double.random(in: 4...10)
                a.targetX = squareX + CGFloat.random(in: -24...24)
            }
        case .away:
            break
        case .leaving:
            remove(v)
        }
    }

    private func remove(_ v: Villager) {
        villagers[v.id] = nil
        order.removeAll { $0 == v.id }
        v.apprentices.forEach { $0.node.removeFromParent() }
        v.actor.node.run(.sequence([.fadeOut(withDuration: 0.6), .removeFromParent()]))
        v.tag.removeFromParent()
        v.leader.removeFromParent()
        refreshDuplicates()
        onChange?()
    }

    /// 터미널을 닫거나 강제로 끝내 SessionEnd 없이 사라진 세션의 주민을 돌려보낸다.
    func dismissGone() {
        let gone = villagers.values.filter {
            $0.state != .leaving && $0.agentConfirmed && AgentProcess.hasExited($0.place.agentPID, seen: $0.lastEvent)
        }
        guard !gone.isEmpty else { return }
        gone.forEach { setState($0, .leaving) }
        onChange?()
    }

    /// 꺼져 있는 동안 쌓인 커밋을 알린다. 성벽에는 이미 들어가 있다.
    func welcomeBack(commits n: Int) {
        guard n > 0 else { return }
        let before = Wall(commits: wall.commits - n)
        if !before.isFinished, wall.isFinished || wall.level > before.level {
            festival("쉬는 동안 커밋 \(n)개로 \(Wall.names[before.level])까지 다 쌓았어요 🏰")
        } else {
            say("🧱 쉬는 동안 커밋 \(n)개를 쌓았어요", over: fire, lift: 40, secs: 7)
        }
    }

    private func cleanupStale() {
        let d = Date()
        for v in villagers.values where v.state != .leaving && !v.agent.isChatApp {
            let age = d.timeIntervalSince(v.lastEvent)
            let limit: TimeInterval = (v.state == .done || v.state == .waiting) ? 4 * 3600 : 45 * 60
            if age > limit { setState(v, .leaving) }
        }
    }

    private func updateEnvironment(atForge: Bool) {
        if builtSeason != season { layoutWorld() }
        let d = darkness
        let tint = SKColor(red: 0.12, green: 0.14, blue: 0.38, alpha: 1)
        func walk(_ n: SKNode) {
            if let s = n as? SKSpriteNode, s.userData?["light"] == nil {
                s.color = tint
                s.colorBlendFactor = d * 0.55
            }
            if n.userData?["light"] != nil { return }
            for c in n.children { walk(c) }
        }
        walk(world)
        for l in lights { l.alpha = d > 0.3 ? 1 : 0 }
        forgeGlow?.alpha = (d > 0.3 || atForge) ? 1 : 0
        for (i, s) in stars.enumerated() { s.alpha = d * (i % 3 == 0 ? 0.6 : 1) }

        // 비 (겨울엔 눈이 대신 온다)
        let date = Date()
        if season != .winter && !opts.noRain {
            if date > nextWeatherRoll {
                nextWeatherRoll = date.addingTimeInterval(20 * 60)
                if Double.random(in: 0..<1) < 0.12 { rainUntil = date.addingTimeInterval(10 * 60) }
            }
            let raining = date < rainUntil
            if raining && rain == nil {
                let r = makeEmitter(color: skColor(0x9cc3e6), rate: W / 6, life: 1.6, speed: 22, size: CGSize(width: 1, height: 2), range: W)
                r.emissionAngleRange = 0.05
                r.position = CGPoint(x: W / 2, y: floor(size.height / S))
                statics.addChild(r)
                rain = r
            } else if !raining, let r = rain {
                r.removeFromParent()
                rain = nil
            }
        }
    }

    private func updateUI() {
        // 가까이 붙은 주민은 이름표를 한 칸씩 올려 겹치지 않게 한다
        var lastX: CGFloat = -1000, level: CGFloat = 0
        var raise: [String: CGFloat] = [:]
        for v in villagers.values.sorted(by: { $0.actor.x < $1.actor.x }) {
            let x = v.actor.x * S
            level = (x - lastX < 150) ? level + 1 : 0
            if level > 2 { level = 0 }
            raise[v.id] = level * 36
            lastX = x
        }
        for v in villagers.values {
            let a = v.actor
            let visible = a.x > -2 && a.x < W
            let caption = v.prompt.isEmpty ? "" : "“" + (v.prompt.count > 16 ? String(v.prompt.prefix(15)) + "…" : v.prompt) + "”"
            let icon = (sleepy(v) && a.arrived) ? "💤" : v.icon
            let key = "\(icon)|\(v.displayName)|\(v.state)|\(caption)|\(hovered == v.id)"
            if key != v.tagKey {
                v.tagKey = key
                v.tag.removeFromParent()
                v.tag = makeTag(icon: icon, name: v.displayName, shirt: v.shirt, state: v.state, caption: caption, hovered: hovered == v.id)
                ui.addChild(v.tag)
            }
            let lift = raise[v.id] ?? 0
            let headY = (a.node.position.y + 11) * S
            v.tag.position = CGPoint(x: a.x * S, y: headY + 4 + lift)
            // 이름표가 위로 밀려났으면 옷 색 지시선으로 머리와 잇는다
            v.leader.isHidden = !visible || lift == 0
            v.leader.size = CGSize(width: 2, height: max(lift, 1))
            v.leader.position = CGPoint(x: a.x * S, y: headY + 2 + lift / 2)
            v.tag.isHidden = !visible
            v.tag.zPosition = hovered == v.id ? 3 : v.state == .waiting ? 2 : (v.state == .done ? 1 : 0)
            v.tag.alpha = (v.state == .waiting && hovered != v.id && Int(now * 2) % 2 == 1) ? 0.6 : 1
        }

        // 말풍선: 겹치지 않게 위로 쌓고, 화면 밖으로 나가지 않게 한다
        bubbles.removeAll { b in
            if now > b.expires {
                b.node.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
                return true
            }
            return false
        }
        var placed: [CGRect] = []
        for b in bubbles {
            var p: CGPoint
            if let f = b.fixed { p = f } else if let a = b.anchor, a.parent != nil {
                p = CGPoint(x: a.position.x * S, y: (a.position.y + b.lift) * S)
            } else { continue }
            let w = b.node.calculateAccumulatedFrame().width
            p.x = min(max(p.x, w / 2 + 4), size.width - w / 2 - 4)
            p.y = min(p.y, size.height - 10)
            var r = CGRect(x: p.x - w / 2, y: p.y - 9, width: w, height: 18)
            while placed.contains(where: { $0.intersects(r) }) && r.maxY + 20 < size.height {
                r.origin.y += 20
            }
            placed.append(r)
            b.node.position = CGPoint(x: r.midX, y: r.midY)
        }
    }

    // MARK: 메뉴바용 요약

    var roster: [(id: String, name: String, status: String, state: VState, icon: String, prompt: String, shirt: UInt32, agent: AgentKind)] {
        order.compactMap { villagers[$0] }.map { ($0.id, $0.displayName, $0.statusText, $0.state, $0.icon, $0.prompt, $0.shirt, $0.agent) }
    }
}

extension Sprites {
    static let campfireFrames: [SKTexture] = (0..<3).map { campfire($0) }
}
