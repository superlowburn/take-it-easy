import AppKit
import CoreGraphics
import Foundation
import ObjectiveC

// MARK: - Generic Read/Write Hardware Control

struct HardwareControl<Value> {
    let read: () -> Value?
    let write: (Value) -> Void
}

// MARK: - Display Mode & Built-In / External Display Discovery

extension CGDisplayMode {
    var sizeLabel: String { "\(width) × \(height)" }

    func matches(_ other: CGDisplayMode) -> Bool {
        ioDisplayModeID == other.ioDisplayModeID &&
            width == other.width &&
            height == other.height &&
            pixelWidth == other.pixelWidth &&
            pixelHeight == other.pixelHeight
    }

    func compatible(with mode: CGDisplayMode) -> Bool {
        let aspect = Double(width) / Double(height)
        return mode.isUsableForDesktopGUI() &&
            mode.pixelWidth * width == pixelWidth * mode.width &&
            mode.pixelHeight * height == pixelHeight * mode.height &&
            abs(Double(mode.width) / Double(mode.height) - aspect) < 0.005 &&
            abs(mode.refreshRate - refreshRate) < 0.1
    }

    func nextLargerText(in modes: [CGDisplayMode]) -> CGDisplayMode? {
        modes
            .filter { compatible(with: $0) && $0.width < width && $0.height < height }
            .max { $0.width < $1.width }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
    }

    var isBuiltInDisplay: Bool {
        CGDisplayIsBuiltin(displayID) != 0
    }
}

struct BuiltInDisplay {
    let id: CGDirectDisplayID
    let current: CGDisplayMode
    let modes: [CGDisplayMode]

    var compatible: [CGDisplayMode] {
        var seen = Set<String>()
        return modes
            .filter { current.compatible(with: $0) && seen.insert($0.sizeLabel).inserted }
            .sorted { $0.width > $1.width }
    }

    static func available(_ id: CGDirectDisplayID) -> Bool {
        CGDisplayIsBuiltin(id) != 0 && CGDisplayIsActive(id) != 0 && CGDisplayIsInMirrorSet(id) == 0
    }

    static func targetScreens(includeExternal: Bool) -> [NSScreen] {
        NSScreen.screens.filter { screen in
            let id = screen.displayID
            guard CGDisplayIsActive(id) != 0 else { return false }
            if includeExternal {
                return true
            }
            return available(id)
        }
    }

    init?() {
        guard let id = NSScreen.screens.map(\.displayID).first(where: { CGDisplayIsBuiltin($0) != 0 }),
              Self.available(id),
              let current = CGDisplayCopyDisplayMode(id),
              let modes = CGDisplayCopyAllDisplayModes(id, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode],
              modes.contains(where: current.matches) else { return nil }
        self.id = id
        self.current = current
        self.modes = modes
    }

    func apply(_ mode: CGDisplayMode) -> Bool {
        var config: CGDisplayConfigRef?
        guard Self.available(id), CGBeginDisplayConfiguration(&config) == .success, let config else { return false }
        guard CGConfigureDisplayWithDisplayMode(config, id, mode, nil) == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        guard CGCompleteDisplayConfiguration(config, .forAppOnly) == .success,
              let actual = CGDisplayCopyDisplayMode(id) else { return false }
        return mode.matches(actual)
    }
}

// MARK: - System Capabilities Snapshot

struct SystemCapabilities {
    let displayScale: Bool
    let brightness: Bool
    let keyboardBacklight: Bool
    let trueTone: Bool
    let nightShiftSupported: Bool
    let nightShiftActive: Bool
    let eInkGrayscale: Bool
    let appearance: Bool
    let autoAppearanceActive: Bool
    let pointerScale: Bool
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let increaseContrast: Bool
    let dockAutoHide: Bool
    let dockTileSize: Bool
    let externalDisplayCount: Int

