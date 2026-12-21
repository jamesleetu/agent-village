import SpriteKit

enum C {
    static let grass: UInt32 = 0x5a9e3a, grassDark: UInt32 = 0x3f7a2a
    static let snow: UInt32 = 0xeef3f8, snowShade: UInt32 = 0xc9d6e3
    static let dirt: UInt32 = 0x9a6b3c, dirtDark: UInt32 = 0x7a5030
    static let wall: UInt32 = 0xe8d3a8, wallShade: UInt32 = 0xc9b083
    static let wood: UInt32 = 0x8a5a33, woodDark: UInt32 = 0x5e3b20, plank: UInt32 = 0xa0703f
    static let roofRed: UInt32 = 0xb5473a, roofBlue: UInt32 = 0x4a6fa5, roofGreen: UInt32 = 0x4f7d4a
    static let roofDark: UInt32 = 0x6e4a3a, slate: UInt32 = 0x55607a
    static let stone: UInt32 = 0x8d8d95, stoneDark: UInt32 = 0x66666e, stoneLight: UInt32 = 0xd9cfc0
    static let window: UInt32 = 0x3a4a63, lit: UInt32 = 0xffd76a, door: UInt32 = 0x6b4226
    static let water: UInt32 = 0x3d7cc9, waterLight: UInt32 = 0x8cc0f0, waterDark: UInt32 = 0x2c5d9c
    static let fire: UInt32 = 0xff9a2e, fireCore: UInt32 = 0xffe066, fireRed: UInt32 = 0xe24b2b
    static let legs: UInt32 = 0x3b2f2a, eye: UInt32 = 0x2b2b2b
    static let pine: UInt32 = 0x2f6b3a, pineDark: UInt32 = 0x1f4f2b, trunk: UInt32 = 0x6b4423
    static let sail: UInt32 = 0xf3ead7, white: UInt32 = 0xffffff

    static let shirts: [UInt32] = [0xc0392b, 0x2e86c1, 0x27ae60, 0x8e44ad, 0xd68910, 0x16a085, 0xd35400, 0x5d6d7e, 0xe84393]
    static let hairs: [UInt32] = [0x3b2a1e, 0x6d4c2f, 0xd4a64a, 0x1c1c1c, 0xa0522d, 0x8c8c8c]
    static let skins: [UInt32] = [0xf1c27d, 0xe0ac69, 0xc68642, 0xffdbac]
}

enum Season { case spring, summer, autumn, winter
    static func of(month: Int) -> Season {
        switch month { case 3...5: .spring; case 6...8: .summer; case 9...11: .autumn; default: .winter }
    }
}

enum Pose: CaseIterable { case stand, walk1, walk2, workA, workB, raise, cheer, play }

enum Sprites {
    static let dot: SKTexture = { let p = Pix(1, 1); p.px(0, 0, C.white); return p.texture }()

    // MARK: 사람

    static func villager(_ pose: Pose, shirt: UInt32, hair: UInt32, skin: UInt32, hat: UInt32? = nil) -> SKTexture {
        let p = Pix(7, 11)
        let sd = darken(shirt)
        // 다리
        switch pose {
        case .walk1: p.px(1, 0, C.legs); p.px(2, 1, C.legs); p.px(4, 1, C.legs); p.px(5, 0, C.legs)
        case .walk2: p.px(2, 1, C.legs); p.px(3, 0, C.legs); p.px(4, 1, C.legs)
        default: p.rect(2, 0, 1, 2, C.legs); p.rect(4, 0, 1, 2, C.legs)
        }
        // 몸통
        p.rect(1, 2, 5, 4, shirt)
        p.rect(1, 2, 5, 1, sd)
        // 머리
        p.rect(2, 6, 3, 3, skin)
        p.px(4, 7, C.eye)
        p.rect(2, 9, 3, 1, hair)
        p.px(2, 8, hair)
        if let hat {
            p.rect(1, 9, 5, 1, hat); p.rect(2, 10, 3, 1, hat)
        }
        // 팔
        func armDown(_ x: Int) { p.rect(x, 3, 1, 2, sd); p.px(x, 2, skin) }
        func armUp(_ x: Int) { p.rect(x, 5, 1, 2, sd); p.px(x, 7, skin) }
        switch pose {
        case .stand, .walk1, .walk2: armDown(0); armDown(6)
        case .workA:
            armDown(0); armUp(6)
            p.px(6, 8, C.trunk); p.px(5, 9, C.stoneDark); p.px(6, 9, C.stoneDark)
        case .workB:
            armDown(0); armDown(6)
            p.px(6, 1, C.stoneDark); p.px(5, 1, C.stoneDark)
        case .raise: armDown(0); armUp(6); p.px(6, 8, skin)
        case .cheer: armUp(0); armUp(6)
        case .play:
            // 류트를 든 악사
            armDown(0); p.rect(5, 3, 2, 2, C.plank); p.px(6, 5, C.trunk); p.px(6, 6, C.trunk); p.px(4, 4, skin)
        }
        return p.texture
    }

