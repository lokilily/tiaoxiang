import SwiftUI
import UIKit

// 点开一瓶：瓶子站在一块短板上，字直接写在墙上。按塞子 = 喷自己；旁边两条试香纸，点「我」喷自己，点另一条喷另一个人（默认写「他」，TiaoXiang.Options.partner 改）。
// 一百格 = 墙上一百个小坑，喷过的填一滴酒：实心是喷自己，空心是喷另一个人。

@available(iOS 26.1, *)
final class XGDetail: UIView, UIScrollViewDelegate {
    private let store: XGShelfStore, scroll = UIScrollView(), plate = UIImageView(), words = UIView(), dots = XGDots(), say = UILabel(), sayTop = XGLabelView(); let bottle = XGBottleView(); private var spray: XGSprayView?, data: XGFlacon, busy = false, poll: Timer?, laid: CGFloat = 0, sel = -1
    private let bBack = XGTap(), bStow = XGTap(), mine = UIButton(type: .custom), his = UIButton(type: .custom), press = UIButton(type: .custom), big = XGLabelView(), of100 = XGLabelView(), state = XGLabelView(), onBody = UIView()
    var night = false, stored = false; var close: (() -> Void)?, stow: (() -> Void)?, toast: ((String) -> Void)?, changed: (() -> Void)?; private var k: CGFloat { bounds.width / 440 }
    static let foot = CGPoint(x: 220, y: 372), u: CGFloat = 22.8
    init(_ s: XGShelfStore, _ b: XGFlacon, night n: Bool) { store = s; data = b; night = n; stored = b.face < 0; super.init(frame: .zero); addSubview(scroll); scroll.delegate = self; scroll.showsVerticalScrollIndicator = false; scroll.contentInsetAdjustmentBehavior = .never; scroll.alwaysBounceVertical = true
        scroll.addSubview(plate); scroll.addSubview(words); scroll.addSubview(bottle); bottle.flip = true; bottle.shade.alpha = n ? 0 : 1; bottle.isUserInteractionEnabled = false
        for v in [press, mine, his] { scroll.addSubview(v); v.addTarget(self, action: #selector(hit), for: .touchUpInside) }; press.accessibilityLabel = "按一下，喷自己"; mine.accessibilityLabel = "我"; his.accessibilityLabel = TXText.partner
        for v in [bBack, bStow, big, of100, state, onBody, dots, say, sayTop] as [UIView] { words.addSubview(v) }; say.numberOfLines = 0; bBack.go = { [weak self] in self?.close?() }; bStow.go = { [weak self] in self?.stow?() }; dots.pick = { [weak self] i in self?.sel = i; self?.write() }
        Task { if let g = await XGSprayGPU.ready() { let v = XGSprayView(g); v.night = self.night; self.spray = v; self.scroll.insertSubview(v, aboveSubview: self.bottle); v.alpha = 0; self.laid = 0; self.setNeedsLayout(); self.layoutIfNeeded(); v.onPress = { [weak self] p in self?.bottle.press(CGFloat(p)) }; UIView.animate(withDuration: 0.3, delay: 0.15) { v.alpha = self.canSpray ? 1 : 0 } } } }
    required init?(coder: NSCoder) { nil }
    var id: Int { data.id }
    /// 还能不能喷：用完了就没有纸
    private var canSpray: Bool { !data.gone }
    override func layoutSubviews() { super.layoutSubviews(); guard bounds.width > 1, laid != bounds.width else { return }; laid = bounds.width; scroll.frame = bounds; let ink = XGInk(night: night); backgroundColor = ink.wall; plate.image = XGArt.image("plate_\(night ? "n" : "d")"); plate.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 700 * k)
        bottle.frame = CGRect(x: (Self.foot.x + nudge) * k, y: (Self.foot.y + 2) * k, width: 0, height: 0); var s = data.spec; if s.sign == .tuo { s.picName = XGPic.of(data) }; bottle.show(s, night: night, u: Self.u * k, fade: false); spray?.frame = CGRect(x: 0, y: 0, width: bounds.width, height: XGSprayView.HP * k); spray?.wet = wetNow
        mine.frame = CGRect(x: 280 * k, y: 240 * k, width: 32 * k, height: 136 * k); his.frame = CGRect(x: 312 * k, y: 246 * k, width: 40 * k, height: 130 * k); write() }
    private var nudge: CGFloat { XGPlan.nudge(data.spec) * Self.u }
    /// 身上还有这瓶：纸上就还湿着，走到后面慢慢干
    private var wetNow: (Float, Float) { func f(_ l: [XGWear]) -> Float { guard let w = l.first(where: { $0.id == data.id }) else { return 0 }; return w.stage == "前调" ? 0.72 : w.stage == "中调" ? 0.46 : 0.26 }; return (f(store.her), f(store.him)) }
    func recolor(_ n: Bool) { guard n != night else { return }; night = n; bottle.shade.alpha = n ? 0 : 1; spray?.night = n; laid = 0; setNeedsLayout(); layoutIfNeeded() }
    func refresh() { Task { await store.refresh(data.id); if let b = store.one(data.id) { data = b; write(); if !(spray?.busy ?? false) { spray?.wet = wetNow } } }; poll?.invalidate(); poll = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in MainActor.assumeIsolated { guard let self, self.window != nil, self.data.waiting else { return }; Task { await self.store.refresh(self.data.id); if let b = self.store.one(self.data.id), b != self.data { self.data = b; self.write() } } } } }
    func leave() { poll?.invalidate(); poll = nil; spray?.stop() }
    var perf: [Double] { spray?.gpuMs ?? [] }
    /// 字先淡出去，瓶子留着给外头接
    func fade(_ out: Bool) { let a: CGFloat = out ? 0 : 1; words.alpha = a; plate.alpha = a; spray?.alpha = out || !canSpray ? 0 : 1; backgroundColor = out ? .clear : XGInk(night: night).wall }
    var offset: CGFloat { scroll.contentOffset.y }

