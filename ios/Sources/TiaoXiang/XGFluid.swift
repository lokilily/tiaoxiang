import Metal
import QuartzCore
import simd
import UIKit

// 香水 · 杯子里那口液体：手机当场算（三路脾气：轻的浮在面上散，花沉下去翻一圈再撕成丝，树脂坠到底慢慢化）。
// 杯子、影子、台面上的光斑是烤好的；每一点的酒色从液体里取，按三档插出来，所以光斑的颜色也跟着变。
// 静下来就不算了。

enum XGFluidSource { static let metal = #"""
#include <metal_stdlib>
using namespace metal;
// 杯子里那一口液体：104 x 28 x 104 格，一格 0.4 毫米。颜色 rgb = 每厘米吸多少光，a = 比酒精重（正）还是轻（负）
struct S { float4 hit; float4 col; float t, dt, v0, kind, swirl, mixr, on, seed; };
constexpr sampler L(filter::linear, address::clamp_to_edge);
#define DX 0.04
static uint pcg(thread uint &s) { s = s * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
static float h3(int3 p) { uint s = uint(p.x * 73856093 ^ p.y * 19349663 ^ p.z * 83492791); return float(pcg(s) >> 8) / 16777216.0; }
static float vn(float3 p) { int3 i = int3(floor(p)); float3 f = fract(p); f = f * f * (3 - 2 * f); float r = 0; for (int k = 0; k < 8; k++) { int3 o = int3(k & 1, (k >> 1) & 1, k >> 2); float3 w = mix(1 - f, f, float3(o)); r += h3(i + o) * w.x * w.y * w.z; } return r * 2 - 1; }
static float3 P(uint3 i, uint3 n) { return (float3(i) + 0.5 - float3(n.x, 0, n.z) * 0.5) * DX; }            // 杯底中心为原点
static bool wall(float3 p) { return length(p.xz) > 1.97; }
kernel void hAdv(texture3d<float> v [[texture(0)]], texture3d<float> c [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], constant S &s [[buffer(0)]], uint3 i [[thread_position_in_grid]]) { uint3 n(v.get_width(), v.get_height(), v.get_depth()); float3 N = float3(n), q = float3(i) + 0.5, p = P(i, n); if (wall(p)) { o.write(float4(0), i); return; }
    float3 a = v.read(i).xyz; a = v.sample(L, (q - 0.5 * s.dt / DX * a) / N).xyz; float3 u = v.sample(L, (q - s.dt / DX * a) / N).xyz; float4 k = c.read(i); float heavy = k.a;
    u.y -= s.dt * (heavy > 45.0 ? 20.0 : clamp(heavy, -60.0, 45.0)); float thick = heavy > 45.0 ? clamp((heavy - 45.0) * 0.16, 0.0, 13.0) : 0.0; u *= exp(-s.dt * (0.35 + thick));
    float r = length(p.xz); float3 sw = float3(-p.z, 0, p.x) * s.swirl * (1 - smoothstep(1.5, 1.98, r)) * smoothstep(0.0, 0.25, p.y); u += (sw - u * float3(1, 0, 1)) * s.dt * 0.55 * float3(1, 0, 1); u += s.dt * 1.5 * float3(vn(float3(p * 1.7) + float3(0, s.t * 0.5, 0)), 0.6 * vn(float3(p * 1.7) + 37 + s.t * 0.4), vn(float3(p * 1.7) + float3(71, 0, s.t * 0.5)));
    if (s.on > 0) { float3 d = p - s.hit.xyz; float e = length(d * float3(1, 0.9, 1)), w = 1 - smoothstep(s.hit.w * 0.8, s.hit.w * 1.35, e); u = mix(u, float3(0, -s.v0, 0) + float3(vn(p * 14 + s.seed), 0, vn(p * 14 + 9 + s.seed)) * s.v0 * 0.16, w); if (s.kind < 0.5) { float2 g = p.xz - s.hit.xz; float rr = length(g) + 1e-3, an = atan2(g.y, g.x); u.xz += g / rr * 9.0 * smoothstep(0.10, 0.22, rr) * exp(-rr * rr / 0.10) * smoothstep(0.80, 1.06, p.y) * max(0.0, 1 + 1.5 * vn(float3(cos(an) * 2.6 + s.seed, sin(an) * 2.6, 3.7)) + 0.7 * vn(float3(cos(an) * 6.0, sin(an) * 6.0 + s.seed, 9.1))); } }
    if (i.y == 0) u = float3(u.x * 0.9, 0, u.z * 0.9); if (i.y == n.y - 1) u.y = 0; o.write(float4(u, 0), i); }
static float3 rv(texture3d<float> v, int3 i, int3 n) { i = clamp(i, int3(0), n - 1); return wall(P(uint3(i), uint3(n))) ? float3(0) : v.read(uint3(i)).xyz; }
kernel void hDiv(texture3d<float> v [[texture(0)]], texture3d<float, access::write> o [[texture(1)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n(v.get_width(), v.get_height(), v.get_depth()); float yb = i.y == 0 ? 0.0 : rv(v, i - int3(0, 1, 0), n).y, yt = i.y == n.y - 1 ? 0.0 : rv(v, i + int3(0, 1, 0), n).y; o.write(float4(0.5 * (rv(v, i + int3(1, 0, 0), n).x - rv(v, i - int3(1, 0, 0), n).x + yt - yb + rv(v, i + int3(0, 0, 1), n).z - rv(v, i - int3(0, 0, 1), n).z)), i0); }
static float rp(texture3d<float> p, int3 i, int3 c, int3 n) { i = clamp(i, int3(0), n - 1); if (wall(P(uint3(i), uint3(n)))) i = c; return p.read(uint3(i)).x; }
kernel void hJac(texture3d<float> p [[texture(0)]], texture3d<float> d [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n(p.get_width(), p.get_height(), p.get_depth()); if (wall(P(i0, uint3(n)))) { o.write(float4(0), i0); return; } float s = 0; int3 e[6] = { int3(1, 0, 0), int3(-1, 0, 0), int3(0, 1, 0), int3(0, -1, 0), int3(0, 0, 1), int3(0, 0, -1) }; for (int k = 0; k < 6; k++) s += rp(p, i + e[k], i, n); o.write(float4((s - d.read(i0).x) / 6), i0); }
kernel void hPro(texture3d<float> p [[texture(0)]], texture3d<float> v [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n(p.get_width(), p.get_height(), p.get_depth()); if (wall(P(i0, uint3(n)))) { o.write(float4(0), i0); return; } float3 g = 0.5 * float3(rp(p, i + int3(1, 0, 0), i, n) - rp(p, i - int3(1, 0, 0), i, n), rp(p, i + int3(0, 1, 0), i, n) - rp(p, i - int3(0, 1, 0), i, n), rp(p, i + int3(0, 0, 1), i, n) - rp(p, i - int3(0, 0, 1), i, n)); float3 u = v.read(i0).xyz - g; if (i.y == 0 || i.y == n.y - 1) u.y = 0; o.write(float4(u, 0), i0); }
// 颜色：往前搬一次、往回搬一次、修掉多抹开的那点（丝才细）
static float4 bt(texture3d<float> c, texture3d<float> v, uint3 i, float dt) { float3 N = float3(c.get_width(), c.get_height(), c.get_depth()), q = float3(i) + 0.5; float3 a = v.read(i).xyz; a = v.sample(L, (q - 0.5 * dt / DX * a) / N).xyz; return c.sample(L, (q - dt / DX * a) / N); }
kernel void hFwd(texture3d<float> c [[texture(0)]], texture3d<float> v [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], constant S &s [[buffer(0)]], uint3 i [[thread_position_in_grid]]) { o.write(bt(c, v, i, s.dt), i); }
kernel void hBak(texture3d<float> c [[texture(0)]], texture3d<float> v [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], constant S &s [[buffer(0)]], uint3 i [[thread_position_in_grid]]) { o.write(bt(c, v, i, -s.dt), i); }
kernel void hFix(texture3d<float> c [[texture(0)]], texture3d<float> v [[texture(1)]], texture3d<float> f [[texture(2)]], texture3d<float> b [[texture(3)]], texture3d<float, access::write> o [[texture(4)]], constant S &s [[buffer(0)]], constant float4 &mean [[buffer(1)]], constant float4 &keep [[buffer(2)]], uint3 i [[thread_position_in_grid]]) {
    uint3 n(c.get_width(), c.get_height(), c.get_depth()); float3 p = P(i, n); if (wall(p)) { o.write(float4(mean.rgb, 0), i); return; } float4 r = f.read(i) + 0.5 * (c.read(i) - b.read(i)); float3 N = float3(n), q = float3(i) + 0.5, a = v.read(i).xyz; a = v.sample(L, (q - 0.5 * s.dt / DX * a) / N).xyz; int3 g = int3(floor(q - s.dt / DX * a - 0.5)); float4 lo = 1e9, hi = -1e9; for (int k = 0; k < 8; k++) { uint3 e = uint3(clamp(g + int3(k & 1, (k >> 1) & 1, k >> 2), int3(0), int3(n) - 1)); float4 x = c.read(e); lo = min(lo, x); hi = max(hi, x); } r = clamp(r, lo, hi); r.rgb *= keep.rgb;
    if (s.on > 0) { float3 d = p - s.hit.xyz; float e = length(d * float3(1, 0.9, 1)), w = 1 - smoothstep(s.hit.w * 0.75, s.hit.w * 1.05, e); r = mix(r, s.col, w); }
    r.rgb += (mean.rgb - r.rgb) * (1 - exp(-s.dt * s.mixr)); r.a *= exp(-s.dt * (0.30 + s.mixr)); o.write(r, i); }
kernel void hSum(texture3d<float> c [[texture(0)]], device atomic_uint *o [[buffer(0)]], uint3 i [[thread_position_in_grid]]) {  uint3 n(c.get_width(), c.get_height(), c.get_depth()); if (wall(P(i, n))) return; float4 x = max(c.read(i), 0.0); for (int k = 0; k < 3; k++) atomic_fetch_add_explicit(&o[k], uint(min(x[k], 200.0) * 256), memory_order_relaxed); atomic_fetch_add_explicit(&o[3], 1, memory_order_relaxed); }
kernel void hZero(texture3d<float, access::write> o [[texture(0)]], uint3 i [[thread_position_in_grid]]) { o.write(float4(0), i); }

kernel void hFlat(texture3d<float> c [[texture(0)]], texture2d<float, access::write> o [[texture(1)]], uint2 i [[thread_position_in_grid]]) { uint n = c.get_height(); float4 s = 0; float w = 0; for (uint y = 0; y < n; y++) { float k = 0.7 + 0.6 * float(y) / float(n); s += c.read(uint3(i.x, y, i.y)) * k; w += k; } o.write(s / w, i); }
// ---------- 画：烤好的杯子（淡、中、浓三档 + 空杯）按这一点的酒色插出来 ----------
struct V { float4 mean; float4 rip[4]; float4 drop, dropC; float4 cam; float4 lv; float t, night, fill, show; };     // rip：xz 水面落点、过了几秒、多大   drop：屏上位置（点）、半径   cam：这块左上角、宽、杯心   lv：三档各多浓 + 插值的弯度
struct VO { float4 p [[position]]; float2 uv; };
vertex VO xgV(uint i [[vertex_id]]) { float2 q = float2((i << 1) & 2, i & 2); VO o; o.p = float4(q * float2(2, -2) + float2(-1, 1), 0, 1); o.uv = q; return o; }
static float3 w3(float u, float3 a) { return float3((u - a.y) * (u - a.z) / ((a.x - a.y) * (a.x - a.z)), (u - a.x) * (u - a.z) / ((a.y - a.x) * (a.y - a.z)), (u - a.x) * (u - a.y) / ((a.z - a.x) * (a.z - a.y))); }
static float2 wave(float2 p, constant V &v, thread float &hh) { float2 g = 0; for (int i = 0; i < 4; i++) { float4 r = v.rip[i]; if (r.w <= 0 || r.z < 0 || r.z > 3.2) continue; float2 d = p - r.xy; float l = length(d) + 1e-3, c = r.z * 2.7, e = exp(-r.z * 1.5) * r.w; for (int k = 0; k < 2; k++) { float L = k ? max(3.9 - length(p + normalize(r.xy + 1e-3) * 0.0) - 1e-3, 0.0) : l; if (k) { e *= 0.45; L = 2.0 * 1.95 - length(p); } float x = (L - c) / 0.17, a = e * exp(-x * x); g += (k ? -normalize(p + 1e-4) : d / l) * a * sin(x * 3.4); hh += a * cos(x * 3.4); } } return g; }
fragment float4 xgF(VO i [[stage_in]], constant V &v [[buffer(0)]], texture2d<float> bei [[texture(0)]], texture2d<float> bg [[texture(1)]], texture2d<float> desk [[texture(2)]], texture2d<float> flat [[texture(3)]]) {
    constexpr sampler S(filter::linear, address::clamp_to_edge); float2 uv = i.uv, pt = v.cam.xy + uv * v.cam.z; float px = 0.5 / (v.cam.z * 3.0); float2 tu = clamp(uv, px, 1 - px);
    #define B(k) bei.sample(S, float2((tu.x + k) / 4.0, tu.y)).r
    #define G(k) bg.sample(S, float2((tu.x + k) / 5.0, tu.y)).r
    float3 base = desk.sample(S, uv).rgb; if (v.show <= 0) return float4(base, 1);
    float2 c = float2(v.cam.w, v.lv.w), q = (pt - c) / 30.0; q = q * 1.004; float lm = G(4), hh = 0; float2 g = wave(q, v, hh) * lm, qq = q + g * 0.075; float3 F = flat.sample(S, qq / 4.16 + 0.5).rgb, m = v.mean.rgb; if (v.night > 0.5) { F *= 2.3; m *= 2.3; } { float s = max(F.r, max(F.g, F.b)), cp = v.lv.z * 3.4; F *= s > cp ? cp / s * (1 + 0.10 * log(s / cp)) : 1.0; } float3 j = mix(m, F, smoothstep(0.02, 0.6, lm) * smoothstep(1.99, 1.90, length(qq)));
    { float YM = v.night > 0.5 ? 0.50 : 0.64, tt = 1.0; const float3 W = float3(0.30, 0.59, 0.11); for (int it = 0; it < 4; it++) { float3 e = exp(-2.4 * tt * j); float y = dot(e, W); if (y >= YM) break; float dy = dot(-2.4 * j * e, W); tt = clamp(tt - (y - YM) / min(dy, -1e-4), 0.0, tt); } j *= tt; }   // 再浓也不往棕里走：亮度留个底
    float3 L = v.lv.xyz, a = exp(-L * 2.4); float2 tw = tu + g * 0.008; float3 K = float3(bei.sample(S, float2(tw.x / 4.0, tw.y)).r, bei.sample(S, float2((tw.x + 1) / 4.0, tw.y)).r, bei.sample(S, float2((tw.x + 2) / 4.0, tw.y)).r), o; float dk = clamp(K.z / max(K.x, 0.02), 0.05, 1.0); for (int k = 0; k < 3; k++) { float u = exp(-j[k] * 2.4); o[k] = u >= a.z ? dot(K, w3(u, a)) : K.z * pow(dk, 0.9 * (log(a.z) - log(u)) / (-log(a.z))); }
    if (v.night > 0.5) o *= 1.0 + 0.24 * smoothstep(0.2, 0.9, lm); o = mix(float3(B(3)), o, v.fill); o += base - G(0); o += lm * v.fill * (v.night > 0.5 ? 0.10 : 0.055) * (hh + dot(g, float2(-0.8, -0.6)) * 1.3);
    if (v.drop.z > 0) { float2 d = (pt - v.drop.xy) / v.drop.z; float r = length(d); float al = smoothstep(1.06, 0.94, r); if (al > 0) { float z = sqrt(max(0.0, 1 - r * r)); float3 n = float3(d, z), dc = exp(-v.dropC.rgb * (0.25 + z * 0.9)); float3 k = mix(o, float3(v.night > 0.5 ? 0.50 : 1.0), 0.5) * dc * (0.72 + 0.28 * z) + 0.9 * pow(max(dot(n, normalize(float3(-0.45, -0.5, 0.74))), 0.0), 40.0) + 0.22 * dc * pow(max(dot(n, normalize(float3(0.5, 0.55, 0.5))), 0.0), 3.0); o = mix(o, k, al); } }
    float2 e = min(uv, 1 - uv) * v.cam.z; float ed = smoothstep(0.0, 14.0, min(e.x < 1e3 ? (uv.x > 0.5 ? e.x : 99.0) : 99.0, uv.y > 0.5 ? e.y : 99.0)); o = mix(base, o, ed * v.show); return float4(saturate(o), 1); }

"""# }

/// 一味料滴下去是哪路脾气
@available(iOS 26.1, *)
struct XGTemper { var rho: Float, v: Float, kind: Float, r: Float
    static func of(_ fam: String) -> XGTemper {
        switch fam { case "柑橘", "草本", "绿叶", "果", "茶", "水矿", "时令", "酒", "分子", "菜蔬": return XGTemper(rho: -14, v: 5.5, kind: 0, r: 0.135)
        case "树脂", "木", "烟革", "苔土", "物件": return XGTemper(rho: 34, v: 4, kind: 2, r: 0.150)
        default: return XGTemper(rho: 9, v: 13, kind: 1, r: 0.135) }
    }
}

@available(iOS 26.1, *)
@MainActor
final class XGFluidGPU {
    let dev: MTLDevice, queue: MTLCommandQueue; fileprivate let p: [String: MTLComputePipelineState], draw: MTLRenderPipelineState
    private init(_ d: MTLDevice, _ q: MTLCommandQueue, _ p: [String: MTLComputePipelineState], _ r: MTLRenderPipelineState) { dev = d; queue = q; self.p = p; draw = r }
    private static var one: XGFluidGPU?
    static func ready() async -> XGFluidGPU? {
        if let o = one { return o }; guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { return nil }
        let r: ([String: MTLComputePipelineState], MTLRenderPipelineState)? = await Task.detached(priority: .userInitiated) {
            do { let l = try d.makeLibrary(source: XGFluidSource.metal, options: nil); var p: [String: MTLComputePipelineState] = [:]; for n in ["hAdv", "hDiv", "hJac", "hPro", "hFwd", "hBak", "hFix", "hSum", "hZero", "hFlat"] { p[n] = try d.makeComputePipelineState(function: l.makeFunction(name: n)!) }
                let r = MTLRenderPipelineDescriptor(); r.vertexFunction = l.makeFunction(name: "xgV"); r.fragmentFunction = l.makeFunction(name: "xgF"); r.colorAttachments[0].pixelFormat = .bgra8Unorm; return (p, try d.makeRenderPipelineState(descriptor: r)) } catch { XGLog.note("fluid", "液体的着色器没编过：\(error)"); return nil } }.value
        guard let r else { return nil }; one = XGFluidGPU(d, q, r.0, r.1); return one
    }
}

/// 烧杯那一块（连同影子、光斑）。坐标用 440 宽的点
@available(iOS 26.1, *)
@MainActor
final class XGBeaker: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private struct S { var hit = SIMD4<Float>(), col = SIMD4<Float>(); var t: Float = 0, dt: Float = 0, v0: Float = 0, kind: Float = 0, swirl: Float = 0, mixr: Float = 0, on: Float = 0, seed: Float = 0 }
    private struct V { var mean = SIMD4<Float>(), r0 = SIMD4<Float>(), r1 = SIMD4<Float>(), r2 = SIMD4<Float>(), r3 = SIMD4<Float>(), drop = SIMD4<Float>(), dropC = SIMD4<Float>(), cam = SIMD4<Float>(), lv = SIMD4<Float>(); var t: Float = 0, night: Float = 0, fill: Float = 0, show: Float = 1 }
    /// 杯心（点）、这块的大小（点）
    nonisolated static let box = CGRect(x: 0, y: 40, width: 250, height: 250), center = SIMD2<Float>(100.3, 140.5)
    var gpu: MTLDevice { g.dev }
    private let g: XGFluidGPU, N = (104, 28, 104); private var va, vb, pa, pb, dv, ca, cb, cc, cd, flat: MTLTexture; private let sums: [MTLBuffer]
    private var bei: [Bool: MTLTexture] = [:], beig: [Bool: MTLTexture] = [:], desk: [Bool: MTLTexture] = [:], link: CADisplayLink?, last: CFTimeInterval = 0, acc: Double = 0, clock: Float = 0, quiet: Float = 99, frameNo = 0
    private var shown = SIMD4<Float>(), mean = SIMD4<Float>(), want = SIMD4<Float>(), keep = SIMD4<Float>(repeating: 1), jobs: [(t: Float, at: SIMD2<Float>, col: SIMD4<Float>, p: XGTemper, want: SIMD4<Float>)] = [], rips: [SIMD4<Float>] = Array(repeating: SIMD4(0, 0, 99, 0), count: 4), ripN = 0, fillTo: Float = 0, fill: Float = 0
    var night = false { didSet { if night != oldValue { wake() } } }
    /// 管口挂着、正往下掉的那滴（点、半径），外头的滴管动画喂进来
    var drop = SIMD4<Float>(), dropC = SIMD4<Float>(); var inFlight = 0
    var offscreen: MTLTexture?          // 出样用：画到这张图上，不上屏
    private(set) var gpuMs: [Double] = []; var onTick: ((Double) -> Void)?

    init(_ g: XGFluidGPU) {
        self.g = g; func t3(_ f: MTLPixelFormat) -> MTLTexture { let d = MTLTextureDescriptor(); d.textureType = .type3D; d.pixelFormat = f; d.width = 104; d.height = 28; d.depth = 104; d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private; return g.dev.makeTexture(descriptor: d)! }
        va = t3(.rgba16Float); vb = t3(.rgba16Float); pa = t3(.r16Float); pb = t3(.r16Float); dv = t3(.r16Float); ca = t3(.rgba16Float); cb = t3(.rgba16Float); cc = t3(.rgba16Float); cd = t3(.rgba16Float)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: 104, height: 104, mipmapped: false); d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private; flat = g.dev.makeTexture(descriptor: d)!; sums = (0..<3).map { _ in g.dev.makeBuffer(length: 16, options: .storageModeShared)! }
        super.init(frame: .zero); let l = layer as! CAMetalLayer; l.device = g.dev; l.pixelFormat = .bgra8Unorm; l.framebufferOnly = true; l.isOpaque = true; l.maximumDrawableCount = 3; isUserInteractionEnabled = false
        if let b = g.queue.makeCommandBuffer(), let e = b.makeComputeCommandEncoder() { for t in [va, vb, pa, pb, dv, ca, cb, cc, cd] { run(e, "hZero", [t]) }; e.endEncoding(); b.commit() }
    }
    required init?(coder: NSCoder) { nil }
    /// 烤好的图：三档 + 空杯、台面灰底 + 遮罩、这块台面
    func load(night n: Bool, bei a: MTLTexture, beig b: MTLTexture, desk c: MTLTexture) { bei[n] = a; beig[n] = b; desk[n] = c; wake() }
    func has(_ n: Bool) -> Bool { bei[n] != nil }

    // ---------- 外头用的 ----------
    /// 直接就是这个颜色（打开、清空、换配方）
    func settle(_ j: SIMD3<Float>?, animated: Bool) { let t = j.map { SIMD4($0, 0) } ?? SIMD4<Float>(); want = t; fillTo = j == nil ? 0 : 1; if !animated { fill = fillTo; mean = t; shown = t; flood(t) } else if j != nil, fill < 0.02 { mean = t; flood(t) }; quiet = min(quiet, 3); wake() }
    /// 落一滴：t 秒以后碰到水面
    func fall(_ j: SIMD3<Float>, raw: SIMD3<Float>, at: SIMD2<Float>, _ p: XGTemper, after t: Float) { let base = jobs.last?.want ?? want, n = SIMD4(j, 0), d = simd_max(n - base, SIMD4(raw, 0) * 0.030); jobs.append((clock + t, at, SIMD4(d.x, d.y, d.z, 0) * (p.kind == 2 ? 560 : 820), p, n)); if fillTo < 1 { fillTo = 1; if fill < 0.02 { mean = SIMD4(); want = SIMD4(); flood(SIMD4()) } }; wake() }
    private func flood(_ c: SIMD4<Float>) { var s = S(); s.on = 1; s.hit = SIMD4(0, 0, 0, 100); s.col = c; s.dt = 1 / 120; s.kind = 1; s.seed = 1; guard let b = g.queue.makeCommandBuffer(), let e = b.makeComputeCommandEncoder() else { return }; for t in [va, vb, pa, pb] { run(e, "hZero", [t]) }; for _ in 0..<2 { step(e, s, sums[0]) }; run2(e); e.endEncoding(); b.commit() }

    /// 这会儿的样子存一张（闻一下那页用）。四边和台面交界的地方淡掉
    func still() -> UIImage? { guard has(night) else { return nil }; let n = 750, d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: n, height: n, mipmapped: false); d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared; guard let t = g.dev.makeTexture(descriptor: d) else { return nil }; let o = offscreen; offscreen = t; paint(0); offscreen = o; let c = XGLab.ctx(n, n), p = c.data!.assumingMemoryBound(to: UInt8.self); var b = [UInt8](repeating: 0, count: n * n * 4); t.getBytes(&b, bytesPerRow: n * 4, from: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0); for y in 0..<n { for x in 0..<n { let i = (y * n + x) * 4, dx = (Float(x) / 3 - Self.center.x - 16) / 112, dy = (Float(y) / 3 + 40 - Self.center.y - 18) / 108, r = (dx * dx + dy * dy).squareRoot(), a = max(0, min(1, (1 - r) / 0.16)), s = a * a * (3 - 2 * a); for k in 0..<3 { p[i + k] = UInt8(Float(b[i + 2 - k]) * s) }; p[i + 3] = UInt8(255 * s) } }; return c.makeImage().map { UIImage(cgImage: $0) } }

    // ---------- 一步 ----------
    private func run(_ e: MTLComputeCommandEncoder, _ k: String, _ t: [MTLTexture]) { e.setComputePipelineState(g.p[k]!); for (i, x) in t.enumerated() { e.setTexture(x, index: i) }; e.dispatchThreadgroups(MTLSize(width: 13, height: 7, depth: 13), threadsPerThreadgroup: MTLSize(width: 8, height: 4, depth: 8)) }
    private func run2(_ e: MTLComputeCommandEncoder) { e.setComputePipelineState(g.p["hFlat"]!); e.setTexture(ca, index: 0); e.setTexture(flat, index: 1); e.dispatchThreadgroups(MTLSize(width: 13, height: 13, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)) }
    private func step(_ e: MTLComputeCommandEncoder, _ s0: S, _ sum: MTLBuffer) { var s = s0; let z = sum.contents().assumingMemoryBound(to: UInt32.self); for i in 0..<4 { z[i] = 0 }
        e.setBytes(&s, length: MemoryLayout<S>.stride, index: 0); run(e, "hAdv", [va, ca, vb]); run(e, "hDiv", [vb, dv]); for _ in 0..<7 { run(e, "hJac", [pa, dv, pb]); run(e, "hJac", [pb, dv, pa]) }; run(e, "hPro", [pa, vb, va]); run(e, "hFwd", [ca, va, cb]); run(e, "hBak", [cb, va, cc]); e.setBytes(&mean, length: 16, index: 1); e.setBytes(&keep, length: 16, index: 2); run(e, "hFix", [ca, va, cb, cc, cd]); e.setBuffer(sum, offset: 0, index: 0); run(e, "hSum", [cd]); swap(&ca, &cd) }
    private static func ez(_ x: Float) -> Float { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }

    // ---------- 一帧 ----------
    func wake() { guard window != nil, link == nil else { return }; last = 0; let l = CADisplayLink(target: self, selector: #selector(tick)); l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); l.add(to: .main, forMode: .common); link = l }
    func stop() { link?.invalidate(); link = nil }
    override func didMoveToWindow() { super.didMoveToWindow(); if window == nil { stop() } else { wake() } }
    @objc private func tick(_ l: CADisplayLink) {
        let now = l.targetTimestamp; if last == 0 { last = now - 1 / 60 }; let dt = min(now - last, 0.05); last = now; advance(dt) }
    /// 往前走这么久，画一帧
    func advance(_ dt: Double) {
        onTick?(dt); acc += dt; var steps = 0; while acc > 1 / 240 && steps < 3 { acc -= 1 / 120; steps += 1 }; if acc > 0.05 { acc = 0 }
        let busy = quiet < 13 || !jobs.isEmpty; let f = Float(dt); if abs(fill - fillTo) > 0.001 { fill += (fillTo - fill) * min(1, f * 6) } else { fill = fillTo }; shown += (want - shown) * min(1, f * 1.6); for i in 0..<4 { rips[i].z += f }
        paint(busy ? steps : 0); if !busy, drop.z <= 0, abs(fill - fillTo) <= 0.001, inFlight == 0 { stop() }
    }
    private func paint(_ steps: Int) {
        let ml = layer as! CAMetalLayer, sc = offscreen == nil ? window?.screen.scale ?? 3 : 3, sz = CGSize(width: (bounds.width * sc).rounded(), height: (bounds.height * sc).rounded()); guard sz.width > 1, let A = bei[night], let B = beig[night], let D = desk[night] else { return }; if ml.drawableSize != sz { ml.drawableSize = sz; ml.contentsScale = sc }
        guard let cb0 = g.queue.makeCommandBuffer() else { return }; let sum = sums[frameNo % 3]; frameNo += 1
        // 上一轮量出来一共多少颜色：搬来搬去不许多也不许少
        do { let z = sum.contents().assumingMemoryBound(to: UInt32.self), n = Float(z[3]); if n > 100, steps > 0 { let m = SIMD4(Float(z[0]), Float(z[1]), Float(z[2]), 0) / 256 / n; mean = m; for i in 0..<3 { keep[i] = want[i] > 1e-4 && m[i] > 1e-4 ? max(0.985, min(1.015, want[i] / m[i])) : want[i] <= 1e-4 ? 0.985 : 1 }; keep.w = 1 } }
        if steps > 0, let e = cb0.makeComputeCommandEncoder() { for _ in 0..<steps { clock += 1 / 120; quiet += 1 / 120; var s = S(); s.dt = 1 / 120; s.t = clock; s.swirl = 0.42 * (1 - Self.ez((quiet - 8) / 4)); s.mixr = quiet > 1.6 ? 0.02 + 0.26 * Self.ez((quiet - 2.2) / 3) : 0
                if let d = jobs.first, clock >= d.t { if clock - 1 / 120 < d.t { rips[ripN % 4] = SIMD4(d.at.x, d.at.y, 0, 1); ripN += 1; want = d.want }; if clock < d.t + (d.p.kind == 2 ? 0.05 : 0.035) { s.on = 1; s.hit = SIMD4(d.at.x, 1.08 - 0.13, d.at.y, d.p.kind == 2 ? 0.16 : 0.15); s.col = d.col; s.col.w = d.p.rho * 4; s.v0 = d.p.v; s.kind = d.p.kind; s.seed = d.t * 10 } else { jobs.removeFirst() }; quiet = 0 }
                step(e, s, sum) }; run2(e); e.endEncoding() }
        let dr = offscreen == nil ? ml.nextDrawable() : nil; guard let out = offscreen ?? dr?.texture else { cb0.commit(); return }
        let rp = MTLRenderPassDescriptor(); rp.colorAttachments[0].texture = out; rp.colorAttachments[0].loadAction = .dontCare; rp.colorAttachments[0].storeAction = .store
        var v = V(); v.mean = shown; v.r0 = rips[0]; v.r1 = rips[1]; v.r2 = rips[2]; v.r3 = rips[3]; v.drop = drop; v.dropC = dropC; v.cam = SIMD4(Float(Self.box.minX), Float(Self.box.minY), Float(Self.box.width), Self.center.x); v.lv = night ? SIMD4(0, 0.35, 1.4, Self.center.y) : SIMD4(0, 0.12, 0.45, Self.center.y); v.t = clock; v.night = night ? 1 : 0; v.fill = fill; v.show = 1
        if let e = cb0.makeRenderCommandEncoder(descriptor: rp) { e.setRenderPipelineState(g.draw); e.setFragmentBytes(&v, length: MemoryLayout<V>.stride, index: 0); for (i, t) in [A, B, D, flat].enumerated() { e.setFragmentTexture(t, index: i) }; e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding() }
        cb0.addCompletedHandler { [weak self] b in let ms = (b.gpuEndTime - b.gpuStartTime) * 1000; DispatchQueue.main.async { MainActor.assumeIsolated { guard let self else { return }; self.gpuMs.append(ms); if self.gpuMs.count > 900 { self.gpuMs.removeFirst(300) } } } }
        if let dr { cb0.present(dr) }; cb0.commit(); if offscreen != nil { cb0.waitUntilCompleted() }
    }
}