    static func probe() -> SystemCapabilities {
        let builtIn = BuiltInDisplay()
        let externalCount = NSScreen.screens.filter { !$0.isBuiltInDisplay }.count
        return SystemCapabilities(
            displayScale: builtIn != nil,
            brightness: builtIn.flatMap { HardwareControls.brightness($0.id)?.read() } != nil,
            keyboardBacklight: HardwareControls.keyboardBacklight?.read() != nil,
            trueTone: HardwareControls.trueTone?.read() != nil,
            nightShiftSupported: HardwareControls.isNightShiftSupported,
            nightShiftActive: HardwareControls.isNightShiftActive,
            eInkGrayscale: HardwareControls.eInkGrayscale != nil,
            appearance: HardwareControls.darkMode?.read() != nil || HardwareControls.isAutoAppearance,
            autoAppearanceActive: HardwareControls.isAutoAppearance,
            pointerScale: HardwareControls.pointerScale?.read() != nil,
            reduceMotion: HardwareControls.reduceMotion != nil,
            reduceTransparency: HardwareControls.reduceTransparency != nil,
            increaseContrast: HardwareControls.increaseContrast != nil,
            dockAutoHide: HardwareControls.dockAutoHide != nil,
            dockTileSize: HardwareControls.dockTileSize != nil,
            externalDisplayCount: externalCount
        )
    }
}

// MARK: - Smooth Float Ramp (60fps Cubic Ease-In-Out)

final class SmoothFloatAnimator {
    private var timer: Timer?
    private var startValue: Float = 0
    private var endValue: Float = 0
    private var startTime: CFTimeInterval = 0
    private var duration: CFTimeInterval = 0.28
    private var onStep: ((Float) -> Void)?
    private var onFinish: (() -> Void)?

    func animate(from: Float, to: Float, duration: CFTimeInterval = 0.28,
                 onStep: @escaping (Float) -> Void, onFinish: (() -> Void)? = nil) {
        cancel()
        guard duration > 0.01, abs(to - from) > 0.002 else {
            onStep(to)
            onFinish?()
            return
        }
        self.startValue = from
        self.endValue = to
        self.duration = duration
        self.startTime = CACurrentMediaTime()
        self.onStep = onStep
        self.onFinish = onFinish

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        onStep = nil
        onFinish = nil
    }

    private func tick() {
        let elapsed = CACurrentMediaTime() - startTime
        let progress = min(max(elapsed / duration, 0), 1)
        // Smooth cubic ease-in-out
        let eased: Double = progress < 0.5
            ? 4 * progress * progress * progress
            : 1 - pow(-2 * progress + 2, 3) / 2
        let value = startValue + (endValue - startValue) * Float(eased)
        onStep?(value)
        if progress >= 1.0 {
            let finish = onFinish
            cancel()
            finish?()
        }
    }
}

// MARK: - Hardware Controls Bridge (Cleanly Isolated Private & System Frameworks)

