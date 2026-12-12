import UIKit

// 香水架主页：一面墙，错落几块短板。一类一面墙，上下滑；点一瓶走近看，点名字换一类。
// 墙、板子、影子是一整条烤好的；瓶子一只一只摆上去。

@available(iOS 26.1, *)
enum XGPlan {
    static let u: CGFloat = 13.2778, top: CGFloat = 21.2          // 一厘米多少点；条子最上头比头一块板高多少厘米
    /// 二十八个位子：站在哪（厘米）
    static let slots: [(CGFloat, CGFloat)] = [(3.6, 0), (-11.4, -11.6), (-3.6, -11.6), (9.6, -21.6), (-8.4, -32.4), (9.2, -42.6), (-11.0, -53.6), (-2.4, -53.6), (10.4, -63.8), (-8.4, -74.6), (3.6, -84.8), (11.4, -84.8), (-10.0, -95.6), (8.2, -105.8), (-10.2, -116.6), (-3.2, -116.6), (9.4, -126.8), (-7.4, -137.4), (9.6, -147.6), (-11.2, -158.6), (-3.4, -158.6), (9.2, -169.8), (-7.6, -180.4), (3.6, -191.0), (11.4, -191.0), (-10.0, -201.8), (8.2, -212.0), (-10.2, -222.8)]
    static let strip: CGFloat = 3460, bar: CGFloat = 52
    static func foot(_ i: Int) -> CGPoint { CGPoint(x: 220 + slots[i].0 * u, y: (top - slots[i].1) * u + 2.8) }
    static func label(_ i: Int) -> CGPoint { CGPoint(x: 220 + slots[i].0 * u, y: (top - slots[i].1 + 1.1) * u + 5.2 + 14) }
    /// 瓶身不在正中的（逗号、月牙）往回挪一点，看着才站得正
    static func nudge(_ s: XGSpec) -> CGFloat { guard let b = XGParts.body[s.body] else { return 0 }; return -CGFloat((b.lo + b.hi) / 2) * 0.62 }
}

