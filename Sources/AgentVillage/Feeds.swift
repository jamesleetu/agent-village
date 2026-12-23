import Foundation

enum Paths {
    static let base: URL = {
        // 시험용: 다른 폴더를 쓴다
        let u = ProcessInfo.processInfo.environment["AGENTVILLAGE_DATA_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/AgentVillage", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        // 요청 첫 줄 같은 기록이 잠시 머무는 곳이라 본인만 열 수 있게 한다
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: u.path)
        return u
    }()
    static var events: URL { base.appendingPathComponent("events.jsonl") }
    static var lock: URL { base.appendingPathComponent("app.lock") }
    static var state: URL { base.appendingPathComponent("state.json") }
}

/// 마을 주민이 어느 도구에서 왔는가.
enum AgentKind: String {
    case claude, codex, claudeApp, chatgpt

    var title: String {
        switch self {
        case .claude: "Claude Code"; case .codex: "Codex"; case .claudeApp: "Claude 앱"; case .chatgpt: "ChatGPT"
        }
    }
    /// 대화형 앱 손님인가 (훅이 없어 앱이 켜져 있는지·보고 있는지만 안다).
    var isChatApp: Bool { self == .claudeApp || self == .chatgpt }
}

struct HookEvent {
    var agent: AgentKind = .claude
    var name: String
    var session: String
    var cwd: String
    var tool: String
    var message: String
    var prompt = ""
    var place = SessionPlace()
    var commit = false

    init?(json: [String: Any]) {
        guard let name = json["hook_event_name"] as? String,
              let session = json["session_id"] as? String else { return nil }
        self.name = name
        self.session = session
        cwd = json["cwd"] as? String ?? ""
        tool = json["tool_name"] as? String ?? ""
        message = json["message"] as? String ?? ""
        prompt = json["prompt"] as? String ?? ""
        place = SessionPlace(json: json)
        commit = json["commit"] as? Bool ?? false
    }

    init(name: String, session: String, cwd: String, tool: String = "", message: String = "", prompt: String = "") {
        self.name = name; self.session = session; self.cwd = cwd; self.tool = tool; self.message = message; self.prompt = prompt
    }
}

/// 이벤트 파일을 어디까지 읽었는가. 성벽 수와 한 파일에 같이 저장해, 다시 켜도 커밋을 빠뜨리거나 두 번 세지 않는다.
struct EventCursor: Codable, Equatable {
    var file: UInt64 = 0     // inode. 0이면 읽던 파일이 없다
    var offset: UInt64 = 0   // 끝까지 읽은 줄의 끝
}

/// 훅이 한 줄씩 덧붙이는 events.jsonl을 꼬리 읽기 한다.
final class EventFeed {
    private let url: URL
    private var reading: URL { url.deletingLastPathComponent().appendingPathComponent("events.reading.jsonl") }
    private let store: Store
    private var cursor = EventCursor()
    private var timer: Timer?
    private let onEvent: (HookEvent) -> Void

    /// 기록을 저장하지 않는 실행(시험)은 파일을 지우지 않고 새로 오는 것만 읽는다.
    init(url: URL = Paths.events, store: Store, onEvent: @escaping (HookEvent) -> Void) {
        self.url = url
        self.store = store
        self.onEvent = onEvent
    }

