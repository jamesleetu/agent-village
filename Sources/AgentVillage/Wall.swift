import SpriteKit

/// 커밋으로 쌓는 성벽. 커밋 하나가 한 칸이고, 한 바퀴를 다 채우면 더 튼튼한 성벽으로 다시 쌓는다.
struct Wall {
    static let slots = 60
    static let names = ["나무 울타리", "돌담", "망루 성벽"]

    /// 앞에 선 돌 건물이 묻히지 않게 건물보다 어두운 돌을 쓴다.
    private static let stone = darken(C.stone, 0.8), joint = darken(C.stone, 0.62), cap = darken(C.stoneLight, 0.8)

    let commits: Int
    /// 지금 쌓는 단계 (0...2). 마지막 단계를 다 쌓으면 그대로 있는다.
    var level: Int { min(commits / Self.slots, Self.names.count - 1) }
    var filled: Int { min(commits - level * Self.slots, Self.slots) }
    var isFinished: Bool { commits >= Self.slots * Self.names.count }
    var title: String { isFinished ? "\(Self.names[level]) 완성" : "\(Self.names[level]) \(filled)/\(Self.slots)" }

    /// 왼쪽부터 filled칸은 지금 단계, 나머지는 이전 단계 모습이다.
    func texture(width: Int, winter: Bool) -> SKTexture {
        let p = Pix(width, 16)
        for i in 0..<Self.slots {
            let lv = i < filled ? level : level - 1
            guard lv >= 0 else { continue }
            let x0 = i * width / Self.slots, x1 = (i + 1) * width / Self.slots
            Self.draw(p, lv, x0, x1, tower: i % 10 == 5)
        }
        if winter { p.capTops(C.snow) }
        return p.texture
    }

    /// slot번째 칸의 가운데 (텍스처 왼쪽 끝 기준).
    static func center(of slot: Int, width: CGFloat) -> CGFloat { (CGFloat(slot) + 0.5) * width / CGFloat(slots) }

    private static func draw(_ p: Pix, _ level: Int, _ x0: Int, _ x1: Int, tower: Bool) {
        switch level {
        case 0:
            // 끝이 뾰족한 말뚝과 가로대
            for x in x0..<x1 {
                let k = x % 3
                p.rect(x, 0, 1, k == 1 ? 7 : 6, k == 2 ? C.woodDark : C.wood)
            }
            p.rect(x0, 3, x1 - x0, 1, C.plank)
        case 1:
            bricks(p, x0, x1, height: 8)
            p.rect(x0, 8, x1 - x0, 1, cap)
        default:
            bricks(p, x0, x1, height: 10)
            for x in x0..<x1 where x % 4 < 2 { p.rect(x, 10, 1, 2, stone) }
            if tower {
                bricks(p, x0, x1, height: 13)
                for x in x0..<x1 where (x - x0) % 2 == 0 { p.px(x, 13, stone) }
                p.rect((x0 + x1) / 2, 7, 1, 3, C.window)
            }
        }
    }

    private static func bricks(_ p: Pix, _ x0: Int, _ x1: Int, height: Int) {
        for y in 0..<height {
            for x in x0..<x1 {
                let seam = y % 3 == 2 || (x + (y / 3) * 3) % 6 == 0
                p.px(x, y, seam ? joint : stone)
            }
        }
    }
}
