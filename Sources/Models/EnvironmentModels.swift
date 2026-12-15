import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Color Helpers & Physically Calibrated Kelvin Science

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

/// Physically inspired blackbody color temperature math (1900K candlelight -> 6500K neutral -> 9000K crisp sky).
enum KelvinScience {
    static let neutral: Double = 6500
    static let minKelvin: Double = 1900
    static let maxKelvin: Double = 9000

    /// Returns RGB white-point multipliers in 0...1 using Tanner Helland's blackbody approximation.
    static func whitePointRGB(kelvin: Double) -> (r: Double, g: Double, b: Double) {
        let clamped = min(max(kelvin, minKelvin), maxKelvin)
        let temp = clamped / 100.0
        let r: Double
        let g: Double
        let b: Double

        if temp <= 66 {
            r = 255
            g = min(max(99.4708025861 * log(temp) - 161.1195681661, 0), 255)
            b = temp <= 19 ? 0 : min(max(138.5177312231 * log(temp - 10) - 305.0447927307, 0), 255)
        } else {
            r = min(max(329.698727446 * pow(temp - 60, -0.1332047592), 0), 255)
            g = min(max(288.1221695283 * pow(temp - 60, -0.0755148492), 0), 255)
            b = 255
        }
        return (r / 255.0, g / 255.0, b / 255.0)
    }

    /// SwiftUI preview swatch color for a given Kelvin temperature.
    static func swatchColor(kelvin: Double) -> Color {
        let rgb = whitePointRGB(kelvin: kelvin)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1.0)
    }

    /// Computes a gentle translucent overlay NSColor combining Kelvin temperature shift and Extra Dim.
    /// At 6500K with 0 dim, returns nil. Below 6500K yields warm golden-amber; above 6500K yields subtle cool crispness.
    static func overlayColor(kelvinEnabled: Bool, kelvin: Double, dimEnabled: Bool, dimAmount: Float) -> NSColor? {
        let black = dimEnabled ? min(max(CGFloat(dimAmount), 0), 0.65) : 0
        var tintR: CGFloat = 0
        var tintG: CGFloat = 0
        var tintB: CGFloat = 0
        var tintAlpha: CGFloat = 0

        if kelvinEnabled {
            let clamped = min(max(kelvin, minKelvin), maxKelvin)
            if clamped < neutral - 50 {
                // Warm shift: 6500K -> 1900K ramps smoothly up to 0.36 alpha rich amber/candlelight
                let factor = CGFloat((neutral - clamped) / (neutral - minKelvin))
                let curved = pow(factor, 1.15)
                let rgb = whitePointRGB(kelvin: clamped)
                tintR = CGFloat(rgb.r)
                tintG = CGFloat(rgb.g * 0.78)
                tintB = CGFloat(rgb.b * 0.35)
                tintAlpha = curved * 0.36
            } else if clamped > neutral + 50 {
                // Cool crisp daylight shift: 6500K -> 9000K ramps subtly up to 0.14 alpha
                let factor = CGFloat((clamped - neutral) / (maxKelvin - neutral))
                tintR = 0.56
                tintG = 0.78
                tintB = 1.0
                tintAlpha = pow(factor, 1.1) * 0.14
            }
        }

        let totalAlpha = black + tintAlpha * (1 - black)
        guard totalAlpha > 0.002 else { return nil }
        let weight = (tintAlpha * (1 - black)) / totalAlpha
        return NSColor(srgbRed: tintR * weight, green: tintG * weight, blue: tintB * weight, alpha: totalAlpha)
    }

    static func label(for kelvin: Double) -> String {
        let k = Int((kelvin / 50).rounded() * 50)
        switch k {
        case ..<2400: return "\(k)K · Candlelight"
        case 2400..<3300: return "\(k)K · Golden Dusk"
        case 3300..<4500: return "\(k)K · Warm Paper"
        case 4500..<5800: return "\(k)K · Soft Daylight"
        case 5800..<7000: return "\(k)K · Neutral Studio"
        default: return "\(k)K · Crisp Sky"
        }
    }
}

// MARK: - Custom Global Hotkey Binding

struct HotkeyBinding: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32 // Carbon modifier mask: cmdKey, shiftKey, optionKey, controlKey

    static let defaultToggle = HotkeyBinding(
        keyCode: UInt32(kVK_ANSI_E),
        modifiers: UInt32(controlKey | shiftKey | cmdKey)
    )
    static let defaultHUD = HotkeyBinding(
        keyCode: UInt32(kVK_Space),
        modifiers: UInt32(controlKey | shiftKey | cmdKey)
    )

    static func numbered(_ n: Int) -> HotkeyBinding? {
        let codes = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        guard (1...9).contains(n) else { return nil }
        return HotkeyBinding(keyCode: UInt32(codes[n - 1]), modifiers: UInt32(controlKey | shiftKey | cmdKey))
    }

    var isValid: Bool { modifiers != 0 }

    var displayString: String {
        var parts = ""
        if modifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        return parts + Self.keyGlyph(for: keyCode)
    }

    var cocoaModifiers: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.control) { mask |= UInt32(controlKey) }
        if flags.contains(.option) { mask |= UInt32(optionKey) }
        if flags.contains(.shift) { mask |= UInt32(shiftKey) }
        if flags.contains(.command) { mask |= UInt32(cmdKey) }
        return mask
    }

    static func keyGlyph(for code: UInt32) -> String {
        switch Int(code) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Escape: return "⎋"
        case kVK_Delete: return "⌫"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Grave: return "`"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "Key\(code)"
        }
    }
}

// MARK: - Atmospheric Palette (MeshGradient Themes — Not Wallpapers)

