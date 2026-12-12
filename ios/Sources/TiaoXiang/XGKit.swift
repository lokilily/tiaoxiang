import SwiftUI
import UIKit

// 香水 · 公用的：颜色、字、瓶子那一层、小动作。尺寸都按 440 宽的点写，乘 k 落到屏上。

@available(iOS 26.1, *)
struct XGInk { var night: Bool
    var text: UIColor { night ? UIColor(red: 0.93, green: 0.90, blue: 0.855, alpha: 1) : UIColor(red: 0.227, green: 0.208, blue: 0.20, alpha: 1) }
    var soft: UIColor { night ? UIColor(red: 0.604, green: 0.576, blue: 0.541, alpha: 1) : UIColor(red: 0.55, green: 0.52, blue: 0.50, alpha: 1) }
    var faint: UIColor { night ? UIColor(white: 0.45, alpha: 1) : UIColor(red: 0.66, green: 0.63, blue: 0.60, alpha: 1) }
    var rose: UIColor { night ? UIColor(red: 0.86, green: 0.55, blue: 0.60, alpha: 1) : UIColor(red: 0.62, green: 0.30, blue: 0.37, alpha: 1) }
    var gold: UIColor { night ? UIColor(red: 0.886, green: 0.745, blue: 0.486, alpha: 1) : UIColor(red: 0.78, green: 0.62, blue: 0.36, alpha: 1) }
    var hair: UIColor { night ? UIColor(white: 1, alpha: 0.16) : UIColor(red: 0.35, green: 0.31, blue: 0.28, alpha: 0.20) }
    var wall: UIColor { night ? UIColor(white: 0.012, alpha: 1) : UIColor(red: 0.961, green: 0.958, blue: 0.953, alpha: 1) }
    var paper: UIColor { night ? UIColor(white: 0.035, alpha: 1) : UIColor(red: 0.988, green: 0.985, blue: 0.978, alpha: 1) } }

@available(iOS 26.1, *)
enum XGFont {
    static func song(_ s: CGFloat) -> UIFont { UIFont(name: "XJSong-Regular", size: s) ?? .systemFont(ofSize: s) }
    static func num(_ s: CGFloat, _ w: CGFloat = 340) -> UIFont { CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: "Fraunces-Regular", kCTFontVariationAttribute: [0x77676874: w, 0x6F70737A: 20]] as CFDictionary), s, nil) as UIFont }
    /// 瓶子上的签也用同一套字
    static func hook() { XGLab.font = { f, s, w in f.hasPrefix("fra") ? CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: "Fraunces-Regular", kCTFontVariationAttribute: [0x77676874: w]] as CFDictionary), s, nil) : CTFontCreateWithName("XJSong-Regular" as CFString, s, nil) } }
}
extension String { func xg(_ f: UIFont, _ c: UIColor, kern: CGFloat = 0, line: CGFloat? = nil, al: NSTextAlignment = .natural) -> NSAttributedString { let p = NSMutableParagraphStyle(); p.alignment = al; var a: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: c, .kern: kern]; if let line { p.minimumLineHeight = line; p.maximumLineHeight = line; a[.baselineOffset] = (line - f.lineHeight) / 2 }; a[.paragraphStyle] = p; return NSAttributedString(string: self, attributes: a) } }

