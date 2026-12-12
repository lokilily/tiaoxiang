import CoreGraphics
import CoreText
import Foundation
import ImageIO
import simd

// 香水 · 瓶子：29 种瓶身、31 种塞子各烤好一张灰图（淡 / 中 / 浓三档，黑底白底各一份），这里按酒色、料子、签当场拼成一只。
// 一张灰图从左到右是一排小格：瓶身 10 格 = 黑底三档、白底三档、空瓶黑底白底、金属占多少、有没有；塞子少空瓶那两格，不透的再少白底三格。
// 单位：厘米，瓶底正中是 (0, 0)，往上是正。一厘米烤 68 个点（点开那页三倍屏正好一比一）。

@available(iOS 26.1, *)
struct XGRand: RandomNumberGenerator { var s: UInt64; init(_ x: UInt64) { s = x }; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }

/// 六种签
@available(iOS 26.1, *)
enum XGSign: String, CaseIterable { case xiao, hei, zhang, tuo, yin, gua
    var half: SIMD2<Float> { switch self { case .xiao: return [1.16, 0.78]; case .hei: return [1.18, 0.80]; case .zhang: return [1.16, 0.82]; case .tuo: return [1.04, 1.36]; case .yin: return [1.45, 0.95]; case .gua: return [0.94, 0.76] } }
    /// 库里存的还是老名字：一种新签认一个，老的四十种各归到最像的那种
    var key: String { switch self { case .xiao: return "pharm"; case .hei: return "ink"; case .zhang: return "plate"; case .tuo: return "oval"; case .yin: return "glass"; case .gua: return "hangs" } }
    init(old k: String) {
        switch k { case "ink", "book", "film", "chart", "phase": self = .hei
        case "plate", "wax", "medal", "shield", "ribbon", "ruyi": self = .zhang
        case "oval", "arch", "scallop", "pressed", "sprig", "stamp", "fan": self = .tuo
        case "glass", "vellum", "blotter", "waves", "tile": self = .yin
        case "hang", "hangw", "hangr", "hangs": self = .gua
        default: self = .xiao }
    }
}

@available(iOS 26.1, *)
struct XGSpec: Hashable {
    var body: String, cap: String, tone: String, acc: String, sign: XGSign, name: String, who: String, day: String
    var juice: SIMD3<Float>, uses: Int = 100, picName = ""
    var pic: CGImage? = nil
    static func == (a: XGSpec, b: XGSpec) -> Bool { a.key == b.key }
    func hash(into h: inout Hasher) { h.combine(key) }
    var key: String { "\(body)-\(cap)-\(tone)-\(acc)-\(sign.rawValue)-\(name)-\(who)-\(day)-\(String(format: "%.3f,%.3f,%.3f", juice.x, juice.y, juice.z))-\(uses)-\(picName)" }
    var deep: Bool { juice.y > 0.09 || juice.z > 0.3 }
    var paper: Int { switch sign { case .xiao, .gua: return 0xFAF8F4; case .hei: return 0x141317; case .zhang: return 0xDDB878; case .tuo: return 0xFBFAF6; case .yin: return deep ? 0xFDFAF4 : 0x2A2624 } }
    var ink: Int { switch sign { case .xiao, .gua: return 0x2B2725; case .hei: return 0xEDEAF0; case .zhang: return 0x2A2422; case .tuo: return 0x1D2622; case .yin: return paper } }
}

@available(iOS 26.1, *)
struct XGLabel { let w: Int, h: Int, c: [UInt8], m: [UInt8], e: [UInt8], v: [UInt8] }
/// 一层：图 + 它盖在哪（厘米）
@available(iOS 26.1, *)
struct XGLayer { let img: CGImage, r: CGRect }          // r：x 左边、y 底边
@available(iOS 26.1, *)
struct XGBottle { let body: XGLayer, cap: XGLayer, spec: XGSpec; var pump: Bool { spec.cap != "atomizer" }
    /// 整只占多大（厘米）
    var box: CGRect { body.r.union(cap.r) } }