enum ScenePalette: String, Codable, CaseIterable, Identifiable {
    case solstice
    case glacier
    case amber
    case obsidian
    case sage
    case ink

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .solstice: return "Solstice"
        case .glacier: return "Glacier"
        case .amber: return "Amber"
        case .obsidian: return "Obsidian"
        case .sage: return "Sage"
        case .ink: return "Paper"
        }
    }

    var icon: String {
        switch self {
        case .solstice: return "sun.horizon.fill"
        case .glacier: return "sparkles"
        case .amber: return "book.pages.fill"
        case .obsidian: return "moon.stars.fill"
        case .sage: return "leaf.fill"
        case .ink: return "doc.plaintext.fill"
        }
    }

    var accent: Color {
        switch self {
        case .solstice: return Color(hex: 0xF59E6C)
        case .glacier: return Color(hex: 0x62B8FF)
        case .amber: return Color(hex: 0xE6A960)
        case .obsidian: return Color(hex: 0x9888FF)
        case .sage: return Color(hex: 0x73C7A4)
        case .ink: return Color(hex: 0xB8C0CC)
        }
    }

    /// 9-point 3x3 MeshGradient color array.
    var meshColors: [Color] {
        switch self {
        case .solstice:
            return [
                Color(hex: 0x261E47), Color(hex: 0x5B3A70), Color(hex: 0xB96B73),
                Color(hex: 0x3D2B5B), Color(hex: 0x9C556A), Color(hex: 0xE89B6E),
                Color(hex: 0x1A1530), Color(hex: 0x4A2E52), Color(hex: 0xC6735C),
            ]
        case .glacier:
            return [
                Color(hex: 0x0E223A), Color(hex: 0x1E4D76), Color(hex: 0x4889B3),
                Color(hex: 0x153555), Color(hex: 0x2F6F9E), Color(hex: 0x82C2DF),
                Color(hex: 0x0A1829), Color(hex: 0x1B4163), Color(hex: 0x3D7A9E),
            ]
        case .amber:
            return [
                Color(hex: 0x2B1D17), Color(hex: 0x613B24), Color(hex: 0xB06D3E),
                Color(hex: 0x40271B), Color(hex: 0x8B522D), Color(hex: 0xE2A663),
                Color(hex: 0x1D130F), Color(hex: 0x4E2E1D), Color(hex: 0x996034),
            ]
        case .obsidian:
            return [
                Color(hex: 0x0B0E24), Color(hex: 0x1C2252), Color(hex: 0x3D3E82),
                Color(hex: 0x121636), Color(hex: 0x2C306B), Color(hex: 0x6A5DB2),
                Color(hex: 0x070917), Color(hex: 0x191D42), Color(hex: 0x37346E),
            ]
        case .sage:
            return [
                Color(hex: 0x102725), Color(hex: 0x234F47), Color(hex: 0x568875),
                Color(hex: 0x163834), Color(hex: 0x386F60), Color(hex: 0x8EC2A6),
                Color(hex: 0x0B1B1A), Color(hex: 0x1F443C), Color(hex: 0x4B7867),
            ]
        case .ink:
            return [
                Color(hex: 0x1B1D21), Color(hex: 0x343840), Color(hex: 0x595F6B),
                Color(hex: 0x25282E), Color(hex: 0x474C56), Color(hex: 0x848B98),
                Color(hex: 0x121417), Color(hex: 0x2D3138), Color(hex: 0x4E535E),
            ]
        }
    }

    static func fromLegacyTheme(_ index: Int) -> ScenePalette {
        switch index {
        case 0: return .glacier
        case 1: return .amber
        case 2: return .solstice
        case 3: return .obsidian
        case 4: return .sage
        default: return .solstice
        }
    }
}

// MARK: - Cinema Color Grades & macOS System Accent Colors

enum ColorGrade: String, Codable, CaseIterable, Identifiable {
    case natural = "Natural"
    case candlelight = "Candlelight"
    case warmPaper = "Warm Paper"
    case velvetDusk = "Velvet Dusk"
    case nordicDaylight = "Nordic"
    case darkroomRed = "Darkroom"
    case eInkMatte = "E-Ink"

    var id: String { rawValue }

    var swatch: Color {
        switch self {
        case .natural: return Color(hex: 0xE6ECF5)
        case .candlelight: return Color(hex: 0xF5A453)
        case .warmPaper: return Color(hex: 0xEAD4AD)
        case .velvetDusk: return Color(hex: 0x8F7AE8)
        case .nordicDaylight: return Color(hex: 0x8CCFFF)
        case .darkroomRed: return Color(hex: 0xD9453B)
        case .eInkMatte: return Color(hex: 0xAEB4BE)
        }
    }

    var shortNote: String {
        switch self {
        case .natural: return "Pure blackbody white point"
        case .candlelight: return "Golden highlights, deep ink shadows"
        case .warmPaper: return "Book-like cream highlights, low glare"
        case .velvetDusk: return "Plum-indigo shadows, warm ivory text"
        case .nordicDaylight: return "Crisp daylight clarity & micro-contrast"
        case .darkroomRed: return "Deep red with reduced blue"
        case .eInkMatte: return "Monochrome paper curve & crisp ink"
        }
    }
}

enum SystemAccent: Int, Codable, CaseIterable, Identifiable {
    case blue = 4
    case purple = 5
    case pink = 6
    case red = 0
    case orange = 1
    case yellow = 2
    case green = 3
    case graphite = -1

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .pink: return "Pink"
        case .red: return "Red"
        case .orange: return "Amber"
        case .yellow: return "Gold"
        case .green: return "Sage"
        case .graphite: return "Graphite"
        }
    }

    var color: Color {
        switch self {
        case .blue: return Color(hex: 0x0A84FF)
        case .purple: return Color(hex: 0xBF5AF2)
        case .pink: return Color(hex: 0xFF375F)
        case .red: return Color(hex: 0xFF453A)
        case .orange: return Color(hex: 0xFF9F0A)
        case .yellow: return Color(hex: 0xFFD60A)
        case .green: return Color(hex: 0x30D158)
        case .graphite: return Color(hex: 0x8E8E93)
        }
    }

}

enum StudioWallpaper: String, Codable, CaseIterable, Identifiable {
    case solsticeSilk = "solstice_silk"
    case glacierMonolith = "glacier_monolith"
    case linenSun = "linen_sun"
    case velvetHorizon = "velvet_horizon"
    case architecturalStone = "architectural_stone"
    case emberVoid = "ember_void"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .solsticeSilk: return "Solstice Silk"
        case .glacierMonolith: return "Glacier Monolith"
        case .linenSun: return "Linen Sun"
        case .velvetHorizon: return "Velvet Horizon"
        case .architecturalStone: return "Architectural Stone"
        case .emberVoid: return "Ember Void"
        }
    }

    var filename: String { "\(rawValue).jpg" }

    var fileURL: URL? {
        if let res = Bundle.main.resourceURL?.appendingPathComponent("Wallpapers").appendingPathComponent(filename),
           FileManager.default.fileExists(atPath: res.path) {
            return res
        }
        guard Bundle.main.bundleURL.pathExtension != "app" else { return nil }
        let dev = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("assets/Wallpapers")
            .appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: dev.path) ? dev : nil
    }
}

// MARK: - Domain Profiles

