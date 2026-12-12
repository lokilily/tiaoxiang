import CoreText
import UIKit

// 调香台 · 原生版的门。
//
//   let o = TiaoXiang.Options(server: URL(string: "http://localhost:8787")!)
//   TiaoXiang.open(.shelf, options: o)        // 香水架
//   TiaoXiang.open(.bench, options: o)        // 制香台
//
// 页面盖满屏，从左边缘往右划一层一层退，退到底就关。白天夜里跟着系统。
// 后端就是仓库里的 src/core.js（examples/node-server.mjs 起一个），路由见 docs/INTEGRATION.md。
// 页面里的代码是从别的 App 搬来的，原来走 /api/xiang/*，这里的 TXBackend 把它转到 /api/tiaoxiang/*，再把回来的东西对齐成页面要的样子。

@available(iOS 26.1, *)
public enum TiaoXiang {
    public enum Page: Sendable, Equatable {
        /// 香水架
        case shelf
        /// 制香台
        case bench
        /// 直接走到某一瓶跟前
        case bottle(Int)
    }

    public struct Options: Sendable {
        /// 后端的地址，比如 http://localhost:8787
        public var server: URL
        /// 路由前缀，跟 node-server.mjs 一样就不用改
        public var path = "/api/tiaoxiang/"
        /// 每个请求都带上，鉴权用
        public var headers: [String: String] = [:]
        /// 点开一瓶，旁边两条试香纸：一条「我」，一条写这个。喷在这条上会记成 meta.on = "him"
        public var partner = "他"
        /// 瓶签上 PAR 后面那个名字
        public var signature = "TOI"
        /// 瓶签顶上那一行小字（品牌）
        public var brand = "HEIMA"
        public init(server: URL, path: String = "/api/tiaoxiang/", headers: [String: String] = [:], partner: String = "他", signature: String = "TOI", brand: String = "HEIMA") {
            self.server = server; self.path = path; self.headers = headers; self.partner = partner; self.signature = signature; self.brand = brand
        }
    }

    /// 关页时报一份帧数：kind、secs、frames、slow（超过 20ms 的帧）、gpu50、gpu95……
    @MainActor public static var onReport: (([String: Any]) -> Void)?
    /// 后端回 401 时页面会自己关掉，然后叫这个
    @MainActor public static var onUnauthorized: (() -> Void)?

    private nonisolated(unsafe) static var slide: XGSlide?
    @MainActor private static weak var page: UIViewController?

    /// 盖满屏打开。from 不传就找最上面那个页面。已经开着就不再开
    @MainActor @discardableResult
    public static func open(_ p: Page = .shelf, options: Options, from: UIViewController? = nil) -> Bool {
        if page != nil { return true }
        guard var top = from ?? UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return false }
        while let q = top.presentedViewController, !q.isBeingDismissed { top = q }
        let r = makeViewController(p, options: options), s = XGSlide()
        slide = s; r.modalPresentationStyle = .fullScreen; r.transitioningDelegate = s
        page = r; XGHap.tick(); top.present(r, animated: true)
        return true
    }

    /// 自己摆的话拿这个（要盖满屏，关的时候它会 dismiss 自己）
    @MainActor public static func makeViewController(_ p: Page = .shelf, options: Options) -> UIViewController {
        prepare(options)
        let r: XGRoom
        switch p { case .shelf: r = XGRoom(.shelf(nil)); case .bench: r = XGRoom(.bench); case .bottle(let i): r = XGRoom(.shelf(i)) }
        r.onGone = { [weak r] in r?.dismiss(animated: true) { onUnauthorized?() } }
        r.report = { o in var x = o, u = utsname(); uname(&u); x["model"] = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }; onReport?(x) }
        return r
    }

    /// 一瓶的小图：瓶子裁到边、透明底的 PNG，五百多点高。聊天卡、信箱这种地方用
    @MainActor public static func thumbnail(bottle id: Int, night: Bool = false, options: Options) async -> Data? {
        prepare(options)
        guard let d = try? await XGNet.get("bottle/\(id)"), let f = XGFlacon(d) else { return nil }
        var s = f.spec; if s.sign == .tuo { s.picName = XGPic.of(f) }; s.uses = 100
        return await XGThumb.png(s, night: night)
    }

    @MainActor static func prepare(_ o: Options) {
        TXText.partner = o.partner.isEmpty ? "他" : o.partner
        TXText.signature = o.signature
        TXText.brand = o.brand
        TXBackend.options = o
        XGNet.call = { m, p, q, b, t in try await TXBackend.call(m, p, q, b, t) }
        XGNet.data = { p in try await TXBackend.data(p) }
        XGHap.tickF = { let g = UIImpactFeedbackGenerator(style: .light); g.impactOccurred(intensity: 0.7) }
        XGHap.bumpF = { let g = UIImpactFeedbackGenerator(style: .soft); g.impactOccurred(intensity: 0.8) }
        TXFonts.register()
        XGFont.hook()
    }
}

