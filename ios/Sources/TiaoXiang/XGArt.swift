import ImageIO
import Metal
import UIKit

// 香水 · 图从哪来：包里 XGArt/ 下面的 heic。灰图（瓶子零件、杯子）是数据不是照片，读出来就是一格一格的数。

@available(iOS 26.1, *)
enum XGLog { static func note(_ k: String, _ m: String) { NSLog("[香水] %@：%@", k, m) } }

@available(iOS 26.1, *)
final class XGArt: XGTiles, @unchecked Sendable {
    static let shared = XGArt()
    private let lock = NSLock(); private var lastGray: [String: (px: [UInt8], w: Int, h: Int)] = [:], order: [String] = []
    static func url(_ n: String) -> URL? { for e in ["heic", "png"] { if let u = Bundle.module.url(forResource: "xg_" + n, withExtension: e, subdirectory: "Art") { return u } }; return nil }
    static func cg(_ n: String) -> CGImage? { guard let u = url(n), let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { XGLog.note("art", "没有图 \(n)"); return nil }; return CGImageSourceCreateImageAtIndex(s, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) }
    /// 一张图，解好了再给（主线程不用等）
    static func image(_ n: String, scale: CGFloat = 3) -> UIImage? { cg(n).map { UIImage(cgImage: $0, scale: scale, orientation: .up) } }
    func gray(_ n: String) -> (px: [UInt8], w: Int, h: Int)? {
        lock.lock(); if let g = lastGray[n] { lock.unlock(); return g }; lock.unlock()
        guard let i = Self.cg(n) else { return nil }; let w = i.width, h = i.height; var p = [UInt8](repeating: 0, count: w * h)
        let ok = p.withUnsafeMutableBytes { b -> Bool in guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: i.colorSpace?.model == .monochrome ? i.colorSpace! : CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return false }; c.setBlendMode(.copy); c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return true }; guard ok else { return nil }
        let g = (px: p, w: w, h: h); lock.lock(); lastGray[n] = g; order.append(n); while order.count > 10 { lastGray[order.removeFirst()] = nil }; lock.unlock(); return g }
    func forget() { lock.lock(); lastGray = [:]; order = []; lock.unlock() }
    /// 灰图 → 显卡上一张单色图
    func grayTexture(_ n: String, _ d: MTLDevice) -> MTLTexture? { guard let g = gray(n) else { return nil }; let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: g.w, height: g.h, mipmapped: false); t.usage = .shaderRead; t.storageMode = .shared; guard let x = d.makeTexture(descriptor: t) else { return nil }; x.replace(region: MTLRegionMake2D(0, 0, g.w, g.h), mipmapLevel: 0, withBytes: g.px, bytesPerRow: g.w); return x }
    /// 彩图里切一块（点，440 宽）→ 显卡
    static func texture(_ i: CGImage, crop r: CGRect, _ d: MTLDevice) -> MTLTexture? { let k = CGFloat(i.width) / 440, b = CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k).integral; guard let c = i.cropping(to: b) else { return nil }; let x = XGLab.ctx(c.width, c.height); x.draw(c, in: CGRect(x: 0, y: 0, width: c.width, height: c.height)); let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: c.width, height: c.height, mipmapped: false); t.usage = .shaderRead; t.storageMode = .shared; guard let o = d.makeTexture(descriptor: t) else { return nil }; o.replace(region: MTLRegionMake2D(0, 0, c.width, c.height), mipmapLevel: 0, withBytes: x.data!, bytesPerRow: c.width * 4); return o }
}