@available(iOS 26.1, *)
enum XGParts {
    static let PX: CGFloat = 68, tilt: Float = 2.2 * .pi / 180
    /// 瓶身：左、右、最高（颈口）、酒面
    static let body: [String: (lo: Float, hi: Float, ny: Float, nr: Float, lv: Float, dz: Float)] = [
        "amphora": (-3.2, 3.2, 8.3, 0.8, 5.500, 2.9),
        "bell": (-3.3, 3.3, 8.7, 0.86, 6.100, 3.3),
        "carafe": (-3.3, 3.3, 9.35, 0.8, 6.350, 3.3),
        "column": (-2.2, 2.2, 9.75, 0.8, 7.200, 2.2),
        "comma": (-5, 1.2, 8.85, 0.8, 5.750, 2.6),
        "diamond": (-3.3, 3.3, 8.55, 0.86, 5.900, 2.4),
        "flask": (-3.3, 3.3, 8, 0.92, 5.500, 1.8),
        "gourd": (-3, 3, 8.75, 0.8, 5.950, 3),
        "heart": (-4.3, 4.3, 7.95, 0.66, 4.750, 1.8),
        "hex": (-2.9, 2.9, 8.15, 0.86, 5.350, 2.5),
        "keyhole": (-3.2, 3.2, 8.75, 0.8, 5.950, 1.6),
        "lantern": (-3.45, 3.45, 8.2, 0.8, 5.100, 3.2),
        "leafy": (-3.4, 3.4, 8.6, 0.86, 6.150, 1.9),
        "moon": (-5.95, 1.2, 7.75, 0.74, 5.200, 1.8),
        "obelisk": (-2.5, 2.5, 9.35, 0.76, 6.650, 2.5),
        "oct": (-3.15, 3.15, 7.6, 0.9, 5.000, 3.15),
        "pebble": (-3.8, 3.8, 6.5, 0.86, 4.200, 2.4),
        "pumpkin": (-3.85, 3.85, 6.65, 0.86, 4.350, 3.85),
        "rib": (-3.4, 3.4, 7.7, 0.86, 5.100, 3.4),
        "round": (-3.2, 3.2, 6.95, 0.86, 4.150, 3.2),
        "shell": (-5.4, 5.4, 7.55, 0.8, 5.150, 1.9),
        "slab": (-3.25, 3.25, 7.4, 0.86, 5.100, 1.6),
        "square": (-2.75, 2.75, 7.6, 0.86, 4.800, 2.75),
        "star5": (-4.5, 4.5, 7.7, 0.8, 4.750, 2.1),
        "stepped": (-3.35, 3.35, 8, 0.84, 5.500, 3.35),
        "tear": (-2.9, 2.9, 8.75, 0.8, 5.750, 2.9),
        "trio": (-2.85, 2.85, 8.75, 0.8, 6.250, 2.85),
        "tulip": (-3.3, 3.3, 8.05, 0.86, 5.400, 3.3),
        "twist": (-2.75, 2.75, 9.15, 0.8, 5.950, 2.75)
    ]
    static let cap: [String: (lo: Float, hi: Float, h: Float)] = [
        "atomizer": (-1, 6.1, 3.2),
        "ball": (-1.7, 1.7, 3.45),
        "berry": (-1.35, 1.35, 3.05),
        "bird": (-3.1, 2, 2.85),
        "bow": (-2.45, 2.45, 2.3),
        "bud": (-1.4, 1.4, 3.2),
        "butterfly": (-2.7, 2.7, 3.3),
        "cone": (-1.35, 1.35, 3.95),
        "cork": (-1.15, 1.15, 1.75),
        "crescent": (-1.6, 1.6, 3.35),
        "crown": (-1.5, 1.5, 2),
        "cyl": (-1.25, 1.25, 3.2),
        "disc": (-2.1, 2.1, 1.4),
        "drop": (-1.3, 1.5, 3.65),
        "facet": (-1.5, 1.5, 3.05),
        "feather": (-2, 1.6, 5),
        "gem": (-1.8, 1.8, 3.1),
        "heartcap": (-1.8, 1.8, 3.3),
        "helix": (-1.45, 1.45, 4.25),
        "knot": (-1.9, 1.9, 3.75),
        "leaves": (-2.4, 2.4, 3.35),
        "mushroom": (-1.7, 1.7, 2.55),
        "pearls": (-1.1, 1.1, 4.45),
        "ring": (-1.5, 1.5, 3.4),
        "rosecap": (-2.1, 2.1, 2.25),
        "saturn": (-2.15, 2.15, 2.95),
        "shellcap": (-1.7, 1.7, 2.95),
        "spire": (-0.85, 0.85, 5.15),
        "stack": (-2, 2, 2.5),
        "star": (-1.8, 1.8, 3.85),
        "tilt": (-1.9, 1.9, 3.3)
    ]
    /// 签贴在哪（正中）
    static let at: [String: SIMD2<Float>] = ["slab": [0, 3.05], "tear": [0, 2.80], "oct": [0, 3.10], "heart": [0, 3.45], "leafy": [0.02, 3.00], "comma": [-2.02, 2.62], "diamond": [0, 4.30], "pumpkin": [0, 2.75], "bell": [0, 3.45], "flask": [0, 3.15], "lantern": [0, 3.45], "column": [0, 4.35], "rib": [0, 3.10], "tulip": [0, 3.35], "pebble": [0, 2.85],
        "round": [0, 3.10], "square": [0, 3.10], "hex": [0, 3.50], "obelisk": [0, 2.75], "stepped": [0, 2.40], "gourd": [0, 2.45], "twist": [0, 3.60], "carafe": [0, 2.60], "amphora": [0, 3.90], "trio": [0, 2.35], "keyhole": [0, 2.60], "shell": [0, 3.60], "star5": [0, 3.55], "moon": [-3.05, 2.10]]
    /// 吊牌挂在哪（正中 + 离瓶面多远）
    static let hang: [String: SIMD3<Float>] = ["heart": [0.10, 3.45, 1.60], "shell": [0.10, 3.10, 1.72], "star5": [0.50, 3.40, 2.30], "moon": [0.62, 3.30, 0.98], "bell": [0.62, 4.45, 2.36], "lantern": [0.50, 3.75, 2.36], "pebble": [0.72, 3.00, 2.42]]
    static let shapes = body.keys.sorted(), caps = cap.keys.sorted()
    static let tones = ["gold", "rose", "silver", "bronze", "pearl", "jade", "coral", "sky", "lilac", "ink", "wood", "aqua", "rosy", "amber", "violet", "clear", "smoke"], accents = ["gold", "rose", "silver", "bronze"]
    static let metal: [String: SIMD3<Float>] = ["gold": [0.93, 0.79, 0.565], "rose": [0.93, 0.74, 0.65], "silver": [0.92, 0.92, 0.935], "bronze": [0.80, 0.66, 0.49]]
    /// 料子：哪一类烤图（C 清玻璃 F 磨砂玻璃 J 玉 L 淡紫 O 瓷和漆 W 木 M 金属）+ 颜色
    static let tone: [String: (String, SIMD3<Float>)] = ["gold": ("M", [0.93, 0.79, 0.565]), "rose": ("M", [0.93, 0.74, 0.65]), "silver": ("M", [0.92, 0.92, 0.935]), "bronze": ("M", [0.80, 0.66, 0.49]),
        "clear": ("C", [0.010, 0.004, 0.006]), "smoke": ("C", [0.74, 0.83, 0.90]), "rosy": ("C", [0.012, 0.28, 0.15]), "violet": ("C", [0.55, 1.05, 0.10]), "aqua": ("C", [0.20, 0.030, 0.034]), "coral": ("C", [0.008, 0.20, 0.165]),
        "amber": ("F", [0.04, 0.22, 0.62]), "pearl": ("F", [0.02, 0.03, 0.04]), "jade": ("J", [0, 0, 0]), "lilac": ("L", [0, 0, 0]), "sky": ("O", [0.50, 0.66, 0.80]), "ink": ("O", [0.020, 0.020, 0.024]), "wood": ("W", [0, 0, 0]), "shellwhite": ("O", [0.90, 0.875, 0.83])]
    /// 气囊、封蜡的颜色跟着料子走
    static let silk: [String: SIMD3<Float>] = ["ink": [0.040, 0.036, 0.036], "rosy": [0.80, 0.40, 0.46], "coral": [0.80, 0.40, 0.36], "pearl": [0.86, 0.82, 0.74], "jade": [0.42, 0.66, 0.54], "lilac": [0.66, 0.56, 0.80], "violet": [0.36, 0.26, 0.52], "sky": [0.50, 0.66, 0.80], "aqua": [0.46, 0.74, 0.80], "amber": [0.72, 0.46, 0.18], "wood": [0.62, 0.46, 0.30], "smoke": [0.26, 0.25, 0.26], "clear": [0.90, 0.86, 0.84], "gold": [0.80, 0.64, 0.36], "rose": [0.82, 0.56, 0.50], "silver": [0.74, 0.74, 0.77], "bronze": [0.50, 0.36, 0.24]]
}

