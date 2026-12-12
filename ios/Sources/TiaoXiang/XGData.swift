import Foundation
import simd

// 香水 · 数据：瓶子、料、配方、身上。接口是 /api/xiang/*，TiaoXiang.swift 里的 TXBackend 把它转到仓库自己的 /api/tiaoxiang/*。

@available(iOS 26.1, *)
struct XGErr: LocalizedError { var msg: String; var code = 0; var errorDescription: String? { msg } }
/// 取数从外头接进来（App 里走网页那份登录；出样用编的数据）
@available(iOS 26.1, *)
@MainActor enum XGNet {
    static var call: (_ method: String, _ path: String, _ query: [String: String], _ body: [String: Any]?, _ timeout: Double) async throws -> [String: Any] = { _, _, _, _, _ in throw XGErr(msg: "没连上，再试一下") }
    static var data: (_ path: String) async throws -> Data = { _ in throw XGErr(msg: "没连上") }
    static func get(_ p: String, _ q: [String: String] = [:]) async throws -> [String: Any] { try await call("GET", "/api/xiang/" + p, q, nil, 20) }
    static func post(_ p: String, _ b: [String: Any], timeout: Double = 20) async throws -> [String: Any] { try await call("POST", "/api/xiang/" + p, [:], b, timeout) }
}

@available(iOS 26.1, *)
struct XGLogLine: Identifiable, Equatable { var id: Int, at: String, who: String, by: String, text: String, wait: Bool
    var phrase: String { who == "her" ? "喷在自己身上" : "喷在" + TXText.partner + "身上" }
    /// 12-07 08:12 → 十二月七日 上午八点
    var when: String { XGText.when(at) } }

@available(iOS 26.1, *)
struct XGFlacon: Identifiable, Equatable {
    var id: Int, name: String, src: String, by: String, date: String, year: String, uses: Int, notes: [String?], reach: Int, review: String, face: Int, slot: Int, log: [XGLogLine], shape: String, capKind: String, tone: String, accent: String, labK: String, tint: [[String]]
    init?(_ d: [String: Any]) { guard let i = d["id"] as? Int, let n = d["name"] as? String else { return nil }; id = i; name = n; src = d["src"] as? String ?? ""; by = d["by"] as? String ?? "him"; date = d["date"] as? String ?? ""; year = d["y"] as? String ?? ""; uses = d["uses"] as? Int ?? 100; notes = (d["n"] as? [Any?] ?? []).map { $0 as? String }; reach = d["reach"] as? Int ?? 3; review = d["rv"] as? String ?? ""; face = d["face"] as? Int ?? -1; slot = d["slot"] as? Int ?? -1
        let s = d["spec"] as? [String: Any] ?? [:]; shape = s["shape"] as? String ?? "flask"; capKind = s["capKind"] as? String ?? "ball"; tone = s["cap"] as? String ?? "clear"; accent = s["accent"] as? String ?? "gold"; labK = s["labK"] as? String ?? "pharm"; tint = s["tint"] as? [[String]] ?? []
        log = (d["log"] as? [[String: Any]] ?? []).map { XGLogLine(id: $0["id"] as? Int ?? 0, at: $0["at"] as? String ?? "", who: $0["who"] as? String ?? "her", by: $0["by"] as? String ?? "他", text: $0["t"] as? String ?? "", wait: ($0["st"] as? String) == "wait") } }
    var waiting: Bool { log.last?.wait ?? false }
    var gone: Bool { uses <= 0 }
    var mine: Bool { by == "her" }
    /// 该放哪一面
    var home: Int { gone ? 5 : src.contains("带回来") ? 3 : src.contains("送") ? 2 : src.contains("调") ? 1 : 0 }
    /// 他送你的 · 十一月十四
    var from: String { src + " · " + XGText.day(date) }
    var spec: XGSpec { let k = XGLook.known[id], s = XGSpec(body: XGParts.body[shape] == nil ? "flask" : shape, cap: XGParts.cap[capKind] == nil ? "ball" : capKind, tone: k?.2 ?? tone, acc: accent, sign: k?.0 ?? XGSign(old: labK), name: name, who: TXText.signature, day: XGText.french(date), juice: k?.1 ?? XGLook.juice(tint), uses: uses); return s }
}

@available(iOS 26.1, *)
struct XGWear: Equatable { var id: Int, name: String, stage: String }

