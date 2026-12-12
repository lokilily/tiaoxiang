import UIKit

// 香水 · 一整间：香水架和制香台两头走，别的都叠在上面。左边缘往右划退一层，退到底就关。

@available(iOS 26.1, *)
final class XGRoom: UIViewController {
    enum Start { case shelf(Int?), bench }
    let store = XGShelfStore(), mats = XGMats.shared; private let start: Start; private lazy var wall = XGWall(store); private var bench: XGBench?, detail: XGDetail?, layers: [UIView] = [], tip = UILabel(), tipN = 0, shade = UIView(), flying = false
    var onGone: (() -> Void)?, report: (([String: Any]) -> Void)?; private let t0 = CACurrentMediaTime(); private var frames: [Double] = [], meter: CADisplayLink?, lastF: CFTimeInterval = 0
    var night: Bool { traitCollection.userInterfaceStyle == .dark }; private var k: CGFloat { view.bounds.width / 440 }
    init(_ s: Start) { start = s; super.init(nibName: nil, bundle: nil); XGFont.hook() }
    required init?(coder: NSCoder) { nil }
    override var preferredStatusBarStyle: UIStatusBarStyle { night ? .lightContent : .darkContent }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    private var fromShelf: Bool { if case .shelf = start { return true }; return false }

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = XGInk(night: night).wall; store.onGone = { [weak self] in self?.onGone?() }; mats.onGone = { [weak self] in self?.onGone?() }
        wall.night = night; wall.open = { [weak self] b, v in self?.open(b, from: v) }; wall.faces = { [weak self] in self?.faces() }; wall.find = { [weak self] in self?.find() }; wall.depot = { [weak self] in self?.depot() }; wall.bench = { [weak self] in self?.toBench() }; wall.put = { [weak self] p, f, s in self?.put(p, f, s) }; wall.cancel = { [weak self] in self?.wall.endPlacing(); self?.depot() }; wall.retry = { [weak self] in self?.pull() }
        view.addSubview(wall); tip.alpha = 0; tip.textAlignment = .center; tip.isUserInteractionEnabled = false; view.addSubview(tip)
        let e = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(edge)); e.edges = .left; view.addGestureRecognizer(e)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (v: XGRoom, _: UITraitCollection) in v.recolor() }
        if fromShelf { store.loadCache(); if let f = first() { wall.go(f, animated: false) }; pull() } else { wall.isHidden = true; toBench(animated: false); Task { await store.load() } }
    }
    /// 打开先看哪一面：最近喷过的那瓶在哪就在哪，不然「我调的」
    private func first() -> Int? { if let r = store.recent.first, r.face >= 0 { return r.face }; return [1, 0, 2, 3, 4, 5].first { !store.on($0).isEmpty } }
    private func pull() { let was = store.loaded; Task { await store.load(); if !was, let f = first() { wall.go(f, animated: false) }; wall.rebuild(); if case .shelf(let id?) = start, let b = store.one(id), detail == nil { if b.face >= 0 { wall.go(b.face, animated: false); wall.reveal(id) }; open(b, from: b.face >= 0 ? wall.bottle(id) : nil) } } }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); let b = view.bounds; for v in [wall, bench, detail] as [UIView?] { if let v { place(v) } }; for v in layers { place(v) }; tip.frame = CGRect(x: 30, y: b.height - 130 * k, width: b.width - 60, height: 40) }
    private func place(_ v: UIView) { let b = view.bounds; if let c = v as? XGCard { let t = c.top * k; c.bounds = CGRect(x: 0, y: 0, width: b.width, height: b.height - t); c.center = CGPoint(x: b.midX, y: t + (b.height - t) / 2) } else { v.bounds = CGRect(origin: .zero, size: b.size); v.center = CGPoint(x: b.midX, y: b.midY) } }
    private func recolor() { setNeedsStatusBarAppearanceUpdate(); view.backgroundColor = XGInk(night: night).wall; wall.recolor(night); bench?.recolor(night); detail?.recolor(night); for v in layers { (v as? XGSheet)?.recolor(night); (v as? XGCard)?.recolor(night); (v as? XGSmellPage)?.recolor(night) } }
    func toast(_ s: String) { tipN += 1; let n = tipN; tip.attributedText = s.xg(XGFont.song(13.5 * k), XGInk(night: night).text, kern: 1.2 * k, al: .center); view.bringSubviewToFront(tip); UIView.animate(withDuration: 0.2) { self.tip.alpha = 1 }; DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) { if n == self.tipN { UIView.animate(withDuration: 0.35) { self.tip.alpha = 0 } } } }

    // ---------- 一层一层 ----------
    private func push(_ v: UIView, up: Bool) { layers.append(v); view.addSubview(v); place(v); v.layoutIfNeeded(); if up { v.transform = CGAffineTransform(translationX: 0, y: v.bounds.height + 30); UIView.animate(springDuration: 0.46, bounce: 0.04, options: [.allowUserInteraction]) { v.transform = .identity } } else { v.alpha = 0; UIView.animate(withDuration: 0.26, delay: 0, options: [.allowUserInteraction]) { v.alpha = 1 } } }
    private func pop(_ v: UIView? = nil, animated: Bool = true, _ then: (() -> Void)? = nil) { guard let x = v ?? layers.last, let i = layers.firstIndex(where: { $0 === x }) else { then?(); return }; layers.remove(at: i); x.endEditing(true); x.isUserInteractionEnabled = false; let end = { x.removeFromSuperview(); self.settle(); then?() }; guard animated else { end(); return }; if x is XGCard, !(x is XGFamilies) { UIView.animate(springDuration: 0.38, bounce: 0, options: [.beginFromCurrentState]) { x.transform = CGAffineTransform(translationX: 0, y: x.bounds.height + 30) } completion: { _ in end() } } else { UIView.animate(withDuration: 0.24) { x.alpha = 0 } completion: { _ in end() } } }
    @objc private func edge(_ g: UIScreenEdgePanGestureRecognizer) { guard g.state == .ended, g.translation(in: view).x > 60 || g.velocity(in: view).x > 400 else { return }; XGHap.tick(); back() }
    func back() {
        if flying { return }; if !layers.isEmpty { pop(); return }; if let d = detail { shut(d); return }; if wall.placing != nil { wall.endPlacing(); return }
        if let b = bench, b.superview != nil { if fromShelf { leaveBench() } else { dismiss(animated: true) } } else { dismiss(animated: true) } }

    // ---------- 香水架 ----------
    private func faces() { let v = XGFaces(store, night: night); v.cur = wall.face; v.pick = { [weak self] f in self?.wall.go(f, animated: false); self?.pop() }; push(v, up: false) }
    private func find() { let v = XGFind(store, night: night); v.close = { [weak self] in self?.pop() }; v.pick = { [weak self, weak v] b in guard let self else { return }; if b.face >= 0 { self.wall.go(b.face, animated: false); self.wall.reveal(b.id) }; self.open(b, from: nil, over: v) }; push(v, up: false) }
    private func depot() { let v = XGDepot(store, night: night); v.close = { [weak self] in self?.pop() }; v.pick = { [weak self, weak v] b in self?.open(b, from: nil, over: v) }; push(v, up: false) }
    private func open(_ b: XGFlacon, from v: XGBottleView?, over: UIView? = nil) {
        guard detail == nil, !flying else { return }; let d = XGDetail(store, b, night: night); detail = d; d.close = { [weak self, weak d] in if let d { self?.shut(d) } }; d.toast = { [weak self] in self?.toast($0) }; d.stow = { [weak self, weak d] in if let d { self?.stow(d) } }; d.changed = { [weak self] in self?.wall.rebuild() }; view.addSubview(d); d.frame = view.bounds; d.layoutIfNeeded(); d.refresh()
        guard let v, let s = v.spec else { d.alpha = 0; d.bottle.transform = CGAffineTransform(translationX: 0, y: 8 * k).scaledBy(x: 0.97, y: 0.97); UIView.animate(springDuration: 0.42, bounce: 0) { d.alpha = 1; d.bottle.transform = .identity } completion: { _ in if let over { self.pop(over, animated: false) } }; return }
        flying = true; d.fade(true); d.bottle.isHidden = true; let f = XGBottleView(), U = XGDetail.u * k; f.frame = d.bottle.frame; f.show(s, night: night, u: U, fade: false); f.shade.alpha = night ? 0 : 1; view.addSubview(f); let p = view.convert(v.frame.origin, from: v.superview), z = v.u / U; f.transform = CGAffineTransform(translationX: p.x - f.frame.minX, y: p.y - f.frame.minY).scaledBy(x: z, y: z); v.isHidden = true
        UIView.animate(withDuration: 0.22) { self.wall.fadeRest(true, except: b.id) }; UIView.animate(withDuration: 0.34, delay: 0.16, options: [.curveEaseOut]) { d.fade(false) }; UIView.animate(springDuration: 0.56, bounce: 0.08) { f.transform = .identity; if f.b != nil { f.flip = true; f.lay() } } completion: { _ in d.bottle.isHidden = false; f.removeFromSuperview(); self.flying = false } }
    /// 放回去：瓶子回到它那块板上
    private func shut(_ d: XGDetail, to: CGPoint? = nil) {
        guard detail === d, !flying else { return }; d.leave(); frames += d.perf; detail = nil; wall.rebuild(); let v = wall.bottle(d.id), home = v != nil && !d.stored && !layers.contains(where: { $0 is XGSheet })
        guard home || to != nil, let s = d.bottle.spec else { v?.isHidden = false; wall.fadeRest(false, except: -1); UIView.animate(withDuration: 0.26) { d.alpha = 0 } completion: { _ in d.removeFromSuperview() }; return }
        flying = true; let f = XGBottleView(), U = XGDetail.u * k; f.flip = true; f.frame = d.bottle.frame.offsetBy(dx: 0, dy: -d.offset); f.show(s, night: night, u: U, fade: false); f.shade.alpha = night ? 0 : 1; view.addSubview(f); d.bottle.isHidden = true; if to == nil { wall.reveal(d.id) }; let p = to ?? view.convert(v!.frame.origin, from: v!.superview), z = to != nil ? 0.16 : v!.u / U; wall.fadeRest(true, except: -1); v?.isHidden = to == nil
        UIView.animate(withDuration: 0.20) { d.fade(true) }; UIView.animate(withDuration: 0.34, delay: 0.14) { self.wall.fadeRest(false, except: -1) }; UIView.animate(springDuration: 0.50, bounce: to == nil ? 0.06 : 0) { f.flip = false; f.lay(); f.transform = CGAffineTransform(translationX: p.x - f.frame.minX, y: p.y - f.frame.minY).scaledBy(x: z, y: z); if to != nil { f.alpha = 0 } } completion: { _ in v?.isHidden = false; f.removeFromSuperview(); d.removeFromSuperview(); self.flying = false } }
    private func stow(_ d: XGDetail) { guard let b = store.one(d.id) else { return }; if d.stored { shut(d); for v in layers where v is XGSheet { pop(v, animated: false) }; wall.startPlacing(b); return }; Task { do { try await store.move(b.id, face: -1, slot: -1); shut(d, to: CGPoint(x: 226 * k, y: view.bounds.height - 22 * k)); toast("收进库房了") } catch { toast((error as? XGErr)?.msg ?? "这下没成，再试一下") } } }
    private func put(_ p: XGFlacon, _ f: Int, _ s: Int) { let old = store.on(f).first { $0.slot == s }; Task { do { try await store.move(p.id, face: f, slot: s); wall.endPlacing(); wall.reveal(p.id); XGHap.bump(); toast(old.map { "《\($0.name)》收进库房了" } ?? "摆好了") } catch { toast((error as? XGErr)?.msg ?? "这下没成，再试一下") } } }

    // ---------- 制香台 ----------
    private func toBench(animated: Bool = true) { let b = bench ?? { let b = XGBench(mats, night: night); bench = b; b.openMat = { [weak self] m in self?.mat(m) }; b.index = { [weak self] t in self?.index(t) }; b.write = { [weak self] in self?.write() }; b.smell = { [weak self] in self?.smell() }; b.families = { [weak self] in self?.families() }; b.retry = { [weak self] in self?.stock() }; return b }(); if b.night != night { b.recolor(night) }; view.insertSubview(b, belowSubview: tip); place(b); b.wake(); if mats.all.isEmpty { stock() } else { b.reload(keep: true); stock() }; guard animated else { return }; b.transform = CGAffineTransform(translationX: view.bounds.width, y: 0); UIView.animate(springDuration: 0.44, bounce: 0) { b.transform = .identity; self.wall.transform = CGAffineTransform(translationX: -self.view.bounds.width * 0.22, y: 0) } }
    private func stock() { let n = mats.all.count + mats.own.count; Task { await mats.load(); if mats.all.count + mats.own.count != n || mats.failed != nil { bench?.reload(keep: true) } else { bench?.refresh() } } }
    private func leaveBench(_ then: (() -> Void)? = nil) { guard let b = bench else { return }; b.rest(); settle(); UIView.animate(springDuration: 0.42, bounce: 0) { b.transform = CGAffineTransform(translationX: self.view.bounds.width, y: 0); self.wall.transform = .identity } completion: { _ in b.removeFromSuperview(); b.transform = .identity; then?() } }
    private func mat(_ m: XGMat) { guard let b = bench else { return }; if let t = layers.last as? XGMatCard, t.mat.name == m.name { return }; let v = XGMatCard(b, mats.by[m.name] ?? m); v.close = { [weak self, weak v] in self?.pop(v) }; v.toast = { [weak self] in self?.toast($0) }; push(v, up: true); front() }
    private func index(_ t: Int) { guard let b = bench else { return }; let v = XGIndex(b, tab: t); v.close = { [weak self, weak v] in self?.pop(v) }; v.openMat = { [weak self] m in self?.mat(m) }; v.smell = { [weak self, weak v] in self?.pop(v) { self?.smell() } }; push(v, up: true); front() }
    private func write() { guard let b = bench else { return }; let v = XGWrite(b); v.close = { [weak self, weak v] in self?.pop(v) }; v.saved = { [weak self, weak v] n in guard let self else { return }; self.bench?.reload(keep: true); self.pop(v) { self.bench?.turn(toMat: n); if let m = self.mats.by[n] { DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { self.mat(m) } } } }; push(v, up: true); front() }
    private func families() { guard let b = bench else { return }; let v = XGFamilies(b); v.close = { [weak self, weak v] in self?.pop(v) }; v.pick = { [weak self, weak v] f in self?.pop(v); self?.bench?.turn(to: f) }; push(v, up: false) }
    private func smell() { guard let b = bench, mats.total > 0 else { return }; let v = XGSmellPage(b); v.close = { [weak self, weak v] in self?.pop(v) }; v.bottle = { [weak self] s in self?.seal(s) }; push(v, up: false) }
    private func seal(_ s: XGSmell) { let v = XGSeal(store, s, night: night); v.close = { [weak self, weak v] in self?.pop(v) }; v.toast = { [weak self] in self?.toast($0) }; v.done = { [weak self] id in guard let self else { return }; self.mats.clear(); self.bench?.refresh(); self.bench?.cup(animated: false); let b = self.store.one(id); self.wall.isHidden = false; self.wall.transform = .identity; if let b, b.face >= 0 { self.wall.go(b.face, animated: false); self.wall.rebuild(); self.wall.reveal(id) }; self.bench?.rest(); self.bench?.removeFromSuperview(); for l in self.layers { if l === v { self.pop(l) } else { self.pop(l, animated: false) } }; self.sealed = true; self.toast(b.map { $0.face >= 0 ? "封好了，放在「\(XGShelfStore.faces[$0.face])」" : "这一面摆满了，先放进库房" } ?? "封好了") }; push(v, up: false) }
    private var sealed = false
    /// 卡都收了，滴管放回石台上
    private func settle() { guard let b = bench, let p = b.pip, p.superview !== b, !layers.contains(where: { $0 is XGCard }) else { return }; b.addSubview(p); p.frame = b.bounds }
    /// 滴管要飞在卡的上面
    private func front() { guard let p = bench?.pip, let c = layers.last as? XGCard else { return }; p.removeFromSuperview(); view.insertSubview(p, aboveSubview: c); p.frame = view.bounds }

    // ---------- 帧数：关的时候报一份 ----------
    private func collect() { if let b = bench { frames += b.beaker?.gpuMs ?? [] } }
    private var slow = 0, all = 0
    @objc private func beat(_ l: CADisplayLink) { if lastF > 0 { let d = (l.timestamp - lastF) * 1000; all += 1; if d > 20 { slow += 1 } }; lastF = l.timestamp }
    override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); lastF = 0; let m = CADisplayLink(target: self, selector: #selector(beat)); m.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); m.add(to: .main, forMode: .common); meter = m; DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in self?.meter?.invalidate(); self?.meter = nil } }
    override func viewDidDisappear(_ a: Bool) { super.viewDidDisappear(a); meter?.invalidate(); meter = nil; bench?.rest(); detail?.leave(); guard isBeingDismissed || presentingViewController == nil else { return }; collect(); let v = frames.sorted(); report?(["kind": "xiang", "secs": Int(CACurrentMediaTime() - t0), "frames": all, "slow": slow, "gpu50": v.isEmpty ? 0 : v[v.count / 2], "gpu95": v.isEmpty ? 0 : v[v.count * 95 / 100]]); XGArt.shared.forget(); XGCabinet.shared.forget(); XGDish.shared.forget() }
    override func didReceiveMemoryWarning() { super.didReceiveMemoryWarning(); XGArt.shared.forget(); XGCabinet.shared.forget() }
}
