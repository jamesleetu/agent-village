import AppKit

/// 앱 아이콘: 하늘 바탕에 집 한 채, 주민 한 명, 모닥불. 픽셀 그대로 키운다.
enum AppIcon {
    static func png(size: Int) -> Data? {
        let p = Pix(32, 32)
        // 하늘 (위로 갈수록 밝게)
        for y in 0..<32 { p.rect(0, y, 32, 1, y > 20 ? 0x9cc8f0 : (y > 10 ? 0x86bbea : 0x74aee4)) }
        // 땅
        p.rect(0, 0, 32, 5, C.dirt); p.rect(0, 5, 32, 1, C.grass); p.rect(0, 4, 32, 1, C.grassDark)
        // 집
        p.rect(4, 6, 13, 7, C.wall); p.rect(16, 6, 1, 7, C.wallShade)
        p.rect(9, 6, 3, 5, C.door); p.rect(6, 8, 2, 2, C.lit); p.rect(13, 8, 2, 2, C.lit)
        p.roof(3, 13, 15, C.roofRed, edge: darken(C.roofRed))
        p.rect(14, 16, 1, 3, C.stoneDark)
        // 주민
        let v = 21
        p.rect(v + 1, 6, 1, 2, C.legs); p.rect(v + 3, 6, 1, 2, C.legs)
        p.rect(v, 8, 5, 4, C.shirts[1]); p.rect(v + 1, 12, 3, 3, C.skins[0]); p.px(v + 3, 13, C.eye)
        p.rect(v + 1, 15, 3, 1, C.hairs[0]); p.px(v - 1, 12, C.skins[0]); p.rect(v - 1, 10, 1, 2, darken(C.shirts[1]))
        // 모닥불
        p.rect(27, 6, 4, 1, C.trunk); p.rect(28, 7, 2, 2, C.fire); p.px(28, 9, C.fireRed); p.px(29, 7, C.fireCore)
        // 별
        p.px(6, 27, 0xfff6d5); p.px(25, 25, 0xfff6d5); p.px(18, 29, 0xfff6d5)
        guard let small = p.cgImage else { return nil }

        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // macOS 아이콘 격자: 가장자리 여백 10%, 둥근 모서리
        let inset = CGFloat(size) * 0.1
        let rect = CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: rect.width * 0.225, cornerHeight: rect.width * 0.225, transform: nil))
        ctx.clip()
        ctx.interpolationQuality = .none
        ctx.draw(small, in: rect)
        guard let img = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
    }
}
