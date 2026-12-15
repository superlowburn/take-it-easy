import AppKit
import CoreGraphics
import Foundation

// MARK: - Crash-Safe Session Transaction Engine

struct PendingChange<Value: Codable & Equatable>: Codable {
    let before: Value
    let target: Value
    let name: String
}

final class PendingSessionState: Codable {
    var displayID: CGDirectDisplayID?
    var brightness: PendingChange<Float>?
    var keyboardBacklight: PendingChange<Float>?
    var pointerScale: PendingChange<Float>?
    var darkMode: PendingChange<Bool>?
    var reduceMotion: PendingChange<Bool>?
    var reduceTransparency: PendingChange<Bool>?
    var increaseContrast: PendingChange<Bool>?
    var eInkGrayscale: PendingChange<Bool>?
    var trueTone: PendingChange<Bool>?
    var systemAccent: PendingChange<Int>?
    var dockAutoHide: PendingChange<Bool>?
    var dockTileSize: PendingChange<Float>?
    var menuBarAutoHide: PendingChange<Bool>?
    var hideDesktopIcons: PendingChange<Bool>?
    var desktopWallpaper: PendingChange<String>?
    private var wallpaperByDisplay: [String: PendingChange<String>]?

    var wallpapers: [String: PendingChange<String>] {
        get { wallpaperByDisplay ?? [:] }
        set { wallpaperByDisplay = newValue.isEmpty ? nil : newValue }
    }

    var isEmpty: Bool {
        brightness == nil &&
            keyboardBacklight == nil &&
            pointerScale == nil &&
            darkMode == nil &&
            reduceMotion == nil &&
            reduceTransparency == nil &&
            increaseContrast == nil &&
            eInkGrayscale == nil &&
            trueTone == nil &&
            systemAccent == nil &&
            dockAutoHide == nil &&
            dockTileSize == nil &&
            menuBarAutoHide == nil &&
            hideDesktopIcons == nil &&
            desktopWallpaper == nil && wallpapers.isEmpty
    }

    func save(to defaults: UserDefaults, key: String = "restore_v3") {
        let data = isEmpty ? nil : try? JSONEncoder().encode(self)
        defaults.set(data, forKey: key)
    }

    func update<Value: Codable & Equatable>(
        _ keyPath: ReferenceWritableKeyPath<PendingSessionState, PendingChange<Value>?>,
        name: String,
        control: HardwareControl<Value>?,
        desired: Value?,
        notes: inout [String],
        defaults: UserDefaults,
        storageKey: String,
        verifyAfterWrite: Bool = true,
        equal: (Value, Value) -> Bool = (==)
    ) {
        let prior = self[keyPath: keyPath]
        guard desired != nil || prior != nil else { return }

        guard let control, let current = control.read() else {
            notes.append(prior == nil ? "\(name) unavailable." : "Couldn’t restore \(name.lowercased()).")
            return
        }

        // Respect manual user overrides made outside Take It Easy
        if let prior, !equal(current, prior.target) {
            if desired.map({ equal($0, prior.target) }) ?? true {
                if desired == nil { self[keyPath: keyPath] = nil }
                if !equal(current, prior.before) {
                    notes.append("Kept your manual \(name.lowercased()) change.")
                }
                return
            }
            self[keyPath: keyPath] = nil
        }

        let original = self[keyPath: keyPath]?.before ?? current
        let target = desired ?? original

        if !equal(target, current) {
            if !equal(target, original) {
                self[keyPath: keyPath] = PendingChange(before: original, target: target, name: name)
                save(to: defaults, key: storageKey)
            }
            control.write(target)

            if verifyAfterWrite {
                if control.read().map({ equal($0, target) }) != true {
                    if equal(target, original) {
                        notes.append("Couldn’t restore \(name.lowercased()). Try Back to Usual again.")
                        return
                    }
                    control.write(original)
                    if control.read().map({ equal($0, original) }) == true {
                        self[keyPath: keyPath] = nil
                        notes.append("Couldn’t change \(name.lowercased()). Restored original.")
                    } else {
                        self[keyPath: keyPath] = PendingChange(before: original, target: control.read() ?? current, name: name)
                        notes.append("Couldn’t verify \(name.lowercased()).")
                    }
                    return
                }
            }
        }

        if equal(target, original) {
            self[keyPath: keyPath] = nil
        }
    }
}