@available(iOS 26.1, *)
enum XGLook {
    /// 哪几瓶要指定签、酒色、料子就按瓶号写在这里；空着就全照配方算
    static let known: [Int: (XGSign, SIMD3<Float>, String?)] = [:]
    static func lin(_ h: String) -> SIMD3<Float> { let v = Int(h.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0xEEEEEE; func g(_ c: Int) -> Float { pow(Float(c & 255) / 255, 2.2) }; return [g(v >> 16), g(v >> 8), g(v)] }
    static func sigma(_ h: String) -> SIMD3<Float> { let c = simd_max(lin(h), SIMD3(repeating: 0.02)); return [-log(c.x), -log(c.y), -log(c.z)] }
    /// 两样颜色混在一起会发灰：把三格里共有的那一份减掉大半，颜色才干净
    static func clean(_ s: SIMD3<Float>) -> SIMD3<Float> { s - 0.72 * min(s.x, min(s.y, s.z)) }
    /// 后来做的瓶子：最重的两味是什么颜色，酒就偏什么颜色
    static func juice(_ t: [[String]]) -> SIMD3<Float> { let a = t.first?.last ?? "#F5E3BE", b = t.count > 1 ? t[1].last ?? a : a; let s = clean(sigma(a) * 0.66 + sigma(b) * 0.34); return simd_clamp(s * 0.30 + 0.010, SIMD3(repeating: 0.008), SIMD3(repeating: 0.46)) }
}

@available(iOS 26.1, *)
enum XGText {
    private static let D = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
    static func num(_ n: Int) -> String { n <= 10 ? D[max(0, n)] : n < 20 ? "十" + D[n - 10] : n % 10 == 0 && n < 100 ? D[n / 10] + "十" : n < 100 ? D[n / 10] + "十" + D[n % 10] : "\(n)" }
    static func day(_ md: String) -> String { let p = md.split(separator: "-").compactMap { Int($0) }; return p.count == 2 ? num(p[0]) + "月" + num(p[1]) : md }
    static func when(_ s: String) -> String { let p = s.split(separator: " "), t = p.count > 1 ? p[1].split(separator: ":").compactMap { Int($0) } : []; guard p.count > 1, t.count == 2 else { return s }; let h = t[0], k = h < 5 ? "凌晨" : h < 12 ? "上午" : h == 12 ? "中午" : h < 18 ? "下午" : "晚上", x = h == 0 ? 0 : h > 12 ? h - 12 : h; return day(String(p[0])) + "日 " + (h == 0 ? "零点" : k + num(x) + "点") + (t[1] == 0 ? "" : (t[1] < 10 ? "零" : "") + num(t[1])) }
    private static let FR = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    static func french(_ md: String) -> String { let p = md.split(separator: "-").compactMap { Int($0) }; guard p.count == 2, (1...12).contains(p[0]) else { return "" }; return (p[1] == 1 ? "1er" : "\(p[1])") + " " + FR[p[0] - 1] }
    static func hours(_ m: Int) -> String { m < 90 ? "\(m) 分钟" : "\(Int((Double(m) / 60).rounded())) 小时" }
}

@available(iOS 26.1, *)
struct XGMat: Identifiable, Equatable { var name: String, layer: String, minutes: Int, power: Int, smell: String, change: String, origin: String, fam: String, real: Bool, form: [String], hasArt: Bool, by: String, no: Int; var id: String { name }
    init?(_ d: [String: Any], no n: Int) { guard let k = d["名"] as? String else { return nil }; name = k; layer = d["层"] as? String ?? "中"; minutes = d["留分钟"] as? Int ?? 60; power = d["强"] as? Int ?? 3; smell = d["闻"] as? String ?? ""; change = d["变"] as? String ?? ""; origin = d["来历"] as? String ?? ""; fam = d["类"] as? String ?? XGMats.mine; real = d["真实"] as? Bool ?? false; form = (d["form"] as? [Any] ?? []).compactMap { $0 as? String }; hasArt = !((d["art"] as? String) ?? "").isEmpty; by = d["by"] as? String ?? ""; no = n }
    static let LAY: [String: [String]] = ["前": ["前", "前中"], "中": ["前中", "中", "中尾"], "尾": ["中尾", "尾"]]
    func on(_ l: String) -> Bool { Self.LAY[l]!.contains(layer) } }

@available(iOS 26.1, *)
struct XGPair: Identifiable, Equatable { var key: String, type: String, names: [String], line: String, at: Double, fresh = false; var id: String { key }
    init?(_ d: [String: Any]) { guard let k = d["key"] as? String else { return nil }; key = k; type = d["type"] as? String ?? ""; names = d["names"] as? [String] ?? []; line = d["line"] as? String ?? ""; at = d["at"] as? Double ?? 0; fresh = d["fresh"] as? Bool ?? false } }

@available(iOS 26.1, *)
struct XGSmell { var rec: [String: Int], lines: [String], verdict: String, lasts: String, fired: [XGPair], name: String, names: [String], dup: String?, tint: [[String]]
    init(_ d: [String: Any]) { rec = d["rec"] as? [String: Int] ?? [:]; lines = (d["lines"] as? [Any?] ?? []).map { $0 as? String ?? "" }; verdict = d["verdict"] as? String ?? ""; lasts = d["lasts"] as? String ?? ""; fired = (d["fired"] as? [[String: Any]] ?? []).compactMap(XGPair.init); name = d["name"] as? String ?? ""; names = d["names"] as? [String] ?? []; dup = (d["dup"] as? [String: Any])?["name"] as? String; tint = d["tint"] as? [[String]] ?? [] } }

/// 架子上、库房里的瓶子
@available(iOS 26.1, *)
@MainActor final class XGShelfStore {
    static var faces = ["常喷的", "我调的", "心头好", "带回来的", "还没舍得喷", "用完了的"]   // 架子六面的名字，开页时照服务器给的换
    private(set) var all: [XGFlacon] = [], her: [XGWear] = [], him: [XGWear] = [], failed: String?, loaded = false
    var onGone: (() -> Void)?
    private static let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("xiang-shelf.json")
    func loadCache() { guard all.isEmpty, let d = try? Data(contentsOf: Self.file), let x = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }; take(x) }
    private func take(_ x: [String: Any]) { all = (x["bottles"] as? [[String: Any]] ?? []).compactMap(XGFlacon.init); if let w = x["wear"] as? [String: Any] { wear(w) }; loaded = true }
    private func wear(_ w: [String: Any]) { func f(_ k: String) -> [XGWear] { (w[k] as? [[String: Any]] ?? []).compactMap { guard let i = $0["id"] as? Int else { return nil }; return XGWear(id: i, name: $0["name"] as? String ?? "", stage: $0["stage"] as? String ?? "") } }; her = f("her"); him = f("him") }
    func load() async { do { let x = try await XGNet.get("shelf"); failed = nil; take(x); if let d = try? JSONSerialization.data(withJSONObject: x) { try? d.write(to: Self.file, options: [.atomic, .completeFileProtection]) } } catch { if (error as? XGErr)?.code == 401 { onGone?(); return }; if all.isEmpty { failed = "架子没摆出来，点一下再试" } } }
    func on(_ f: Int) -> [XGFlacon] { all.filter { $0.face == f && $0.slot >= 0 }.sorted { $0.slot < $1.slot } }
    var depot: [XGFlacon] { all.filter { $0.face < 0 || $0.slot < 0 }.sorted { $0.id > $1.id } }
    /// 最近喷过、还有的，前几瓶
    var recent: [XGFlacon] { all.filter { !$0.log.isEmpty && $0.uses > 0 }.sorted { $0.log.last!.id > $1.log.last!.id } }
    func one(_ id: Int) -> XGFlacon? { all.first { $0.id == id } }
    /// 这一类最近喷过的那瓶，没喷过就头一瓶
    func front(_ f: Int) -> XGFlacon? { let l = on(f); return l.max { ($0.log.last?.id ?? -$0.slot) < ($1.log.last?.id ?? -$1.slot) } }
    private func put(_ d: Any?) { guard let d = d as? [String: Any], let b = XGFlacon(d) else { return }; if let i = all.firstIndex(where: { $0.id == b.id }) { all[i] = b } else { all.append(b) } }
    func refresh(_ id: Int) async { if let d = try? await XGNet.get("bottle/\(id)") { put(d) }; if let s = try? await XGNet.get("state") { wear(s) } }
    func spray(_ id: Int, him h: Bool) async throws { let r = try await XGNet.post("spray", ["id": id, "on": h ? "him" : "her"]); put(r["bottle"]); if let s = try? await XGNet.get("state") { wear(s) } }
    func move(_ id: Int, face: Int, slot: Int) async throws { _ = try await XGNet.post("move", ["id": id, "face": face, "slot": slot]); if let i = all.firstIndex(where: { $0.id == id }) { if face >= 0, let o = all.firstIndex(where: { $0.face == face && $0.slot == slot && $0.id != id }) { all[o].face = -1; all[o].slot = -1 }; all[i].face = face; all[i].slot = slot } }
    func seal(_ rec: [String: Int], name: String, spec: [String: Any]) async throws -> Int { let r = try await XGNet.post("seal", ["rec": rec, "name": name, "spec": spec], timeout: 60); put(r["bottle"]); guard let i = r["id"] as? Int else { throw XGErr(msg: "这下没成，再试一下") }; return i }
}