    // MARK: 건물 (본체, 밤에만 켜지는 불빛)

    static func house(roof: UInt32, winter: Bool) -> (SKTexture, SKTexture) {
        let p = Pix(13, 13), l = Pix(13, 13)
        p.rect(1, 0, 11, 6, C.wall)
        p.rect(11, 0, 1, 6, C.wallShade)
        p.rect(5, 0, 3, 4, C.door); p.px(7, 2, C.lit)
        p.rect(2, 2, 2, 2, C.window); p.rect(9, 2, 2, 2, C.window)
        l.rect(2, 2, 2, 2, C.lit); l.rect(9, 2, 2, 2, C.lit)
        p.roof(0, 6, 13, roof, edge: darken(roof))
        p.rect(9, 9, 1, 3, C.stoneDark)
        if winter { p.capTops(C.snow) }
        return (p.texture, l.texture)
    }

    static func forge(winter: Bool) -> (SKTexture, SKTexture) {
        let p = Pix(16, 13), l = Pix(16, 13)
        p.rect(0, 0, 12, 7, C.stone)
        for y in stride(from: 0, to: 7, by: 2) { for x in 0..<12 where (x + y * 2) % 4 == 0 { p.px(x, y, C.stoneDark) } }
        p.rect(3, 0, 5, 4, 0x2a1d17)
        p.rect(4, 0, 3, 1, C.fireRed)
        l.rect(4, 0, 3, 2, C.fire); l.px(5, 0, C.fireCore)
        p.rect(0, 7, 12, 2, C.roofDark)
        p.rect(1, 9, 10, 1, C.roofDark)
        p.rect(8, 9, 2, 4, C.stoneDark)
        // 모루
        p.rect(13, 0, 1, 2, C.stoneDark); p.rect(12, 2, 4, 1, C.stoneDark)
        if winter { p.capTops(C.snow, from: 0, to: 12) }
        return (p.texture, l.texture)
    }

    static func workshop(winter: Bool) -> (SKTexture, SKTexture) {
        let p = Pix(16, 13), l = Pix(16, 13)
        p.rect(0, 0, 13, 6, C.wood)
        for x in stride(from: 1, to: 13, by: 3) { p.rect(x, 0, 1, 6, C.woodDark) }
        p.rect(2, 0, 4, 4, 0x3a2614)
        p.rect(8, 2, 3, 2, C.window)
        l.rect(8, 2, 3, 2, C.lit)
        p.roof(0, 6, 13, C.roofBlue, edge: darken(C.roofBlue))
        // 통나무 더미
        p.rect(13, 0, 3, 1, C.trunk); p.rect(13, 1, 3, 1, C.plank); p.px(14, 2, C.trunk)
        if winter { p.capTops(C.snow, from: 0, to: 13) }
        return (p.texture, l.texture)
    }

    static func library(winter: Bool) -> (SKTexture, SKTexture) {
        let p = Pix(15, 17), l = Pix(15, 17)
        p.rect(0, 0, 15, 9, C.stoneLight)
        p.rect(1, 0, 1, 9, C.stone); p.rect(13, 0, 1, 9, C.stone)
        p.rect(6, 0, 3, 4, C.door); p.px(7, 4, C.door)
        p.rect(2, 3, 2, 4, C.window); p.rect(11, 3, 2, 4, C.window)
        l.rect(2, 3, 2, 4, C.lit); l.rect(11, 3, 2, 4, C.lit)
        p.px(6, 6, C.roofRed); p.px(7, 6, C.roofBlue); p.px(8, 6, C.roofGreen)
        p.roof(0, 9, 15, C.slate, edge: darken(C.slate))
        if winter { p.capTops(C.snow) }
        return (p.texture, l.texture)
    }