struct DisplayProfile: Codable, Equatable {
    var scaleEnabled: Bool = false
    var resolution: String = "" // "" means "One step larger"
    var includeExternalDisplays: Bool = true
    var brightnessEnabled: Bool = false
    var brightness: Float = 0.55
    var colorGrade: ColorGrade = .natural
    var kelvinEnabled: Bool = false
    var kelvin: Double = 4200
    var contrast: Float = 1.0 // 0.75 soft low-glare .. 1.30 crisp punch
    var whiteSoftness: Float = 0.0 // 0.0 .. 0.35 peak white roll-off
    var extraDimEnabled: Bool = false
    var extraDim: Float = 0.12
    var vignetteEnabled: Bool = false
    var vignetteIntensity: Float = 0.25
    var eInkMode: Bool = false
    var trueTone: Bool? = nil
    var keyboardBacklightEnabled: Bool = false
    var keyboardBacklight: Float = 0.25
    var wallpaperEnabled: Bool = false
    var studioWallpaper: StudioWallpaper = .solsticeSilk
    var customWallpaperPath: String? = nil

    static let usual = DisplayProfile()

    enum CodingKeys: String, CodingKey {
        case scaleEnabled, resolution, includeExternalDisplays, brightnessEnabled, brightness
        case colorGrade, kelvinEnabled, kelvin, contrast, whiteSoftness
        case extraDimEnabled, extraDim, vignetteEnabled, vignetteIntensity, eInkMode, trueTone
        case keyboardBacklightEnabled, keyboardBacklight
        case wallpaperEnabled, studioWallpaper, customWallpaperPath
    }

    init(
        scaleEnabled: Bool = false,
        resolution: String = "",
        includeExternalDisplays: Bool = true,
        brightnessEnabled: Bool = false,
        brightness: Float = 0.55,
        colorGrade: ColorGrade = .natural,
        kelvinEnabled: Bool = false,
        kelvin: Double = 4200,
        contrast: Float = 1.0,
        whiteSoftness: Float = 0.0,
        extraDimEnabled: Bool = false,
        extraDim: Float = 0.12,
        vignetteEnabled: Bool = false,
        vignetteIntensity: Float = 0.25,
        eInkMode: Bool = false,
        trueTone: Bool? = nil,
        keyboardBacklightEnabled: Bool = false,
        keyboardBacklight: Float = 0.25,
        wallpaperEnabled: Bool = false,
        studioWallpaper: StudioWallpaper = .solsticeSilk,
        customWallpaperPath: String? = nil
    ) {
        self.scaleEnabled = scaleEnabled
        self.resolution = resolution
        self.includeExternalDisplays = includeExternalDisplays
        self.brightnessEnabled = brightnessEnabled
        self.brightness = brightness
        self.colorGrade = colorGrade
        self.kelvinEnabled = kelvinEnabled
        self.kelvin = kelvin
        self.contrast = contrast
        self.whiteSoftness = whiteSoftness
        self.extraDimEnabled = extraDimEnabled
        self.extraDim = extraDim
        self.vignetteEnabled = vignetteEnabled
        self.vignetteIntensity = vignetteIntensity
        self.eInkMode = eInkMode
        self.trueTone = trueTone
        self.keyboardBacklightEnabled = keyboardBacklightEnabled
        self.keyboardBacklight = keyboardBacklight
        self.wallpaperEnabled = wallpaperEnabled
        self.studioWallpaper = studioWallpaper
        self.customWallpaperPath = customWallpaperPath
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        scaleEnabled = try c.decodeIfPresent(Bool.self, forKey: .scaleEnabled) ?? false
        resolution = try c.decodeIfPresent(String.self, forKey: .resolution) ?? ""
        includeExternalDisplays = try c.decodeIfPresent(Bool.self, forKey: .includeExternalDisplays) ?? true
        brightnessEnabled = try c.decodeIfPresent(Bool.self, forKey: .brightnessEnabled) ?? false
        brightness = try c.decodeIfPresent(Float.self, forKey: .brightness) ?? 0.55
        colorGrade = try c.decodeIfPresent(ColorGrade.self, forKey: .colorGrade) ?? .natural
        kelvinEnabled = try c.decodeIfPresent(Bool.self, forKey: .kelvinEnabled) ?? false
        kelvin = try c.decodeIfPresent(Double.self, forKey: .kelvin) ?? 4200
        contrast = try c.decodeIfPresent(Float.self, forKey: .contrast) ?? 1.0
        whiteSoftness = try c.decodeIfPresent(Float.self, forKey: .whiteSoftness) ?? 0.0
        extraDimEnabled = try c.decodeIfPresent(Bool.self, forKey: .extraDimEnabled) ?? false
        extraDim = try c.decodeIfPresent(Float.self, forKey: .extraDim) ?? 0.12
        vignetteEnabled = try c.decodeIfPresent(Bool.self, forKey: .vignetteEnabled) ?? false
        vignetteIntensity = try c.decodeIfPresent(Float.self, forKey: .vignetteIntensity) ?? 0.25
        eInkMode = try c.decodeIfPresent(Bool.self, forKey: .eInkMode) ?? false
        trueTone = try c.decodeIfPresent(Bool.self, forKey: .trueTone)
        keyboardBacklightEnabled = try c.decodeIfPresent(Bool.self, forKey: .keyboardBacklightEnabled) ?? false
        keyboardBacklight = try c.decodeIfPresent(Float.self, forKey: .keyboardBacklight) ?? 0.25
        wallpaperEnabled = try c.decodeIfPresent(Bool.self, forKey: .wallpaperEnabled) ?? false
        studioWallpaper = try c.decodeIfPresent(StudioWallpaper.self, forKey: .studioWallpaper) ?? .solsticeSilk
        customWallpaperPath = try c.decodeIfPresent(String.self, forKey: .customWallpaperPath)
    }

    var resolvedWallpaperURL: URL? {
        guard wallpaperEnabled else { return nil }
        if let custom = customWallpaperPath {
            guard FileManager.default.isReadableFile(atPath: custom) else { return nil }
            return URL(fileURLWithPath: custom)
        }
        return studioWallpaper.fileURL
    }

    var effectiveEInk: Bool {
        eInkMode || colorGrade == .eInkMatte
    }

    var overlayTint: NSColor? {
        KelvinScience.overlayColor(
            kelvinEnabled: kelvinEnabled,
            kelvin: kelvin,
            dimEnabled: extraDimEnabled,
            dimAmount: extraDim
        )
    }