    // ---------- 墙上的字 ----------
    private var paras: [UILabel] = []
    private func write() {
        guard laid > 0 else { return }; let ink = XGInk(night: night), k = k, f = XGFont.song; paras.forEach { $0.removeFromSuperview() }; paras = []
        func line(_ t: String, _ z: CGFloat, _ x: CGFloat, _ y: CGFloat, _ c: UIColor, _ kern: CGFloat, ax: CGFloat = 0) { let l = XGLabelView(t.xg(f(z * k), c, kern: kern * z * k)); l.place(x * k, y * k, ax); words.addSubview(l); paras.append(l) }
        func para(_ t: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ z: CGFloat, _ lh: CGFloat) -> CGFloat { let l = UILabel(); l.numberOfLines = 0; l.attributedText = t.xg(f(z * k), ink.text, kern: 0.05 * z * k, line: lh * k); let h = ceil(l.sizeThatFits(CGSize(width: w * k, height: 9999)).height); l.frame = CGRect(x: x * k, y: (y - lh / 2) * k, width: w * k, height: h); words.addSubview(l); paras.append(l); return y + h / k }
        let long = data.name.count > 7; line(data.name, long ? 22 : 26, 24, 434, ink.text, long ? 0.08 : 0.16); line(data.from, 12.5, 24, 464, ink.soft, 0.1); bBack.set((stored ? "放回库房" : "放回去").xg(f(13.5 * k), ink.text, kern: 1.6 * k)); bBack.place(416 * k, 434 * k, 1); bStow.set((stored ? "摆上架" : "收进库房").xg(f(13.5 * k), ink.text, kern: 1.6 * k)); bStow.place(416 * k, 464 * k, 1)
        onBody.subviews.forEach { $0.removeFromSuperview() }; let wh = store.her.first { $0.id == data.id }, wm = store.him.first { $0.id == data.id }; let L = [wh.map { "在你身上 · " + $0.stage }, wm.map { "在" + TXText.partner + "身上 · " + $0.stage }].compactMap { $0 }; if !L.isEmpty { let d = UIView(frame: CGRect(x: 24.6 * k, y: 486.6 * k, width: 6.8 * k, height: 6.8 * k)); d.layer.cornerRadius = 3.4 * k; d.backgroundColor = drop; onBody.addSubview(d); let l = XGLabelView(L.joined(separator: "，").xg(f(12.5 * k), ink.text, kern: 1.25 * k)); l.place(38 * k, 490 * k); onBody.addSubview(l) }
        let dy: CGFloat = L.isEmpty ? 0 : 12; big.attributedText = "\(data.uses)".xg(XGFont.num(42 * k, 360), ink.text); big.place(24 * k, (530 + dy) * k); of100.attributedText = "/ 100".xg(XGFont.num(13 * k), ink.soft); of100.place(big.frame.maxX + 6 * k, (538 + dy) * k)
        state.attributedText = (data.gone ? "用完了" : data.waiting ? TXText.partner + "还没写" : "").xg(f(13.5 * k), ink.soft, kern: 1.9 * k); state.place(416 * k, (530 + dy) * k, 1)
        var y: CGFloat = 602 + dy; line("闻到的", 11.5, 24, y, ink.soft, 0.28); y += 30; let can = data.mine ? 3 : data.reach
        for (i, h) in ["前调", "中调", "尾调"].enumerated() { let t = i < data.notes.count ? data.notes[i] ?? "" : ""; if i < can, t.isEmpty { continue }; line(h, 12.5, 24, y, ink.soft, 0.1); if i >= can { let v = UIView(frame: CGRect(x: 66 * k, y: y * k, width: 124 * k, height: 0.7)); v.backgroundColor = ink.soft.withAlphaComponent(0.5); let l = UILabel(frame: v.frame); l.accessibilityLabel = "还没闻到"; l.addSubview(v); v.frame.origin = .zero; words.addSubview(l); paras.append(l); y += 30 } else { y = para(t, 66, y, 350, 14, 23) + 7 } }
        if !data.review.isEmpty { y += 22; line("香评", 11.5, 24, y, ink.soft, 0.28); y += 30; y = para(data.review, 24, y, 392, 14, 25) }
        y += 26; line("喷过的", 11.5, 24, y, ink.soft, 0.28); y += 30; if sel < 0 || sel >= data.log.count { sel = data.log.count - 1 }
        if sel >= 0 { let e = data.log[sel]; line(e.when, 12, 24, y, ink.soft, 0.08); line(e.phrase, 12, 24 + CGFloat(e.when.count) * 12.96 + 14, y, ink.soft, 0.08); y += 25; if e.text.isEmpty { line(e.wait ? TXText.partner + "还没写" : "这一下没写", 14, 24, y, ink.soft, 0.05); y += 24 } else { y = para(e.text, 24, y, 392, 14, 24) } } else { line("还没喷过", 14, 24, y, ink.soft, 0.05); y += 24 }
        y += 4; dots.frame = CGRect(x: 22 * k, y: y * k, width: 396 * k, height: 255 * k); dots.set(data.log.map { $0.who == "him" }, wait: data.waiting, sel: sel, tint: data.spec.juice, night: night); y += 255
        words.frame = CGRect(x: 0, y: 0, width: bounds.width, height: (y + 60) * k); scroll.contentSize = CGSize(width: bounds.width, height: max(bounds.height + 1, (y + 70) * k))
        for v in [press, mine, his] { v.isUserInteractionEnabled = canSpray }; let c = bottle.capBox; press.frame = c.insetBy(dx: -8, dy: -6).offsetBy(dx: bottle.frame.minX, dy: bottle.frame.minY); if press.frame.width < 60 { press.frame = press.frame.insetBy(dx: -16, dy: 0) }
    }
    private var drop: UIColor { let j = data.spec.juice * 5.5; return UIColor(red: CGFloat(exp(-j.x)), green: CGFloat(exp(-j.y)), blue: CGFloat(exp(-j.z)), alpha: 1) }