/// 页面里要换的几个字
enum TXText {
    nonisolated(unsafe) static var partner = "他"
    nonisolated(unsafe) static var signature = "TOI"
    nonisolated(unsafe) static var brand = "HEIMA"
}

/// 字：宋体是思源屏显臻宋（合成一整份改名 XJ Song），数字和瓶签上的西文是 Fraunces，都是 SIL OFL 1.1
enum TXFonts {
    nonisolated(unsafe) private static var done = false
    static func register() {
        guard !done else { return }; done = true
        for n in ["xjsong", "fraunces"] {
            guard let u = Bundle.module.url(forResource: n, withExtension: "ttf", subdirectory: "Fonts") else { NSLog("[调香台] 包里没有字体 %@", n); continue }
            var e: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(u as CFURL, .process, &e) { NSLog("[调香台] 字体 %@ 没登记上：%@", n, "\(String(describing: e?.takeRetainedValue()))") }
        }
    }
}

/// 页面原来说的是 /api/xiang/*，这里转给 core.js 的 /api/tiaoxiang/*，回来的东西对齐成页面认的样子：
/// - 喷：{id, on} → {id, meta: {on}}；记录里的 meta.on 变回 who
/// - 身上：core 只记最后喷的那一瓶（me），按那瓶最后一下喷在谁身上分到 her / him
/// - 架子六面的名字照服务器给的；料里 by = "me" 的算自己写的
@available(iOS 26.1, *)
@MainActor enum TXBackend {
    static var options: TiaoXiang.Options?
    /// 每瓶最后一下喷在谁身上
    private static var lastOn: [Int: String] = [:]

    private static func url(_ p: String, _ q: [String: String]) -> URL? {
        guard let o = options else { return nil }
        let rest = p.hasPrefix("/api/xiang/") ? String(p.dropFirst("/api/xiang/".count)) : p
        let base = o.path.hasSuffix("/") ? o.path : o.path + "/"
        guard var c = URLComponents(url: o.server, resolvingAgainstBaseURL: false) else { return nil }
        let p0 = c.path, root = p0.hasSuffix("/") ? String(p0.dropLast()) : p0
        let full = root + (base.hasPrefix("/") ? base : "/" + base) + rest
        if let i = full.firstIndex(of: "?") { c.path = String(full[..<i]); c.percentEncodedQuery = String(full[full.index(after: i)...]) } else { c.path = full }
        if !q.isEmpty { let more = q.map { URLQueryItem(name: $0.key, value: $0.value) }; c.queryItems = (c.queryItems ?? []) + more }
        return c.url
    }