/// 能点的一行字。点的地方比字大一圈，按住变淡
@available(iOS 26.1, *)
final class XGTap: UIButton {
    var go: (() -> Void)?; private var ln: CALayer?
    init(_ t: NSAttributedString? = nil, underline: UIColor? = nil, _ f: (() -> Void)? = nil) { super.init(frame: .zero); go = f; set(t, underline: underline); addTarget(self, action: #selector(hit), for: .touchUpInside) }
    required init?(coder: NSCoder) { nil }
    func set(_ t: NSAttributedString?, underline u: UIColor? = nil) { setAttributedTitle(t, for: .normal); titleLabel?.lineBreakMode = .byClipping; accessibilityLabel = t?.string; if let u { if ln == nil { let l = CALayer(); layer.addSublayer(l); ln = l }; ln!.backgroundColor = u.withAlphaComponent(0.75).cgColor } else { ln?.removeFromSuperlayer(); ln = nil }; setNeedsLayout() }
    @objc private func hit() { XGHap.tick(); go?() }
    override var isHighlighted: Bool { didSet { UIView.animate(withDuration: isHighlighted ? 0.05 : 0.25) { self.alpha = self.isHighlighted ? 0.45 : 1 } } }
    override func point(inside p: CGPoint, with e: UIEvent?) -> Bool { bounds.insetBy(dx: -max(10, (44 - bounds.width) / 2), dy: -max(8, (44 - bounds.height) / 2)).contains(p) }
    override func layoutSubviews() { super.layoutSubviews(); if let ln, let t = titleLabel { CATransaction.begin(); CATransaction.setDisableActions(true); ln.frame = CGRect(x: t.frame.minX, y: t.frame.maxY + 2.5, width: t.frame.width, height: 0.7); CATransaction.commit() } }
    /// 按锚点摆：ax 0 左 0.5 中 1 右；y 是字的竖直中线
    func place(_ x: CGFloat, _ y: CGFloat, _ ax: CGFloat = 0) { let s = currentAttributedTitle?.size() ?? .zero, w = ceil(s.width) + 2, h = ceil(s.height); frame = CGRect(x: x - w * ax, y: y - h / 2, width: w, height: h); contentHorizontalAlignment = .leading }
}
@available(iOS 26.1, *)
final class XGLabelView: UILabel { convenience init(_ t: NSAttributedString) { self.init(frame: .zero); attributedText = t }
    func place(_ x: CGFloat, _ y: CGFloat, _ ax: CGFloat = 0) { let s = attributedText?.size() ?? .zero; frame = CGRect(x: x - ceil(s.width) * ax, y: y - ceil(s.height) / 2, width: ceil(s.width) + 1, height: ceil(s.height)) } }

@available(iOS 26.1, *)
@MainActor enum XGHap { static var tickF: () -> Void = {}; static var bumpF: () -> Void = {}; static func tick() { tickF() }; static func bump() { bumpF() } }

/// 拼好的瓶子存着，滑来滑去不重拼
@available(iOS 26.1, *)
final class XGCabinet: @unchecked Sendable {
    static let shared = XGCabinet(); private final class Box { let b: XGBottle, shade: CGImage?; init(_ b: XGBottle, _ s: CGImage?) { self.b = b; shade = s } }
    private let mem = NSCache<NSString, Box>(), maker = XGMaker(tiles: XGArt.shared), q = DispatchQueue(label: "xg.cabinet", qos: .userInitiated, attributes: .concurrent), gate = DispatchSemaphore(value: 3)
    init() { mem.totalCostLimit = 90 << 20 }
    /// 关页的时候放掉（小图文件留着）
    func forget() { mem.removeAllObjects(); minis.removeAllObjects() }
    private func key(_ s: XGSpec, _ n: Bool) -> NSString { (s.key + (n ? "|n" : "|d")) as NSString }
    func ready(_ s: XGSpec, night n: Bool) -> (XGBottle, CGImage?)? { mem.object(forKey: key(s, n)).map { ($0.b, $0.shade) } }
    func get(_ s0: XGSpec, night n: Bool) async -> (XGBottle, CGImage?)? {
        if let r = ready(s0, night: n) { return r }; return await withCheckedContinuation { c in q.async { self.gate.wait(); defer { self.gate.signal() }; if let r = self.ready(s0, night: n) { c.resume(returning: r); return }
            var s = s0; if s.sign == .tuo, s.pic == nil, !s.picName.isEmpty { s.pic = XGMatArt.raw(s.picName) }; guard let b = autoreleasepool(invoking: { self.maker.make(s, night: n) }) else { XGLog.note("bottle", "没拼出来 \(s.key)"); c.resume(returning: nil); return }
            let sh = n ? nil : Self.shade(b); self.mem.setObject(Box(b, sh), forKey: self.key(s0, n), cost: b.body.img.bytesPerRow * b.body.img.height + b.cap.img.bytesPerRow * b.cap.img.height); c.resume(returning: (b, sh)) } } }
    // ---------- 架子上用的小的：拼好一次存一张在手机里，下回直接拿 ----------
    struct Mini { let img: CGImage, r: CGRect, shade: CGImage? }
    private final class MBox { let m: Mini; init(_ m: Mini) { self.m = m } }
    private let minis = NSCache<NSString, MBox>(), dir: URL = { let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("xiang-pots-1"); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }()
    static let miniK: CGFloat = 40
    func miniReady(_ s: XGSpec, night n: Bool) -> Mini? { minis.object(forKey: key(s, n))?.m }
    private func file(_ s: XGSpec, _ n: Bool) -> URL { var h: UInt64 = 1469598103934665603; for b in ((s.key + (n ? "|n" : "|d")) as String).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }; return dir.appendingPathComponent(String(h, radix: 36)) }
    func mini(_ s: XGSpec, night n: Bool) async -> Mini? { if let m = miniReady(s, night: n) { return m }; let f = file(s, n), k = key(s, n)
        let got: Mini? = await withCheckedContinuation { c in q.async { guard let d = try? Data(contentsOf: f.appendingPathExtension("png")), let r = (try? Data(contentsOf: f.appendingPathExtension("r"))).flatMap({ try? JSONDecoder().decode([CGFloat].self, from: $0) }), r.count == 4, let g = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateImageAtIndex(g, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { c.resume(returning: nil); return }; let R = CGRect(x: r[0], y: r[1], width: r[2], height: r[3]); c.resume(returning: Mini(img: i, r: R, shade: n ? nil : Self.shade([(i, R, 0.66)], R, s.juice))) } }
        if let got { minis.setObject(MBox(got), forKey: k); return got }; guard let b = await get(s, night: n)?.0 else { return nil }
        return await withCheckedContinuation { c in q.async { let r = b.box, K = Self.miniK, x = XGLab.ctx(Int(ceil(r.width * K)), Int(ceil(r.height * K))); x.interpolationQuality = .high; for l in [b.body, b.cap] { x.draw(l.img, in: CGRect(x: (l.r.minX - r.minX) * K, y: (l.r.minY - r.minY) * K, width: l.r.width * K, height: l.r.height * K)) }; guard let i = x.makeImage() else { c.resume(returning: nil); return }; let R = CGRect(x: r.minX, y: r.minY, width: CGFloat(i.width) / K, height: CGFloat(i.height) / K), m = Mini(img: i, r: R, shade: n ? nil : Self.shade(b)); self.minis.setObject(MBox(m), forKey: k); c.resume(returning: m)
            do { if let p = UIImage(cgImage: i).pngData() { try p.write(to: f.appendingPathExtension("png"), options: .atomic); try JSONEncoder().encode([R.minX, R.minY, R.width, R.height]).write(to: f.appendingPathExtension("r"), options: .atomic) } } catch { XGLog.note("pots", "小图没存下：\(error)") }; self.prune() } } }
    /// 攒多了扔最旧的
    private func prune() { guard let l = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]), l.count > 600 else { return }; let o = l.sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) < ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }; for u in o.prefix(l.count - 400) { try? FileManager.default.removeItem(at: u) } }
    /// 落在墙上的影子：玻璃淡、盖子浓，抹软了，带一点酒的颜色。一厘米 10 点
    static let shadeK: CGFloat = 10, shadeM: CGFloat = 2.4
    private static func shade(_ b: XGBottle) -> CGImage? { shade([(b.body.img, b.body.r, 0.62), (b.cap.img, b.cap.r, 0.80)], b.box, b.spec.juice) }
    private static func shade(_ ls: [(CGImage, CGRect, CGFloat)], _ r: CGRect, _ j: SIMD3<Float>) -> CGImage? { let w = Int((r.width + shadeM * 2) * shadeK), h = Int((r.height + shadeM * 2) * shadeK), c = XGLab.ctx(w, h); for (i, l, a) in ls { c.setAlpha(a); c.draw(i, in: CGRect(x: (l.minX - r.minX + shadeM) * shadeK, y: (l.minY - r.minY + shadeM) * shadeK, width: l.width * shadeK, height: l.height * shadeK)) }
        let p = c.data!.assumingMemoryBound(to: UInt8.self); var a = (0..<(w * h)).map { Float(p[$0 * 4 + 3]) / 255 }; for _ in 0..<3 { for pass in 0..<2 { var o = a; let R = 6; for y in 0..<h { for x in 0..<w { var t: Float = 0; for k in -R...R { let xx = pass == 0 ? x + k : x, yy = pass == 0 ? y : y + k; if xx >= 0, yy >= 0, xx < w, yy < h { t += a[yy * w + xx] } }; o[y * w + x] = t / Float(2 * R + 1) } }; a = o } }
        let t = SIMD3<Float>(exp(-j.x * 6), exp(-j.y * 6), exp(-j.z * 6)) * 0.5; for i in 0..<(w * h) { let v = min(1, a[i]) * 0.125; for k in 0..<3 { p[i * 4 + k] = UInt8(t[k] * v * 255 * 0.55) }; p[i * 4 + 3] = UInt8(v * 255) }; return c.makeImage() }
}

