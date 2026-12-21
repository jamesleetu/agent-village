import AppKit

// 창 없이 끝나는 명령들
let args = CommandLine.arguments
if args.count >= 2 {
    switch args[1] {
    case "--install-hooks", "--uninstall-hooks":
        // 대상: claude | codex | all (설치 기본값은 이 Mac에서 쓰는 도구 전부, 해제 기본값은 전부)
        let install = args[1] == "--install-hooks"
        let which = args.count >= 3 ? args[2] : "all"
        let targets = HookTarget.allCases.filter { which == "all" ? (install ? $0.isPresent : true) : $0.rawValue == which }
        do {
            for t in targets {
                if install { try t.install() } else { try t.uninstall() }
                print("\(t.title): \(install ? "연결" : "연결 해제") 완료 (\(t.displayPath))")
            }
            if install && targets.contains(.codex) { print("Codex에서 /hooks 로 새 훅을 한 번 승인해야 동작해요.") }
            exit(0)
        } catch {
            fputs("\(error.localizedDescription)\n", stderr)
            exit(1)
        }
    case "--export-icon":
        guard args.count >= 4, let size = Int(args[3]), let png = AppIcon.png(size: size) else {
            fputs("사용법: --export-icon 경로 크기\n", stderr); exit(2)
        }
        try? png.write(to: URL(fileURLWithPath: args[2]))
        exit(0)
    default: break
    }
}

let launch = LaunchOptions.parse(CommandLine.arguments)
let app = NSApplication.shared
let delegate = AppDelegate(opts: launch)
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