/// 烤好的灰图从哪来：App 里是包里的 heic，电脑上出样是 png
@available(iOS 26.1, *)
protocol XGTiles: Sendable { func gray(_ name: String) -> (px: [UInt8], w: Int, h: Int)? }

@available(iOS 26.1, *)
enum XGMath {
    static func enc(_ y: Float) -> Float { y < 0.0031308 ? max(0, y) * 12.92 : 1.055 * pow(y, 1 / 2.4) - 0.055 }
    /// 三档插出中间那档：在 u 上过三点的抛物线
    @inline(__always) static func weights(_ u: Float, _ a: SIMD3<Float>) -> SIMD3<Float> { [(u - a.y) * (u - a.z) / ((a.x - a.y) * (a.x - a.z)), (u - a.x) * (u - a.z) / ((a.y - a.x) * (a.y - a.z)), (u - a.x) * (u - a.y) / ((a.z - a.x) * (a.z - a.y))] }
    static func absorb(_ j: Float, _ lv: SIMD3<Float>, _ k: Float) -> SIMD3<Float> { weights(exp(-min(j, lv.z * 1.35) * k), [exp(-lv.x * k), exp(-lv.y * k), exp(-lv.z * k)]) }
    static func albedo(_ c: Float, _ lv: SIMD3<Float>) -> SIMD3<Float> { func g(_ v: Float) -> Float { pow(v, 1 / 2.2) }; return weights(g(c), [g(lv.x), g(lv.y), g(lv.z)]) }
}