enum HardwareControls {
    private static let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let displays = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let hiServices = dlopen("/System/Library/Frameworks/ApplicationServices.framework/Versions/A/Frameworks/HIServices.framework/Versions/A/HIServices", RTLD_LAZY)
    private static let coreGraphics = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY)
    private static let coreBrightnessLoaded: Bool = {
        Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework")?.load() ?? false
    }()

    private static func symbol<Function>(_ library: UnsafeMutableRawPointer?, _ name: String, as type: Function.Type) -> Function? {
        guard let library, let address = dlsym(library, name) else { return nil }
        return unsafeBitCast(address, to: type)
    }

    private typealias ReadFloat = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias WriteFloat = @convention(c) (UInt32, Float) -> Int32
    private typealias ReadBool = @convention(c) () -> Bool
    private typealias WriteBool = @convention(c) (Bool) -> Void

    private static let brightnessAnimator = SmoothFloatAnimator()

    // MARK: Accessibility (Motion, Transparency, Contrast)

    private static func accessibilityControl(_ feature: String) -> HardwareControl<Bool>? {
        guard let get = symbol(hiServices, "_AXInterfaceGet\(feature)Enabled", as: ReadBool.self),
              let set = symbol(hiServices, "_AXInterfaceSet\(feature)Enabled", as: WriteBool.self) else { return nil }
        return HardwareControl(read: { get() }, write: { set($0) })
    }

    static let reduceMotion = accessibilityControl("ReduceMotion")
    static let reduceTransparency = accessibilityControl("ReduceTransparency")
    static let increaseContrast = accessibilityControl("IncreaseContrast")

    // MARK: Display Brightness (with optional Smooth Fade)

    static func brightness(_ id: CGDirectDisplayID, animated: Bool = false) -> HardwareControl<Float>? {
        guard let get = symbol(displays, "DisplayServicesGetBrightness", as: ReadFloat.self),
              let set = symbol(displays, "DisplayServicesSetBrightness", as: WriteFloat.self) else { return nil }
        return HardwareControl(
            read: {
                var level: Float = 0
                guard BuiltInDisplay.available(id), get(id, &level) == 0, (0...1).contains(level) else { return nil }
                return level
            },
            write: { target in
                guard BuiltInDisplay.available(id), (0...1).contains(target) else { return }
                brightnessAnimator.cancel()
                if animated {
                    var current: Float = target
                    if get(id, &current) == 0, abs(current - target) > 0.015 {
                        brightnessAnimator.animate(from: current, to: target, duration: 0.26) { step in
                            if BuiltInDisplay.available(id) { _ = set(id, step) }
                        }
                        return
                    }
                }
                _ = set(id, target)
            }
        )
    }

    static func cancelBrightnessAnimation() {
        brightnessAnimator.cancel()
    }

    // MARK: Pointer Scale

    static let pointerScale: HardwareControl<Float>? = {
        guard let conn = symbol(sky, "SLSMainConnectionID", as: (@convention(c) () -> UInt32).self),
              let get = symbol(sky, "SLSGetCursorScale", as: ReadFloat.self),
              let set = symbol(sky, "SLSSetCursorScale", as: WriteFloat.self) else { return nil }
        return HardwareControl(
            read: {
                var size: Float = 0
                guard get(conn(), &size) == 0, (1...4).contains(size) else { return nil }
                return size
            },
            write: { size in
                if (1...4).contains(size) { _ = set(conn(), size) }
            }
        )
    }()

    // MARK: Appearance (Light / Dark, Auto-Aware)

    private static let autoAppearanceFn = symbol(sky, "SLSGetAppearanceThemeSwitchesAutomatically", as: ReadBool.self)
    static var isAutoAppearance: Bool { autoAppearanceFn?() == true }

    static let darkMode: HardwareControl<Bool>? = {
        guard let autoFn = autoAppearanceFn,
              let get = symbol(sky, "SLSGetAppearanceThemeLegacy", as: ReadBool.self),
              let set = symbol(sky, "SLSSetAppearanceThemeNotifying", as: (@convention(c) (Bool, Bool) -> Void).self) else { return nil }
        return HardwareControl(
            read: { autoFn() ? nil : get() },
            write: { dark in if !autoFn() { set(dark, true) } }
        )
    }()

    // MARK: E-Ink Hardware Grayscale

    static let eInkGrayscale: HardwareControl<Bool>? = {
        guard let get = symbol(coreGraphics, "CGDisplayUsesForceToGray", as: (@convention(c) () -> Bool).self),
              let set = symbol(coreGraphics, "CGDisplayForceToGray", as: (@convention(c) (Bool) -> Void).self) else { return nil }
        return HardwareControl(read: { get() }, write: { set($0) })
    }()

    // MARK: Dock Auto-Hide & Dock Icon Size (Native Instant CoreDock)

    static let dockAutoHide: HardwareControl<Bool>? = {
        guard let get = symbol(hiServices, "CoreDockGetAutoHideEnabled", as: ReadBool.self),
              let set = symbol(hiServices, "CoreDockSetAutoHideEnabled", as: WriteBool.self) else { return nil }
        return HardwareControl(read: { get() }, write: { set($0) })
    }()

    static let dockTileSize: HardwareControl<Float>? = {
        guard let get = symbol(hiServices, "CoreDockGetTileSize", as: (@convention(c) () -> Float).self),
              let set = symbol(hiServices, "CoreDockSetTileSize", as: (@convention(c) (Float) -> Void).self) else { return nil }
        return HardwareControl(
            read: {
                let s = get()
                guard s.isFinite, s >= 0, s <= 1.5 else { return nil }
                return s
            },
            write: { size in
                set(min(max(size, 0.08), 1.0))
            }
        )
    }()

    // MARK: macOS System Accent Color (AppleAccentColor + AppleHighlightColor)

    /// Encodes macOS Accent Color: nil represents Multicolor (unset preference).
    static let systemAccent: HardwareControl<Int> = HardwareControl(
        read: {
            if let num = CFPreferencesCopyAppValue("AppleAccentColor" as CFString, kCFPreferencesAnyApplication) as? NSNumber {
                return num.intValue
            }
            return -999 // Sentinel for Multicolor (default unset)
        },
        write: { value in
            if value == -999 {
                CFPreferencesSetAppValue("AppleAccentColor" as CFString, nil, kCFPreferencesAnyApplication)
                CFPreferencesSetAppValue("AppleHighlightColor" as CFString, nil, kCFPreferencesAnyApplication)
            } else {
                CFPreferencesSetAppValue("AppleAccentColor" as CFString, NSNumber(value: value), kCFPreferencesAnyApplication)
                if let accent = SystemAccent(rawValue: value) {
                    CFPreferencesSetAppValue("AppleHighlightColor" as CFString, accent.highlightString as CFString, kCFPreferencesAnyApplication)
                }
            }
            CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
            DistributedNotificationCenter.default().postNotificationName(
                NSNotification.Name("AppleColorPreferencesChangedNotification"),
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            DistributedNotificationCenter.default().postNotificationName(
                NSNotification.Name("AppleAquaColorVariantChanged"),
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
        }
    )

    // MARK: Menu Bar Auto-Hide

    static let menuBarAutoHide: HardwareControl<Bool> = HardwareControl(
        read: {
            CFPreferencesCopyAppValue("_HIHideMenuBar" as CFString, kCFPreferencesAnyApplication) as? Bool ?? false
        },
        write: { hide in
            CFPreferencesSetAppValue("_HIHideMenuBar" as CFString, hide as CFBoolean, kCFPreferencesAnyApplication)
            CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
            DistributedNotificationCenter.default().postNotificationName(
                NSNotification.Name("AppleInterfaceMenuBarHidingChangedNotification"),
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
        }
    )

    // MARK: Desktop Icons Visibility (Preserves Real Wallpaper — Never Covers It)

    static let hideDesktopIcons: HardwareControl<Bool> = HardwareControl(
        read: {
            let value = CFPreferencesCopyAppValue("CreateDesktop" as CFString, "com.apple.finder" as CFString) as? Bool
            // Default when unset is true (icons visible), so hidden == false
            return value == false
        },
        write: { hide in
            let createDesktop = !hide
            let current = CFPreferencesCopyAppValue("CreateDesktop" as CFString, "com.apple.finder" as CFString) as? Bool ?? true
            guard current != createDesktop else { return }
            CFPreferencesSetAppValue("CreateDesktop" as CFString, createDesktop as CFBoolean, "com.apple.finder" as CFString)
            CFPreferencesAppSynchronize("com.apple.finder" as CFString)
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            task.arguments = ["Finder"]
            try? task.run()
        }
    )

    // MARK: Native macOS Desktop Wallpaper (NSWorkspace — Restores Exact Original Wallpaper!)

    static func desktopWallpaper(includeExternal: Bool) -> HardwareControl<String> {
        HardwareControl(
            read: {
                guard let screen = NSScreen.screens.first(where: \.isBuiltInDisplay) ?? NSScreen.main ?? NSScreen.screens.first else {
                    return nil
                }
                return NSWorkspace.shared.desktopImageURL(for: screen)?.path
            },
            write: { path in
                let url = URL(fileURLWithPath: path)
                guard FileManager.default.fileExists(atPath: url.path) else { return }
                let screens = BuiltInDisplay.targetScreens(includeExternal: includeExternal)
                let targets = screens.isEmpty ? [NSScreen.main].compactMap { $0 } : screens
                for screen in targets {
                    try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
                }
            }
        )
    }

    // MARK: Keyboard Backlight (CoreBrightness KeyboardBrightnessClient with Native Fade)

    private static let keyboardClient: NSObject? = {
        guard coreBrightnessLoaded,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()

    static let keyboardBacklight: HardwareControl<Float>? = {
        guard let client = keyboardClient else { return nil }
        let readSel = NSSelectorFromString("brightnessForKeyboard:")
        let writeFadeSel = NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:")
        let writeSel = NSSelectorFromString("setBrightness:forKeyboard:")
        guard client.responds(to: readSel), client.responds(to: writeSel) else { return nil }

        typealias GetIMP = @convention(c) (AnyObject, Selector, UInt64) -> Float
        typealias SetFadeIMP = @convention(c) (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool
        typealias SetIMP = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

        guard let getMethod = class_getInstanceMethod(type(of: client), readSel) else { return nil }
        let getFn = unsafeBitCast(method_getImplementation(getMethod), to: GetIMP.self)

        let fadeFn: SetFadeIMP? = class_getInstanceMethod(type(of: client), writeFadeSel).map {
            unsafeBitCast(method_getImplementation($0), to: SetFadeIMP.self)
        }
        let plainFn: SetIMP? = class_getInstanceMethod(type(of: client), writeSel).map {
            unsafeBitCast(method_getImplementation($0), to: SetIMP.self)
        }

        let keyboardID: UInt64 = 1
        return HardwareControl(
            read: {
                let value = getFn(client, readSel, keyboardID)
                guard value.isFinite, value >= 0, value <= 1.01 else { return nil }
                return min(max(value, 0), 1)
            },
            write: { level in
                let clamped = min(max(level, 0), 1)
                if let fadeFn {
                    _ = fadeFn(client, writeFadeSel, clamped, 280, true, keyboardID)
                } else if let plainFn {
                    _ = plainFn(client, writeSel, clamped, keyboardID)
                }
            }
        )
    }()

    // MARK: True Tone (CoreBrightness CBTrueToneClient)

    private static let trueToneClient: NSObject? = {
        guard coreBrightnessLoaded,
              let cls = NSClassFromString("CBTrueToneClient") as? NSObject.Type else { return nil }
        let instance = cls.init()
        let availSel = NSSelectorFromString("available")
        if instance.responds(to: availSel) {
            typealias AvailIMP = @convention(c) (AnyObject, Selector) -> Bool
            if let method = class_getInstanceMethod(type(of: instance), availSel) {
                let fn = unsafeBitCast(method_getImplementation(method), to: AvailIMP.self)
                if !fn(instance, availSel) { return nil }
            }
        }
        return instance
    }()

    static let trueTone: HardwareControl<Bool>? = {
        guard let client = trueToneClient else { return nil }
        let getSel = NSSelectorFromString("enabled")
        let setSel = NSSelectorFromString("setEnabled:")
        guard client.responds(to: getSel), client.responds(to: setSel),
              let getMethod = class_getInstanceMethod(type(of: client), getSel),
              let setMethod = class_getInstanceMethod(type(of: client), setSel) else { return nil }
        typealias GetIMP = @convention(c) (AnyObject, Selector) -> Bool
        typealias SetIMP = @convention(c) (AnyObject, Selector, Bool) -> Bool
        let getFn = unsafeBitCast(method_getImplementation(getMethod), to: GetIMP.self)
        let setFn = unsafeBitCast(method_getImplementation(setMethod), to: SetIMP.self)
        return HardwareControl(
            read: { getFn(client, getSel) },
            write: { _ = setFn(client, setSel, $0) }
        )
    }()

    // MARK: Night Shift Awareness (Read-Only Coordination with macOS)

    private struct BlueLightStatusData {
        var active: Int32 = 0
        var enabled: Int32 = 0
        var sunSchedulePermitted: Int32 = 0
        var mode: Int32 = 0
        var scheduleFromHour: Int32 = 0
        var scheduleFromMinute: Int32 = 0
        var scheduleToHour: Int32 = 0
        var scheduleToMinute: Int32 = 0
        var disableFlags: UInt64 = 0
        var available: Int32 = 0
    }

    private static let blueLightClient: NSObject? = {
        guard coreBrightnessLoaded,
              let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()

    static var isNightShiftSupported: Bool {
        guard let client = blueLightClient else { return false }
        let sel = NSSelectorFromString("supported")
        guard client.responds(to: sel), let method = class_getInstanceMethod(type(of: client), sel) else { return false }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Bool
        return unsafeBitCast(method_getImplementation(method), to: Fn.self)(client, sel)
    }

    static var isNightShiftActive: Bool {
        guard let client = blueLightClient else { return false }
        let sel = NSSelectorFromString("getBlueLightStatus:")
        guard client.responds(to: sel), let method = class_getInstanceMethod(type(of: client), sel) else { return false }
        typealias Fn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        let fn = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        var status = BlueLightStatusData()
        let ok = withUnsafeMutableBytes(of: &status) { ptr -> Bool in
            guard let base = ptr.baseAddress else { return false }
            return fn(client, sel, base)
        }
        return ok && status.enabled != 0
    }
}