    private static func raw(_ m: String, _ u: URL, _ b: [String: Any]?, _ t: Double) async throws -> (Data, Int) {
        var r = URLRequest(url: u, timeoutInterval: t); r.httpMethod = m
        for (k, v) in options?.headers ?? [:] { r.setValue(v, forHTTPHeaderField: k) }
        if let b { r.httpBody = try JSONSerialization.data(withJSONObject: b); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        do { let (d, x) = try await URLSession.shared.data(for: r); return (d, (x as? HTTPURLResponse)?.statusCode ?? 0) } catch { throw XGErr(msg: "没连上，再试一下", code: 0) }
    }

    static func call(_ m: String, _ p: String, _ q: [String: String], _ b: [String: Any]?, _ t: Double) async throws -> [String: Any] {
        let rest = p.hasPrefix("/api/xiang/") ? String(p.dropFirst("/api/xiang/".count)) : p
        guard let u = url(p, q) else { throw XGErr(msg: "没设后端地址") }
        var body = b
        if rest == "spray", var x = body { let on = x["on"] as? String ?? "her"; x["on"] = nil; x["meta"] = ["on": on]; body = x }
        let (d, c) = try await raw(m, u, body, t)
        let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
        guard c == 200 else { throw XGErr(msg: o["error"] as? String ?? "这下没成，再试一下", code: c) }
        return shape(rest, o)
    }

    static func data(_ p: String) async throws -> Data {
        guard let u = url(p, [:]) else { throw XGErr(msg: "没设后端地址") }
        let (d, c) = try await raw("GET", u, nil, 20)
        guard c == 200 else { throw XGErr(msg: "没拿到", code: c) }
        return d
    }

    private static func shape(_ p: String, _ o: [String: Any]) -> [String: Any] {
        var o = o
        switch p {
        case "shelf":
            if let f = o["faces"] as? [String], f.count == 6 { XGShelfStore.faces = f }
            o["bottles"] = (o["bottles"] as? [[String: Any]] ?? []).map(bottle)
            o["wear"] = wear(o["wear"])
        case "state":
            return wear(o["me"])
        case "mats":
            o["mats"] = (o["mats"] as? [[String: Any]] ?? []).map { m in var m = m; if (m["by"] as? String) == "me" { m["by"] = "her" }; return m }
        case _ where p.hasPrefix("bottle/"):
            return bottle(o)
        default:
            if let b = o["bottle"] as? [String: Any] { o["bottle"] = bottle(b) }
        }
        return o
    }

    private static func bottle(_ d: [String: Any]) -> [String: Any] {
        var d = d; d["by"] = "her"
        let log = (d["log"] as? [[String: Any]] ?? []).map { e -> [String: Any] in
            var e = e; e["who"] = ((e["meta"] as? [String: Any])?["on"] as? String) == "him" ? "him" : "her"; e["by"] = "你"; return e }
        d["log"] = log
        if let i = d["id"] as? Int, let w = log.last?["who"] as? String { lastOn[i] = w }
        return d
    }

    private static func wear(_ me: Any?) -> [String: Any] {
        guard let w = me as? [String: Any], let i = w["id"] as? Int else { return ["her": [], "him": []] }
        let one: [String: Any] = ["id": i, "name": w["name"] as? String ?? "", "stage": w["stage"] as? String ?? ""]
        return lastOn[i] == "him" ? ["her": [], "him": [one]] : ["her": [one], "him": []]
    }
}

/// 开从右边推进来，关往右边滑走
@available(iOS 26.1, *)
final class XGSlide: NSObject, UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning {
    private var showing = true
    func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> UIViewControllerAnimatedTransitioning? { showing = true; return self }
    func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? { showing = false; return self }
    func transitionDuration(using c: UIViewControllerContextTransitioning?) -> TimeInterval { 0.42 }
    func animateTransition(using c: UIViewControllerContextTransitioning) {
        let box = c.containerView, w = box.bounds.width
        if showing {
            guard let to = c.view(forKey: .to), let vc = c.viewController(forKey: .to) else { c.completeTransition(false); return }
            let end = c.finalFrame(for: vc); to.frame = end.offsetBy(dx: w, dy: 0); box.addSubview(to)
            UIView.animate(springDuration: 0.42, bounce: 0) { to.frame = end } completion: { _ in c.completeTransition(!c.transitionWasCancelled) }
        } else {
            guard let from = c.view(forKey: .from) else { c.completeTransition(false); return }
            if let to = c.view(forKey: .to), let vc = c.viewController(forKey: .to) { to.frame = c.finalFrame(for: vc); if to.superview == nil { box.insertSubview(to, belowSubview: from) } }
            UIView.animate(springDuration: 0.38, bounce: 0) { from.frame = from.frame.offsetBy(dx: w, dy: 0) } completion: { _ in c.completeTransition(!c.transitionWasCancelled) }
        }
    }
}

/// 一瓶的小图：瓶子裁到边，透明底，五百多点高
@available(iOS 26.1, *)
enum XGThumb {
    static func png(_ s: XGSpec, night: Bool) async -> Data? { guard let b = await XGCabinet.shared.get(s, night: night)?.0 else { return nil }; return await Task.detached(priority: .utility) { draw(b).flatMap { UIImage(cgImage: $0).pngData() } }.value }
    static func draw(_ b: XGBottle) -> CGImage? { let a = tight(b.body), c = tight(b.cap), r = a.union(c), u = min(46, 560 / r.height), x = XGLab.ctx(Int(ceil(r.width * u)), Int(ceil(r.height * u))); x.interpolationQuality = .high; for l in [b.body, b.cap] { x.draw(l.img, in: CGRect(x: (l.r.minX - r.minX) * u, y: (l.r.minY - r.minY) * u, width: l.r.width * u, height: l.r.height * u)) }; return x.makeImage() }
    /// 真画着东西的那一圈（厘米）
    private static func tight(_ l: XGLayer) -> CGRect { let w = l.img.width / 4, h = l.img.height / 4, c = XGLab.ctx(w, h); c.draw(l.img, in: CGRect(x: 0, y: 0, width: w, height: h)); let p = c.data!.assumingMemoryBound(to: UInt8.self); var x0 = w, x1 = 0, y0 = h, y1 = 0; for y in 0..<h { for x in 0..<w where p[(y * w + x) * 4 + 3] > 10 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }; guard x1 > x0 else { return l.r }; let kx = l.r.width / CGFloat(w), ky = l.r.height / CGFloat(h); return CGRect(x: l.r.minX + CGFloat(x0) * kx, y: l.r.maxY - CGFloat(y1 + 1) * ky, width: CGFloat(x1 - x0 + 1) * kx, height: CGFloat(y1 - y0 + 1) * ky) }
}