@available(iOS 26.1, *)
enum XGLab {
    nonisolated(unsafe) static var font: (String, CGFloat, Double) -> CTFont = { _, s, _ in CTFontCreateWithName("Songti SC" as CFString, s, nil) }
    static func ctx(_ w: Int, _ h: Int) -> CGContext { CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)! }
    static func raw(_ c: CGContext) -> [UInt8] { let n = c.width * c.height * 4; return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: n)) }
    static func col(_ h: Int) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    /// 名字太长折两行：折在「的」「个」后面，没有就对半
    static func cut(_ s: String) -> Int { let a = Array(s), m = (a.count + 1) / 2; for d in 0..<a.count { for q in [m - d, m + d] where q > 1 && q < a.count - 1 && "的个了着那".contains(a[q - 1]) { return q } }; return m }
    /// 单位厘米，原点在签的正中。c 画颜色，m 画烫金（黑 = 烫金），e 高低，v 有没有
    static func label(_ s: XGSpec) -> XGLabel {
        let h0 = s.sign.half, pap = s.paper, ink = s.ink, Z: CGFloat = 170, hx = CGFloat(h0.x), hy = CGFloat(h0.y), w = Int(hx * 2 * Z), h = Int(hy * 2 * Z), full = CGRect(x: 0, y: 0, width: w, height: h); var rng = XGRand(UInt64(truncatingIfNeeded: s.name.hashValue | 1))
        let c = ctx(w, h), m = ctx(w, h), e = ctx(w, h), v = ctx(w, h), k0 = CGColor(gray: 0, alpha: 1), k1 = CGColor(gray: 1, alpha: 1)        // 颜色、烫箔、高低、有没有
        c.setFillColor(col(pap)); c.fill(full); m.setFillColor(s.sign == .zhang ? k0 : k1); m.fill(full); e.setFillColor(CGColor(gray: 0.5, alpha: 1)); e.fill(full); v.setFillColor(s.sign == .yin ? k0 : k1); v.fill(full)
        if s.sign != .zhang && s.sign != .yin { for _ in 0..<(w * h / 2600) { let x = CGFloat.random(in: 0...CGFloat(w), using: &rng), y = CGFloat.random(in: 0...CGFloat(h), using: &rng), a = CGFloat.random(in: 0...6.28, using: &rng), l = CGFloat.random(in: 6...30, using: &rng), q = CGFloat.random(in: 0.01...0.045, using: &rng); for (g, t) in [(c, s.sign == .hei ? 1.0 : 0.45), (e, CGFloat.random(in: 0...1, using: &rng))] { g.setStrokeColor(CGColor(gray: t, alpha: g === e ? q * 3 : q)); g.setLineWidth(1.6); g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l)); g.strokePath() } } }
        for g in [c, m, e, v] { g.translateBy(x: CGFloat(w) / 2, y: CGFloat(h) / 2); g.scaleBy(x: Z, y: Z); g.setLineCap(.round); g.setLineJoin(.round) }
        /// 一笔同时落在该落的几层上：foil 烫箔，否则是油墨（油墨压进纸里）
        func lay(_ foil: Bool, _ up: CGFloat, _ f: (CGContext, CGColor) -> Void) { if foil { f(m, k0); if s.sign == .zhang { let t = max(0, min(1, (up - 0.3) / 0.7)); f(c, up < 0.25 ? col(["coral": 0x7A2F3C, "rosy": 0x7A2F3C, "jade": 0x27584A, "violet": 0x47386B, "lilac": 0x47386B, "wood": 0x5A4632][s.tone] ?? 0x2B3A55) : CGColor(srgbRed: 0.86 + 0.14 * t, green: 0.70 + 0.25 * t, blue: 0.43 + 0.38 * t, alpha: 1)) } } else { f(c, col(ink)); f(m, k1) }; f(e, CGColor(gray: up, alpha: 1)); if s.sign == .yin { f(v, k1) } }
        func st(_ p: CGPath, _ lw: CGFloat, foil: Bool = true, up: CGFloat = 0.12) { lay(foil, up) { g, q in g.setStrokeColor(q); g.setLineWidth(lw); g.addPath(p); g.strokePath() } }
        func fl(_ p: CGPath, foil: Bool = true, up: CGFloat = 0.12) { lay(foil, up) { g, q in g.setFillColor(q); g.addPath(p); g.fillPath() } }
        func mk(_ t: String, _ z: CGFloat, _ k: CGFloat, _ f: String, _ wt: Double) -> (CTLine, CGFloat) { let s = NSAttributedString(string: t, attributes: [kCTFontAttributeName as NSAttributedString.Key: font(f, z * 100, wt), NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true, kCTKernAttributeName as NSAttributedString.Key: k * z * 100]), l = CTLineCreateWithAttributedString(s); return (l, CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) / 100 - k * z) }
        func tx(_ t: String, _ z0: CGFloat, _ y: CGFloat, _ k: CGFloat, max mw: CGFloat = 9, foil: Bool = false, up: CGFloat = 0.12, f f0: String = "xjsong.ttf", wt: Double = 420) { let f = t.allSatisfy { $0.isASCII } ? "fraunces.ttf" : f0; var z = z0, (l, wd) = mk(t, z, k, f, wt); if wd > mw { z *= mw / wd; (l, wd) = mk(t, z, k, f, wt) }; let la = f.hasPrefix("fra"), ib = CTLineGetImageBounds(l, c), sx = c.ctm.a; _ = sx; let gb = CTLineGetBoundsWithOptions(l, .useGlyphPathBounds), off = la ? wd / 2 : (gb.minX + gb.maxX) / 200; _ = ib; lay(foil, up) { g, q in g.saveGState(); g.translateBy(x: -off, y: y - z * (la ? 0.35 : 0.36)); g.scaleBy(x: 0.01, y: 0.01); g.setFillColor(q); g.textPosition = .zero; CTLineDraw(l, g); g.restoreGState() } }
        func arc(_ t: String, _ z: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ mid: CGFloat, _ step: CGFloat, foil: Bool, flip: Bool = false, wt: Double = 460) { let ch = Array(t); for (i, q) in ch.enumerated() { let a = mid + (flip ? 1 : -1) * (CGFloat(i) - CGFloat(ch.count - 1) / 2) * step, (l, wd) = mk(String(q), z, 0, "fraunces.ttf", s.sign == .zhang ? 620 : wt), px = cos(a) * rx, py = sin(a) * ry, n = atan2(sin(a) / ry, cos(a) / rx); lay(foil, s.sign == .zhang ? 1.0 : 0.12) { g, cc in g.saveGState(); g.translateBy(x: px, y: py); g.rotate(by: n + (flip ? .pi / 2 : -.pi / 2)); g.translateBy(x: -wd / 2, y: -z * 0.35); g.scaleBy(x: 0.01, y: 0.01); g.setFillColor(cc); g.textPosition = .zero; CTLineDraw(l, g); g.restoreGState() } } }
        func seg(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGPath { let p = CGMutablePath(); p.move(to: CGPoint(x: x0, y: y0)); p.addLine(to: CGPoint(x: x1, y: y1)); return p }
        func oval(_ rx: CGFloat, _ ry: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry), transform: nil) }
        func dia(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGPath { let p = CGMutablePath(); p.move(to: CGPoint(x: x - a, y: y)); p.addQuadCurve(to: CGPoint(x: x, y: y + b), control: CGPoint(x: x - a * 0.2, y: y + b * 0.2)); p.addQuadCurve(to: CGPoint(x: x + a, y: y), control: CGPoint(x: x + a * 0.2, y: y + b * 0.2)); p.addQuadCurve(to: CGPoint(x: x, y: y - b), control: CGPoint(x: x + a * 0.2, y: y - b * 0.2)); p.addQuadCurve(to: CGPoint(x: x - a, y: y), control: CGPoint(x: x - a * 0.2, y: y - b * 0.2)); p.closeSubpath(); return p }
        /// 四角往里凹的框
        func notch(_ i: CGFloat, _ r: CGFloat) -> CGPath { let X = hx - i, Y = hy - i, p = CGMutablePath(); p.move(to: CGPoint(x: -X + r, y: Y)); p.addLine(to: CGPoint(x: X - r, y: Y)); p.addArc(center: CGPoint(x: X, y: Y), radius: r, startAngle: .pi, endAngle: .pi * 1.5, clockwise: false); p.addLine(to: CGPoint(x: X, y: -Y + r)); p.addArc(center: CGPoint(x: X, y: -Y), radius: r, startAngle: .pi / 2, endAngle: .pi, clockwise: false); p.addLine(to: CGPoint(x: -X + r, y: -Y)); p.addArc(center: CGPoint(x: -X, y: -Y), radius: r, startAngle: 0, endAngle: .pi / 2, clockwise: false); p.addLine(to: CGPoint(x: -X, y: Y - r)); p.addArc(center: CGPoint(x: -X, y: Y), radius: r, startAngle: -.pi / 2, endAngle: 0, clockwise: false); p.closeSubpath(); return p }
        let n0 = s.name, by = "PAR " + s.who.uppercased(), day = s.day.uppercased()
        switch s.sign {
        case .xiao: st(notch(0.060, 0.135), 0.017); st(notch(0.108, 0.125), 0.0075); tx(TXText.brand, 0.105, 0.43, 0.46, f: "fraunces.ttf", wt: 520); tx(n0, 0.335, 0.075, 0.16, max: 1.78, up: 0.02); fl(dia(0, -0.215, 0.055, 0.022)); st(seg(-0.30, -0.215, -0.09, -0.215), 0.006); st(seg(0.09, -0.215, 0.30, -0.215), 0.006); tx(by, 0.076, -0.355, 0.26, f: "fraunces.ttf", wt: 480); tx(day, 0.066, -0.485, 0.24, f: "fraunces.ttf", wt: 440)
        case .hei: let i: CGFloat = 0.085, X = hx - i, Y = hy - i, g: CGFloat = 0.17; for s in [1.0, -1.0] as [CGFloat] { st(seg(-X, s * Y, -g, s * Y), 0.010); st(seg(g, s * Y, X, s * Y), 0.010); st(seg(s * X, -Y, s * X, Y), 0.010); fl(dia(0, s * Y, 0.045, 0.045)); for q in [-0.098, 0.098] as [CGFloat] { fl(CGPath(ellipseIn: CGRect(x: q - 0.012, y: s * Y - 0.012, width: 0.024, height: 0.024), transform: nil)) } }; tx(TXText.brand, 0.105, 0.42, 0.46, foil: true, f: "fraunces.ttf", wt: 480); tx(n0, 0.345, 0.045, 0.16, max: 1.86, foil: true); tx(by, 0.074, -0.305, 0.26, foil: true, f: "fraunces.ttf", wt: 440); tx(day, 0.064, -0.430, 0.24, foil: true, f: "fraunces.ttf", wt: 420)
        case .zhang: for k in 0..<120 { let a = CGFloat(k) / 120 * 6.2831853, p = CGMutablePath(); p.move(to: CGPoint(x: cos(a) * hx * 0.12, y: sin(a) * hy * 0.12)); p.addLine(to: CGPoint(x: cos(a) * (hx - 0.16), y: sin(a) * (hy - 0.16))); st(p, 0.006, up: 0.32) }
            st(oval(hx - 0.022, hy - 0.022), 0.040, up: 0.95); st(oval(hx - 0.155, hy - 0.155), 0.012, up: 0.95); let nb = 62; for k in 0..<nb { let a = CGFloat(k) / CGFloat(nb) * 6.2831853, rx = hx - 0.090, ry = hy - 0.090; fl(CGPath(ellipseIn: CGRect(x: cos(a) * rx - 0.024, y: sin(a) * ry - 0.024, width: 0.048, height: 0.048), transform: nil), up: 0.95) }
            let band = CGRect(x: -hx + 0.20, y: -0.27, width: 2 * hx - 0.40, height: 0.54), bp = CGMutablePath(); bp.addEllipse(in: band.insetBy(dx: -0.02, dy: 0)); fl(bp, up: 0.22); tx(n0, 0.36, 0.0, 0.08, max: 1.62, foil: true, up: 1.0); arc(TXText.brand, 0.095, hx - 0.30, hy - 0.255, .pi / 2, 0.24, foil: true); arc(by, 0.070, hx - 0.30, hy - 0.245, -.pi / 2, 0.135, foil: true, flip: true)
        case .tuo: st(oval(hx - 0.045, hy - 0.045), 0.020, foil: false); st(oval(hx - 0.085, hy - 0.085), 0.007, foil: false); st(oval(hx - 0.265, hy - 0.265), 0.008, foil: false); arc(TXText.brand, 0.115, hx - 0.175, hy - 0.175, .pi / 2, 0.19, foil: false); arc(by + " · " + day, 0.078, hx - 0.175, hy - 0.175, -.pi / 2, 0.092, foil: false, flip: true); for s in [-1.0, 1.0] as [CGFloat] { fl(dia(s * (hx - 0.175), 0.10, 0.030, 0.050), foil: false) }
            if let pc = s.pic { engrave(pc, ink, c, CGRect(x: -0.56, y: -0.22, width: 1.12, height: 1.12)) }; if n0.count > 5 { let a = Array(n0), q = XGLab.cut(n0); tx(String(a[0..<q]), 0.20, -0.43, 0.10, max: 1.3); tx(String(a[q...]), 0.20, -0.68, 0.10, max: 1.1) } else { tx(n0, 0.27, -0.52, 0.12, max: 1.22) }
        case .yin: tx(TXText.brand, 0.120, 0.56, 0.52, f: "fraunces.ttf", wt: 500); tx(n0, 0.48, 0.05, 0.22, max: 2.6); st(seg(-0.20, -0.36, 0.20, -0.36), 0.009, foil: false); tx(by, 0.084, -0.52, 0.28, f: "fraunces.ttf", wt: 480); tx(day, 0.074, -0.67, 0.26, f: "fraunces.ttf", wt: 440)
        case .gua: let rx = hx - 0.05, ry = hy - 0.05; lay(true, 0.5) { g, q in g.setFillColor(q); g.fill(CGRect(x: -hx, y: -hy, width: 2 * hx, height: 2 * hy)) }; for g in [m] { g.setFillColor(k1); g.addPath(oval(rx - 0.085, ry - 0.085)); g.fillPath() }; e.setFillColor(CGColor(gray: 0.30, alpha: 1)); e.addPath(oval(rx - 0.085, ry - 0.085)); e.fillPath(); st(oval(rx - 0.125, ry - 0.125), 0.006); for k in 0..<18 { let a = (CGFloat(k) + 0.0) / 18 * 6.2831853; fl(CGPath(ellipseIn: CGRect(x: cos(a) * (rx - 0.025) - 0.022, y: sin(a) * (ry - 0.025) - 0.022, width: 0.044, height: 0.044), transform: nil), up: 0.95) }
            tx(TXText.brand, 0.078, 0.270, 0.40, f: "fraunces.ttf", wt: 520); tx(n0, 0.275, 0.025, 0.10, max: 1.30); tx(by, 0.064, -0.220, 0.24, f: "fraunces.ttf", wt: 480); tx(day, 0.055, -0.325, 0.22, f: "fraunces.ttf", wt: 440)
        default: break }
        return XGLabel(w: w, h: h, c: raw(c), m: raw(m), e: raw(e), v: raw(v))
    }
    /// 把料的照片刻成铜版画：越暗线越粗，暗到一半再压一遍斜线
    static func engrave(_ cell: CGImage, _ inkc: Int, _ c: CGContext, _ box: CGRect) {
        let n = 620, t = ctx(n, n); t.interpolationQuality = .high; t.draw(cell, in: CGRect(x: 0, y: 0, width: n, height: n)); let p = t.data!.assumingMemoryBound(to: UInt8.self)
        func at(_ x: Int, _ y: Int) -> (Float, Float) { let i = (max(0, min(n - 1, y)) * n + max(0, min(n - 1, x))) * 4, a = Float(p[i + 3]) / 255; return (a > 0.02 ? (0.30 * Float(p[i]) + 0.59 * Float(p[i + 1]) + 0.11 * Float(p[i + 2])) / 255 / a : 1, a) }
        var lo: Float = 1, hi: Float = 0; for y in stride(from: 0, to: n, by: 9) { for x in stride(from: 0, to: n, by: 9) { let (l, a) = at(x, y); if a > 0.9 { lo = min(lo, l); hi = max(hi, l) } } }
        let out = ctx(n, n), q = out.data!.assumingMemoryBound(to: UInt8.self), ink = col(inkc).components!, P: Float = Float(n) / 30
        for y in 0..<n { for x in 0..<n { let (l, a) = at(x, y); let X = Float(x), Y = Float(y); var k: Float = 0
            if a > 0.5 { let d = pow(1 - max(0, min(1, (l - lo) / max(0.05, hi - lo))), 0.95); let bend = Y + 26 * Float(n) / 1400 * sin(X / Float(n) * 5.2) + (l - 0.5) * 34 * Float(n) / 1400; let f = abs(bend / P - (bend / P).rounded()) * 2; k = f < d * 0.92 - 0.06 ? 1 : 0; if d > 0.50 { let g = (X * 0.80 + Y * 0.60) / P; let f2 = abs(g - g.rounded()) * 2; if f2 < (d - 0.50) * 1.25 { k = 1 } }; let gx = at(x + 2, y).0 - at(x - 2, y).0, gy = at(x, y + 2).0 - at(x, y - 2).0; if (gx * gx + gy * gy).squareRoot() > 0.20 { k = 1 } }
            var ed = false; for (dx, dy) in [(3, 0), (-3, 0), (0, 3), (0, -3)] where (at(x + dx, y + dy).1 > 0.5) != (a > 0.5) { ed = true }; if ed { k = 1 }
            let i = (y * n + x) * 4; q[i] = UInt8(ink[0] * 255 * CGFloat(k)); q[i + 1] = UInt8(ink[1] * 255 * CGFloat(k)); q[i + 2] = UInt8(ink[2] * 255 * CGFloat(k)); q[i + 3] = UInt8(k * 255) } }
        c.interpolationQuality = .high; c.draw(out.makeImage()!, in: box)
    }
}