/// 一只瓶子：影子、瓶身、塞子三层。原点在瓶底正中
@available(iOS 26.1, *)
final class XGBottleView: UIView {
    let body = UIImageView(), cap = UIImageView(), bulb = UIImageView(), shade = UIImageView(); private let flat = UIImageView(); private(set) var b: XGBottle?, spec: XGSpec?, u: CGFloat = 13.28; private var token = 0, m: XGCabinet.Mini?
    /// 气囊换到左边（点开那页：喷头要朝着试香纸）
    var flip = false
    override init(frame: CGRect) { super.init(frame: frame); for v in [shade, flat, body, cap, bulb] { addSubview(v) }; isAccessibilityElement = true; accessibilityTraits = .button }
    required init?(coder: NSCoder) { nil }
    /// lite：只要小的那张（架子、库房、找一瓶）；点开、封瓶要整的，塞子才按得动
    func show(_ s: XGSpec, night: Bool, u: CGFloat, fade: Bool = true, lite: Bool = false) { self.u = u; spec = s; accessibilityLabel = s.name; token += 1; let my = token, C = XGCabinet.shared
        if !lite, let r = C.ready(s, night: night) { put(r.0, r.1); alpha = 1; return }; let first = b == nil && m == nil; if let r = C.miniReady(s, night: night) { b = nil; small(r); alpha = 1; if lite { return } } else if first { alpha = 0 }
        Task { if self.alpha == 0 || lite { if let r = await C.mini(s, night: night), my == self.token, self.b == nil || lite { self.b = nil; self.small(r); if self.alpha < 1 { if fade { UIView.animate(withDuration: 0.35) { self.alpha = 1 } } else { self.alpha = 1 } } } }; if lite { return }; guard let r = await C.get(s, night: night), my == self.token else { return }; self.put(r.0, r.1); self.alpha = 1 } }
    private func small(_ r: XGCabinet.Mini) { m = r; flat.image = UIImage(cgImage: r.img); shade.image = r.shade.map { UIImage(cgImage: $0) }; for v in [body, cap, bulb] { v.image = nil }; lay() }
    private func put(_ x: XGBottle, _ sh: CGImage?) { b = x; m = nil; flat.image = nil; body.image = UIImage(cgImage: x.body.img); shade.image = sh.map { UIImage(cgImage: $0) }
        if !x.pump, let l = x.cap.img.cropping(to: CGRect(x: 0, y: 0, width: Self.cut(x), height: CGFloat(x.cap.img.height))), let r = x.cap.img.cropping(to: CGRect(x: Self.cut(x), y: 0, width: CGFloat(x.cap.img.width) - Self.cut(x), height: CGFloat(x.cap.img.height))) { cap.image = UIImage(cgImage: l); bulb.image = UIImage(cgImage: r) } else { cap.image = UIImage(cgImage: x.cap.img); bulb.image = nil }; lay() }
    private static func cut(_ x: XGBottle) -> CGFloat { ((2.86 - x.cap.r.minX) * XGParts.PX).rounded() }
    private func rect(_ r: CGRect) -> CGRect { CGRect(x: r.minX * u, y: -r.maxY * u, width: r.width * u, height: r.height * u) }
    func lay() { if b == nil, let m { for v in [flat, shade] { v.transform = .identity }; flat.frame = rect(m.r); let M = XGCabinet.shadeM; shade.frame = rect(m.r.insetBy(dx: -M, dy: -M).offsetBy(dx: 5.6, dy: -4.9)); return }; guard let b else { return }; for v in [body, cap, bulb, shade] { v.transform = .identity }; body.frame = rect(b.body.r); var c = b.cap.r, d = CGRect.zero; if !b.pump { let w = Self.cut(b) / XGParts.PX; d = CGRect(x: c.minX + w, y: c.minY, width: c.width - w, height: c.height); c.size.width = w }; cap.frame = rect(c); bulb.frame = rect(d)
        if flip, !b.pump { for v in [cap, bulb] { let f = v.frame; v.frame = CGRect(x: -f.maxX, y: f.minY, width: f.width, height: f.height); v.transform = CGAffineTransform(scaleX: -1, y: 1) } }
        let m = XGCabinet.shadeM, r = b.box.insetBy(dx: -m, dy: -m); shade.frame = rect(r.offsetBy(dx: 5.6, dy: -4.9)) }
    /// 按下去：0 松开 1 到底。气囊是捏扁
    func press(_ p: CGFloat) { guard let b else { return }; if b.pump { cap.transform = CGAffineTransform(translationX: 0, y: p * 0.395 * u) } else { let s = CGAffineTransform(scaleX: flip ? -1 : 1, y: 1); bulb.transform = s.scaledBy(x: 1 + 0.03 * p, y: 1 - 0.20 * p) } }
    /// 喷头在哪（厘米，从瓶底正中量，没算放大）
    var nozzle: SIMD2<Float> { guard let b, let B = XGParts.body[b.spec.body] else { return [0.7, 9] }; return b.pump ? [0.68, B.ny + 0.36] : [flip ? 0.86 : -0.86, B.ny + 1.36] }
    /// 能点的地方（自己的坐标）
    var hitBox: CGRect { guard let b else { return m.map { rect($0.r) } ?? .zero }; return rect(b.body.r.union(CGRect(x: max(-2.4, b.cap.r.minX), y: b.cap.r.minY, width: min(4.8, b.cap.r.width), height: b.cap.r.height))) }
    var capBox: CGRect { guard let b else { return .zero }; let r = b.pump ? b.cap.r : b.cap.r; return flip ? { let q = rect(r); return CGRect(x: -q.maxX, y: q.minY, width: q.width, height: q.height) }() : rect(r) }
    override func point(inside p: CGPoint, with e: UIEvent?) -> Bool { hitBox.insetBy(dx: -4, dy: -4).contains(p) }
}