    var effectiveVignette: CGFloat {
        vignetteEnabled ? CGFloat(min(max(vignetteIntensity, 0), 0.7)) : 0
    }
}

struct ComfortProfile: Codable, Equatable {
    var appearanceEnabled: Bool = false
    var darkMode: Bool = true
    var systemAccent: SystemAccent? = nil
    var pointerEnabled: Bool = false
    var pointerScale: Float = 1.4
    var reduceMotion: Bool? = nil
    var reduceTransparency: Bool? = nil
    var increaseContrast: Bool? = nil

    static let usual = ComfortProfile()

    enum CodingKeys: String, CodingKey {
        case appearanceEnabled, darkMode, systemAccent, pointerEnabled, pointerScale
        case reduceMotion, reduceTransparency, increaseContrast
    }

    init(
        appearanceEnabled: Bool = false,
        darkMode: Bool = true,
        systemAccent: SystemAccent? = nil,
        pointerEnabled: Bool = false,
        pointerScale: Float = 1.4,
        reduceMotion: Bool? = nil,
        reduceTransparency: Bool? = nil,
        increaseContrast: Bool? = nil
    ) {
        self.appearanceEnabled = appearanceEnabled
        self.darkMode = darkMode
        self.systemAccent = systemAccent
        self.pointerEnabled = pointerEnabled
        self.pointerScale = pointerScale
        self.reduceMotion = reduceMotion
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appearanceEnabled = try c.decodeIfPresent(Bool.self, forKey: .appearanceEnabled) ?? false
        darkMode = try c.decodeIfPresent(Bool.self, forKey: .darkMode) ?? true
        systemAccent = try c.decodeIfPresent(SystemAccent.self, forKey: .systemAccent)
        pointerEnabled = try c.decodeIfPresent(Bool.self, forKey: .pointerEnabled) ?? false
        pointerScale = try c.decodeIfPresent(Float.self, forKey: .pointerScale) ?? 1.4
        reduceMotion = try c.decodeIfPresent(Bool.self, forKey: .reduceMotion)
        reduceTransparency = try c.decodeIfPresent(Bool.self, forKey: .reduceTransparency)
        increaseContrast = try c.decodeIfPresent(Bool.self, forKey: .increaseContrast)
    }
}

struct FocusProfile: Codable, Equatable {
    var spotlightEnabled: Bool = false
    var spotlightOpacity: Float = 0.38
    var spotlightBlur: Bool = true
    var spotlightWarmTone: Bool = true
    var autoHideDock: Bool? = nil
    var dockSizeEnabled: Bool = false
    var dockTileSize: Float = 0.35 // normalized 0.10 .. 0.85 for CoreDockSetTileSize
    var autoHideMenuBar: Bool? = nil
    var hideDesktopIcons: Bool = false
    var enterShortcut: String = ""
    var leaveShortcut: String = ""

    static let usual = FocusProfile()

    enum CodingKeys: String, CodingKey {
        case spotlightEnabled, spotlightOpacity, spotlightBlur, spotlightWarmTone
        case autoHideDock, dockSizeEnabled, dockTileSize, autoHideMenuBar, hideDesktopIcons
        case enterShortcut, leaveShortcut
    }

    init(
        spotlightEnabled: Bool = false,
        spotlightOpacity: Float = 0.38,
        spotlightBlur: Bool = true,
        spotlightWarmTone: Bool = true,
        autoHideDock: Bool? = nil,
        dockSizeEnabled: Bool = false,
        dockTileSize: Float = 0.35,
        autoHideMenuBar: Bool? = nil,
        hideDesktopIcons: Bool = false,
        enterShortcut: String = "",
        leaveShortcut: String = ""
    ) {
        self.spotlightEnabled = spotlightEnabled
        self.spotlightOpacity = spotlightOpacity
        self.spotlightBlur = spotlightBlur
        self.spotlightWarmTone = spotlightWarmTone
        self.autoHideDock = autoHideDock
        self.dockSizeEnabled = dockSizeEnabled
        self.dockTileSize = dockTileSize
        self.autoHideMenuBar = autoHideMenuBar
        self.hideDesktopIcons = hideDesktopIcons
        self.enterShortcut = enterShortcut
        self.leaveShortcut = leaveShortcut
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        spotlightEnabled = try c.decodeIfPresent(Bool.self, forKey: .spotlightEnabled) ?? false
        spotlightOpacity = try c.decodeIfPresent(Float.self, forKey: .spotlightOpacity) ?? 0.38
        spotlightBlur = try c.decodeIfPresent(Bool.self, forKey: .spotlightBlur) ?? true
        spotlightWarmTone = try c.decodeIfPresent(Bool.self, forKey: .spotlightWarmTone) ?? true
        autoHideDock = try c.decodeIfPresent(Bool.self, forKey: .autoHideDock)
        dockSizeEnabled = try c.decodeIfPresent(Bool.self, forKey: .dockSizeEnabled) ?? false
        dockTileSize = try c.decodeIfPresent(Float.self, forKey: .dockTileSize) ?? 0.35
        autoHideMenuBar = try c.decodeIfPresent(Bool.self, forKey: .autoHideMenuBar)
        hideDesktopIcons = try c.decodeIfPresent(Bool.self, forKey: .hideDesktopIcons) ?? false
        enterShortcut = try c.decodeIfPresent(String.self, forKey: .enterShortcut) ?? ""
        leaveShortcut = try c.decodeIfPresent(String.self, forKey: .leaveShortcut) ?? ""
    }
}

struct AppComfortProfile: Codable, Equatable {
    var applyToBrowsers: Bool = false
    var browserZoomPercent: Double = 115
    var applyToEditors: Bool = false
    var editorFontDelta: Int = 2

    static let usual = AppComfortProfile()
}

// MARK: - Environment Scene

struct EnvironmentScene: Codable, Identifiable, Equatable {
    static let blendID = UUID(uuidString: "00000000-0000-0000-0000-00000000BEEF")!