    /// 꺼져 있는 동안 쌓인 커밋을 세고 지난 기록을 지운다. 켤 때 한 번, start() 전에 부른다.
    func catchUp() -> Int {
        guard store.persist else {
            cursor = EventCursor(file: Self.inode(url), offset: Self.size(url))
            return 0
        }
        var missed = 0
        // 읽은 자리를 남기지 않던 예전 버전의 기록은 이미 센 커밋일 수 있어 세지 않는다
        if let saved = store.s.cursor {
            for file in [reading, url] {
                let id = Self.inode(file)
                guard id != 0, file == url || id == saved.file else { continue }
                cursor = EventCursor(file: id, offset: id == saved.file ? saved.offset : 0)
                read(file) { if $0.commit { missed += 1 } }
            }
        }
        store.s.commits = (store.s.commits ?? 0) + missed
        store.s.xp += missed * 3
        cursor = EventCursor()
        store.s.cursor = cursor
        // 센 것을 저장하지 못했으면 기록을 남겨 둔다
        guard store.save() else {
            cursor = EventCursor(file: Self.inode(url), offset: Self.size(url))
            store.s.cursor = cursor
            return missed
        }
        for f in ["events.old.jsonl", "events.reading.jsonl", url.lastPathComponent] {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent().appendingPathComponent(f))
        }
        return missed
    }

    func start() {
        // 파일이 커지거나 새로 생길 때만 읽는다. 혹시 놓친 알림에 대비해 10초마다 한 번 더 본다.
        watch()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.fileSource == nil { self.watch() }
            self.poll()
        }
        timer?.tolerance = 2
    }

    /// 앱을 끌 때: 마저 읽고, 요청 글귀가 남지 않게 지운다.
    func finish() {
        timer?.invalidate()
        fileSource?.cancel()
        dirSource?.cancel()
        read(url, onEvent)
        rotate()
    }

    private var fileSource: DispatchSourceFileSystemObject?
    private var dirSource: DispatchSourceFileSystemObject?

    /// 이벤트 파일(덧붙임)과 그 폴더(파일 생성·교체)를 지켜본다.
    private func watch() {
        if dirSource == nil {
            let dfd = open(url.deletingLastPathComponent().path, O_EVTONLY)
            if dfd >= 0 {
                let d = DispatchSource.makeFileSystemObjectSource(fileDescriptor: dfd, eventMask: [.write], queue: .main)
                d.setEventHandler { [weak self] in
                    guard let self else { return }
                    if self.fileSource == nil { self.watch() }
                    self.poll()
                }
                d.setCancelHandler { close(dfd) }
                d.resume()
                dirSource = d
            }
        }
        guard fileSource == nil else { return }
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let f = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.extend, .write, .delete, .rename], queue: .main)
        f.setEventHandler { [weak self, weak f] in
            guard let self else { return }
            let ev = f?.data ?? []
            self.poll()
            if ev.contains(.delete) || ev.contains(.rename) {
                // 파일이 옮겨지거나 지워졌으면 새 파일을 다시 지켜본다
                self.fileSource?.cancel()
                self.fileSource = nil
                self.watch()
            }
        }
        f.setCancelHandler { close(fd) }
        f.resume()
        fileSource = f
    }

    func poll() {
        read(url, onEvent)
        // 다 읽은 기록이 쌓이면 지운다
        if cursor.offset > 256_000 { rotate() }
    }

    /// 읽은 기록을 지운다. 옮긴 사이에 덧붙은 줄까지 마저 읽고, 저장이 끝난 뒤에 지운다.
    private func rotate() {
        let fm = FileManager.default
        guard store.persist, cursor.offset > 0 else { return }
        try? fm.removeItem(at: reading)
        guard (try? fm.moveItem(at: url, to: reading)) != nil else { return }
        read(reading, onEvent)
        cursor = EventCursor()
        store.s.cursor = cursor
        if store.save() { try? fm.removeItem(at: reading) }
    }

    private static func attributes(_ u: URL) -> [FileAttributeKey: Any]? { try? FileManager.default.attributesOfItem(atPath: u.path) }
    private static func inode(_ u: URL) -> UInt64 { (attributes(u)?[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0 }
    private static func size(_ u: URL) -> UInt64 { (attributes(u)?[.size] as? NSNumber)?.uint64Value ?? 0 }

    private func read(_ file: URL, _ deliver: (HookEvent) -> Void) {
        guard let fh = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? fh.close() }
        var st = stat()
        guard fstat(fh.fileDescriptor, &st) == 0 else { return }
        // 파일이 바뀌었거나 줄었으면 처음부터 읽는다
        if UInt64(st.st_ino) != cursor.file || UInt64(st.st_size) < cursor.offset { cursor = EventCursor(file: UInt64(st.st_ino)) }
        guard UInt64(st.st_size) > cursor.offset, (try? fh.seek(toOffset: cursor.offset)) != nil,
              let data = try? fh.readToEnd() else { return }
        var from = data.startIndex
        // 덜 쓰인 마지막 줄은 다음에 읽는다
        while let nl = data[from...].firstIndex(of: 0x0A) {
            let line = data.subdata(in: from..<nl)
            from = nl + 1
            // 처리하는 중에 저장되어도 맞도록 한 줄씩 옮긴다
            cursor.offset += UInt64(line.count + 1)
            store.s.cursor = cursor
            guard !line.isEmpty,
                  let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            // Codex 훅은 {"agent":"codex","e":{…}} 로 감싸서 남긴다
            let payload = (obj["e"] as? [String: Any]) ?? obj
            guard var ev = HookEvent(json: payload) else { continue }
            if let a = obj["agent"] as? String, let k = AgentKind(rawValue: a) { ev.agent = k }
            deliver(ev)
        }
    }
}