/// 拼
@available(iOS 26.1, *)
struct XGMaker: Sendable {
    let tiles: XGTiles
    private struct P { var k: UnsafeBufferPointer<UInt8>, w: Int, n: Int, h: Int; @inline(__always) func at(_ t: Int, _ x: Int, _ y: Int) -> Float { Float(k[(y * n + t) * w + x]) / 255 } }

    func make(_ s: XGSpec, night: Bool) -> XGBottle? { guard let b = body(s, night), let c = cap(s, night) else { return nil }; return XGBottle(body: b, cap: c, spec: s) }

    private func image(_ o: inout [UInt8], _ w: Int, _ h: Int) -> CGImage { let c = XGLab.ctx(w, h); o.withUnsafeBytes { c.data!.copyMemory(from: $0.baseAddress!, byteCount: w * h * 4) }; return c.makeImage()! }
    /// 黑底 k、白底 w（都已经过了屏幕的亮度曲线）→ 带透明的一点
    @inline(__always) private func put(_ o: UnsafeMutablePointer<UInt8>, _ k: SIMD3<Float>, _ w: SIMD3<Float>, _ m: Float, _ night: Bool) {
        if m < 0.02 { o[0] = 0; o[1] = 0; o[2] = 0; o[3] = 0; return }
        let t = simd_clamp(w - k, SIMD3(repeating: 0), SIMD3(repeating: 1)), ta = (t.x + t.y + t.z) / 3, al = max(0, min(1, 1 - ta)) ; var c = night ? k + (t - ta) * 0.34 : w - (1 - al); let a = al * m; c = simd_clamp(c, SIMD3(repeating: 0), SIMD3(repeating: al)) * m
        o[0] = UInt8(c.x * 255 + 0.5); o[1] = UInt8(c.y * 255 + 0.5); o[2] = UInt8(c.z * 255 + 0.5); o[3] = UInt8(min(1, a) * 255 + 0.5)
    }
    private static let warm = SIMD3<Float>(1.015, 0.985, 0.945)
    @inline(__always) private func tint(_ m: SIMD3<Float>, _ night: Bool) -> SIMD3<Float> { let p: Float = night ? 1.8 / 2.4 : 1 / 2.4; return [pow(m.x / 0.9, p), pow(m.y / 0.9, p), pow(m.z / 0.9, p)] }