    var id: UUID = UUID()
    var name: String
    var subtitle: String = ""
    var palette: ScenePalette = .solstice
    var iconOverride: String? = nil
    var display: DisplayProfile = .usual
    var comfort: ComfortProfile = .usual
    var focus: FocusProfile = .usual
    var appComfort: AppComfortProfile = .usual
    var hotkey: HotkeyBinding? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, subtitle, palette, iconOverride, display, comfort, focus, appComfort, hotkey
    }

    init(
        id: UUID = UUID(),
        name: String,
        subtitle: String = "",
        palette: ScenePalette = .solstice,
        iconOverride: String? = nil,
        display: DisplayProfile = .usual,
        comfort: ComfortProfile = .usual,
        focus: FocusProfile = .usual,
        appComfort: AppComfortProfile = .usual,
        hotkey: HotkeyBinding? = nil
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.palette = palette
        self.iconOverride = iconOverride
        self.display = display
        self.comfort = comfort
        self.focus = focus
        self.appComfort = appComfort
        self.hotkey = hotkey
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        palette = try c.decodeIfPresent(ScenePalette.self, forKey: .palette) ?? .solstice
        iconOverride = try c.decodeIfPresent(String.self, forKey: .iconOverride)
        display = try c.decodeIfPresent(DisplayProfile.self, forKey: .display) ?? .usual
        comfort = try c.decodeIfPresent(ComfortProfile.self, forKey: .comfort) ?? .usual
        focus = try c.decodeIfPresent(FocusProfile.self, forKey: .focus) ?? .usual
        appComfort = try c.decodeIfPresent(AppComfortProfile.self, forKey: .appComfort) ?? .usual
        hotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .hotkey)
    }

    var title: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }

    var icon: String { iconOverride ?? palette.icon }

    var summaryChips: [String] {
        var chips: [String] = []
        if display.colorGrade != .natural { chips.append(display.colorGrade.rawValue) }
        if display.scaleEnabled { chips.append(display.resolution.isEmpty ? "Larger text" : display.resolution) }
        if display.kelvinEnabled { chips.append("\(Int((display.kelvin / 50).rounded() * 50))K") }
        if display.effectiveEInk && display.colorGrade != .eInkMatte { chips.append("E-Ink") }
        if display.brightnessEnabled { chips.append("\(Int((display.brightness * 100).rounded()))% bright") }
        if display.extraDimEnabled { chips.append("\(Int((display.extraDim * 100).rounded()))% dim") }
        if focus.spotlightEnabled { chips.append(focus.spotlightBlur ? "Bokeh Focus" : "Spotlight") }
        if let accent = comfort.systemAccent { chips.append(accent.displayName) }
        if comfort.appearanceEnabled { chips.append(comfort.darkMode ? "Dark" : "Light") }
        if focus.autoHideDock == true { chips.append("Zen Dock") }
        if appComfort.applyToBrowsers { chips.append("Browser \(Int(appComfort.browserZoomPercent))%") }
        if appComfort.applyToEditors { chips.append("Editor +\(appComfort.editorFontDelta)pt") }
        if chips.isEmpty {
            chips.append("Usual display")
        }
        return Array(chips.prefix(4))
    }

    static func starterLibrary() -> [EnvironmentScene] {
        // 1. Take it easy — Instant warm afternoon relief
        let takeItEasy = EnvironmentScene(
            name: "Take it easy",
            subtitle: "Warm golden light, larger UI, and gentle frosted focus",
            palette: .solstice,
            iconOverride: "eye.fill",
            display: DisplayProfile(
                scaleEnabled: true,
                resolution: "",
                includeExternalDisplays: true,
                brightnessEnabled: true,
                brightness: 0.55,
                colorGrade: .candlelight,
                kelvinEnabled: true,
                kelvin: 3900,
                contrast: 0.94,
                whiteSoftness: 0.12,
                extraDimEnabled: true,
                extraDim: 0.10,
                vignetteEnabled: true,
                vignetteIntensity: 0.20,
                eInkMode: false,
                trueTone: nil,
                keyboardBacklightEnabled: true,
                keyboardBacklight: 0.25,
                wallpaperEnabled: true,
                studioWallpaper: .solsticeSilk
            ),
            comfort: ComfortProfile(appearanceEnabled: false, darkMode: true, systemAccent: .orange, pointerEnabled: false, pointerScale: 1.3),
            focus: FocusProfile(spotlightEnabled: true, spotlightOpacity: 0.28, spotlightBlur: true, spotlightWarmTone: true)
        )

        // 2. Deep Work — Surgical clarity, zero peripheral distractions
        let deepWork = EnvironmentScene(
            name: "Deep Work",
            subtitle: "Crisp Nordic clarity, strong bokeh spotlight, hidden Dock",
            palette: .glacier,
            iconOverride: "bolt.circle.fill",
            display: DisplayProfile(
                scaleEnabled: false,
                resolution: "",
                includeExternalDisplays: true,
                brightnessEnabled: true,
                brightness: 0.78,
                colorGrade: .nordicDaylight,
                kelvinEnabled: true,
                kelvin: 6500,
                contrast: 1.08,
                whiteSoftness: 0.0,
                extraDimEnabled: false,
                extraDim: 0,
                vignetteEnabled: false,
                vignetteIntensity: 0,
                eInkMode: false,
                trueTone: false,
                keyboardBacklightEnabled: false,
                keyboardBacklight: 0.4,
                wallpaperEnabled: true,
                studioWallpaper: .glacierMonolith
            ),
            comfort: ComfortProfile(appearanceEnabled: false, darkMode: false, systemAccent: .blue, reduceTransparency: false),
            focus: FocusProfile(spotlightEnabled: true, spotlightOpacity: 0.48, spotlightBlur: true, spotlightWarmTone: false, autoHideDock: true, dockSizeEnabled: true, dockTileSize: 0.22, hideDesktopIcons: false)
        )

        // 3. Reading — Warm printed-book comfort & browser zoom
        let readingRoom = EnvironmentScene(
            name: "Reading",
            subtitle: "Warm linen paper curve, low-glare whites, and 120% browser zoom",
            palette: .amber,
            iconOverride: "book.pages.fill",
            display: DisplayProfile(
                scaleEnabled: true,
                resolution: "",
                includeExternalDisplays: true,
                brightnessEnabled: true,
                brightness: 0.52,
                colorGrade: .warmPaper,
                kelvinEnabled: true,
                kelvin: 3300,
                contrast: 0.90,
                whiteSoftness: 0.22,
                extraDimEnabled: true,
                extraDim: 0.08,
                vignetteEnabled: true,
                vignetteIntensity: 0.24,
                eInkMode: false,
                trueTone: nil,
                keyboardBacklightEnabled: true,
                keyboardBacklight: 0.15,
                wallpaperEnabled: true,
                studioWallpaper: .linenSun
            ),
            comfort: ComfortProfile(systemAccent: .yellow, reduceMotion: true),
            focus: FocusProfile(spotlightEnabled: true, spotlightOpacity: 0.38, spotlightBlur: true, spotlightWarmTone: true, autoHideDock: true, hideDesktopIcons: false),
            appComfort: AppComfortProfile(applyToBrowsers: true, browserZoomPercent: 120)
        )

        // 4. Evening — Dark velvet twilight sanctuary
        let evening = EnvironmentScene(
            name: "Evening",
            subtitle: "Velvet dusk blacks, warm amber highlights, and hidden Dock",
            palette: .obsidian,
            iconOverride: "moon.stars.fill",
            display: DisplayProfile(
                scaleEnabled: true,
                resolution: "",
                includeExternalDisplays: true,
                brightnessEnabled: true,
                brightness: 0.36,
                colorGrade: .velvetDusk,
                kelvinEnabled: true,
                kelvin: 2650,
                contrast: 0.96,
                whiteSoftness: 0.20,
                extraDimEnabled: true,
                extraDim: 0.18,
                vignetteEnabled: true,
                vignetteIntensity: 0.34,
                eInkMode: false,
                trueTone: nil,
                keyboardBacklightEnabled: true,
                keyboardBacklight: 0.12,
                wallpaperEnabled: true,
                studioWallpaper: .velvetHorizon
            ),
            comfort: ComfortProfile(appearanceEnabled: true, darkMode: true, systemAccent: .purple, reduceMotion: true),
            focus: FocusProfile(spotlightEnabled: true, spotlightOpacity: 0.42, spotlightBlur: true, spotlightWarmTone: true, autoHideDock: true)
        )

        // 5. Paper & Ink — Radical Light-mode monochrome e-reader calm
        let paperInk = EnvironmentScene(
            name: "Paper & Ink",
            subtitle: "Hardware monochrome grayscale, crisp paper contrast, zero distractions",
            palette: .ink,
            iconOverride: "doc.plaintext.fill",
            display: DisplayProfile(
                scaleEnabled: true,
                resolution: "",
                includeExternalDisplays: true,
                brightnessEnabled: true,
                brightness: 0.58,
                colorGrade: .eInkMatte,
                kelvinEnabled: false,
                kelvin: 5500,
                contrast: 1.14,
                whiteSoftness: 0.14,
                extraDimEnabled: false,
                extraDim: 0,
                vignetteEnabled: true,
                vignetteIntensity: 0.18,
                eInkMode: true,
                trueTone: nil,
                keyboardBacklightEnabled: true,
                keyboardBacklight: 0.0,
                wallpaperEnabled: true,
                studioWallpaper: .architecturalStone
            ),
            comfort: ComfortProfile(appearanceEnabled: true, darkMode: false, systemAccent: .graphite, pointerEnabled: true, pointerScale: 1.5, reduceMotion: true, increaseContrast: true),
            focus: FocusProfile(spotlightEnabled: true, spotlightOpacity: 0.36, spotlightBlur: true, spotlightWarmTone: false, autoHideDock: true, hideDesktopIcons: false)
        )

        let darkroom = EnvironmentScene(
            name: "Darkroom",
            subtitle: "Deep red, reduced blue, low glare, and dim keys",
            palette: .solstice,
            iconOverride: "moon.haze.fill",
            display: DisplayProfile(
                scaleEnabled: false,
                resolution: "",
                includeExternalDisplays: true,
                brightnessEnabled: true,
                brightness: 0.30,
                colorGrade: .darkroomRed,
                kelvinEnabled: true,
                kelvin: 2200,
                contrast: 1.02,
                whiteSoftness: 0.15,
                extraDimEnabled: true,
                extraDim: 0.16,
                vignetteEnabled: true,
                vignetteIntensity: 0.34,
                eInkMode: false,
                trueTone: false,
                keyboardBacklightEnabled: true,
                keyboardBacklight: 0.10,
                wallpaperEnabled: true,
                studioWallpaper: .emberVoid
            ),
            comfort: ComfortProfile(appearanceEnabled: true, darkMode: true, systemAccent: .red, reduceMotion: true),
            focus: FocusProfile(spotlightEnabled: true, spotlightOpacity: 0.46, spotlightBlur: true, spotlightWarmTone: true, autoHideDock: true, hideDesktopIcons: false)
        )

        return [takeItEasy, deepWork, readingRoom, evening, paperInk, darkroom]
    }
}