enum CargoKind: String, Codable, CaseIterable {
    case image, video, audio, document, package, code, other

    var title: String {
        switch self {
        case .image: "그림"; case .video: "영상"; case .audio: "악보"; case .document: "문서"
        case .package: "꾸러미"; case .code: "설계도"; case .other: "잡화"
        }
    }
    var icon: String {
        switch self {
        case .image: "🖼"; case .video: "🎞"; case .audio: "🎵"; case .document: "📜"
        case .package: "📦"; case .code: "📐"; case .other: "🧺"
        }
    }
    var color: UInt32 {
        switch self {
        case .image: 0xd9a441; case .video: 0x7a4fa0; case .audio: 0x2e86c1; case .document: 0xe8e0c8
        case .package: 0x8a5a33; case .code: 0x4a90c0; case .other: 0x9a9a9a
        }
    }

    static func of(_ name: String) -> CargoKind {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "svg", "tiff", "bmp", "psd", "avif": return .image
        case "mp4", "mov", "mkv", "avi", "webm", "m4v": return .video
        case "mp3", "wav", "m4a", "aac", "flac", "ogg", "aiff": return .audio
        case "pdf", "doc", "docx", "txt", "md", "rtf", "pages", "hwp", "hwpx", "xls", "xlsx", "csv", "ppt", "pptx", "key", "numbers", "epub": return .document
        case "zip", "dmg", "pkg", "tar", "gz", "tgz", "7z", "rar", "app", "ipa", "apk", "xip": return .package
        case "json", "swift", "js", "ts", "py", "go", "html", "css", "yml", "yaml", "sh", "kt", "java", "rs", "c", "cpp", "h", "sql", "plist": return .code
        default: return .other
        }
    }
}

struct Cargo {
    var name: String
    var kind: CargoKind
}

/// ~/Downloads에 새로 들어온 파일을 감지한다. 파일 내용은 열지 않고 이름과 크기만 본다.
final class DownloadsWatcher {
    private let dir: URL
    private var known: Set<String> = []
    private var growing: [String: UInt64] = [:]
    private var primed = false
    private var timer: Timer?
    private let onCargo: (Cargo) -> Void

    init(dir: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads"),
         onCargo: @escaping (Cargo) -> Void) {
        self.dir = dir
        self.onCargo = onCargo
    }

    private var source: DispatchSourceFileSystemObject?