    // ---------- 喷 ----------
    @objc private func hit(_ b: UIButton) { go(him: b === his) }
    func go(him h: Bool) {
        guard canSpray, !busy, !(spray?.busy ?? false) else { return }; if data.waiting { toast?("上一下" + TXText.partner + "还没写完"); return }; busy = true; if scroll.contentOffset.y > 60 { scroll.setContentOffset(.zero, animated: true) }
        XGHap.tick(); spray?.wet = wetNow; spray?.spray(h ? 1 : 0, nozzle: SIMD2(bottle.nozzle.x * 1.14 + Float(nudge) / 20, bottle.nozzle.y * 1.14), left: false); DispatchQueue.main.asyncAfter(deadline: .now() + 0.58) { XGHap.bump() }
        let t0 = Date(); Task { defer { self.busy = false }; do { try await self.store.spray(self.data.id, him: h); let wait = max(0, 0.95 - Date().timeIntervalSince(t0)); try? await Task.sleep(nanoseconds: UInt64(wait * 1e9)); if let b = self.store.one(self.data.id) { self.data = b; self.sel = -1; UIView.transition(with: self.words, duration: 0.3, options: [.transitionCrossDissolve, .allowUserInteraction]) { self.write() }; self.relevel() }; self.changed?() } catch { self.toast?((error as? XGErr)?.msg ?? "没连上，再试一下") } } }
    /// 酒面跟着落一点
    private func relevel() { var s = data.spec; if s.sign == .tuo { s.picName = XGPic.of(data) }; bottle.show(s, night: night, u: Self.u * k); if data.gone { UIView.animate(withDuration: 0.5, delay: 2.4) { self.spray?.alpha = 0 } } }
}

