import AppKit
import CoreGraphics
import Foundation

// MARK: - 256-Entry Hardware RGB LUT Color-Grading Engine (Zero Alpha-Fog, Pure Ink Blacks)

/// Pure mathematical LUT generator + smooth 60fps hardware display transfer animator.
/// Uses `CGSetDisplayTransferByTable` so pure black (0.0) stays pure ink-black (0.0)
/// while highlights, warmth, contrast, white-point softness, and extra-dim transform cleanly
/// at the display scanout level.
final class ColorGradeEngine {
    static let tableSize = 256

    struct RGBTables: Equatable {
        var r: [CGGammaValue]
        var g: [CGGammaValue]
        var b: [CGGammaValue]

        static let identity: RGBTables = {
            let linear = (0..<ColorGradeEngine.tableSize).map { CGGammaValue($0) / CGGammaValue(ColorGradeEngine.tableSize - 1) }
            return RGBTables(r: linear, g: linear, b: linear)
        }()

        var isIdentity: Bool {
            for i in [0, 64, 128, 192, 255] {
                let expected = Float(i) / 255.0
                if abs(r[i] - expected) > 0.004 || abs(g[i] - expected) > 0.004 || abs(b[i] - expected) > 0.004 {
                    return false
                }
            }
            return true
        }

        static func lerp(_ a: RGBTables, _ b: RGBTables, t: Float) -> RGBTables {
            let clamped = min(max(t, 0), 1)
            var r = [CGGammaValue](repeating: 0, count: ColorGradeEngine.tableSize)
            var g = [CGGammaValue](repeating: 0, count: ColorGradeEngine.tableSize)
            var bl = [CGGammaValue](repeating: 0, count: ColorGradeEngine.tableSize)
            for i in 0..<ColorGradeEngine.tableSize {
                r[i] = a.r[i] + (b.r[i] - a.r[i]) * clamped
                g[i] = a.g[i] + (b.g[i] - a.g[i]) * clamped
                bl[i] = a.b[i] + (b.b[i] - a.b[i]) * clamped
            }
            return RGBTables(r: r, g: g, b: bl)
        }
    }

    private var currentTables: RGBTables = .identity
    private var startTables: RGBTables = .identity
    private var targetTables: RGBTables = .identity
    private var targetDisplayIDs: [CGDirectDisplayID] = []
    private var animationTimer: Timer?
    private var animationStart: CFTimeInterval = 0
    private var animationDuration: CFTimeInterval = 0.28
    private var isModified = false

    deinit {
        animationTimer?.invalidate()
    }

    // MARK: - Pure LUT Synthesis (Testable Headlessly!)

    static func buildTables(for display: DisplayProfile) -> RGBTables {
        let count = tableSize
        var rOut = [CGGammaValue](repeating: 0, count: count)
        var gOut = [CGGammaValue](repeating: 0, count: count)
        var bOut = [CGGammaValue](repeating: 0, count: count)

        // 1. Kelvin White-Point Multipliers (Black-Preserving Multiplicative Channel Gains)
        var gainR: Double = 1.0
        var gainG: Double = 1.0
        var gainB: Double = 1.0

        if display.kelvinEnabled {
            let wp = KelvinScience.whitePointRGB(kelvin: display.kelvin)
            // Keep neutral 6500K cleanly at (1,1,1); smoothly shape warmth/coolness
            gainR = wp.r
            gainG = wp.g
            gainB = wp.b
        }

        // 2. Cinema Color Grade Channel Shaping
        let grade = display.colorGrade
        var gammaR: Double = 1.0
        var gammaG: Double = 1.0
        var gammaB: Double = 1.0
        var sCurveStrength: Double = 0.0
        var paperSoftness: Double = Double(display.whiteSoftness)

        switch grade {
        case .natural:
            break
        case .candlelight:
            // Rich golden highlights with deep velvet shadows (slight warm midtone curve, clean black floor)
            gainR = min(1.0, gainR * 1.0)
            gainG *= 0.87
            gainB *= 0.64
            gammaR = 0.96
            gammaG = 1.02
            gammaB = 1.12
            sCurveStrength = 0.08
        case .warmPaper:
            // Soft book-like white ceiling & gentle low-glare midtones
            gainR *= 0.98
            gainG *= 0.92
            gainB *= 0.78
            paperSoftness = max(paperSoftness, 0.14)
            gammaG = 0.99
            gammaB = 1.05
        case .velvetDusk:
            // Cool deep plum-indigo shadows melting into warm amber-ivory highlights
            gainR *= 0.94
            gainG *= 0.86
            gainB *= 0.90
            gammaR = 1.03
            gammaG = 1.08
            gammaB = 0.94
            sCurveStrength = 0.10
        case .nordicDaylight:
            // Crisp high-clarity daylight with subtle micro-contrast punch
            gainR *= 0.95
            gainG *= 0.98
            gainB = min(1.0, gainB * 1.0)
            sCurveStrength = 0.14
        case .darkroomRed:
            // True astronomer darkroom red-shift: preserves night vision, eliminates blue & most green
            gainR = min(1.0, gainR)
            gainG *= 0.24
            gainB *= 0.06
            gammaG = 1.35
            gammaB = 1.6
        case .eInkMatte:
            // Matte e-reader paper transfer: slightly softer top white + crisp midtone ink contrast
            paperSoftness = max(paperSoftness, 0.10)
            sCurveStrength = 0.18
        }

        // 3. User Contrast & Black-Preserving Extra Dim
        let contrast = min(max(Double(display.contrast), 0.75), 1.30)
        // Extra Dim scales the white ceiling cleanly downward while keeping black = 0.0!
        let dimCeiling = display.extraDimEnabled ? (1.0 - min(max(Double(display.extraDim), 0), 0.65)) : 1.0
        // Highlight softness gently rolls off harsh peak whites (0.0 -> 0.35 ceiling roll)
        let highlightCeiling = 1.0 - min(max(paperSoftness, 0), 0.35) * 0.45
        let totalCeiling = max(0.28, dimCeiling * highlightCeiling)

        let contrastPower = 1.0 / contrast // contrast > 1 darkens shadows slightly & punches mids; < 1 softens glare

        for i in 0..<count {
            let x = Double(i) / Double(count - 1) // 0.0 ... 1.0

            // Apply gentle cinema S-curve if grade requests punch
            var base = x
            if sCurveStrength > 0.001 {
                let sCurve = x * x * (3.0 - 2.0 * x) // smoothstep S-curve
                base = x + (sCurve - x) * sCurveStrength
            }

            // Apply user contrast curve around midpoint 0.5 while anchoring 0.0 -> 0.0!
            if abs(contrast - 1.0) > 0.005 {
                if contrast < 1.0 {
                    // Low-glare soft contrast: compresses harsh extremes gently without lifting true black
                    let soft = pow(base, 0.85 + 0.15 * contrast)
                    base = base + (soft - base) * (1.0 - contrast) * 1.5
                } else {
                    let punched = pow(base, contrastPower)
                    base = base + (punched - base) * 0.65
                }
            }

            // Per-channel black-preserving gamma + gain + ceiling
            let rv = pow(max(0, min(1, base)), gammaR) * gainR * totalCeiling
            let gv = pow(max(0, min(1, base)), gammaG) * gainG * totalCeiling
            let bv = pow(max(0, min(1, base)), gammaB) * gainB * totalCeiling

            rOut[i] = CGGammaValue(max(0, min(1, rv)))
            gOut[i] = CGGammaValue(max(0, min(1, gv)))
            bOut[i] = CGGammaValue(max(0, min(1, bv)))
        }

        // Guarantee pure ink-black floor: index 0 is ALWAYS exactly 0.0!
        rOut[0] = 0
        gOut[0] = 0
        bOut[0] = 0

        return RGBTables(r: rOut, g: gOut, b: bOut)
    }