    func start() {
        poll()
        // 폴더가 바뀔 때만 들여다본다. 다 받아질 때까지 크기를 확인하는 동안만 2초마다 다시 본다.
        let fd = open(dir.path, O_EVTONLY)
        if fd >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
            src.setEventHandler { [weak self] in self?.poll() }
            src.setCancelHandler { close(fd) }
            src.resume()
            source = src
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, self.source == nil || !self.growing.isEmpty else { return }
            self.poll()
        }
        timer?.tolerance = 1
    }

    private static let partial: Set<String> = ["download", "crdownload", "part", "partial", "tmp", "opdownload"]

    private func poll() {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
        let current = Set(names.filter { !$0.hasPrefix(".") })
        if !primed { known = current; primed = true; return }
        for name in current.subtracting(known) {
            let ext = (name as NSString).pathExtension.lowercased()
            if Self.partial.contains(ext) { continue }
            let size = ((try? fm.attributesOfItem(atPath: dir.appendingPathComponent(name).path))?[.size] as? UInt64) ?? 0
            // 크기가 두 번 연속 같으면 다 받은 것으로 본다.
            if let prev = growing[name], prev == size {
                growing[name] = nil
                known.insert(name)
                onCargo(Cargo(name: name, kind: CargoKind.of(name)))
            } else {
                growing[name] = size
            }
        }
        known.formIntersection(current)
        growing = growing.filter { current.contains($0.key) }
    }
}

struct VillageState: Codable {
    var xp = 0
    var tools = 0
    var turns = 0
    var downloads = 0
    var sessions = 0
    var crates: [String: Int] = [:]
    var stage = 0
    /// 성벽을 쌓은 커밋 수
    var commits: Int?
    /// 이벤트 파일을 읽은 자리. 예전 버전의 저장 파일에는 없다
    var cursor: EventCursor?

    init() {}

    /// 없는 값은 기본값으로 둔다. 항목이 늘어도 예전 저장 파일을 읽을 수 있다.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func int(_ k: CodingKeys) throws -> Int { max(0, try c.decodeIfPresent(Int.self, forKey: k) ?? 0) }
        xp = try int(.xp); tools = try int(.tools); turns = try int(.turns)
        downloads = try int(.downloads); sessions = try int(.sessions)
        crates = try c.decodeIfPresent([String: Int].self, forKey: .crates) ?? [:]
        stage = min(try int(.stage), Store.thresholds.count - 1)
        commits = try c.decodeIfPresent(Int.self, forKey: .commits).map { max(0, $0) }
        cursor = try c.decodeIfPresent(EventCursor.self, forKey: .cursor)
    }
}

final class Store {
    var s = VillageState()
    let persist: Bool

    private let url: URL
    private var backup: URL { url.deletingLastPathComponent().appendingPathComponent("state.backup.json") }

    /// persist가 아니어도 load면 읽기만 한다 (촬영, 두 번째로 뜬 마을).
    init(persist: Bool, load: Bool = false, url: URL = Paths.state) {
        self.persist = persist
        self.url = url
        guard persist else {
            if load, let d = try? Data(contentsOf: url), let v = Self.decode(d) { s = v }
            return
        }
        if let d = try? Data(contentsOf: url), let v = Self.decode(d) {
            s = v
            // 잘 읽힌 기록을 켤 때마다 하나 남겨 둔다
            try? d.write(to: backup, options: .atomic)
            return
        }
        // 읽지 못하는 기록은 덮어쓰지 않고 옆으로 치운 뒤, 지난번 기록으로 이어 간다
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            let aside = url.deletingLastPathComponent().appendingPathComponent("state.broken-\(Int(Date().timeIntervalSince1970)).json")
            try? fm.moveItem(at: url, to: aside)
            NSLog("AgentVillage: 마을 기록을 읽지 못해 %@ 로 옮겼어요", aside.lastPathComponent)
        }
        if let d = try? Data(contentsOf: backup), let v = Self.decode(d) { s = v }
    }

    private static func decode(_ d: Data) -> VillageState? { try? JSONDecoder().decode(VillageState.self, from: d) }

    @discardableResult
    func save() -> Bool {
        guard persist, let d = try? JSONEncoder().encode(s) else { return false }
        return (try? d.write(to: url, options: .atomic)) != nil
    }

    static let thresholds = [0, 60, 250, 800, 2000]
    static let stageNames = ["야영지", "마을", "읍", "도시", "성곽 도시"]

    var computedStage: Int { Store.thresholds.lastIndex(where: { s.xp >= $0 }) ?? 0 }
}
