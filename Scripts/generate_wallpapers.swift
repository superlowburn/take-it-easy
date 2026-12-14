import AppKit
import CoreGraphics
import Foundation

// Generates 6 bespoke 2560x1600 Apple-Studio-grade atmospheric wallpapers with
// sculptural soft light fields and subtle analog film-grain dithering (zero banding!).

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

struct WallpaperSpec {
    let filename: String
    let baseTop: (Double, Double, Double)
    let baseBottom: (Double, Double, Double)
    let glow1: (x: Double, y: Double, r: Double, color: (Double, Double, Double), alpha: Double)
    let glow2: (x: Double, y: Double, r: Double, color: (Double, Double, Double), alpha: Double)
    let glow3: (x: Double, y: Double, r: Double, color: (Double, Double, Double), alpha: Double)
    let ribbonColor: (Double, Double, Double)
    let ribbonAlpha: Double
    let grain: Double
}

let specs: [WallpaperSpec] = [
    // 1. Solstice Silk — Take it easy (warm apricot-plum silk horizon)
    WallpaperSpec(
        filename: "solstice_silk.jpg",
        baseTop: (0.11, 0.08, 0.21),
        baseBottom: (0.24, 0.13, 0.22),
        glow1: (0.72, 0.34, 0.72, (0.95, 0.62, 0.42), 0.72),
        glow2: (0.26, 0.70, 0.68, (0.58, 0.32, 0.56), 0.62),
        glow3: (0.52, 0.18, 0.50, (0.99, 0.84, 0.62), 0.32),
        ribbonColor: (1.0, 0.78, 0.58),
        ribbonAlpha: 0.16,
        grain: 1.6
    ),
    // 2. Glacier Monolith — Deep Work (serene architectural slate & glacial blue)
    WallpaperSpec(
        filename: "glacier_monolith.jpg",
        baseTop: (0.04, 0.08, 0.15),
        baseBottom: (0.08, 0.15, 0.24),
        glow1: (0.24, 0.72, 0.75, (0.18, 0.46, 0.74), 0.68),
        glow2: (0.78, 0.30, 0.65, (0.36, 0.70, 0.90), 0.46),
        glow3: (0.50, 0.52, 0.55, (0.11, 0.28, 0.48), 0.50),
        ribbonColor: (0.68, 0.88, 1.0),
        ribbonAlpha: 0.14,
        grain: 1.5
    ),
    // 3. Linen Sun — Reading (warm sunlit cream parchment & honey ochre)
    WallpaperSpec(
        filename: "linen_sun.jpg",
        baseTop: (0.86, 0.79, 0.67),
        baseBottom: (0.75, 0.62, 0.47),
        glow1: (0.70, 0.72, 0.80, (0.98, 0.93, 0.84), 0.78),
        glow2: (0.24, 0.30, 0.70, (0.84, 0.56, 0.34), 0.52),
        glow3: (0.48, 0.54, 0.60, (0.95, 0.83, 0.64), 0.45),
        ribbonColor: (1.0, 0.96, 0.88),
        ribbonAlpha: 0.24,
        grain: 2.0
    ),
    // 4. Velvet Horizon — Evening (deep midnight indigo + warm dusk rose-amber glow)
    WallpaperSpec(
        filename: "velvet_horizon.jpg",
        baseTop: (0.03, 0.04, 0.11),
        baseBottom: (0.08, 0.06, 0.19),
        glow1: (0.68, 0.26, 0.68, (0.42, 0.30, 0.68), 0.66),
        glow2: (0.28, 0.68, 0.62, (0.18, 0.20, 0.50), 0.58),
        glow3: (0.76, 0.20, 0.42, (0.88, 0.52, 0.46), 0.34),
        ribbonColor: (0.76, 0.68, 1.0),
        ribbonAlpha: 0.12,
        grain: 1.5
    ),
    // 5. Architectural Stone — Paper & Ink (serene matte gallery warm stone)
    WallpaperSpec(
        filename: "architectural_stone.jpg",
        baseTop: (0.84, 0.83, 0.81),
        baseBottom: (0.70, 0.70, 0.69),
        glow1: (0.30, 0.76, 0.78, (0.95, 0.95, 0.93), 0.75),
        glow2: (0.76, 0.26, 0.70, (0.56, 0.57, 0.58), 0.48),
        glow3: (0.52, 0.48, 0.60, (0.86, 0.86, 0.85), 0.40),
        ribbonColor: (1.0, 1.0, 1.0),
        ribbonAlpha: 0.20,
        grain: 2.2
    ),
    // 6. Ember Void — Darkroom (near-black obsidian with subtle crimson ember)
    WallpaperSpec(
        filename: "ember_void.jpg",
        baseTop: (0.02, 0.012, 0.015),
        baseBottom: (0.05, 0.015, 0.018),
        glow1: (0.65, 0.28, 0.62, (0.44, 0.09, 0.08), 0.62),
        glow2: (0.25, 0.66, 0.58, (0.24, 0.05, 0.06), 0.48),
        glow3: (0.72, 0.22, 0.35, (0.72, 0.22, 0.12), 0.28),
        ribbonColor: (0.85, 0.28, 0.20),
        ribbonAlpha: 0.10,
        grain: 1.3
    ),
]