@available(iOS 26.1, *)
final class XGWall: UIView, UIScrollViewDelegate {
    private let store: XGShelfStore, scroll = UIScrollView(), strip = UIView(), bar = UIImageView(), head = XGTap(), count = XGLabelView(), chev = UIImageView(), place = UIView(); private var tiles: [UIImageView] = [], bottles: [Int: XGBottleView] = [:], names: [Int: XGLabelView] = [:], order: [(Int, Int)] = [], marks: [UIButton] = []
    private(set) var face = 2; var night = false, placing: XGFlacon?
    var open: ((XGFlacon, XGBottleView) -> Void)?, faces: (() -> Void)?, find: (() -> Void)?, depot: (() -> Void)?, bench: (() -> Void)?, put: ((XGFlacon, Int, Int) -> Void)?, cancel: (() -> Void)?
    private let bFind = XGTap(), bDepot = XGTap(), bMake = XGTap(), note = XGTap(); private var k: CGFloat { bounds.width / 440 }
    init(_ s: XGShelfStore) { store = s; super.init(frame: .zero); clipsToBounds = true
        addSubview(scroll); scroll.addSubview(strip); scroll.showsVerticalScrollIndicator = false; scroll.contentInsetAdjustmentBehavior = .never; scroll.delegate = self; scroll.alwaysBounceVertical = true; scroll.backgroundColor = .clear
        for v in [head, count, chev] as [UIView] { scroll.addSubview(v) }; addSubview(bar); bar.contentMode = .scaleToFill; bar.isUserInteractionEnabled = true; for b in [bFind, bDepot, bMake] { bar.addSubview(b) }; addSubview(note); note.isHidden = true
        head.go = { [weak self] in self?.faces?() }; bFind.go = { [weak self] in self?.placing == nil ? self?.find?() : () }; bDepot.go = { [weak self] in guard let self else { return }; self.placing == nil ? self.depot?() : self.cancel?() }; bMake.go = { [weak self] in self?.placing == nil ? self?.bench?() : () }; note.go = { [weak self] in self?.retry?() } }
    required init?(coder: NSCoder) { nil }
    var retry: (() -> Void)?
    private var laid: CGSize = .zero
    override func layoutSubviews() { super.layoutSubviews(); guard bounds.width > 1, laid != bounds.size else { return }; laid = bounds.size; scroll.frame = bounds; paintWalls(); rebuild() }
    func recolor(_ n: Bool) { night = n; if laid != .zero { paintWalls(); rebuild() } }
    private var tileNight: Bool?
    private func paintWalls() { let ink = XGInk(night: night); backgroundColor = ink.wall; let h = XGPlan.strip * k, n = 6, th = h / CGFloat(n); if tiles.isEmpty { tiles = (0..<n).map { _ in let v = UIImageView(); v.contentMode = .scaleToFill; strip.addSubview(v); return v } }
        strip.frame = CGRect(x: 0, y: 0, width: bounds.width, height: h); for (i, v) in tiles.enumerated() { v.frame = CGRect(x: 0, y: CGFloat(i) * th, width: bounds.width, height: th) }
        if tileNight != night { tileNight = night; let nn = night; for (i, v) in tiles.enumerated() { v.image = nil; Task { [weak v] in let im = await Task.detached(priority: i < 2 ? .userInitiated : .utility) { XGArt.image("wall\(i)_\(nn ? "n" : "d")") }.value; guard let v, self.tileNight == nn else { return }; v.image = im; if i < 2 { v.alpha = 0; UIView.animate(withDuration: 0.2) { v.alpha = 1 } } } }; bar.image = XGArt.image("bar_\(night ? "n" : "d")") }
        let sb = safeAreaInsets.bottom, bh = XGPlan.bar * k + max(0, sb - 18); bar.frame = CGRect(x: 0, y: bounds.height - bh, width: bounds.width, height: bh); footer() }
    private func footer() { let ink = XGInk(night: night), y = 26 * k, f = XGFont.song(14 * k); if placing != nil { bFind.setImage(nil, for: .normal); bFind.frame = .zero; bMake.set(nil); bMake.frame = .zero; bDepot.set("先不摆了".xg(f, ink.soft, kern: 2.2 * k)); bDepot.place(416 * k, y, 1); return }
        let c = UIImage.SymbolConfiguration(pointSize: 14.5 * k, weight: .light); bFind.setImage(UIImage(systemName: "magnifyingglass", withConfiguration: c)?.withTintColor(ink.text, renderingMode: .alwaysOriginal), for: .normal); bFind.accessibilityLabel = "找一瓶"; bFind.frame = CGRect(x: 14 * k, y: y - 20 * k, width: 40 * k, height: 40 * k); bDepot.set("库房".xg(f, ink.text, kern: 2.8 * k)); bDepot.place(220 * k, y, 0.5); bMake.set("调一瓶".xg(f, ink.text, kern: 2.8 * k)); bMake.place(416 * k, y, 1) }
    /// 换一面墙
    func go(_ f: Int, animated: Bool) { guard f != face else { if animated { scroll.setContentOffset(.zero, animated: true) }; return }; face = f; let work = { self.scroll.contentOffset = .zero; self.rebuild() }; guard animated, window != nil else { work(); return }; let s = snapshotView(afterScreenUpdates: false); if let s { s.frame = scroll.frame; insertSubview(s, aboveSubview: scroll) }; work(); UIView.animate(withDuration: 0.36) { s?.alpha = 0 } completion: { _ in s?.removeFromSuperview() } }
    func rebuild() {
        guard laid != .zero else { return }; let ink = XGInk(night: night), list = store.on(face), k = k; order = list.map { ($0.id, min(27, $0.slot)) }; let keep = Set(list.map(\.id)); for (i, v) in bottles where !keep.contains(i) { v.removeFromSuperview(); bottles[i] = nil; names[i]?.removeFromSuperview(); names[i] = nil }
        for b in list { let i = min(27, b.slot), v = bottles[b.id] ?? { let v = XGBottleView(); v.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap))); bottles[b.id] = v; scroll.addSubview(v); return v }(), s = spec(b), p = XGPlan.foot(i); v.tag = b.id; v.bounds = CGRect(x: 0, y: 0, width: 1, height: 1); v.center = .zero; v.frame = CGRect(x: (p.x + XGPlan.nudge(s) * XGPlan.u) * k, y: p.y * k, width: 0, height: 0); v.show(s, night: night, u: XGPlan.u * k, lite: true)
            let l = names[b.id] ?? { let l = XGLabelView(); names[b.id] = l; scroll.addSubview(l); return l }(), q = XGPlan.label(i); l.attributedText = b.name.xg(XGFont.song(11 * k), ink.soft, kern: 1.54 * k); l.place(q.x * k, q.y * k, 0.5) }
        head.set(XGShelfStore.faces[face].xg(XGFont.song(20 * k), ink.text, kern: 4.4 * k)); head.place(24 * k, 72 * k); count.attributedText = "\(list.count)".xg(XGFont.num(13 * k), ink.soft); count.place(head.frame.maxX + 3 * k, 73 * k); chev.image = UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 8.5 * k, weight: .regular))?.withTintColor(ink.soft, renderingMode: .alwaysOriginal); chev.sizeToFit(); chev.center = CGPoint(x: count.frame.maxX + 11 * k, y: 73 * k)
        let last = order.map(\.1).max() ?? 2, need = placing != nil ? 27 : last, end = (XGPlan.top - XGPlan.slots[min(27, max(need, 2))].1 + 4.5) * XGPlan.u * k + XGPlan.bar * k + 26 * k; scroll.contentSize = CGSize(width: bounds.width, height: min(XGPlan.strip * k, max(bounds.height + 1, end))); spots()
        note.isHidden = !(store.all.isEmpty && store.failed != nil); if !note.isHidden { note.set((store.failed ?? "").xg(XGFont.song(13.5 * k), ink.soft, kern: 1.2 * k)); note.place(bounds.width / 2, bounds.height * 0.48, 0.5) }
    }
    func spec(_ b: XGFlacon) -> XGSpec { var s = b.spec; if s.sign == .tuo { s.picName = XGPic.of(b) }; return s }
    @objc private func tap(_ g: UITapGestureRecognizer) { guard let v = g.view as? XGBottleView, let b = store.one(v.tag) else { return }; XGHap.tick(); if let p = placing { put?(p, face, b.slot); return }; open?(b, v) }
    func bottle(_ id: Int) -> XGBottleView? { bottles[id] }
    /// 滑到这一瓶看得见的地方
    func reveal(_ id: Int) { guard let i = order.first(where: { $0.0 == id })?.1 else { return }; let y = XGPlan.foot(i).y * k; scroll.contentOffset.y = min(max(0, y - bounds.height * 0.55), max(0, scroll.contentSize.height - bounds.height)) }
    func fadeRest(_ out: Bool, except id: Int) { let a: CGFloat = out ? 0 : 1; for (i, v) in bottles where i != id { v.alpha = a }; for (_, l) in names { l.alpha = a }; for v in [head, count, chev, bar] as [UIView] { v.alpha = a } }
    // ---------- 摆上架：空位子上一个小圆点，点了放下；点一瓶就换下来 ----------
    func startPlacing(_ b: XGFlacon) { placing = b; go(b.home, animated: false); footer(); rebuild(); ghost() }
    func endPlacing() { placing = nil; place.removeFromSuperview(); footer(); rebuild() }
    private func ghost() { place.subviews.forEach { $0.removeFromSuperview() }; guard let b = placing else { return }; let ink = XGInk(night: night); if place.superview == nil { addSubview(place) }; let y = bounds.height - bar.frame.height; place.frame = CGRect(x: 0, y: y, width: bounds.width, height: 0); let v = XGBottleView(); v.frame = CGRect(x: 52 * k, y: 10 * k, width: 0, height: 0); v.show(spec(b), night: night, u: 6.2 * k, lite: true); v.shade.isHidden = true; v.isUserInteractionEnabled = false; place.addSubview(v); let l = XGLabelView(b.name.xg(XGFont.song(15 * k), ink.text, kern: 1.5 * k)); l.place(92 * k, 26 * k); place.addSubview(l) }
    private func spots() { marks.forEach { $0.removeFromSuperview() }; marks = []; guard placing != nil else { return }; let used = Set(order.map(\.1)), ink = XGInk(night: night); for i in 0..<28 where !used.contains(i) { let p = XGPlan.foot(i), b = UIButton(type: .custom); b.tag = i; b.frame = CGRect(x: (p.x - 34) * k, y: (p.y - 96) * k, width: 68 * k, height: 110 * k); let d = CALayer(); d.frame = CGRect(x: 30 * k, y: 88 * k, width: 8 * k, height: 8 * k); d.cornerRadius = 4 * k; d.borderWidth = 1; d.borderColor = ink.gold.cgColor; b.layer.addSublayer(d); b.accessibilityLabel = "空位子"; b.addTarget(self, action: #selector(drop), for: .touchUpInside); scroll.addSubview(b); marks.append(b) } }
    @objc private func drop(_ b: UIButton) { guard let p = placing else { return }; XGHap.tick(); put?(p, face, b.tag) }
}

/// 椭圆版画那种签上刻哪一味：头二十四瓶是定好的，后来的挑配方里最重的（没有配方就按香族挑一味）
@available(iOS 26.1, *)
enum XGPic { private static let known: [Int: String] = [5: "草莓", 13: "日本柚子", 16: "桂花", 19: "红橘", 23: "日本柚子", 24: "辣椒"]
    private static let by: [String: String] = ["#FFD78E": "柠檬", "#ABDDB8": "迷迭香", "#C3E6A2": "苦橙叶", "#FBB79E": "辣椒", "#FBEBC9": "桂花", "#F6B9D0": "大马士革玫瑰", "#FBB0AE": "草莓", "#F6CF9E": "刚划的火柴", "#D5DA92": "绿茶", "#ABDBEE": "海盐", "#EEC8A6": "柏木", "#B3DAC2": "橡木苔", "#F8C985": "松脂", "#C6BDE6": "烟草叶", "#F2CCC8": "白麝香", "#BCDFA4": "黄瓜", "#F5E3BE": "燕麦", "#E8B3C1": "梅酒", "#D2D7EA": "紫罗兰酮", "#B9D6F2": "秋天烧落叶", "#DBC4E6": "火车站", "#E3D3B4": "旧钥匙", "#F9CCBE": "桃子", "#F7C6DA": "牡丹"]
    static func of(_ b: XGFlacon) -> String { known[b.id] ?? by[b.tint.first?.last ?? ""] ?? "桂花" } }