// MARK: - Schedule Rule

struct ScheduleRule: Codable, Identifiable, Equatable {
    enum Trigger: String, CaseIterable, Codable {
        case time = "At time"
        case sunrise = "Sunrise"
        case sunset = "Sunset"
    }

    var id: UUID = UUID()
    var trigger: Trigger = .time
    var minutes: Int = 18 * 60
    var target: UUID? = nil // nil => Back to usual
    var enabled: Bool = false

    func occurrence(on day: Date) -> Date? {
        let calendar = Calendar.current
        if trigger == .time {
            return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
        }
        guard let coords = Self.coordinates,
              let ordinal = calendar.ordinality(of: .day, in: .year, for: day),
              let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) else { return nil }
        let angle = 2 * Double.pi * Double(ordinal - 1) / 365
        let equation = 229.18 * (0.000075 + 0.001868 * cos(angle) - 0.032077 * sin(angle)
                                 - 0.014615 * cos(2 * angle) - 0.040849 * sin(2 * angle))
        let declination = 0.006918 - 0.399912 * cos(angle) + 0.070257 * sin(angle)
            - 0.006758 * cos(2 * angle) + 0.000907 * sin(2 * angle)
            - 0.002697 * cos(3 * angle) + 0.00148 * sin(3 * angle)
        let lat = coords.latitude * .pi / 180
        let cosine = cos(90.833 * .pi / 180) / (cos(lat) * cos(declination)) - tan(lat) * tan(declination)
        guard (-1...1).contains(cosine) else { return nil }
        let offset = Double(calendar.timeZone.secondsFromGMT(for: noon)) / 60
        let hourAngle = acos(cosine) * 180 / .pi * (trigger == .sunrise ? -1 : 1)
        let delta = offset - 4 * coords.longitude - equation + 4 * hourAngle
        return noon.addingTimeInterval(delta.rounded() * 60)
    }

    static func minutesSinceMidnight(for date: Date) -> Double {
        let cal = Calendar.current
        let h = cal.component(.hour, from: date)
        let m = cal.component(.minute, from: date)
        return Double(h * 60 + m)
    }

    static func solarTimes(on day: Date = Date()) -> (sunrise: Date?, sunset: Date?) {
        let r = ScheduleRule(trigger: .sunrise).occurrence(on: day)
        let s = ScheduleRule(trigger: .sunset).occurrence(on: day)
        return (r, s)
    }

    private static let locations: [String: String] = {
        guard let table = try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8) else { return [:] }
        var entries: [String: String] = [:]
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let fields = line.split(separator: "\t")
            if fields.count >= 3 { entries[String(fields[2])] = String(fields[1]) }
        }
        return entries
    }()

    private static var coordinates: (latitude: Double, longitude: Double)? {
        guard let value = locations[TimeZone.current.identifier],
              let split = value.dropFirst().firstIndex(where: { $0 == "+" || $0 == "-" }) else { return nil }
        func degrees(_ part: Substring, digits: Int) -> Double? {
            let numbers = part.dropFirst()
            guard let d = Double(numbers.prefix(digits)),
                  let m = Double(numbers.dropFirst(digits).prefix(2)) else { return nil }
            let s = Double(numbers.dropFirst(digits + 2)) ?? 0
            return (part.first == "-" ? -1 : 1) * (d + m / 60 + s / 3600)
        }
        guard let lat = degrees(value[..<split], digits: 2),
              let lon = degrees(value[split...], digits: 3) else { return nil }
        return (lat, lon)
    }

    static func latest(in rules: [ScheduleRule], since last: Date, now: Date) -> ScheduleRule? {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now
        var latest: (date: Date, rule: ScheduleRule)?
        for day in [yesterday, now] {
            for rule in rules where rule.enabled {
                guard let date = rule.occurrence(on: day), date > last, date <= now else { continue }
                if latest == nil || date >= latest!.date { latest = (date, rule) }
            }
        }
        return latest?.rule
    }
}

