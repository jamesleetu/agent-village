import AppKit
import ServiceManagement
import SwiftUI

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

/// 처음 실행할 때 한 번 보여 주는 안내 창.
struct OnboardingView: View {
    @State private var connected: [HookTarget: Bool] = Dictionary(uniqueKeysWithValues: HookTarget.allCases.map { ($0, $0.isInstalled) })
    @State private var login = LoginItem.isEnabled
    @State private var error: String?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("🏘 에이전트 마을에 오신 걸 환영해요").font(.title2.bold())
            Text("Dock 바로 위에 작은 마을이 생겨요. Claude Code 세션 하나가 주민 한 명이 되어, 에이전트가 하는 일을 마을 생활로 보여 줘요.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                Label("🔨 명령 실행은 대장간, 🪚 코드 수정은 목공소, 📖 읽기는 도서관", systemImage: "person.2")
                Label("🙋 승인이 필요하면 손을 들고, ✅ 일을 마치면 환호해요", systemImage: "hand.raised")
                Label("📦 다운로드 폴더에 파일이 오면 항구에 배가 들어와요", systemImage: "shippingbox")
                Label("🧓 자리를 비웠다 오면 이장이 그동안 일을 요약해 줘요", systemImage: "clock")
            }
            .font(.callout)

            GroupBox {
                VStack(alignment: .leading, spacing: 4) {
                    Text("마을이 읽는 것").font(.callout.bold())
                    Text("• Claude Code·Codex가 쓰는 도구 이름, 작업 폴더 이름, 요청의 첫 줄\n• Claude 앱·ChatGPT 앱이 켜져 있는지, 앞에 떠 있는지 (대화 내용은 보지 않아요)\n• 다운로드 폴더에 새로 생긴 파일의 이름과 크기 (내용은 열지 않아요)\n• 마지막 키보드·마우스 입력 뒤 지난 시간 (무엇을 입력했는지는 보지 않아요)\n코드나 명령 결과는 저장하지 않고, 위 정보도 마을이 읽은 뒤 바로 지워요. 어디로도 보내지 않아요.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            ForEach(HookTarget.allCases.filter { $0.isPresent || $0.isInstalled }, id: \.self) { t in
                Toggle(isOn: Binding(get: { connected[t] ?? false }, set: { on in
                    do {
                        if on { try t.install() } else { try t.uninstall() }
                        connected[t] = t.isInstalled
                        error = nil
                    } catch { self.error = error.localizedDescription }
                })) {
                    VStack(alignment: .leading) {
                        Text("\(t.title) 연결")
                        Text(t == .codex
                             ? "\(t.displayPath) 에 훅을 추가해요. Codex에서 /hooks 로 한 번 승인해야 동작해요."
                             : "\(t.displayPath) 에 훅을 추가해요. 데스크톱 앱의 Code 탭도 같이 연결돼요.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Text("Claude 데스크톱 채팅과 ChatGPT 앱은 훅이 없어서, 켜져 있으면 손님이 오고 앞에 띄워 두면 대화 중으로만 보여요. 메뉴에서 끌 수 있어요.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Toggle("로그인할 때 마을 열기", isOn: Binding(get: { login }, set: { on in
                do { try LoginItem.set(on); login = LoginItem.isEnabled; error = nil } catch { self.error = error.localizedDescription }
            }))
            if let error { Text(error).font(.caption).foregroundStyle(.red) }

            HStack {
                Spacer()
                Button("시작하기") { close() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
    }
}

final class OnboardingController {
    private var window: NSWindow?

    func show() {
        if let window { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "에이전트 마을"
        w.isReleasedWhenClosed = false
        w.contentViewController = NSHostingController(rootView: OnboardingView { [weak self] in self?.close() })
        w.center()
        window = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        UserDefaults.standard.set(true, forKey: "onboarded")
        window?.close()
    }
}