let width = 2560
let height = 1600
let cs = CGColorSpace(name: CGColorSpace.sRGB)!

func makeColor(_ rgb: (Double, Double, Double), _ a: Double) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat(rgb.0), CGFloat(rgb.1), CGFloat(rgb.2), CGFloat(a)])!
}

for spec in specs {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: width * 4,
        bitsPerPixel: 32
    )!
    rep.size = NSSize(width: width, height: height)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let w = CGFloat(width), h = CGFloat(height)

    // 1. Base vertical atmospheric gradient
    let baseGrad = CGGradient(
        colorsSpace: cs,
        colors: [makeColor(spec.baseTop, 1), makeColor(spec.baseBottom, 1)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(baseGrad, start: CGPoint(x: w * 0.15, y: h), end: CGPoint(x: w * 0.85, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    // 2. Sculptural multi-point radial light fields
    for g in [spec.glow1, spec.glow2, spec.glow3] {
        let center = CGPoint(x: w * CGFloat(g.x), y: h * CGFloat(g.y))
        let radius = max(w, h) * CGFloat(g.r)
        let grad = CGGradient(
            colorsSpace: cs,
            colors: [makeColor(g.color, g.alpha), makeColor(g.color, g.alpha * 0.35), makeColor(g.color, 0)] as CFArray,
            locations: [0, 0.45, 1]
        )!
        ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    // 3. Sweeping Apple-Studio architectural glass curve
    ctx.saveGState()
    let wave = CGMutablePath()
    wave.move(to: CGPoint(x: -w * 0.1, y: h * 0.38))
    wave.addCurve(
        to: CGPoint(x: w * 1.1, y: h * 0.62),
        control1: CGPoint(x: w * 0.32, y: h * 0.78),
        control2: CGPoint(x: w * 0.66, y: h * 0.16)
    )
    wave.addLine(to: CGPoint(x: w * 1.1, y: -h * 0.1))
    wave.addLine(to: CGPoint(x: -w * 0.1, y: -h * 0.1))
    wave.closeSubpath()
    ctx.addPath(wave)
    ctx.clip()

    let ribGrad = CGGradient(
        colorsSpace: cs,
        colors: [makeColor(spec.ribbonColor, spec.ribbonAlpha), makeColor(spec.ribbonColor, 0)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(ribGrad, start: CGPoint(x: w * 0.5, y: h * 0.72), end: CGPoint(x: w * 0.5, y: h * 0.10), options: [])
    ctx.restoreGState()

    // Second opposing subtle fold
    ctx.saveGState()
    let wave2 = CGMutablePath()
    wave2.move(to: CGPoint(x: -w * 0.1, y: h * 0.68))
    wave2.addCurve(
        to: CGPoint(x: w * 1.1, y: h * 0.32),
        control1: CGPoint(x: w * 0.35, y: h * 0.25),
        control2: CGPoint(x: w * 0.68, y: h * 0.82)
    )
    wave2.addLine(to: CGPoint(x: w * 1.1, y: h * 1.1))
    wave2.addLine(to: CGPoint(x: -w * 0.1, y: h * 1.1))
    wave2.closeSubpath()
    ctx.addPath(wave2)
    ctx.clip()

    let ribGrad2 = CGGradient(
        colorsSpace: cs,
        colors: [makeColor(spec.ribbonColor, spec.ribbonAlpha * 0.65), makeColor(spec.ribbonColor, 0)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(ribGrad2, start: CGPoint(x: w * 0.45, y: h * 0.28), end: CGPoint(x: w * 0.55, y: h * 0.90), options: [])
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()

    // 4. Fine analog film-grain dithering (eliminates 8-bit gradient banding completely!)
    if let ptr = rep.bitmapData {
        let totalPixels = width * height
        var seed: UInt64 = 0x9E3779B97F4A7C15 ^ UInt64(spec.filename.hashValue & 0x7FFFFFFF)
        let grainScale = spec.grain
        for i in 0..<totalPixels {
            // Fast xorshift64* PRNG
            seed ^= seed >> 12
            seed ^= seed << 25
            seed ^= seed >> 27
            let rand = Double(Int64(bitPattern: seed & 0xFF) - 128) / 128.0 * grainScale
            let delta = Int(rand.rounded())
            let offset = i * 4
            ptr[offset] = UInt8(clamping: Int(ptr[offset]) + delta)
            ptr[offset + 1] = UInt8(clamping: Int(ptr[offset + 1]) + delta)
            ptr[offset + 2] = UInt8(clamping: Int(ptr[offset + 2]) + delta)
        }
    }

    let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.94])!
    try jpegData.write(to: outputDir.appendingPathComponent(spec.filename))
    print("Generated \(spec.filename) (\(jpegData.count / 1024) KB)")
}