    private func body(_ s: XGSpec, _ night: Bool) -> XGLayer? {
        let md = night ? "n" : "d"; guard let B = XGParts.body[s.body], let g = tiles.gray("b_\(s.body)_\(md)") else { return nil }
        let w = g.w / 10, h = g.h, lv = SIMD3<Float>(0, 0.10, 0.42), q = (0..<3).map { XGMath.absorb(s.juice[$0], lv, 3.0) }, met = tint(XGParts.metal[s.acc] ?? [0.92, 0.92, 0.93], night), W = night ? Self.warm : SIMD3(repeating: 1), x0 = B.lo - 0.25, y1 = B.ny + 0.85, PX = Float(XGParts.PX)
        // 酒面：一百下喷到底。喷掉多少，酒面落多少
        let floor: Float = 0.62, lev = s.uses >= 100 ? B.lv : floor + (B.lv - floor) * Float(max(0, s.uses)) / 100, row: (Float) -> Float = { (y1 - $0) * PX }, yL = row(B.lv), yN = row(lev), empty = s.uses <= 0
        var o = [UInt8](repeating: 0, count: w * h * 4)
        g.px.withUnsafeBufferPointer { gp in o.withUnsafeMutableBufferPointer { op in
            let p = P(k: gp, w: w, n: g.w / w, h: h)
            // 每一行瓶身有多宽：酒面落下去以后那条线要跟着变宽变窄
            func span(_ y: Int) -> (Float, Float) { var a = 0, b = w - 1; while a < w - 1, p.at(9, a, y) < 0.5 { a += 1 }; while b > a, p.at(9, b, y) < 0.5 { b -= 1 }; return (Float(a), Float(b)) }
            let sL = span(min(h - 1, Int(yL))), band: Float = 9
            for y in 0..<h { let d = Float(y) - yN, sy = d < -band || empty ? 0 : d < band ? 1 : 2, yy = sy == 1 ? min(h - 1, max(0, Int((yL + d).rounded()))) : y, sN = sy == 1 ? span(y) : sL, kx = (sL.1 - sL.0) / max(1, sN.1 - sN.0), mix = sy == 1 ? max(0, min(1, (band - abs(d)) / 3)) : 0
                for x in 0..<w { let m = p.at(9, x, y); if m < 0.02 { continue }
                    var k = SIMD3<Float>(), v = SIMD3<Float>()
                    @inline(__always) func full(_ x: Int, _ y: Int) -> (SIMD3<Float>, SIMD3<Float>) { let a = SIMD3(p.at(0, x, y), p.at(1, x, y), p.at(2, x, y)), b = SIMD3(p.at(3, x, y), p.at(4, x, y), p.at(5, x, y)); return (SIMD3(simd_dot(a, q[0]), simd_dot(a, q[1]), simd_dot(a, q[2])), SIMD3(simd_dot(b, q[0]), simd_dot(b, q[1]), simd_dot(b, q[2]))) }
                    if s.uses >= 100 || sy == 2 { (k, v) = full(x, y) } else { let e = (SIMD3(repeating: p.at(6, x, y)), SIMD3(repeating: p.at(7, x, y))); if sy == 0 { (k, v) = e } else { let xx = max(0, min(w - 1, Int((sL.0 + (Float(x) - sN.0) * kx).rounded()))), f = full(xx, yy), r = d < 0 ? e : full(x, y); k = r.0 + (f.0 - r.0) * mix; v = r.1 + (f.1 - r.1) * mix } }
                    let mm = p.at(8, x, y); if mm > 0.02 { let t = SIMD3<Float>(repeating: 1) + (met - 1) * mm; k *= t; v *= t }
                    put(op.baseAddress! + (y * w + x) * 4, k * W, v * W, m, night) } } } }
        // 带气囊的三种喷头：颈圈不一样，另烤了一小截换上
        if s.cap == "atomizer", let n = tiles.gray("b_\(s.body)_neck_\(md)") { let nw = n.w / 8; if nw == w { o.withUnsafeMutableBufferPointer { op in n.px.withUnsafeBufferPointer { gp in let p = P(k: gp, w: nw, n: 8, h: n.h), cut = Int(0.95 * PX) + Int(0.85 * PX); for y in 0..<min(n.h, cut) { for x in 0..<w { let m = p.at(7, x, y), a = SIMD3(p.at(0, x, y), p.at(1, x, y), p.at(2, x, y)), b = SIMD3(p.at(3, x, y), p.at(4, x, y), p.at(5, x, y)), mm = p.at(6, x, y), t = SIMD3<Float>(repeating: 1) + (met - 1) * mm; let e0 = SIMD3(a.x, a.x, a.x), e1 = SIMD3(b.x, b.x, b.x); put(op.baseAddress! + (y * w + x) * 4, e0 * t * W, e1 * t * W, m, night) } } } } } }
        let im = image(&o, w, h), c = XGLab.ctx(w, h); c.draw(im, in: CGRect(x: 0, y: 0, width: w, height: h)); c.translateBy(x: CGFloat(-x0 * PX), y: CGFloat(Float(h) - y1 * PX)); c.scaleBy(x: XGParts.PX, y: XGParts.PX); c.interpolationQuality = .high
        sign(s, B.ny, B.nr, B.dz, night, c)
        return XGLayer(img: c.makeImage()!, r: CGRect(x: CGFloat(x0), y: CGFloat(y1) - CGFloat(h) / XGParts.PX, width: CGFloat(w) / XGParts.PX, height: CGFloat(h) / XGParts.PX))
    }