    static func warehouse(winter: Bool) -> SKTexture {
        let p = Pix(18, 11)
        p.rect(0, 0, 18, 7, C.wood)
        for x in stride(from: 0, to: 18, by: 3) { p.rect(x, 0, 1, 7, C.woodDark) }
        p.rect(6, 0, 6, 5, C.woodDark)
        for i in 0..<5 { p.px(6 + i, i, C.plank); p.px(11 - i, i, C.plank) }
        p.rect(0, 7, 18, 2, C.roofDark); p.rect(1, 9, 16, 1, C.roofDark); p.rect(3, 10, 12, 1, C.roofDark)
        if winter { p.capTops(C.snow) }
        return p.texture
    }

    static func market() -> SKTexture {
        let p = Pix(11, 9)
        p.rect(0, 0, 11, 3, C.wood)
        p.rect(0, 3, 1, 4, C.woodDark); p.rect(10, 3, 1, 4, C.woodDark)
        for x in 0..<11 { p.rect(x, 7, 1, 2, x % 2 == 0 ? C.roofRed : C.sail) }
        p.px(2, 3, 0xe74c3c); p.px(3, 3, 0xf1c40f); p.px(5, 3, 0x27ae60); p.px(7, 3, 0xe67e22); p.px(8, 3, 0x8e44ad)
        return p.texture
    }

    static func gate() -> SKTexture {
        let p = Pix(7, 10)
        p.rect(0, 0, 1, 9, C.woodDark); p.rect(6, 0, 1, 9, C.woodDark)
        p.rect(0, 8, 7, 2, C.wood)
        p.rect(2, 5, 3, 2, C.plank)
        return p.texture
    }

    static func campfire(_ frame: Int) -> SKTexture {
        let p = Pix(7, 7)
        p.px(0, 0, C.stone); p.px(6, 0, C.stone)
        p.rect(1, 0, 5, 1, C.trunk)
        switch frame % 3 {
        case 0:
            p.rect(2, 1, 3, 2, C.fireRed); p.rect(3, 1, 1, 4, C.fire); p.px(3, 1, C.fireCore); p.px(3, 2, C.fireCore)
        case 1:
            p.rect(2, 1, 3, 1, C.fireRed); p.rect(2, 2, 2, 2, C.fire); p.px(4, 2, C.fireRed); p.px(2, 4, C.fire); p.px(3, 1, C.fireCore)
        default:
            p.rect(2, 1, 3, 2, C.fire); p.px(4, 3, C.fire); p.px(4, 4, C.fireRed); p.px(3, 3, C.fireRed); p.px(2, 1, C.fireCore)
        }
        return p.texture
    }

    static func pine(winter: Bool, seed: UInt64) -> SKTexture {
        let p = Pix(9, 14)
        p.rect(4, 0, 1, 3, C.trunk)
        p.roof(0, 2, 9, C.pine, edge: C.pineDark)
        p.roof(1, 5, 7, C.pine, edge: C.pineDark)
        p.roof(2, 8, 5, C.pine, edge: C.pineDark)
        p.px(4, 11, C.pine)
        if winter {
            p.capTops(C.snow)
            p.px(1, 3, C.snow); p.px(7, 3, C.snow); p.px(2, 6, C.snow); p.px(6, 6, C.snow)
        }
        _ = seed
        return p.texture
    }

    static func oak(season: Season, seed: UInt64) -> SKTexture {
        let p = Pix(9, 12)
        p.rect(4, 0, 1, 5, C.trunk)
        let leaf: UInt32, dark: UInt32
        switch season {
        case .spring: leaf = 0x6dbb4a; dark = 0x4e9a35
        case .summer: leaf = 0x3e8e3a; dark = 0x2c6e2b
        case .autumn: leaf = (seed % 2 == 0) ? 0xd9822b : 0xc9532b; dark = 0x9e4f1f
        case .winter: leaf = 0; dark = 0
        }
        if season == .winter {
            p.px(3, 5, C.trunk); p.px(2, 6, C.trunk); p.px(5, 5, C.trunk); p.px(6, 6, C.trunk); p.px(4, 6, C.trunk)
            p.px(4, 7, C.trunk); p.px(1, 7, C.trunk); p.px(7, 7, C.trunk); p.px(2, 7, C.snow); p.px(6, 7, C.snow)
        } else {
            p.rect(1, 4, 7, 5, leaf); p.rect(2, 9, 5, 2, leaf)
            p.rect(1, 4, 7, 1, dark); p.px(1, 8, dark); p.px(7, 6, dark)
            if season == .spring {
                p.px(2, 6, 0xf5b7c8); p.px(5, 9, 0xf5b7c8); p.px(6, 5, 0xf5b7c8); p.px(3, 8, 0xf5b7c8)
            }
            p.rect(4, 3, 1, 2, C.trunk)
        }
        return p.texture
    }

