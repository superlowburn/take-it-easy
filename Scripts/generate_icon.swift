import AppKit
import CoreGraphics
import Foundation

// Generates a bespoke Apple-grade 1024x1024 macOS squircle App Icon (AppIcon.iconset)
// Luminous twilight indigo-to-solstice-amber glass horizon & serene aperture prism.

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1])
let fm = FileManager.default
try? fm.removeItem(at: iconsetURL)
try fm.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixelSize, height: pixelSize)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("No CGContext") }

    let s = CGFloat(pixelSize)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS standard icon inset (~8% margin) + continuous squircle silhouette
    let inset = s * 0.095
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle outer drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.04, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.34))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(srgbRed: 0.07, green: 0.08, blue: 0.16, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle interior
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let cs = CGColorSpace(name: CGColorSpace.sRGB)!

    // Deep Atmospheric Twilight Sky Gradient
    let bgGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.07, green: 0.08, blue: 0.20, alpha: 1.0),
            CGColor(srgbRed: 0.16, green: 0.15, blue: 0.36, alpha: 1.0),
            CGColor(srgbRed: 0.38, green: 0.24, blue: 0.44, alpha: 1.0),
            CGColor(srgbRed: 0.78, green: 0.43, blue: 0.36, alpha: 1.0),
        ] as CFArray,
        locations: [0.0, 0.36, 0.72, 1.0]
    )!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [])

    // Warm Solstice Sun Glow Radiant Halo (lower-center horizon)
    let sunCenter = CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.34)
    let haloGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 1.0, green: 0.87, blue: 0.62, alpha: 0.92),
            CGColor(srgbRed: 0.98, green: 0.63, blue: 0.38, alpha: 0.52),
            CGColor(srgbRed: 0.60, green: 0.32, blue: 0.56, alpha: 0.0),
        ] as CFArray,
        locations: [0.0, 0.42, 1.0]
    )!
    ctx.drawRadialGradient(haloGrad, startCenter: sunCenter, startRadius: 0, endCenter: sunCenter, endRadius: rect.width * 0.56, options: [])

    // Cool Specular Glass Ribbon (Upper-Left)
    let topGlow = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.55, green: 0.76, blue: 1.0, alpha: 0.28),
            CGColor(srgbRed: 0.55, green: 0.76, blue: 1.0, alpha: 0.0),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        topGlow,
        startCenter: CGPoint(x: rect.minX + rect.width * 0.24, y: rect.maxY - rect.height * 0.16),
        startRadius: 0,
        endCenter: CGPoint(x: rect.minX + rect.width * 0.24, y: rect.maxY - rect.height * 0.16),
        endRadius: rect.width * 0.5,
        options: []
    )

    // Translucent Frosted Horizon Lens (Lower Half)
    let glassRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.40)
    let glassGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.10, green: 0.08, blue: 0.20, alpha: 0.52),
            CGColor(srgbRed: 0.14, green: 0.12, blue: 0.26, alpha: 0.72),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(glassGrad, start: CGPoint(x: glassRect.midX, y: glassRect.maxY), end: CGPoint(x: glassRect.midX, y: glassRect.minY), options: [])

    // Horizon Specular Hairline
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 0.93, blue: 0.82, alpha: 0.42))
    ctx.setLineWidth(max(1, s * 0.004))
    ctx.move(to: CGPoint(x: rect.minX, y: glassRect.maxY))
    ctx.addLine(to: CGPoint(x: rect.maxX, y: glassRect.maxY))
    ctx.strokePath()

    // Iconic Serene Eye / Aperture Emblem in Crystalline White Glass
    let eyeCenter = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
    let eyeW = rect.width * 0.56
    let eyeH = rect.height * 0.30

    let eyePath = CGMutablePath()
    eyePath.move(to: CGPoint(x: eyeCenter.x - eyeW * 0.5, y: eyeCenter.y))
    eyePath.addQuadCurve(
        to: CGPoint(x: eyeCenter.x + eyeW * 0.5, y: eyeCenter.y),
        control: CGPoint(x: eyeCenter.x, y: eyeCenter.y + eyeH)
    )
    eyePath.addQuadCurve(
        to: CGPoint(x: eyeCenter.x - eyeW * 0.5, y: eyeCenter.y),
        control: CGPoint(x: eyeCenter.x, y: eyeCenter.y - eyeH)
    )
    eyePath.closeSubpath()

    // Translucent Glass Fill for the Eye Aperture
    ctx.saveGState()
    ctx.addPath(eyePath)
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.17))
    ctx.fillPath()
    ctx.addPath(eyePath)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.88))
    ctx.setLineWidth(max(2, s * 0.026))
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Luminous Solstice Iris Orb
    let irisRadius = rect.width * 0.115
    let irisGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 1.0, green: 0.98, blue: 0.90, alpha: 1.0),
            CGColor(srgbRed: 0.99, green: 0.78, blue: 0.48, alpha: 1.0),
            CGColor(srgbRed: 0.86, green: 0.48, blue: 0.54, alpha: 1.0),
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: eyeCenter.x - irisRadius, y: eyeCenter.y - irisRadius, width: irisRadius * 2, height: irisRadius * 2))
    ctx.clip()
    ctx.drawRadialGradient(
        irisGrad,
        startCenter: CGPoint(x: eyeCenter.x - irisRadius * 0.25, y: eyeCenter.y + irisRadius * 0.25),
        startRadius: 0,
        endCenter: eyeCenter,
        endRadius: irisRadius * 1.15,
        options: []
    )
    ctx.restoreGState()

    // Subtle Crystalline Inner Pupil Highlight
    let specR = irisRadius * 0.30
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.92))
    ctx.fillEllipse(in: CGRect(
        x: eyeCenter.x - irisRadius * 0.34 - specR * 0.5,
        y: eyeCenter.y + irisRadius * 0.32 - specR * 0.5,
        width: specR,
        height: specR
    ))

    // Top-Lit Glass Squircle Rim Specular Highlight
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.34))
    ctx.setLineWidth(max(1.5, s * 0.012))
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in sizes {
    let rep = renderIcon(pixelSize: px)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: iconsetURL.appendingPathComponent(name))
}
print("Generated iconset at \(iconsetURL.path)")