// MARK: - Environment Library & v2 Migration

struct EnvironmentLibrary: Codable, Equatable {
    static let storageKey = "studio_v6"
    static let previousV3StorageKey = "studio_v3"
    static let legacyStorageKey = "studio"

    var scenes: [EnvironmentScene]
    var favoriteID: UUID
    var productiveID: UUID
    var relaxedID: UUID
    var blendAmount: Double = 0.5
    var rules: [ScheduleRule] = []
    var toggleHotkey: HotkeyBinding = .defaultToggle
    var hudHotkey: HotkeyBinding = .defaultHUD
    var smoothTransitions: Bool = true

    func scene(_ id: UUID) -> EnvironmentScene {
        scenes.first { $0.id == id } ?? scenes[0]
    }

    func blend(usualBrightness: Float?, usualPointer: Float?, usualKeyboard: Float?) -> EnvironmentScene {
        let start = scene(productiveID)
        let end = scene(relaxedID)
        let t = min(max(blendAmount, 0), 1)
        let tf = Float(t)

        var mix = t < 0.5 ? start : end
        mix.id = EnvironmentScene.blendID
        mix.name = "Blend · \(Int((t * 100).rounded()))%"
        mix.subtitle = "\(start.title) ↔ \(end.title)"
        mix.hotkey = nil
        mix.focus.enterShortcut = ""
        mix.focus.leaveShortcut = ""

        func lerpF(_ a: Float, _ b: Float) -> Float { a + (b - a) * tf }
        func lerpD(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }

        // Smoothly interpolate Kelvin color temperature
        if start.display.kelvinEnabled || end.display.kelvinEnabled {
            let kStart = start.display.kelvinEnabled ? start.display.kelvin : KelvinScience.neutral
            let kEnd = end.display.kelvinEnabled ? end.display.kelvin : KelvinScience.neutral
            mix.display.kelvin = lerpD(kStart, kEnd)
            mix.display.kelvinEnabled = abs(mix.display.kelvin - KelvinScience.neutral) > 60
        } else {
            mix.display.kelvinEnabled = false
        }

        // Smoothly interpolate Contrast, White Softness, Extra Dim
        mix.display.contrast = lerpF(start.display.contrast, end.display.contrast)
        mix.display.whiteSoftness = lerpF(start.display.whiteSoftness, end.display.whiteSoftness)
        let dimStart = start.display.extraDimEnabled ? start.display.extraDim : 0
        let dimEnd = end.display.extraDimEnabled ? end.display.extraDim : 0
        mix.display.extraDim = lerpF(dimStart, dimEnd)
        mix.display.extraDimEnabled = mix.display.extraDim > 0.005

        // Smoothly interpolate Vignette
        let vigStart = start.display.vignetteEnabled ? start.display.vignetteIntensity : 0
        let vigEnd = end.display.vignetteEnabled ? end.display.vignetteIntensity : 0
        mix.display.vignetteIntensity = lerpF(vigStart, vigEnd)
        mix.display.vignetteEnabled = mix.display.vignetteIntensity > 0.01

        // Smoothly interpolate Spotlight
        let spotStart = start.focus.spotlightEnabled ? start.focus.spotlightOpacity : 0
        let spotEnd = end.focus.spotlightEnabled ? end.focus.spotlightOpacity : 0
        mix.focus.spotlightOpacity = lerpF(spotStart, spotEnd)
        mix.focus.spotlightEnabled = mix.focus.spotlightOpacity > 0.02

        // Smoothly interpolate Brightness, Pointer, Keyboard Backlight when between endpoints
        if t > 0 && t < 1 {
            if let base = usualBrightness, start.display.brightnessEnabled || end.display.brightnessEnabled {
                mix.display.brightnessEnabled = true
                mix.display.brightness = max(0.05, lerpF(
                    start.display.brightnessEnabled ? start.display.brightness : base,
                    end.display.brightnessEnabled ? end.display.brightness : base
                ))
            }
            if let base = usualPointer, start.comfort.pointerEnabled || end.comfort.pointerEnabled {
                mix.comfort.pointerEnabled = true
                mix.comfort.pointerScale = lerpF(
                    start.comfort.pointerEnabled ? start.comfort.pointerScale : base,
                    end.comfort.pointerEnabled ? end.comfort.pointerScale : base
                )
            }
            if let base = usualKeyboard, start.display.keyboardBacklightEnabled || end.display.keyboardBacklightEnabled {
                mix.display.keyboardBacklightEnabled = true
                mix.display.keyboardBacklight = lerpF(
                    start.display.keyboardBacklightEnabled ? start.display.keyboardBacklight : base,
                    end.display.keyboardBacklightEnabled ? end.display.keyboardBacklight : base
                )
            }
        }

        // Smoothly interpolate Browser Zoom
        mix.appComfort.browserZoomPercent = lerpD(start.appComfort.browserZoomPercent, end.appComfort.browserZoomPercent)

        return mix
    }

