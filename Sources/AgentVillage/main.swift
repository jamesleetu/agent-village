import AppKit

// 창 없이 끝나는 명령들
let args = CommandLine.arguments
if args.count >= 2 {
    switch args[1] {
    case "--install-hooks", "--uninstall-hooks":
        do {
            if args[1] == "--install-hooks" { try HookInstaller.install() } else { try HookInstaller.uninstall() }
            print(args[1] == "--install-hooks" ? "Claude Code 연결 완료" : "Claude Code 연결 해제 완료")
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
