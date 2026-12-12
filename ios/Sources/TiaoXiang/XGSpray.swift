import Metal
import QuartzCore
import simd
import UIKit

// 香水 · 喷一下：按下去，那条试香纸抬起来迎到喷头前，雾打在纸上、纸被吹弯、湿一块，再落回板子上。
// 空气是一格一格真算的（88×64×56），六万粒小水珠跟着走；纸也是当场弯的。瓶子在底下那层，这一层透明。
// 没在喷就不算，纸只画一张。

enum XGSpraySource { static let metal = #"""
#include <metal_stdlib>
using namespace metal;
// 一口香水雾：一格空气（速度、压力）+ 几十万粒小水珠跟着空气走。单位厘米、秒
struct P { float3 p; float age; float3 v; float tau; float born, life, w, big; };
#define HPT 490.0
#define MASS 5.0
struct G { float4 org; float4 noz; float4 dir; float4 cam, f, r, u; float4 sun; float4 tint; float t, dt, h, emit, night, k0, sub, seed; uint4 n; };
/// 试香纸：中心、三根轴、半宽半高；bend 尖上被吹弯多少；wet 湿了多少、洇开多大
struct Z { float4 c, r, u, n, h, bd, wet; };
static bool onZ(float3 a, float3 b, constant Z &z) { float da = dot(a - z.c.xyz, z.n.xyz), db = dot(b - z.c.xyz, z.n.xyz); if (da * db >= 0) return false; float3 q = mix(a, b, da / (da - db)) - z.c.xyz; return abs(dot(q, z.r.xyz)) < z.h.x && abs(dot(q, z.u.xyz)) < z.h.y; }
static uint pcg(thread uint &s) { s = s * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
static float rnd(thread uint &s) { return float(pcg(s) >> 8) / 16777216.0; }
static float h3(int3 p) { uint s = uint(p.x * 73856093 ^ p.y * 19349663 ^ p.z * 83492791); return float(pcg(s) >> 8) / 16777216.0; }
static float vn(float3 p) { int3 i = int3(floor(p)); float3 f = fract(p); f = f * f * (3 - 2 * f); float r = 0; for (int k = 0; k < 8; k++) { int3 o = int3(k & 1, (k >> 1) & 1, k >> 2); float3 w = mix(1 - f, f, float3(o)); r += h3(i + o) * w.x * w.y * w.z; } return r * 2 - 1; }
constexpr sampler S(filter::linear, address::clamp_to_edge, coord::normalized);
#define DIM float3(g.n.xyz)
kernel void advect(texture3d<float> v [[texture(0)]], texture3d<float, access::write> o [[texture(1)]], constant G &g [[buffer(0)]], device atomic_uint *den [[buffer(1)]], uint3 i [[thread_position_in_grid]]) {
    float3 c = float3(i) + 0.5, u = v.read(i).xyz; float3 m = c - 0.5 * g.dt / g.h * u; u = v.sample(S, m / DIM).xyz; float3 a = v.sample(S, (c - g.dt / g.h * u) / DIM).xyz; a *= exp(-g.dt * (g.emit > 0 ? 0.6 : 3.4));
    float3 p = g.org.xyz + c * g.h, q = p - g.noz.xyz; float s = dot(q, g.dir.xyz), r = length(q - s * g.dir.xyz);
    if (g.emit > 0 && s > -0.1 && s < 17.0) { float R = 0.20 + 0.27 * max(s, 0.0), w = exp(-r * r / (R * R)) * g.emit * (1 - smoothstep(9.0, 17.0, s)) * 0.085; float3 jit = float3(vn(float3(p * 2.2 + g.t * 90)), vn(float3(p * 2.2 + 31 + g.t * 90)), vn(float3(p * 2.2 + 77 - g.t * 90))); float3 out = normalize(g.dir.xyz * (s + 0.75) + (q - s * g.dir.xyz)); float vs = g.dir.w * 0.46 / (1 + 0.17 * max(s, 0.0)); a = mix(a, out * vs * (0.8 + 0.35 * jit.x) + (jit * 0.40 + 0.55 * float3(vn(p * 0.8 + float3(0, g.t * 22, 5)), vn(p * 0.8 + float3(50, 3, g.t * 22)), vn(p * 0.8 + float3(g.t * 22, 70, 9)))) * vs, w); }
    float d = float(atomic_load_explicit(&den[i.z * g.n.x * g.n.y + i.y * g.n.x + i.x], memory_order_relaxed)) / 256.0; a.y -= g.dt * min(d * 0.125, 30.0) * 2.2;
    a += g.dt * (g.emit > 0 ? 5.0 : 12.0) * float3(vn(p * 0.30 + float3(0, g.t * 0.5, 3)), vn(p * 0.30 + float3(9, 5, g.t * 0.5)) + 0.10, vn(p * 0.30 + float3(g.t * 0.5, 21, 7)));
    if (g.emit <= 0) a += g.dt * 34.0 * float3(vn(p * 1.0 + float3(40, g.t * 1.5, 3)), vn(p * 1.0 + float3(19, 5, g.t * 1.5)), vn(p * 1.0 + float3(g.t * 1.5, 61, 7)));
    if (i.z == 0) a.z = max(a.z, 0.0); o.write(float4(a, 0), i); }
static float3 rd(texture3d<float> t, int3 i, int3 n) { return t.read(uint3(clamp(i, int3(0), n - 1))).xyz; }
kernel void curl(texture3d<float> v [[texture(0)]], texture3d<float, access::write> o [[texture(1)]], constant G &g [[buffer(0)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n = int3(g.n.xyz), X(1, 0, 0), Y(0, 1, 0), Z(0, 0, 1); float3 a = rd(v, i + X, n) - rd(v, i - X, n), b = rd(v, i + Y, n) - rd(v, i - Y, n), c = rd(v, i + Z, n) - rd(v, i - Z, n); float3 w = float3(b.z - c.y, c.x - a.z, a.y - b.x) / (2 * g.h); o.write(float4(w, length(w)), i0); }
kernel void confine(texture3d<float> w [[texture(0)]], texture3d<float> v [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], constant G &g [[buffer(0)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n = int3(g.n.xyz);
#define L(q) w.read(uint3(clamp(i + int3 q, int3(0), n - 1))).w
    float3 e = float3(L((1, 0, 0)) - L((-1, 0, 0)), L((0, 1, 0)) - L((0, -1, 0)), L((0, 0, 1)) - L((0, 0, -1))); e /= length(e) + 1e-3; o.write(float4(v.read(i0).xyz + g.dt * 0.32 * g.h * 6.0 * cross(e, w.read(i0).xyz), 0), i0); }
kernel void diverge(texture3d<float> v [[texture(0)]], texture3d<float, access::write> o [[texture(1)]], constant G &g [[buffer(0)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n = int3(g.n.xyz); float zl = i.z == 0 ? 0.0 : rd(v, i - int3(0, 0, 1), n).z; float d = rd(v, i + int3(1, 0, 0), n).x - rd(v, i - int3(1, 0, 0), n).x + rd(v, i + int3(0, 1, 0), n).y - rd(v, i - int3(0, 1, 0), n).y + rd(v, i + int3(0, 0, 1), n).z - zl; o.write(float4(d * 0.5), i0); }
kernel void jacobi(texture3d<float> p [[texture(0)]], texture3d<float> d [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n = int3(p.get_width(), p.get_height(), p.get_depth());
#define Q(q) (any(i + int3 q >= n) || (i + int3 q).x < 0 || (i + int3 q).y < 0 ? 0.0 : p.read(uint3(max(i + int3 q, int3(0)))).x)
    o.write(float4((Q((1, 0, 0)) + Q((-1, 0, 0)) + Q((0, 1, 0)) + Q((0, -1, 0)) + Q((0, 0, 1)) + Q((0, 0, -1)) - d.read(i0).x) / 6), i0); }
kernel void project(texture3d<float> p [[texture(0)]], texture3d<float> v [[texture(1)]], texture3d<float, access::write> o [[texture(2)]], uint3 i0 [[thread_position_in_grid]]) { int3 i = int3(i0), n = int3(p.get_width(), p.get_height(), p.get_depth()); float3 a = v.read(i0).xyz - 0.5 * float3(Q((1, 0, 0)) - Q((-1, 0, 0)), Q((0, 1, 0)) - Q((0, -1, 0)), Q((0, 0, 1)) - Q((0, 0, -1))); if (i.z == 0) a.z = 0; o.write(float4(a, 0), i0); }
kernel void wipe(device atomic_uint *den [[buffer(1)]], uint i [[thread_position_in_grid]]) { atomic_store_explicit(&den[i], 0, memory_order_relaxed); }
kernel void born(device P *ps [[buffer(0)]], constant G &g [[buffer(2)]], uint i [[thread_position_in_grid]]) { uint s = i * 1664525u + uint(g.seed) * 7919u + 11u; pcg(s); P p; float a = rnd(s), b = rnd(s), c = rnd(s); p.born = g.t + g.dt * float(i) / float(g.n.w); (void)a; p.big = rnd(s) < 0.005 ? 1 : 0; float z = sqrt(-2 * log(max(b, 1e-5))) * cos(6.2831853 * c); p.tau = p.big > 0 ? 0.012 + 0.030 * rnd(s) : 0.0150 * exp(0.65 * z); p.life = p.big > 0 ? 0.25 + 0.55 * rnd(s) : 0.55 + 2.6 * pow(rnd(s), 1.5); p.w = 1; float th = 6.2831853 * rnd(s), ra = 0.36 * pow(rnd(s), 0.62); float3 d = g.dir.xyz, x = normalize(cross(float3(0, 1, 0), d)), y = cross(d, x); p.v = normalize(d + (x * cos(th) + y * sin(th)) * ra) * g.dir.w * (0.8 + 0.6 * rnd(s)); p.p = g.noz.xyz; p.age = -1; ps[i] = p; }
kernel void move(device P *ps [[buffer(0)]], constant G &g [[buffer(2)]], device atomic_uint *den [[buffer(1)]], texture3d<float> v [[texture(0)]], constant Z *zs [[buffer(5)]], uint i [[thread_position_in_grid]]) { P p = ps[i]; float3 was = p.p; if (g.t + g.dt < p.born) return; float dt = g.dt; if (p.age < 0) { p.age = 0; dt = g.t + g.dt - p.born; } p.age += dt; if (p.age > p.life) return; float3 c = (p.p - g.org.xyz) / g.h / DIM; float3 a = all(c > 0.0) && all(c < 1.0) ? v.sample(S, c).xyz : float3(0); uint s = i * 747u + 5u; pcg(s); { float z = 2 * rnd(s) - 1, f = 6.2831853 * rnd(s), m = pow(rnd(s), 0.7); a += float3(sqrt(1 - z * z) * float2(cos(f), sin(f)), z).xzy * m * (p.big > 0 ? 0.0 : 5.5); } s = i * 31u + uint(g.t * 4000.0); pcg(s); a += (float3(rnd(s), rnd(s), rnd(s)) - 0.5) * 7.0 * (p.big > 0 ? 0.0 : 1.0); float k = 1 - exp(-dt / p.tau); p.v += (a - p.v) * k; p.v.y -= 981 * dt * (p.big > 0 ? 0.40 : min(0.22, p.tau / 0.10)); p.p += p.v * dt; if (onZ(was, p.p, zs[0])) { uint h = i * 17u + 3u; if (rnd(h) < 0.86) { p.age = p.life + 1; ps[i] = p; return; } p.p = was; p.v = reflect(p.v, zs[0].n.xyz) * 0.12; } if (p.p.z < 0.02) { p.p.z = 0.02; p.v *= 0.1; } ps[i] = p;
    int3 q = int3((p.p - g.org.xyz) / g.h); if (all(q >= 0) && all(q < int3(g.n.xyz))) atomic_fetch_add_explicit(&den[q.z * g.n.x * g.n.y + q.y * g.n.x + q.x], uint(256.0 * MASS * (1 - smoothstep(0.35, 1.0, p.age / p.life))), memory_order_relaxed); }
struct V { float4 pos [[position]]; float size [[point_size]]; float3 c; float hard; };
static float fadeIn(float a) { return smoothstep(0.0, 0.004, a); }
/// 看过去的样子：x 有多浓，y 亮多少，z 一粒粒的闪
vertex V seeV(constant float4 &sc [[buffer(7)]], device P *ps [[buffer(0)]], constant G &g [[buffer(2)]], device uint *den [[buffer(1)]], constant Z *zs [[buffer(5)]], uint i [[vertex_id]]) { P p = ps[i]; V o; o.pos = float4(9, 9, 0, 1); o.size = 1; o.c = 0; o.hard = 0; if (p.age < 0 || p.age > p.life || onZ(g.cam.xyz, p.p, zs[0]) || onZ(g.cam.xyz, p.p, zs[1])) return o; float f = 1 - smoothstep(0.30, 1.0, p.age / p.life);
    uint js = i * 97u + uint(g.t * 24000.0); pcg(js); float3 q = p.p - p.v * g.dt * rnd(js) * step(g.dt, p.age) - g.cam.xyz; float w = dot(q, g.f.xyz), k = g.k0 / w; float2 s = float2(440 + dot(q, g.r.xyz) * k, g.cam.w - dot(q, g.u.xyz) * k); o.pos = float4(s.x / 440 - 1, 1 - s.y / HPT, 0, 1);
    float L = 0; float3 l = g.sun.xyz; for (int j = 1; j <= 8; j++) { int3 c = int3((p.p + l * (float(j) * 0.50) - g.org.xyz) / g.h); if (any(c < 0) || any(c >= int3(g.n.xyz))) break; L += float(den[c.z * g.n.x * g.n.y + c.y * g.n.x + c.x]) / 256.0; } float lit = 0.25 + 0.75 * exp(-L * 0.012 * 1.78 * 0.125);
    bool grain = p.big > 0 || (i % 7u) == 0; if (grain != (sc.y > 0.5)) { o.pos = float4(9, 9, 0, 1); return o; } float R = grain ? (p.big > 0 ? 1.35 : 0.95) : (0.055 + 0.23 * sqrt(p.age)) * k; o.size = (grain ? R * 2.4 : clamp(R * 4.6, 5.0, 110.0)) * sc.x; float area = grain ? 2.2 : MASS * 0.80 / (R * R); uint sd = i; float tw = 0.35 + 1.3 * pow(rnd(sd), 3.0); o.c = grain ? float3(0, 0, f * tw * lit * (p.big > 0 ? 1.4 : 0.55) * fadeIn(p.age)) : float3(f, f * lit, 0) * area; o.hard = grain ? 1 : 0; return o; }
fragment float4 seeF(V v [[stage_in]], float2 c [[point_coord]], constant G &g [[buffer(2)]]) { float2 q = c * 2 - 1; float r = dot(q, q); if (r > 1) discard_fragment(); float a = v.hard > 0 ? exp(-r * 2.2) : exp(-r * 4.0) - 0.018; return float4(v.c * a * g.sub, 0); }
/// 落在墙上的影子
vertex V shdV(constant float4 &sc [[buffer(7)]], device P *ps [[buffer(0)]], constant G &g [[buffer(2)]], uint i [[vertex_id]]) { P p = ps[i]; V o; o.pos = float4(9, 9, 0, 1); o.size = 1; o.c = 0; o.hard = 0; if (p.age < 0 || p.age > p.life || (i & 1u)) return o; float f = 1 - smoothstep(0.30, 1.0, p.age / p.life); float3 l = g.sun.xyz, h = p.p - l * (p.p.z / l.z), q = h - g.cam.xyz; float w = dot(q, g.f.xyz), k = g.k0 / w; float2 s = float2(440 + dot(q, g.r.xyz) * k, g.cam.w - dot(q, g.u.xyz) * k); o.pos = float4(s.x / 440 - 1, 1 - s.y / HPT, 0, 1); float R = (0.30 + 0.30 * sqrt(p.age) + 0.15 * p.p.z) * k; o.size = clamp(R * 4.0, 6.0, 400.0) * sc.x; o.c = f / (R * R) * 2 * MASS; return o; }
// ---------- 试香纸 ----------
struct ZV { float4 pos [[position]]; float2 q; float3 n; float3 w; };
static float3 zAt(constant Z &z, float a, float b) { float k = (b + 1) * 0.5; return z.c.xyz + z.r.xyz * a * z.h.x + z.u.xyz * (b * z.h.y - abs(z.bd.w) * 0.10 * k * k) + z.bd.xyz * z.bd.w * k * k; }
static float4 toScr(float3 p, constant G &g) { float3 q = p - g.cam.xyz; float w = dot(q, g.f.xyz), k = g.k0 / w; float2 s = float2(440 + dot(q, g.r.xyz) * k, g.cam.w - dot(q, g.u.xyz) * k); return float4(s.x / 440 - 1, 1 - s.y / HPT, saturate(w / 400), 1); }
vertex ZV zV(constant G &g [[buffer(2)]], constant Z *zs [[buffer(5)]], uint i [[vertex_id]], uint k [[instance_id]]) { constant Z &z = zs[k]; float a = (i & 1u) ? 1 : -1, b = float(i >> 1) / 24.0 * 2 - 1; float3 p = zAt(z, a, b), t = zAt(z, a, b + 0.01) - zAt(z, a, b - 0.01); ZV o; o.pos = toScr(p, g); o.q = float2(a, b); o.n = normalize(cross(z.r.xyz, t)); o.w = p; return o; }
fragment float4 zF(ZV v [[stage_in]], constant G &g [[buffer(2)]], constant Z &z [[buffer(6)]], texture2d<float> tx [[texture(0)]]) {
    constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge); if (v.w.z < 10.3 && abs(v.w.x) < 6.6 && v.pos.y > g.seed * g.tint.w) discard_fragment();
    float3 ink = tx.sample(s, float2(v.q.x, -v.q.y) * 0.5 + 0.5, bias(-0.7)).rgb; ink = pow(ink, float3(2.2)); float3 l = g.sun.xyz; float nd = dot(v.n, l) / l.z; float lit = g.night > 0.5 ? 0.50 + 0.50 * max(nd, 0.0) : 0.90 + 0.10 * clamp(nd, 0.0, 1.45);
    float2 q = v.q * z.h.xy, w = q - float2(0.04, z.h.y - z.wet.z); float R = z.wet.y, r = length(w * float2(1.0, 0.82)); w.y += 0.16 * vn(float3(q.x * 2.6, 1.5, 4)) + 0.10 * vn(float3(q.x * 7.0, 8.5, 2)) + 0.22 * w.x * w.x; r = length(w * float2(0.95, 0.82)); float ns = vn(float3(q * 5.0, 3)) * 0.5 + vn(float3(q * 17.0, 9)) * 0.35, sp = smoothstep(0.50, 0.62, vn(float3(q * 8.5, 21)) + 0.75 * exp(-r * r / (R * R * 2.6)) - 0.10) * z.wet.x * exp(-r * r / (R * R * 4.5)) * 0.55; float m = z.wet.x * 1.75 * exp(-r * r / (R * R)) - 0.42 + ns * mix(0.62, 0.34, z.wet.w); float wet = max(smoothstep(-0.06, 0.62, m), sp), ring = smoothstep(0.0, 0.10, m) * (1 - smoothstep(0.10, 0.34, m));
    float3 c = float3(z.r.w, z.c.w, z.u.w) * lit * ink; if (g.night > 0.5) c *= 1.0 + 0.16 * exp(-max(v.w.y - 16.3, 0.0) / 1.6) - 0.10 * smoothstep(17.0, 23.0, v.w.y) * (1 - saturate((v.w.z - 1.0) / 4.0)); if (g.night < 0.5) { float up = smoothstep(0.6, 4.0, v.w.z); c *= mix(1.0 - 0.030 * smoothstep(1.0, -1.0, v.q.y), 1.085 - 0.035 * smoothstep(1.0, -1.0, v.q.y), up) - 0.010 * v.q.x; float ex = (1 - v.q.x) * z.h.x, ey = (1 + v.q.y) * z.h.y, lx = (1 + v.q.x) * z.h.x; c = min(c, 1.0) * (1 - 0.26 * smoothstep(0.050, 0.022, ex) - 0.18 * smoothstep(0.050, 0.022, ey) - 0.075 * smoothstep(0.040, 0.016, lx)); } c *= 0.985 + 0.03 * vn(float3(q * 24.0, 5)) * 0.8; float wk = g.night > 0.5 ? 1.0 : 0.72; c *= 1 - wk * wet * float3(0.070, 0.092, 0.160) - ring * z.wet.w * float3(0.035, 0.05, 0.09); return float4(pow(min(c, 1.0), float3(1 / 2.2)), 1); }
/// 纸落在墙上的影子：太阳有点大，挪着画四十八遍
vertex ZV zsV(constant G &g [[buffer(2)]], constant Z *zs [[buffer(5)]], uint i [[vertex_id]], uint k [[instance_id]]) { constant Z &z = zs[k & 1u]; bool sky = k >= 96; float j = float((k % 96) >> 1) + 0.5, an = j * 2.39996, rr = (sky ? 1.25 : 0.16) * sqrt(j / 48.0); float3 l = sky ? normalize(float3(-0.12, 0.35, 1)) : g.sun.xyz, ax = normalize(cross(float3(0, 1, 0), l)), ay = cross(l, ax); l = normalize(l + ax * cos(an) * rr + ay * sin(an) * rr); float a = (i & 1u) ? 1 : -1, b = float(i >> 1) / 24.0 * 2 - 1; float3 p = zAt(z, a, b); ZV o; o.w = p - l * (p.z / l.z); o.pos = toScr(o.w, g); o.q = sky ? float2(0, 1) : float2(1, 0); o.n = 0; return o; }
fragment float4 zsF(ZV v [[stage_in]], constant G &g [[buffer(2)]]) { if (abs(v.w.x) < 7.2 && v.pos.y > g.seed * g.tint.w && v.pos.y < (g.seed + 62) * g.tint.w) discard_fragment(); return float4(v.q, 0, 0) / 48.0; }

struct Q4 { float4 pos [[position]]; float2 uv; };
vertex Q4 qV(uint i [[vertex_id]]) { float2 q = float2((i << 1) & 2, i & 2); Q4 o; o.pos = float4(q * float2(2, -2) + float2(-1, 1), 0, 1); o.uv = q; return o; }
/// 纸的影子（先画，垫在纸底下）
fragment float4 qS(Q4 i [[stage_in]], texture2d<float> t [[texture(0)]], constant G &g [[buffer(2)]]) { constexpr sampler s(filter::linear, address::clamp_to_edge); float2 sh = min(t.sample(s, i.uv).xy, 1.0); float k = (1 - sh.x * 0.155) * (1 - sh.y * 0.205); return float4(0, 0, 0, 1 - pow(k, 1 / 2.2)); }
/// 雾：盖在瓶子和墙上面
fragment float4 qF(Q4 i [[stage_in]], texture2d<float> see [[texture(0)]], texture2d<float> shd [[texture(1)]], texture2d<float> gr [[texture(2)]], constant G &g [[buffer(2)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float3 d = see.sample(s, i.uv).rgb; float w = shd.sample(s, i.uv).x, k = gr.sample(s, i.uv).z, L = d.x > 1e-5 ? d.y / d.x : 0; float3 c; float a;
    if (g.night > 0.5) { a = 1 - exp(-d.x * 0.17); float3 m = float3(1.0, 0.925, 0.805); c = pow(m * a * L * 0.62 + m * min(k, 3.0) * 0.20, float3(1 / 2.2)); return float4(min(c, 1.0), max(0.45 * a, max(c.x, max(c.y, c.z)) * 0.6)); }
    a = (1 - exp(-pow(d.x, 0.72) * 0.95)) * 0.90; float3 m = mix(float3(0.735, 0.748, 0.768), float3(0.968, 0.972, 0.978), smoothstep(0.30, 0.95, L)); float q = exp(-min(k, 2.2) * 0.105), sh = 1 - 0.045 * (1 - exp(-w * 0.8)); float3 o = m * a * q + smoothstep(0.8, 2.0, k) * 0.24; return float4(o, saturate(1 - (1 - a) * q * sh)); }

"""# }

@available(iOS 26.1, *)
@MainActor
final class XGSprayGPU {
    let dev: MTLDevice, queue: MTLCommandQueue; fileprivate let k: [String: MTLComputePipelineState], r: [String: MTLRenderPipelineState]
    private init(_ d: MTLDevice, _ q: MTLCommandQueue, _ k: [String: MTLComputePipelineState], _ r: [String: MTLRenderPipelineState]) { dev = d; queue = q; self.k = k; self.r = r }
    private static var one: XGSprayGPU?
    static func ready() async -> XGSprayGPU? {
        if let o = one { return o }; guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { return nil }
        let x: ([String: MTLComputePipelineState], [String: MTLRenderPipelineState])? = await Task.detached(priority: .userInitiated) {
            do { let l = try d.makeLibrary(source: XGSpraySource.metal, options: nil); var k: [String: MTLComputePipelineState] = [:], r: [String: MTLRenderPipelineState] = [:]
                for n in ["advect", "curl", "confine", "diverge", "jacobi", "project", "wipe", "born", "move"] { k[n] = try d.makeComputePipelineState(function: l.makeFunction(name: n)!) }
                func rp(_ n: String, _ v: String, _ f: String, _ pf: MTLPixelFormat, _ blend: Int, _ ms: Int = 1) throws { let p = MTLRenderPipelineDescriptor(); p.vertexFunction = l.makeFunction(name: v); p.fragmentFunction = l.makeFunction(name: f); p.rasterSampleCount = ms; let c = p.colorAttachments[0]!; c.pixelFormat = pf; if blend > 0 { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one; c.destinationRGBBlendFactor = blend == 1 ? .one : .oneMinusSourceAlpha; c.destinationAlphaBlendFactor = blend == 1 ? .one : .oneMinusSourceAlpha }; r[n] = try d.makeRenderPipelineState(descriptor: p) }
                try rp("see", "seeV", "seeF", .rgba16Float, 1); try rp("shd", "shdV", "seeF", .rgba16Float, 1); try rp("zs", "zsV", "zsF", .rgba16Float, 1); try rp("z", "zV", "zF", .bgra8Unorm, 2, 4); try rp("qs", "qV", "qS", .bgra8Unorm, 2, 4); try rp("qf", "qV", "qF", .bgra8Unorm, 2, 4); return (k, r) } catch { XGLog.note("spray", "喷雾的着色器没编过：\(error)"); return nil } }.value
        guard let x else { return nil }; one = XGSprayGPU(d, q, x.0, x.1); return one
    }
}

/// 盖在点开那一页最上面 490 点高的一层。坐标跟烤瓶子那台镜头一样：一厘米 20 点，板面在 y 372
@available(iOS 26.1, *)
@MainActor
final class XGSprayView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private struct G { var org = SIMD4<Float>(), noz = SIMD4<Float>(), dir = SIMD4<Float>(), cam = SIMD4<Float>(), f = SIMD4<Float>(), r = SIMD4<Float>(), u = SIMD4<Float>(), sun = SIMD4<Float>(), tint = SIMD4<Float>(); var t: Float = 0, dt: Float = 0, h: Float = 0, emit: Float = 0, night: Float = 0, k0: Float = 0, sub: Float = 1, seed: Float = 0; var n = SIMD4<UInt32>() }
    private struct Z { var c = SIMD4<Float>(), r = SIMD4<Float>(), u = SIMD4<Float>(), n = SIMD4<Float>(), h = SIMD4<Float>(), bd = SIMD4<Float>(), wet = SIMD4<Float>() }
    private typealias F3 = SIMD3<Float>
    static let HP: CGFloat = 490, LY: Float = 16.3, onT: Float = 0.60, len: Float = 0.27, total: Float = 4.4
    private let g0: XGSprayGPU, NX = 88, NY = 64, NZ = 56, NP = 60_000
    private var va, vb, vc, pa, pb, dv: MTLTexture!; private var den, ps: MTLBuffer!, see, shd, grain, zsT, ms: MTLTexture?, paper: [MTLTexture] = [], g = G(), link: CADisplayLink?, t0: CFTimeInterval = 0, clock: Float = -1, done: Float = 0, who = 0, left = false
    private let rest = [F3(3.95, 16.3 + 3.18, 0.17), F3(5.15, 16.3 + 2.93, 0.27)], hs: [Float] = [3.15, 2.9], rolls: [Float] = [0.055, -0.085]
    /// 纸上现在湿着多少（我、他）
    var wet: (Float, Float) = (0, 0) { didSet { once() } }
    var night = false { didSet { g.night = night ? 1 : 0; g.sun = SIMD4(simd_normalize(night ? F3(-0.55, 0.40, 0.74) : F3(-0.66, 0.62, 0.58)), 0); once() } }
    var busy: Bool { link != nil }; var onPress: ((Float) -> Void)?, onEnd: (() -> Void)?; private(set) var gpuMs: [Double] = []

    init(_ gpu: XGSprayGPU) {
        g0 = gpu; super.init(frame: .zero); let l = layer as! CAMetalLayer; l.device = gpu.dev; l.pixelFormat = .bgra8Unorm; l.framebufferOnly = true; l.isOpaque = false; l.maximumDrawableCount = 3; backgroundColor = .clear; isUserInteractionEnabled = false
        let VH: Float = 69.8, th = tan(10 * Float.pi / 180), look = F3(0, 0, 5), cam = look + F3(0, 4, VH / 2 / th), f = simd_normalize(look - cam), r = simd_normalize(simd_cross(f, F3(0, 1, 0))), up = simd_cross(r, f)
        g.cam = SIMD4(cam, 1396); g.f = SIMD4(f, 0); g.r = SIMD4(r, 0); g.u = SIMD4(up, 0); g.k0 = 1396 / th; g.h = 0.25; g.n = SIMD4(UInt32(NX), UInt32(NY), UInt32(NZ), UInt32(NP)); night = false; g.sun = SIMD4(simd_normalize(F3(-0.66, 0.62, 0.58)), 0); let w = simd_dot(F3(0, Self.LY, 10.5) - cam, f); g.seed = 1396 - simd_dot(F3(0, Self.LY, 10.5) - cam, up) * g.k0 / w
        paper = [pap("我", 3.15), pap(TXText.partner, 2.9)].compactMap { $0 }
    }
    required init?(coder: NSCoder) { nil }
    private func pap(_ s: String, _ hy: CGFloat) -> MTLTexture? { let w = 128, h = Int(128 * hy / 0.5), c = XGLab.ctx(w, h); c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); let k: CGFloat = 128, l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.init(kCTFontAttributeName as String): XGLab.font("xjsong.ttf", 0.62 * k, 400), .init(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.14, green: 0.12, blue: 0.11, alpha: 1)])), b = CTLineGetBoundsWithOptions(l, .useGlyphPathBounds); c.textPosition = CGPoint(x: CGFloat(w) / 2 - b.midX, y: CGFloat(h) - 0.72 * k - b.midY); CTLineDraw(l, c)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: true); d.usage = .shaderRead; d.storageMode = .shared; guard let t = g0.dev.makeTexture(descriptor: d), let q = g0.queue.makeCommandBuffer(), let e = q.makeBlitCommandEncoder() else { return nil }; t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: c.data!, bytesPerRow: w * 4); e.generateMipmaps(for: t); e.endEncoding(); q.commit(); return t }
    private func rooms() { if va != nil { return }; func t3(_ f: MTLPixelFormat) -> MTLTexture { let d = MTLTextureDescriptor(); d.textureType = .type3D; d.pixelFormat = f; d.width = NX; d.height = NY; d.depth = NZ; d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private; return g0.dev.makeTexture(descriptor: d)! }; va = t3(.rgba16Float); vb = t3(.rgba16Float); vc = t3(.rgba16Float); pa = t3(.r16Float); pb = t3(.r16Float); dv = t3(.r16Float); den = g0.dev.makeBuffer(length: NX * NY * NZ * 4, options: .storageModePrivate)!; ps = g0.dev.makeBuffer(length: 80 * NP, options: .storageModePrivate)! }
    override func layoutSubviews() { super.layoutSubviews(); once() }
    override func didMoveToWindow() { super.didMoveToWindow(); if window == nil { stop() } else { once() } }

    /// 喷：哪条纸（0 我 1 他）；喷头在瓶口上方哪里（厘米，从板面正中量）；朝左还是朝右
    func spray(_ i: Int, nozzle: SIMD2<Float>, left l: Bool) { guard link == nil else { return }; rooms(); who = i; left = l; let sx: Float = l ? -1 : 1; g.noz = SIMD4(nozzle.x, Self.LY + nozzle.y, 5.77, 0); g.dir = SIMD4(simd_normalize(F3(0.905 * sx, 0.07, 0.40)), 330); g.org = SIMD4(l ? nozzle.x - 17.7 : nozzle.x - 4.3, Self.LY + nozzle.y - 8.2, 0, 0); clock = 0; t0 = 0; done = 0
        if let b = g0.queue.makeCommandBuffer(), let e = b.makeComputeCommandEncoder() { var b0 = g; b0.t = Self.onT; b0.dt = Self.len; b0.seed = Float.random(in: 1...90); e.setComputePipelineState(g0.k["born"]!); e.setBuffer(ps, offset: 0, index: 0); e.setBytes(&b0, length: MemoryLayout<G>.stride, index: 2); e.dispatchThreadgroups(MTLSize(width: (NP + 63) / 64, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1)); e.endEncoding(); b.commit() }
        fresh = true; let k = CADisplayLink(target: self, selector: #selector(tick)); k.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); k.add(to: .main, forMode: .common); link = k; if offscreen != nil { k.isPaused = true } }
    private var fresh = false, waiting = false
    func stop() { link?.invalidate(); link = nil; clock = -1 }
    private func once() { guard link == nil, !waiting, window != nil, bounds.width > 1 else { return }; waiting = true; DispatchQueue.main.async { [weak self] in guard let self else { return }; self.waiting = false; if self.link == nil { self.draw(0) } } }
    @objc private func tick(_ l: CADisplayLink) { if t0 == 0 { t0 = l.targetTimestamp }; at(Float(l.targetTimestamp - t0)) }
    /// 喷到第几秒
    func at(_ T: Float) { clock = T; let on = Self.onT, p: Float = clock < on - 0.08 ? 0 : clock < on + 0.035 ? Self.ez((clock - on + 0.08) / 0.115) : clock < on + 0.28 ? 1 : max(0, 1 - Self.ez((clock - on - 0.28) / 0.17)); onPress?(p)
        var n = 0; if clock > on - 0.01 { while done < clock - on, n < 3 { done += 1 / 120; n += 1 }; if done < clock - on - 0.1 { done = clock - on } }
        if clock > on + 0.1 { let w = min(1, (clock - on) / (Self.len * 0.9)); if who == 0 { if wet.0 < w { quiet { wet.0 = w } } } else if wet.1 < w { quiet { wet.1 = w } } }
        draw(n); if clock > Self.total { stop(); onEnd?(); once() } }
    var offscreen: MTLTexture?          // 出样用
    private func quiet(_ f: () -> Void) { waiting = true; f(); waiting = false }
    private static func ez(_ x: Float) -> Float { let t = max(0, min(1, x)); return t * t * t * (t * (t * 6 - 15) + 10) }

    private func strips() -> [Z] { let C0: F3 = night ? F3(0.60, 0.57, 0.52) : F3(0.985, 0.975, 0.955); return (0..<2).map { k in var c = rest[k], roll = rolls[k], yaw: Float = 0, bend: Float = 0; let hy = hs[k], up = clock, sx: Float = left ? -1 : 1
        if k == who, clock >= 0 { let a = Self.ez((up - 0.08) / 0.42), b = Self.ez((up - 1.42) / 0.56), m = a * (1 - b); roll = rolls[k] + (-0.10 * sx - rolls[k]) * m; yaw = -0.72 * sx * m; let U = F3(-sin(roll), cos(roll), 0), n = F3(g.noz.x, g.noz.y, g.noz.z), d = F3(g.dir.x, g.dir.y, g.dir.z), C1 = n + d * 4.7 - U * (hy - 1.35), Q = left ? F3((rest[k].x + C1.x) / 2, rest[k].y + 4.5, 9.5) : rest[k] + F3(1.1, 1.2, 8.2), s = 1 - m; c = rest[k] * s * s + Q * 2 * s * m + C1 * m * m; c += F3(0.05 * sin(up * 2.1), 0.06 * sin(up * 2.7 + 1), 0) * m; let ts = up - Self.onT
            if ts > 0 { if ts < Self.len { bend = 1.15 * (1 - exp(-ts / 0.045)) * (1 + 0.10 * sin(ts * 95)) } else { let q = ts - Self.len; bend = 1.15 * exp(-q / 0.17) * cos(q * 27) } } }
        let cr = cos(roll), sr = sin(roll), cy = cos(yaw), sy = sin(yaw); func Y(_ p: F3) -> F3 { F3(cy * p.x + sy * p.z, p.y, -sy * p.x + cy * p.z) }; var z = Z(); z.c = SIMD4(c, C0.y); z.r = SIMD4(Y(F3(cr, sr, 0)), C0.x); z.u = SIMD4(Y(F3(-sr, cr, 0)), C0.z); z.n = SIMD4(Y(F3(0, 0, 1)), 0); z.h = SIMD4(0.5, hy, 0, 0); z.bd = SIMD4(g.dir.x, g.dir.y, g.dir.z, bend); let w = k == 0 ? wet.0 : wet.1, so = k == who && clock >= 0 ? min(1, max(0, clock - Self.onT - 0.1) / 0.8) : 1; z.wet = SIMD4(w, 0.62 + 0.20 * so, 1.35, so); return z } }
    private func target(_ t: inout MTLTexture?, _ w: Int, _ h: Int, _ f: MTLPixelFormat, ms n: Int = 1) -> MTLTexture { if let t, t.width == w, t.height == h { return t }; let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false); d.usage = n > 1 ? .renderTarget : [.renderTarget, .shaderRead]; if n > 1 { d.textureType = .type2DMultisample; d.sampleCount = n
            #if targetEnvironment(simulator)
            d.storageMode = .private
            #else
            d.storageMode = .memoryless
            #endif
        } else { d.storageMode = .private }; t = g0.dev.makeTexture(descriptor: d)!; return t! }
    private func pass(_ b: MTLCommandBuffer, _ t: MTLTexture) -> MTLRenderCommandEncoder? { let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = t; d.colorAttachments[0].loadAction = .clear; d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); d.colorAttachments[0].storeAction = .store; return b.makeRenderCommandEncoder(descriptor: d) }
    private func go(_ e: MTLComputeCommandEncoder, _ n: String, _ t: [MTLTexture]) { e.setComputePipelineState(g0.k[n]!); for (i, x) in t.enumerated() { e.setTexture(x, index: i) }; e.dispatchThreadgroups(MTLSize(width: NX / 8, height: NY / 8, depth: NZ / 4), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 4)) }
    private func draw(_ steps: Int) {
        let ml = layer as! CAMetalLayer, sc = offscreen == nil ? window?.screen.scale ?? 3 : 3, sz = CGSize(width: (bounds.width * sc).rounded(), height: (bounds.height * sc).rounded()); guard sz.width > 1, paper.count == 2 else { return }; if ml.drawableSize != sz { ml.drawableSize = sz; ml.contentsScale = sc }
        guard let b = g0.queue.makeCommandBuffer() else { return }; let GS = MemoryLayout<G>.stride, ZS = MemoryLayout<Z>.stride; g.tint.w = Float(sz.width) / 880; var zz = strips(), mist = clock > Self.onT - 0.01
        if steps > 0, let e = b.makeComputeCommandEncoder() { if fresh { fresh = false }
            for i in 0..<steps { g.dt = 1 / 120; g.t = Self.onT + done - Float(steps - i) / 120; let et = (g.t - Self.onT) / Self.len; g.emit = et >= 0 && et < 1 ? min(1, et * 12) * min(1, (1 - et) * 5) : 0
                e.setBytes(&g, length: GS, index: 0); e.setBuffer(den, offset: 0, index: 1); e.setBytes(&g, length: GS, index: 2); go(e, "advect", [va, vb]); go(e, "curl", [vb, vc]); go(e, "confine", [vc, vb, va]); go(e, "diverge", [va, dv]); for _ in 0..<6 { go(e, "jacobi", [pa, dv, pb]); go(e, "jacobi", [pb, dv, pa]) }; go(e, "project", [pa, va, vb]); swap(&va, &vb)
                e.setComputePipelineState(g0.k["wipe"]!); e.dispatchThreadgroups(MTLSize(width: NX * NY * NZ / 256, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1))
                e.setComputePipelineState(g0.k["move"]!); e.setBytes(&zz, length: ZS * 2, index: 5); e.setBuffer(ps, offset: 0, index: 0); e.setTexture(va, index: 0); e.dispatchThreadgroups(MTLSize(width: (NP + 63) / 64, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1)) }
            e.endEncoding() } else if clock < Self.onT { mist = false }
        let w2 = Int(sz.width) / 3, h2 = Int(sz.height) / 3, S = target(&see, w2, h2, .rgba16Float), H = target(&shd, w2 / 2, h2 / 2, .rgba16Float), R = target(&grain, Int(sz.width) / 2, Int(sz.height) / 2, .rgba16Float), T = target(&zsT, w2, h2, .rgba16Float), M = target(&ms, Int(sz.width), Int(sz.height), .bgra8Unorm, ms: 4)
        if mist { for (t, p, w) in [(S, "see", Float(0)), (R, "see", 1), (H, "shd", 0)] where !(night && p == "shd") { if let e = pass(b, t) { var s = SIMD4<Float>(Float(t.width) / 880, w, 0, 0); e.setRenderPipelineState(g0.r[p]!); e.setVertexBuffer(ps, offset: 0, index: 0); e.setVertexBuffer(den, offset: 0, index: 1); e.setVertexBytes(&zz, length: ZS * 2, index: 5); e.setVertexBytes(&g, length: GS, index: 2); e.setVertexBytes(&s, length: 16, index: 7); e.setFragmentBytes(&g, length: GS, index: 2); e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: NP); e.endEncoding() } } }
        if !night, let e = pass(b, T) { var gz = g; gz.tint.w = Float(w2) / 880; e.setRenderPipelineState(g0.r["zs"]!); e.setVertexBytes(&g, length: GS, index: 2); e.setFragmentBytes(&gz, length: GS, index: 2); e.setVertexBytes(&zz, length: ZS * 2, index: 5); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 50, instanceCount: 192); e.endEncoding() }
        let dr = offscreen == nil ? ml.nextDrawable() : nil; guard let out = offscreen ?? dr?.texture else { b.commit(); return }; let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = M; d.colorAttachments[0].resolveTexture = out; d.colorAttachments[0].loadAction = .clear; d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); d.colorAttachments[0].storeAction = .multisampleResolve
        if let e = b.makeRenderCommandEncoder(descriptor: d) { e.setVertexBytes(&g, length: GS, index: 2); e.setFragmentBytes(&g, length: GS, index: 2); if !night { e.setRenderPipelineState(g0.r["qs"]!); e.setFragmentTexture(T, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }
            e.setRenderPipelineState(g0.r["z"]!); for k in zz[0].c.z > zz[1].c.z ? [1, 0] : [0, 1] { var one = zz[k]; e.setVertexBytes(&one, length: ZS, index: 5); e.setFragmentBytes(&one, length: ZS, index: 6); e.setFragmentTexture(paper[k], index: 0); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 50) }
            if mist { e.setRenderPipelineState(g0.r["qf"]!); e.setFragmentTexture(S, index: 0); e.setFragmentTexture(night ? S : H, index: 1); e.setFragmentTexture(R, index: 2); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }; e.endEncoding() }
        b.addCompletedHandler { [weak self] b in let ms = (b.gpuEndTime - b.gpuStartTime) * 1000; DispatchQueue.main.async { MainActor.assumeIsolated { guard let self else { return }; self.gpuMs.append(ms); if self.gpuMs.count > 900 { self.gpuMs.removeFirst(300) } } } }
        if let dr { b.present(dr) }; b.commit(); if offscreen != nil { b.waitUntilCompleted() }
    }
}