    static func ship() -> SKTexture {
        let p = Pix(20, 15)
        p.rect(2, 0, 16, 1, C.woodDark)
        p.rect(1, 1, 18, 1, C.wood)
        p.rect(0, 2, 20, 2, C.wood)
        p.rect(0, 3, 20, 1, C.roofRed)
        p.rect(9, 4, 1, 10, C.woodDark)
        p.rect(5, 6, 9, 6, C.sail)
        p.rect(5, 9, 9, 1, C.roofRed)
        p.px(10, 13, C.roofRed); p.px(11, 13, C.roofRed); p.px(10, 12, C.roofRed)
        return p.texture
    }

    static func pier(width: Int) -> SKTexture {
        let p = Pix(width, 5)
        for x in stride(from: 2, to: width, by: 12) { p.rect(x, 0, 1, 3, C.woodDark) }
        p.rect(0, 3, width, 2, C.wood)
        for x in stride(from: 0, to: width, by: 4) { p.px(x, 4, C.plank) }
        return p.texture
    }

    static func water(width: Int, frame: Int) -> SKTexture {
        let p = Pix(width, 5)
        p.rect(0, 0, width, 5, C.water)
        p.rect(0, 0, width, 1, C.waterDark)
        for x in 0..<width {
            if (x + frame * 3) % 9 < 3 { p.px(x, 4, C.waterLight) }
            if (x + frame * 5 + 4) % 13 < 2 { p.px(x, 2, C.waterLight) }
        }
        return p.texture
    }

    static func ground(width: Int, season: Season, plaza: ClosedRange<Int>, waterFrom: Int) -> SKTexture {
        let p = Pix(width, 4)
        let top: UInt32 = season == .winter ? C.snow : (season == .autumn ? 0x7f9a3a : C.grass)
        let speck: UInt32 = season == .winter ? C.snowShade : C.grassDark
        for x in 0..<width where x < waterFrom {
            let onPlaza = plaza.contains(x)
            p.rect(x, 0, 1, 3, onPlaza ? C.dirtDark : C.dirt)
            p.px(x, 3, onPlaza ? (season == .winter ? C.snowShade : C.dirt) : top)
            if !onPlaza && stableHash("g\(x)") % 5 == 0 { p.px(x, 3, speck) }
            if stableHash("d\(x)") % 7 == 0 { p.px(x, 1, C.dirtDark) }
        }
        return p.texture
    }

    static func crate(_ color: UInt32) -> SKTexture {
        let p = Pix(4, 4)
        p.rect(0, 0, 4, 4, color)
        let d = darken(color, 0.6)
        p.rect(0, 0, 4, 1, d); p.rect(0, 3, 4, 1, d); p.px(0, 1, d); p.px(3, 2, d)
        p.px(1, 1, d); p.px(2, 2, d)
        return p.texture
    }

    static func lighthouse() -> (SKTexture, SKTexture) {
        let p = Pix(7, 23), l = Pix(7, 23)
        for y in 0..<16 { p.rect(1, y, 5, 1, (y / 3) % 2 == 0 ? C.white : C.roofRed) }
        p.rect(0, 16, 7, 1, C.stoneDark)
        p.rect(2, 17, 3, 3, C.window)
        l.rect(2, 17, 3, 3, C.lit)
        p.roof(1, 20, 5, C.roofRed)
        return (p.texture, l.texture)
    }

    static func tower(banner: UInt32, winter: Bool) -> (SKTexture, SKTexture) {
        let p = Pix(14, 26), l = Pix(14, 26)
        p.rect(2, 0, 10, 18, C.stone)
        for y in stride(from: 1, to: 18, by: 3) { for x in 2..<12 where (x + y) % 5 == 0 { p.px(x, y, C.stoneDark) } }
        for x in stride(from: 2, to: 12, by: 3) { p.rect(x, 18, 2, 2, C.stone) }
        p.rect(5, 0, 4, 5, C.door)
        p.rect(6, 9, 2, 3, C.window); l.rect(6, 9, 2, 3, C.lit)
        p.rect(7, 20, 1, 6, C.woodDark)
        p.rect(8, 22, 4, 3, banner); p.px(11, 22, darken(banner))
        if winter { p.capTops(C.snow, from: 2, to: 12) }
        return (p.texture, l.texture)
    }

    static let note: SKTexture = {
        let p = Pix(3, 4)
        p.rect(0, 0, 2, 1, C.eye); p.rect(1, 0, 1, 4, C.eye); p.px(2, 3, C.eye)
        return p.texture
    }()
}