    // MARK: - Hardware Application with Smooth 60fps Crossfade

    func apply(display: DisplayProfile?, animated: Bool) {
        animationTimer?.invalidate()
        animationTimer = nil

        guard let display else {
            restore(animated: animated)
            return
        }

        let nextTables = Self.buildTables(for: display)
        if nextTables.isIdentity {
            restore(animated: animated)
            return
        }

        let screens = BuiltInDisplay.targetScreens(includeExternal: display.includeExternalDisplays)
        let ids = screens.map(\.displayID)
        guard !ids.isEmpty else {
            restore(animated: false)
            return
        }

        // If external displays were previously tinted and are now excluded, restore them cleanly
        let removedIDs = Set(targetDisplayIDs).subtracting(ids)
        if !removedIDs.isEmpty {
            writeTables(.identity, to: Array(removedIDs))
        }

        targetDisplayIDs = ids
        isModified = true

        if animated {
            animate(to: nextTables, on: ids, restoreOnFinish: false)
        } else {
            currentTables = nextTables
            writeTables(nextTables, to: ids)
        }
    }

    func restore(animated: Bool) {
        animationTimer?.invalidate()
        animationTimer = nil

        guard isModified else { return }
        let ids = targetDisplayIDs.isEmpty
            ? NSScreen.screens.map(\.displayID)
            : targetDisplayIDs

        if animated && !currentTables.isIdentity {
            animate(to: .identity, on: ids, restoreOnFinish: true)
        } else {
            currentTables = .identity
            isModified = false
            targetDisplayIDs = []
            CGDisplayRestoreColorSyncSettings()
        }
    }

    private func animate(to destination: RGBTables, on ids: [CGDirectDisplayID], restoreOnFinish: Bool) {
        startTables = currentTables
        targetTables = destination
        animationStart = CACurrentMediaTime()
        animationDuration = 0.28

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let elapsed = CACurrentMediaTime() - self.animationStart
            let p = min(max(elapsed / self.animationDuration, 0), 1)
            let eased = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            let frame = RGBTables.lerp(self.startTables, self.targetTables, t: Float(eased))
            self.currentTables = frame
            self.writeTables(frame, to: ids)
            if p >= 1.0 {
                t.invalidate()
                self.animationTimer = nil
                if restoreOnFinish {
                    self.isModified = false
                    self.targetDisplayIDs = []
                    CGDisplayRestoreColorSyncSettings()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    private func writeTables(_ tables: RGBTables, to ids: [CGDirectDisplayID]) {
        for id in ids where CGDisplayIsActive(id) != 0 {
            _ = CGSetDisplayTransferByTable(id, UInt32(Self.tableSize), tables.r, tables.g, tables.b)
        }
    }
}