/// Abstracts hardware controls so SessionEngine can be thoroughly unit-tested headlessly with zero live side effects.
struct ControlBackend {
    var displayBrightness: (CGDirectDisplayID, Bool) -> HardwareControl<Float>?
    var keyboardBacklight: () -> HardwareControl<Float>?
    var pointerScale: () -> HardwareControl<Float>?
    var isAutoAppearance: () -> Bool
    var darkMode: () -> HardwareControl<Bool>?
    var reduceMotion: () -> HardwareControl<Bool>?
    var reduceTransparency: () -> HardwareControl<Bool>?
    var increaseContrast: () -> HardwareControl<Bool>?
    var eInkGrayscale: () -> HardwareControl<Bool>?
    var trueTone: () -> HardwareControl<Bool>?
    var systemAccent: () -> HardwareControl<Int>?
    var dockAutoHide: () -> HardwareControl<Bool>?
    var dockTileSize: () -> HardwareControl<Float>?
    var menuBarAutoHide: () -> HardwareControl<Bool>?
    var hideDesktopIcons: () -> HardwareControl<Bool>?
    var desktopWallpapers: () -> [String: HardwareControl<String>]
    var finishBrightnessAnimation: () -> Void = {}
    var canChangeAccessibility: () -> Bool = { true }

    static let live = ControlBackend(
        displayBrightness: { id, animated in HardwareControls.brightness(id, animated: animated) },
        keyboardBacklight: { HardwareControls.keyboardBacklight },
        pointerScale: { HardwareControls.pointerScale },
        isAutoAppearance: { HardwareControls.isAutoAppearance },
        darkMode: { HardwareControls.darkMode },
        reduceMotion: { HardwareControls.reduceMotion },
        reduceTransparency: { HardwareControls.reduceTransparency },
        increaseContrast: { HardwareControls.increaseContrast },
        eInkGrayscale: { HardwareControls.eInkGrayscale },
        trueTone: { HardwareControls.trueTone },
        systemAccent: { HardwareControls.systemAccent },
        dockAutoHide: { HardwareControls.dockAutoHide },
        dockTileSize: { HardwareControls.dockTileSize },
        menuBarAutoHide: { HardwareControls.menuBarAutoHide },
        hideDesktopIcons: { HardwareControls.hideDesktopIcons },
        desktopWallpapers: HardwareControls.desktopWallpapers,
        finishBrightnessAnimation: HardwareControls.finishBrightnessAnimation,
        canChangeAccessibility: { HardwareControls.canChangeAccessibility }
    )
}

final class SessionEngine {
    private var pending = PendingSessionState()
    private var scale: (usual: CGDisplayMode, active: CGDisplayMode)?
    private let defaults: UserDefaults
    private let storageKey: String
    private let backend: ControlBackend
    private let allowDisplayModeSwitch: Bool

    private(set) var notes: [String] = []
    var onWillChangeDisplayMode: (() -> Void)?
    var usualSizeLabel: String? { scale?.usual.sizeLabel }
    var hasChanges: Bool { !pending.isEmpty || scale != nil }

    var usualBrightness: Float? {
        pending.brightness?.before ?? BuiltInDisplay().flatMap { backend.displayBrightness($0.id, false)?.read() }
    }
    var usualPointer: Float? {
        pending.pointerScale?.before ?? backend.pointerScale()?.read()
    }
    var usualKeyboardBacklight: Float? {
        pending.keyboardBacklight?.before ?? backend.keyboardBacklight()?.read()
    }

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "restore_v3",
        backend: ControlBackend = .live,
        allowDisplayModeSwitch: Bool = true
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.backend = backend
        self.allowDisplayModeSwitch = allowDisplayModeSwitch

