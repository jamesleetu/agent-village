import Foundation
import IOKit.ps

/// 화면 프레임 단계. 움직임이 있을 때의 초당 장수이고, 조용할 때는 그 절반을 그린다.
enum FramePreset: String, CaseIterable {
    case eco, normal, smooth, max

    var busyFPS: Int {
        switch self { case .eco: 6; case .normal: 12; case .smooth: 24; case .max: 30 }
    }
    var title: String {
        switch self { case .eco: "절전"; case .normal: "기본"; case .smooth: "부드럽게"; case .max: "최대" }
    }
    /// 메뉴에 보여 줄 설명. CPU는 조용할 때 ~ 계속 움직일 때 실측값 (M 시리즈 Mac 기준).
    var detail: String {
        switch self {
        case .eco: "초당 6장 · CPU 0.5~2%"
        case .normal: "초당 12장 · CPU 1~5%"
        case .smooth: "초당 24장 · CPU 3~9%"
        case .max: "초당 30장 · CPU 최대 10%"
        }
    }

    static var saved: FramePreset {
        get { FramePreset(rawValue: UserDefaults.standard.string(forKey: "framePreset") ?? "") ?? .normal }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "framePreset") }
    }
    static var ecoOnBattery: Bool {
        get { UserDefaults.standard.bool(forKey: "ecoOnBattery") }
        set { UserDefaults.standard.set(newValue, forKey: "ecoOnBattery") }
    }
}

/// 전원 어댑터를 뽑거나 꽂을 때 알려 준다.
final class PowerWatcher {
    private var source: CFRunLoopSource?
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) { self.onChange = onChange }

    static var onBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? else { return false }
        return type == kIOPSBatteryPowerValue
    }

    func start() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<PowerWatcher>.fromOpaque(ctx).takeUnretainedValue().onChange()
        }, ctx)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        source = src
    }

    deinit {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode) }
    }
}