/// 料的图：真料一张一张在包里；自己写的 = 上了色的白瓷小件；服务器给了画的（料带 art）= 去 matpic 拿
@available(iOS 26.1, *)
enum XGMatArt {
    private static let index: [String: Int] = { guard let u = Bundle.module.url(forResource: "xg_mats", withExtension: "json", subdirectory: "Art"), let d = try? Data(contentsOf: u) else { XGLog.note("mats", "料的目录不在包里"); return [:] }; return (try? JSONSerialization.jsonObject(with: d) as? [String: Int]) ?? [:] }()
    static let forms: [(String, String)] = [("bloom", "花"), ("rose", "玫瑰"), ("beads", "小花"), ("leaves", "叶子"), ("sprig", "枝"), ("grass", "草"), ("wheel", "柑橘"), ("fruit", "果"), ("pods", "籽"), ("resin", "树脂"), ("chips", "木片"), ("sticks", "木条"), ("roots", "根"), ("moss", "苔"), ("powder", "粉"), ("crystal", "晶"), ("stone", "石"), ("fluff", "绒"), ("vial", "小瓶"), ("glassTop", "一杯"), ("honey", "蜜"), ("cloud", "云"), ("tar", "黑油"), ("ash", "灰")]
    static let swatch: [(String, String)] = [("#FFF0B8", "#FFD78E"), ("#FFD9CF", "#FBB0AE"), ("#FDE0EA", "#F6B9D0"), ("#E9E5FB", "#CAC4F4"), ("#D9F0F7", "#ABDBEE"), ("#D6EFD2", "#ABDDB8"), ("#E6F4C0", "#C3E6A2"), ("#FDEBCF", "#F6CF9E"), ("#F4F2F7", "#D9D5E3"), ("#FBEAE6", "#F2CCC8")]
    static func known(_ n: String) -> Bool { index[n] != nil }
    static func raw(_ n: String) -> CGImage? { index[n].flatMap { XGArt.cg(String(format: "m_%03d", $0)) } }
    /// 白瓷小件上一层釉
    static func clay(_ f: String, _ hex: String) -> CGImage? { guard let i = forms.firstIndex(where: { $0.0 == f }), let g = XGArt.cg(String(format: "m_%03d", 900 + i)) else { return nil }; let w = g.width, h = g.height, c = XGLab.ctx(w, h); c.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h)); let p = c.data!.assumingMemoryBound(to: UInt8.self), t = XGLook.lin(hex); let k = SIMD3<Float>(pow(t.x, 0.46), pow(t.y, 0.46), pow(t.z, 0.46)); for i in 0..<(w * h) { let o = i * 4, a = Float(p[o + 3]); if a < 1 { continue }; let l = (0.3 * Float(p[o]) + 0.59 * Float(p[o + 1]) + 0.11 * Float(p[o + 2])) / a, s = pow(min(1, l * 1.06), 1.15), d = 1 - s; for j in 0..<3 { p[o + j] = UInt8(min(1, max(0, s * (k[j] - d * 0.30 * (1 - k[j])))) * a) } }; return c.makeImage() }
}