/// 一百个小坑
@available(iOS 26.1, *)
final class XGDots: UIView {
    var pick: ((Int) -> Void)?; private var n = 0, him: [Bool] = [], wait = false, sel = -1, tint = SIMD3<Float>(), night = false; private let ring = CAShapeLayer(), glow = CAShapeLayer()
    override init(frame: CGRect) { super.init(frame: frame); isOpaque = false; backgroundColor = .clear; contentMode = .redraw; layer.addSublayer(ring); layer.addSublayer(glow); ring.fillColor = nil; glow.fillColor = nil; addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap))) }
    required init?(coder: NSCoder) { nil }
    func set(_ h: [Bool], wait w: Bool, sel s: Int, tint t: SIMD3<Float>, night g: Bool) { him = h; n = h.count; wait = w; sel = s; tint = t; night = g; setNeedsDisplay(); mark() }
    private func at(_ i: Int) -> CGPoint { let sx = bounds.width / 396; return CGPoint(x: (20 + CGFloat(i % 10) * 39.5) * sx, y: (16 + CGFloat(i / 10) * 25.5) * sx) }
    private func mark() { let sx = bounds.width / 396, c = XGInk(night: night).gold.cgColor; CATransaction.begin(); CATransaction.setDisableActions(true); ring.strokeColor = c; ring.lineWidth = 0.9; ring.path = sel >= 0 && sel < 100 ? UIBezierPath(arcCenter: at(sel), radius: 8.6 * sx, startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath : nil; glow.path = nil; glow.removeAllAnimations(); if wait, n > 0, n <= 100 { glow.path = UIBezierPath(arcCenter: at(n - 1), radius: 6.6 * sx, startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath; glow.strokeColor = c; glow.lineWidth = 1.2; let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 0.1; a.toValue = 0.8; a.duration = 1.3; a.autoreverses = true; a.repeatCount = .infinity; glow.add(a, forKey: "w") }; CATransaction.commit() }
    override func draw(_ r: CGRect) { guard let c = UIGraphicsGetCurrentContext() else { return }; let sx = bounds.width / 396, R = 5.1 * sx, j = tint * (night ? 4.6 : 5.6), col = UIColor(red: CGFloat(exp(-j.x)) * (night ? 0.82 : 0.95), green: CGFloat(exp(-j.y)) * (night ? 0.80 : 0.94), blue: CGFloat(exp(-j.z)) * (night ? 0.76 : 0.92), alpha: 1)
        for i in 0..<100 { let p = at(i), b = CGRect(x: p.x - R, y: p.y - R, width: R * 2, height: R * 2)
            if i < n { let full = !(i < him.count && him[i]); c.saveGState(); if !night { c.setShadow(offset: CGSize(width: 1.1 * sx, height: 1.1 * sx), blur: 2 * sx, color: col.withAlphaComponent(0.5).cgColor) }; if full { c.setFillColor(col.cgColor); c.fillEllipse(in: b); c.restoreGState(); c.saveGState(); c.addEllipse(in: b); c.clip(); let g = CGGradient(colorsSpace: nil, colors: [UIColor(white: 1, alpha: 0.42).cgColor, UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 0, alpha: night ? 0.16 : 0.10).cgColor] as CFArray, locations: [0, 0.5, 1])!; c.drawRadialGradient(g, startCenter: CGPoint(x: p.x - R * 0.3, y: p.y - R * 0.35), startRadius: 0, endCenter: p, endRadius: R * 1.05, options: []); c.restoreGState() } else { c.setStrokeColor(col.withAlphaComponent(0.85).cgColor); c.setLineWidth(2.2 * sx); c.strokeEllipse(in: b.insetBy(dx: 1.1 * sx, dy: 1.1 * sx)); c.restoreGState() } }
            else { c.saveGState(); c.addEllipse(in: b); c.clip(); let g = night ? CGGradient(colorsSpace: nil, colors: [UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 0.02).cgColor, UIColor(white: 0.85, alpha: 0.46).cgColor] as CFArray, locations: [0, 0.72, 1])! : CGGradient(colorsSpace: nil, colors: [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.035).cgColor, UIColor(white: 0, alpha: 0.11).cgColor] as CFArray, locations: [0, 0.7, 1])!; let o = CGPoint(x: p.x + R * 0.38, y: p.y + R * 0.38); c.drawRadialGradient(g, startCenter: o, startRadius: 0, endCenter: o, endRadius: R * 1.5, options: [.drawsAfterEndLocation]); c.restoreGState() } } }
    @objc private func tap(_ g: UITapGestureRecognizer) { let q = g.location(in: self); var best = -1, d = CGFloat(400); for i in 0..<min(n, 100) { let p = at(i), e = (p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y); if e < d { d = e; best = i } }; if best >= 0 { XGHap.tick(); pick?(best) } }
}
