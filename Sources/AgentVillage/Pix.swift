import SpriteKit

/// 아주 작은 픽셀 캔버스. y는 아래에서 위로 증가한다.
final class Pix {
    let w: Int
    let h: Int
    private var buf: [UInt8]

    init(_ w: Int, _ h: Int) {
        self.w = w
        self.h = h
        buf = .init(repeating: 0, count: w * h * 4)
    }

    func px(_ x: Int, _ y: Int, _ c: UInt32, _ a: UInt8 = 255) {
        guard x >= 0, y >= 0, x < w, y < h else { return }
        let i = ((h - 1 - y) * w + x) * 4
        let r = Int((c >> 16) & 0xff), g = Int((c >> 8) & 0xff), b = Int(c & 0xff)
        let al = Int(a)
        buf[i] = UInt8(r * al / 255)
        buf[i + 1] = UInt8(g * al / 255)
        buf[i + 2] = UInt8(b * al / 255)
        buf[i + 3] = a
    }

    func isSet(_ x: Int, _ y: Int) -> Bool {
        guard x >= 0, y >= 0, x < w, y < h else { return false }
        return buf[((h - 1 - y) * w + x) * 4 + 3] > 0
    }

    func rect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32) {
        guard rw > 0, rh > 0 else { return }
        for yy in y..<(y + rh) { for xx in x..<(x + rw) { px(xx, yy, c) } }
    }

    /// 계단식 삼각 지붕. 한 줄 올라갈 때마다 양쪽이 1칸씩 줄어든다.
    func roof(_ x: Int, _ y: Int, _ rw: Int, _ c: UInt32, edge: UInt32? = nil) {
        var l = x, r = x + rw - 1, yy = y
        while l <= r {
            for xx in l...r { px(xx, yy, (edge != nil && (xx == l || xx == r)) ? edge! : c) }
            l += 1; r -= 1; yy += 1
        }
    }

    /// 각 열의 가장 위 픽셀을 덮는다 (눈 쌓기).
    func capTops(_ c: UInt32, from x0: Int = 0, to x1: Int? = nil) {
        for x in x0..<(x1 ?? w) {
            var y = h - 1
            while y >= 0 && !isSet(x, y) { y -= 1 }
            if y >= 0 { px(x, y, c) }
        }
    }

    var cgImage: CGImage? {
        let provider = CGDataProvider(data: Data(buf) as CFData)!
        return CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    var texture: SKTexture {
        let data = Data(buf) as CFData
        let provider = CGDataProvider(data: data)!
        let img = CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let t = SKTexture(cgImage: img)
        t.filteringMode = .nearest
        return t
    }
}

func darken(_ c: UInt32, _ f: Double = 0.72) -> UInt32 {
    let r = UInt32(Double((c >> 16) & 0xff) * f)
    let g = UInt32(Double((c >> 8) & 0xff) * f)
    let b = UInt32(Double(c & 0xff) * f)
    return (r << 16) | (g << 8) | b
}

func skColor(_ c: UInt32, _ a: CGFloat = 1) -> SKColor {
    SKColor(srgbRed: CGFloat((c >> 16) & 0xff) / 255, green: CGFloat((c >> 8) & 0xff) / 255,
            blue: CGFloat(c & 0xff) / 255, alpha: a)
}

/// 실행마다 바뀌지 않는 문자열 해시 (FNV-1a).
func stableHash(_ s: String) -> UInt64 {
    var h: UInt64 = 0xcbf29ce484222325
    for b in s.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
    return h
}