    static func defaultLibrary() -> EnvironmentLibrary {
        let starters = EnvironmentScene.starterLibrary()
        return EnvironmentLibrary(
            scenes: starters,
            favoriteID: starters[0].id,
            productiveID: starters[1].id,
            relaxedID: starters[3].id,
            blendAmount: 0.5,
            rules: [
                ScheduleRule(trigger: .sunset, target: starters[3].id, enabled: false),
                ScheduleRule(trigger: .sunrise, target: nil, enabled: false),
            ]
        )
    }

    static func load(from defaults: UserDefaults = .standard) -> EnvironmentLibrary {
        for key in [storageKey, "studio_v5", "studio_v4", previousV3StorageKey] {
            guard let data = defaults.data(forKey: key),
                  var decoded = try? JSONDecoder().decode(EnvironmentLibrary.self, from: data),
                  decoded.scenes.count >= 2 else { continue }
            let starters = EnvironmentScene.starterLibrary()
            for index in decoded.scenes.indices {
                let scene = decoded.scenes[index]
                guard scene.iconOverride != nil,
                      let starter = starters.first(where: { $0.name == scene.name && $0.iconOverride == scene.iconOverride }) else { continue }
                if key == "studio_v5" {
                    var oldFocus = starter.focus
                    var oldSubtitle = starter.subtitle
                    switch scene.name {
                    case "Deep Work":
                        oldSubtitle = "Crisp Nordic clarity, strong bokeh spotlight, hidden Dock & icons"
                        oldFocus.hideDesktopIcons = true
                    case "Reading", "Paper & Ink":
                        oldFocus.hideDesktopIcons = true
                    case "Evening":
                        oldSubtitle = "Velvet dusk blacks, warm amber highlights, hidden Dock & menu bar"
                        oldFocus.autoHideMenuBar = true
                    case "Darkroom":
                        oldSubtitle = "Zero-blue night-vision red shift, ultra-dim screen & keys, obsidian bunker"
                        oldFocus.spotlightOpacity = 0.52
                        oldFocus.autoHideMenuBar = true
                        oldFocus.hideDesktopIcons = true
                    default: break
                    }
                    if scene.subtitle == oldSubtitle && scene.focus == oldFocus {
                        decoded.scenes[index].focus = starter.focus
                        decoded.scenes[index].subtitle = starter.subtitle
                    }
                }
                if scene.name == "Darkroom" && ["Zero-blue night-vision red shift, low glare, and dim keys", "Zero-blue night-vision red shift, ultra-dim screen & keys, obsidian bunker"].contains(scene.subtitle) {
                    if scene.appComfort == AppComfortProfile(applyToEditors: true) {
                        decoded.scenes[index].appComfort.applyToEditors = false
                    }
                    decoded.scenes[index].subtitle = starter.subtitle
                }
            }
            if key != storageKey && defaults.data(forKey: storageKey) == nil { decoded.save(to: defaults) }
            return decoded
        }
        let library = defaults.data(forKey: legacyStorageKey).flatMap(migrateLegacyV2) ?? defaultLibrary()
        if defaults.data(forKey: storageKey) == nil { library.save(to: defaults) }
        return library
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    // MARK: - Legacy v2 Migration

    private struct LegacySetup: Codable {
        var scale: Bool
        var resolution: String
        var brightness: Bool
        var level: Float
        var dim: Bool
        var shade: Float
        var warm: Bool
        var warmth: Float
        var appearance: Bool
        var dark: Bool
        var pointer: Bool
        var size: Float
        var motion: Bool?
        var transparency: Bool?
        var contrast: Bool?
    }

    private struct LegacyReading: Codable {
        var family: String
        var points: Double
        var spacing: Double
        var paper: String
    }

    private struct LegacyScene: Codable {
        var id: UUID
        var name: String
        var theme: Int
        var setup: LegacySetup
        var reading: LegacyReading
        var hideIcons: Bool
        var shortcut: Int
        var enter: String
        var leave: String
    }

    private struct LegacyRule: Codable {
        var id: UUID
        var trigger: ScheduleRule.Trigger
        var minutes: Int
        var target: UUID?
        var enabled: Bool
    }

    private struct LegacyLibrary: Codable {
        var scenes: [LegacyScene]
        var favorite: UUID
        var productive: UUID
        var relaxed: UUID
        var amount: Double
        var rules: [LegacyRule]
    }

    private static func migrateLegacyV2(data: Data) -> EnvironmentLibrary? {
        guard let old = try? JSONDecoder().decode(LegacyLibrary.self, from: data),
              old.scenes.count >= 2 else { return nil }

        let migratedScenes: [EnvironmentScene] = old.scenes.map { legacy in
            let kelvin = legacy.setup.warm ? max(2200, 6500 - Double(legacy.setup.warmth) * 3900) : 4200
            return EnvironmentScene(
                id: legacy.id,
                name: legacy.name,
                subtitle: "",
                palette: ScenePalette.fromLegacyTheme(legacy.theme),
                display: DisplayProfile(
                    scaleEnabled: legacy.setup.scale,
                    resolution: legacy.setup.resolution,
                    includeExternalDisplays: true,
                    brightnessEnabled: legacy.setup.brightness,
                    brightness: legacy.setup.level,
                    kelvinEnabled: legacy.setup.warm,
                    kelvin: kelvin,
                    extraDimEnabled: legacy.setup.dim,
                    extraDim: legacy.setup.shade
                ),
                comfort: ComfortProfile(
                    appearanceEnabled: legacy.setup.appearance,
                    darkMode: legacy.setup.dark,
                    pointerEnabled: legacy.setup.pointer,
                    pointerScale: legacy.setup.size,
                    reduceMotion: legacy.setup.motion,
                    reduceTransparency: legacy.setup.transparency,
                    increaseContrast: legacy.setup.contrast
                ),
                focus: FocusProfile(
                    hideDesktopIcons: legacy.hideIcons,
                    enterShortcut: legacy.enter,
                    leaveShortcut: legacy.leave
                ),
                hotkey: HotkeyBinding.numbered(legacy.shortcut)
            )
        }

        let migratedRules = old.rules.map {
            ScheduleRule(id: $0.id, trigger: $0.trigger, minutes: $0.minutes, target: $0.target, enabled: $0.enabled)
        }

        return EnvironmentLibrary(
            scenes: migratedScenes,
            favoriteID: old.favorite,
            productiveID: old.productive,
            relaxedID: old.relaxed,
            blendAmount: old.amount,
            rules: migratedRules
        )
    }
}