    /// 一只空瓶身，没有签
    func bare(_ n: String, night: Bool) -> XGLayer? {
        guard let B = XGParts.body[n], let g = tiles.gray("b_\(n)_\(night ? "n" : "d")") else { return nil }; let w = g.w / 10, h = g.h, W = night ? Self.warm : SIMD3<Float>(repeating: 1), met = tint([0.93, 0.79, 0.565], night), y1 = B.ny + 0.85; var o = [UInt8](repeating: 0, count: w * h * 4)
        g.px.withUnsafeBufferPointer { gp in o.withUnsafeMutableBufferPointer { op in let p = P(k: gp, w: w, n: 10, h: h); for y in 0..<h { for x in 0..<w { let m = p.at(9, x, y); if m < 0.02 { continue }; let t = SIMD3<Float>(repeating: 1) + (met - 1) * p.at(8, x, y); put(op.baseAddress! + (y * w + x) * 4, SIMD3(repeating: p.at(6, x, y)) * t * W, SIMD3(repeating: p.at(7, x, y)) * t * W, m, night) } } } }
        return XGLayer(img: image(&o, w, h), r: CGRect(x: CGFloat(B.lo - 0.25), y: CGFloat(y1) - CGFloat(h) / XGParts.PX, width: CGFloat(w) / XGParts.PX, height: CGFloat(h) / XGParts.PX)) }