/// 料、配方、闻出来的配合
@available(iOS 26.1, *)
@MainActor final class XGMats {
    nonisolated static let mine = "我加的"
    nonisolated static let fams = ["柑橘", "草本", "绿叶", "菜蔬", "辛香", "白花", "粉花", "果", "甘味", "米和奶", "酒", "茶", "水矿", "分子", "木", "苔土", "树脂", "烟革", "肤兽", "时令", "地方", "物件", "身上"]
    static let shared = XGMats()
    private(set) var all: [XGMat] = [], own: [XGMat] = [], by: [String: XGMat] = [:], tint: [String: [String]] = [:], book: [XGPair] = [], failed: String?
    private(set) var rec: [(String, Int)] = [], used: [String] = []
    var onRec: (() -> Void)?, onGone: (() -> Void)?
    init() { let d = UserDefaults.standard; rec = (d.array(forKey: "xg.rec") as? [[Any]] ?? []).compactMap { guard $0.count == 2, let n = $0[0] as? String, let k = $0[1] as? Int else { return nil }; return (n, k) }; used = d.stringArray(forKey: "xg.used") ?? [] }
    func load() async { do { let d = try await XGNet.get("mats"); failed = nil; var a: [XGMat] = [], o: [XGMat] = []; for (i, x) in (d["mats"] as? [[String: Any]] ?? []).enumerated() { guard let m = XGMat(x, no: i + 1) else { continue }; if m.by.isEmpty && Self.fams.contains(m.fam) { a.append(m) } else { o.append(m) } }
            all = a; own = o; by = Dictionary((a + o).map { ($0.name, $0) }, uniquingKeysWith: { x, _ in x }); tint = d["tint"] as? [String: [String]] ?? [:]; book = (d["book"] as? [[String: Any]] ?? []).compactMap(XGPair.init); rec.removeAll { by[$0.0] == nil }; save() } catch { if (error as? XGErr)?.code == 401 { onGone?(); return }; if all.isEmpty { failed = (error as? XGErr)?.msg ?? "料没拿到，点一下再试" } } }
    func list(_ f: String) -> [XGMat] { f == Self.mine ? own : all.filter { $0.fam == f } }
    func color(_ f: String) -> [String] { tint[f] ?? tint[Self.mine] ?? ["#FFE7F0", "#F7C6DA"] }
    func count(_ n: String) -> Int { rec.first { $0.0 == n }?.1 ?? 0 }
    var total: Int { rec.reduce(0) { $0 + $1.1 } }
    func add(_ n: String) { if let i = rec.firstIndex(where: { $0.0 == n }) { rec[i].1 = min(99, rec[i].1 + 1) } else { rec.append((n, 1)) }; save() }
    func less(_ n: String) { guard let i = rec.firstIndex(where: { $0.0 == n }) else { return }; rec[i].1 -= 1; if rec[i].1 <= 0 { rec.remove(at: i) }; save() }
    func clear() { rec = []; save() }
    /// 网页上没做完的那张配方接过来（只在手机上这份是空的时候）
    func adopt(_ r: [String: Int], used u: [String]) { if rec.isEmpty, !r.isEmpty { rec = r.sorted { $0.key < $1.key }.map { ($0.key, $0.value) } }; if used.isEmpty { used = u }; save() }
    private func save() { let on = rec.map(\.0); used = Array((on + used.filter { !on.contains($0) }).prefix(12)); let d = UserDefaults.standard; d.set(rec.map { [$0.0, $0.1] as [Any] }, forKey: "xg.rec"); d.set(used, forKey: "xg.used"); onRec?() }
    /// 按分量重的在前
    var heavy: [(XGMat, Int)] { rec.compactMap { r in by[r.0].map { ($0, r.1) } }.sorted { $0.1 * $0.0.power > $1.1 * $1.0.power } }
    func raw(_ m: XGMat) -> SIMD3<Float> { XGLook.sigma(color(m.fam).last ?? "#F7C6DA") }
    /// 这一杯该是什么颜色（每厘米吃多少光）；空的回 nil
    var juice: SIMD3<Float>? { let h = heavy; guard !h.isEmpty else { return nil }; var s = SIMD3<Float>(), w: Float = 0; for (m, d) in h { let k = Float(d * m.power); s += raw(m) * k; w += k }; return XGLook.clean(s / w) * min(0.40, 0.165 + 0.013 * Float(total)) + 0.008 }
    func pairs(_ n: String) -> [XGPair] { book.filter { $0.names.contains(n) } }
    func smell() async throws -> XGSmell { let r = XGSmell(try await XGNet.post("smell", ["rec": Dictionary(uniqueKeysWithValues: rec.map { ($0.0, $0.1) })], timeout: 70)); for f in r.fired where !book.contains(where: { $0.key == f.key }) { var g = f; g.at = Date().timeIntervalSince1970; book.append(g) }; return r }
    func write(_ b: [String: Any]) async throws { _ = try await XGNet.post("mat", b, timeout: 60); await load() }
    func remove(_ n: String) async throws { _ = try await XGNet.call("DELETE", "/api/xiang/mat", [:], ["name": n], 15); rec.removeAll { $0.0 == n }; await load() }
}