        // Recover any crash-interrupted session state immediately on launch
        if let data = defaults.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode(PendingSessionState.self, from: data) {
            pending = saved
            if let legacy = pending.desktopWallpaper {
                pending.wallpapers[HardwareControls.builtInWallpaperKey] = legacy
                pending.desktopWallpaper = nil
            }
            restoreUsual(animated: false)
        }
    }

    func restoreUsual(animated: Bool = true) {
        apply(display: .usual, comfort: .usual, focus: .usual, animated: animated)
    }

    func apply(scene: EnvironmentScene?, animated: Bool) {
        if let scene {
            apply(display: scene.display, comfort: scene.comfort, focus: scene.focus, animated: animated)
        } else {
            restoreUsual(animated: animated)
        }
    }

    func apply(display: DisplayProfile, comfort: ComfortProfile, focus: FocusProfile, animated: Bool) {
        notes = []
        if pending.brightness != nil { backend.finishBrightnessAnimation() }
        let builtIn = allowDisplayModeSwitch ? BuiltInDisplay() : nil
        if scale == nil && pending.brightness == nil {
            pending.displayID = allowDisplayModeSwitch ? builtIn?.id : 1
        }

        if allowDisplayModeSwitch && (display.scaleEnabled || scale != nil) {
            changeScale(builtIn, display)
        }

        let floatClose: (Float, Float) -> Bool = { abs($0 - $1) < 0.015 }

        // Display Brightness (smooth animated fade when switching environments!)
        let safeBrightness = (0.05...1.0).contains(display.brightness)
        let fade = animated && display.brightnessEnabled && safeBrightness &&
            pending.brightness.map { !floatClose($0.before, display.brightness) } ?? true
        let brightnessControl = pending.displayID.flatMap { backend.displayBrightness($0, fade) }
        if display.brightnessEnabled && !safeBrightness {
            notes.append("Brightness outside safe range (5–100%).")
        }
        pending.update(
            \.brightness,
            name: "Brightness",
            control: brightnessControl,
            desired: (display.brightnessEnabled && safeBrightness) ? display.brightness : nil,
            notes: &notes,
            defaults: defaults,
            storageKey: storageKey,
            verifyAfterWrite: !fade,
            equal: floatClose
        )

        let safeKB = (0.0...1.0).contains(display.keyboardBacklight)
        pending.update(
            \.keyboardBacklight,
            name: "Keyboard backlight",
            control: backend.keyboardBacklight(),
            desired: (display.keyboardBacklightEnabled && safeKB) ? display.keyboardBacklight : nil,
            notes: &notes,
            defaults: defaults,
            storageKey: storageKey,
            verifyAfterWrite: false,
            equal: floatClose
        )

        // True Tone
        pending.update(
            \.trueTone,
            name: "True Tone",
            control: backend.trueTone(),
            desired: display.trueTone,
            notes: &notes,
            defaults: defaults,
            storageKey: storageKey
        )

        // E-Ink Grayscale (either explicit toggle or E-Ink color grade!)
        pending.update(
            \.eInkGrayscale,
            name: "E-Ink grayscale",
            control: backend.eInkGrayscale(),
            desired: display.effectiveEInk ? true : nil,
            notes: &notes,
            defaults: defaults,
            storageKey: storageKey
        )

        // System Accent Color (AppleAccentColor)
        pending.update(
            \.systemAccent,
            name: "System accent color",
            control: backend.systemAccent(),
            desired: comfort.systemAccent?.rawValue,
            notes: &notes,
            defaults: defaults,
            storageKey: storageKey,
            verifyAfterWrite: false
        )

        // Pointer Scale
        pending.update(
            \.pointerScale,
            name: "Pointer size",
            control: backend.pointerScale(),
            desired: comfort.pointerEnabled ? comfort.pointerScale : nil,
            notes: &notes,
            defaults: defaults,
            storageKey: storageKey,
            equal: floatClose
        )

        // Appearance (respects macOS Auto appearance!)
        if backend.isAutoAppearance() {
            if comfort.appearanceEnabled || pending.darkMode != nil {
                notes.append("Auto appearance is active — left untouched.")
            }
            pending.darkMode = nil
        } else {
            pending.update(
                \.darkMode,
                name: "Appearance",
                control: backend.darkMode(),
                desired: comfort.appearanceEnabled ? comfort.darkMode : nil,
                notes: &notes,
                defaults: defaults,
                storageKey: storageKey
            )
        }

        // Accessibility Comfort
        let restoringAccessibility = pending.reduceMotion != nil || pending.reduceTransparency != nil || pending.increaseContrast != nil
        let requestsAccessibility = comfort.reduceMotion != nil || comfort.reduceTransparency != nil || comfort.increaseContrast != nil
        if restoringAccessibility || requestsAccessibility {
            if backend.canChangeAccessibility() {
                pending.update(\.reduceMotion, name: "Reduce motion", control: backend.reduceMotion(), desired: comfort.reduceMotion, notes: &notes, defaults: defaults, storageKey: storageKey)
                pending.update(\.reduceTransparency, name: "Reduce transparency", control: backend.reduceTransparency(), desired: comfort.reduceTransparency, notes: &notes, defaults: defaults, storageKey: storageKey)
                pending.update(\.increaseContrast, name: "Increase contrast", control: backend.increaseContrast(), desired: comfort.increaseContrast, notes: &notes, defaults: defaults, storageKey: storageKey)
            } else {
                notes.append(restoringAccessibility
                    ? "Restore pending. Allow Accessibility access, then choose Back to Usual."
                    : "Skipped motion, transparency and contrast settings. No Accessibility access.")
            }
        }

        // Zen Controls: Dock Auto-Hide, Dock Icon Size, Menu Bar, Desktop Icons
        pending.update(\.dockAutoHide, name: "Auto-hide Dock", control: backend.dockAutoHide(), desired: focus.autoHideDock, notes: &notes, defaults: defaults, storageKey: storageKey)
        pending.update(
            \.dockTileSize,
            name: "Dock size",
            control: backend.dockTileSize(),
            desired: focus.dockSizeEnabled ? focus.dockTileSize : nil,
            notes: &notes,
            defaults: defaults,
            storageKey: storageKey,
            verifyAfterWrite: false,
            equal: floatClose
        )
        pending.update(\.menuBarAutoHide, name: "Auto-hide menu bar", control: backend.menuBarAutoHide(), desired: focus.autoHideMenuBar, notes: &notes, defaults: defaults, storageKey: storageKey, verifyAfterWrite: false)
        pending.update(\.hideDesktopIcons, name: "Hide desktop icons", control: backend.hideDesktopIcons(), desired: focus.hideDesktopIcons ? true : nil, notes: &notes, defaults: defaults, storageKey: storageKey, verifyAfterWrite: false)

        updateWallpapers(display)
        pending.save(to: defaults, key: storageKey)
    }

    private func updateWallpapers(_ display: DisplayProfile) {
        guard display.wallpaperEnabled || !pending.wallpapers.isEmpty else { return }
        let controls = backend.desktopWallpapers()
        let path = display.resolvedWallpaperURL?.path
        let targets = Set(controls.keys.filter { display.includeExternalDisplays || $0 == HardwareControls.builtInWallpaperKey })
        if display.wallpaperEnabled {
            if path == nil { notes.append("Wallpaper image unavailable. Choose another image.") }
            if targets.isEmpty { notes.append("No unmirrored display available for wallpaper.") }
        }
        for key in targets.union(pending.wallpapers.keys) {
            pending.update(
                \.wallpapers[key], name: "Desktop wallpaper", control: controls[key],
                desired: targets.contains(key) ? path : nil, notes: &notes,
                defaults: defaults, storageKey: storageKey
            )
        }
    }

    private func changeScale(_ builtIn: BuiltInDisplay?, _ display: DisplayProfile) {
        guard let builtIn, builtIn.id == pending.displayID else {
            notes.append("Reconnect the unmirrored built-in display to adjust scale.")
            return
        }
        if let scale, !builtIn.current.matches(scale.active) {
            self.scale = nil
            notes.append("Kept your manual display scale.")
            return
        }
        let original = scale?.usual ?? builtIn.current
        var target: CGDisplayMode?
        if display.scaleEnabled {
            target = display.resolution.isEmpty
                ? original.nextLargerText(in: builtIn.modes)
                : builtIn.compatible.first { $0.sizeLabel == display.resolution }
            if target == nil {
                notes.append("Requested display size unavailable.")
            }
        }
        guard let mode = target ?? builtIn.modes.first(where: original.matches) else {
            notes.append("Couldn’t restore display size.")
            return
        }
        guard !builtIn.current.matches(mode) else { return }
        onWillChangeDisplayMode?()
        if builtIn.apply(mode) {
            scale = mode.matches(original) ? nil : (original, mode)
        } else {
            if let actual = CGDisplayCopyDisplayMode(builtIn.id) {
                scale = actual.matches(original) ? nil : (original, actual)
            }
            notes.append("Couldn’t verify display size.")
        }
    }
}