    /// 签：纸面吃光、烫金反光，底下垫一线软影
    static func signImage(_ s: XGSpec, night: Bool) -> CGImage {
        let l = XGLab.label(s), w = l.w, h = l.h; var o = [UInt8](repeating: 0, count: w * h * 4); let foil: SIMD3<Float> = s.acc == "silver" && s.sign != .gua ? [0.80, 0.80, 0.85] : s.acc == "rose" && s.sign != .gua ? [0.90, 0.68, 0.58] : [0.86, 0.69, 0.42], E: Float = night ? 0.80 : 0.985, gua = s.sign == .gua
        for y in 0..<h { for x in 0..<w { let i = (y * w + x) * 4, v = Float(l.v[i]) / 255, m = 1 - Float(l.m[i]) / 255; if v < 0.01 { continue }
            var c = night && s.sign == .yin ? SIMD3<Float>(0.90, 0.87, 0.82) : SIMD3(Float(l.c[i]), Float(l.c[i + 1]), Float(l.c[i + 2])) / 255 * E; let X = Float(x) / Float(w), Y = Float(y) / Float(h), a = max(0, min(h - 1, y - 1)) * w + max(0, x - 1), b = min(h - 1, y + 1) * w + min(w - 1, x + 1), rise = Float(Int(l.e[b * 4]) - Int(l.e[a * 4])) / 255
            if m > 0.01 { let sh = (night ? 0.50 : 0.86) + 0.34 * sin(X * 3.6 + Y * 2.2 - 0.4) * (night ? 1.1 : 0.55) - rise * (s.sign == .zhang ? 1.5 : 0.7), f = (s.sign == .zhang ? SIMD3(Float(l.c[i]), Float(l.c[i + 1]), Float(l.c[i + 2])) / 255 : foil) * sh; c += (f - c) * m } else { c -= rise * 0.10 }
            var al = v; if gua { let hx = s.sign.half.x - 0.05, hy = s.sign.half.y - 0.05, px = (X - 0.5) * 2 * s.sign.half.x / hx, py = (0.5 - Y) * 2 * s.sign.half.y / hy, r = (px * px + py * py).squareRoot(), an = atan2(py, px), e = (1 + 0.052 * abs(cos(an * 9)) - r) * 60; al *= max(0, min(1, e)); let qx = (X - 0.5) * 2 * s.sign.half.x, qy = (0.5 - Y) * 2 * s.sign.half.y - (s.sign.half.y - 0.15); al *= max(0, min(1, ((qx * qx + qy * qy).squareRoot() - 0.055) * 60)) }
            else if s.sign == .zhang || s.sign == .tuo { let px = (X - 0.5) * 2, py = (Y - 0.5) * 2; al *= max(0, min(1, (1 - (px * px + py * py).squareRoot()) * 70)) } else if s.sign == .xiao { let hx = s.sign.half.x, hy = s.sign.half.y, dx = hx - abs(X - 0.5) * 2 * hx, dy = hy - abs(Y - 0.5) * 2 * hy; al *= max(0, min(1, ((dx * dx + dy * dy).squareRoot() - 0.15) * 80)) }
            c = simd_clamp(c, SIMD3(repeating: 0), SIMD3(repeating: 1)) * al; o[i] = UInt8(c.x * 255 + 0.5); o[i + 1] = UInt8(c.y * 255 + 0.5); o[i + 2] = UInt8(c.z * 255 + 0.5); o[i + 3] = UInt8(al * 255 + 0.5) } }
        let c = XGLab.ctx(w, h); o.withUnsafeBytes { c.data!.copyMemory(from: $0.baseAddress!, byteCount: w * h * 4) }; return c.makeImage()!
    }
    private func sign(_ s: XGSpec, _ ny: Float, _ nr: Float, _ dz: Float, _ night: Bool, _ c: CGContext) {
        let im = Self.signImage(s, night: night), h = s.sign.half, st = CGFloat(sin(XGParts.tilt)); var p = XGParts.at[s.body] ?? [0, 3], z: Float = 0.9 * dz; if s.sign == .zhang { p.y += 0.45 } else if s.sign == .tuo { p.y += 0.05 }
        if s.sign == .gua { let q = XGParts.hang[s.body] ?? [0.12, max(2.4, p.y + 0.3), dz + 0.1]; p = [q.x, q.y]; z = q.z }
        let cx = CGFloat(p.x), cy = CGFloat(p.y) - CGFloat(z) * st, r = CGRect(x: cx - CGFloat(h.x), y: cy - CGFloat(h.y), width: CGFloat(h.x * 2), height: CGFloat(h.y * 2))
        if s.sign == .gua { // 细绳：绕瓶颈一圈，前面垂下两股穿过小孔
            let H = CGPoint(x: cx, y: cy + CGFloat(h.y) - 0.15), y0 = CGFloat(ny) - 0.80 - CGFloat(nr) * st, g = night ? CGColor(srgbRed: 0.80, green: 0.64, blue: 0.40, alpha: 1) : CGColor(srgbRed: 0.80, green: 0.65, blue: 0.40, alpha: 1); c.saveGState(); c.setStrokeColor(g); c.setLineCap(.round)
            c.setLineWidth(0.046); let R = CGFloat(nr) + 0.14; c.move(to: CGPoint(x: -R, y: y0 + 0.02)); c.addQuadCurve(to: CGPoint(x: R, y: y0 + 0.02), control: CGPoint(x: 0, y: y0 - 0.05)); c.strokePath(); c.setLineWidth(0.040)
            for a in [(-0.20, -0.08), (0.30, 0.10)] as [(CGFloat, CGFloat)] { let A = CGPoint(x: a.0, y: y0); c.move(to: A); c.addQuadCurve(to: H, control: CGPoint(x: (A.x + H.x) / 2 + a.1, y: (A.y + H.y) / 2 - 0.25)); c.strokePath() }; c.restoreGState()
        }
        c.saveGState(); if s.sign != .yin { c.setShadow(offset: CGSize(width: 1.5, height: -2), blur: s.sign == .gua ? 9 : 4, color: CGColor(gray: 0, alpha: night ? 0.5 : s.sign == .gua ? 0.22 : 0.16)) }; c.draw(im, in: r); c.restoreGState()
    }

    private func cap(_ s: XGSpec, _ night: Bool) -> XGLayer? {
        let md = night ? "n" : "d"; guard let C = XGParts.cap[s.cap], let B = XGParts.body[s.body] else { return nil }
        let soft = s.cap == "atomizer" || s.cap == "cork", T = XGParts.tone[s.tone] ?? ("C", [0.01, 0.004, 0.006]), cls = soft ? "P" : T.0; guard let g = tiles.gray("c_\(s.cap)_\(cls)_\(md)") else { return nil }
        let glass = "CFJL".contains(cls), n = glass ? 8 : 5, w = g.w / n, h = g.h, met = tint(XGParts.metal[s.acc] ?? [0.92, 0.92, 0.93], night), W = night ? Self.warm : SIMD3(repeating: 1), direct = cls == "J" || cls == "L" || cls == "W"; var q: [SIMD3<Float>] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
        if cls == "C" || cls == "F" { q = (0..<3).map { XGMath.absorb(T.1[$0], [0, 0.25, 1.0], 1.2) } } else if cls == "O" { q = (0..<3).map { XGMath.albedo(T.1[$0], [0.02, 0.45, 0.90]) } } else if cls == "M" { q = (0..<3).map { XGMath.albedo(T.1[$0], [0.45, 0.70, 0.95]) } } else if cls == "P" { let c = XGParts.silk[s.tone] ?? [0.86, 0.82, 0.8]; q = (0..<3).map { XGMath.albedo(c[$0], [0.02, 0.45, 0.90]) } }; _ = direct
        var o = [UInt8](repeating: 0, count: w * h * 4)
        g.px.withUnsafeBufferPointer { gp in o.withUnsafeMutableBufferPointer { op in let p = P(k: gp, w: w, n: n, h: h)
            for y in 0..<h { for x in 0..<w { let m = p.at(n - 1, x, y); if m < 0.02 { continue }; let a = SIMD3(p.at(0, x, y), p.at(1, x, y), p.at(2, x, y)); var k = SIMD3(simd_dot(a, q[0]), simd_dot(a, q[1]), simd_dot(a, q[2])), v = k
                if glass { let b = SIMD3(p.at(3, x, y), p.at(4, x, y), p.at(5, x, y)); v = SIMD3(simd_dot(b, q[0]), simd_dot(b, q[1]), simd_dot(b, q[2])) }
                let mm = p.at(n - 2, x, y); if mm > 0.02 { let t = SIMD3<Float>(repeating: 1) + (met - 1) * mm; k *= t; v *= t }; put(op.baseAddress! + (y * w + x) * 4, k * W, v * W, m, night) } } } }
        let x0 = C.lo - 0.25, y1 = B.ny + C.h + (s.cap == "atomizer" ? 0.3 : 1.25); return XGLayer(img: image(&o, w, h), r: CGRect(x: CGFloat(x0), y: CGFloat(y1) - CGFloat(h) / XGParts.PX, width: CGFloat(w) / XGParts.PX, height: CGFloat(h) / XGParts.PX))
    }
}