/// 一碟料（碟子、料的影子、料）拼成一张，转盘上、单子里都用它
@available(iOS 26.1, *)
final class XGDish: @unchecked Sendable {
    static let shared = XGDish(); private let mem = NSCache<NSString, UIImage>(), q = DispatchQueue(label: "xg.dish", qos: .userInitiated, attributes: .concurrent); private let lock = NSLock(); private var plate: [String: CGImage] = [:], far: [String: CGImage] = [:]
    init() { mem.totalCostLimit = 60 << 20 }
    func forget() { mem.removeAllObjects(); lock.lock(); plate = [:]; far = [:]; lock.unlock() }
    enum Kind: Hashable { case mat(String), clay(String, String), svg(String), empty }
    static func kind(_ m: XGMat) -> Kind { if XGMatArt.known(m.name) { return .mat(m.name) }; if let f = m.form.first, m.form.count > 1 { return .clay(f, m.form[1]) }; return m.hasArt ? .svg(m.name) : .clay("stone", "#EDE7F3") }
    private func key(_ k: Kind, _ n: Bool, _ g: Bool, _ big: Bool) -> NSString { "\(k)|\(n)|\(g)|\(big)" as NSString }
    private func dish(_ n: Bool, _ g: Bool, _ big: Bool) -> CGImage? { let k = "die\(big ? "da" : "")\(g ? 1 : 0)_\(n ? "n" : "d")"; lock.lock(); defer { lock.unlock() }; if let p = plate[k] { return p }; let p = XGArt.cg(k); plate[k] = p; return p }
    func ready(_ k: Kind, night n: Bool, gold g: Bool, big: Bool = false) -> UIImage? { mem.object(forKey: key(k, n, g, big)) }
    /// 出来的图：碟子直径占多宽 —— 小碟 56 / 100，大碟 134 / 200
    func get(_ k: Kind, night n: Bool, gold g: Bool, big: Bool = false) async -> UIImage? {
        if let i = ready(k, night: n, gold: g, big: big) { return i }; if case .svg(let name) = k, artOf(name) == nil { if let d = try? await XGNet.data("/api/xiang/matpic?name=" + (name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")), let s = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) { keep(name, i) } else { XGLog.note("mats", "画的「\(name)」没拿到") } }
        return await withCheckedContinuation { c in q.async { let i = autoreleasepool { self.draw(k, n, g, big) }; if let i { self.mem.setObject(i, forKey: self.key(k, n, g, big), cost: Int(i.size.width * i.size.height * 4)) }; c.resume(returning: i) } } }
    private func artOf(_ n: String) -> CGImage? { lock.lock(); defer { lock.unlock() }; return far[n] }
    private func keep(_ n: String, _ i: CGImage) { lock.lock(); far[n] = i; lock.unlock() }
    private func draw(_ k: Kind, _ n: Bool, _ g: Bool, _ big: Bool) -> UIImage? { guard let p = dish(n, g, big) else { return nil }; let S = big ? 600 : 240, c = XGLab.ctx(S, S), s = CGFloat(S); c.interpolationQuality = .high; c.draw(p, in: CGRect(x: 0, y: 0, width: s, height: s)); let d = s * (big ? 0.67 : 0.56), cx = s * (big ? 85.0 / 200 : 42.0 / 100), cy = s * (1 - (big ? 85.0 / 200 : 42.0 / 100))
        var im: CGImage?, f: CGFloat = 0.80; switch k { case .mat(let m): im = XGMatArt.raw(m); case .clay(let a, let b): im = XGMatArt.clay(a, b); f = 0.74; case .svg(let m): im = artOf(m); f = 0.86; case .empty: break }
        if let im { let w = d * f, r = CGRect(x: cx - w / 2, y: cy - w / 2, width: w, height: w); c.saveGState(); c.setShadow(offset: CGSize(width: s * 0.016, height: -s * 0.013), blur: s * 0.022, color: CGColor(gray: 0, alpha: n ? 0.75 : 0.30)); c.draw(im, in: r); c.restoreGState(); if n { c.saveGState(); c.clip(to: r, mask: im); c.restoreGState() } }
        return c.makeImage().map { UIImage(cgImage: $0) } }
}
