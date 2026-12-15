import AppKit
import Carbon.HIToolbox
import Foundation
import SwiftUI

// MARK: - Headless Test & Offscreen Visual QA Runner (ZERO Focus Steal, ZERO Live State Mutation)

@MainActor
@main
struct HeadlessSuite {
    static var passed = 0
    static var failed = 0

    static func assert(_ condition: @autoclosure () -> Bool, _ message: String) {
        if condition() {
            passed += 1
        } else {
            failed += 1
            print("❌ FAIL: \(message)")
        }
    }

    static func main() {
        // Keep activation policy strictly prohibited — never steals focus or shows in Dock!
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        print("─── Take It Easy \(UpdateEngine.displayVersion) Headless Verification Suite ───")
        testKelvinScience()
        testColorGradeLUTs()
        testHotkeys()
        testV2MigrationAndPersistence()
        testStudioUpgradesAndSwitching()
        testEditorRecovery()
        testBlendInterpolation()
        testSolarScheduleAndCatchUp()
        testSessionSafetyAndCrashRecovery()
        testLiveReadOnlyProbe()

        if let outDir = CommandLine.arguments.dropFirst().first {
            renderOffscreenPreviews(to: URL(fileURLWithPath: outDir))
        }

        print("─── Result: \(passed) passed, \(failed) failed ───")
        exit(failed == 0 ? 0 : 1)
    }

    // MARK: 1. Kelvin Blackbody Color Science

    static func testKelvinScience() {
        let neutral = KelvinScience.overlayColor(kelvinEnabled: true, kelvin: 6500, dimEnabled: false, dimAmount: 0)
        assert(neutral == nil, "6500K with 0 dim should produce nil overlay")

        let warm = KelvinScience.overlayColor(kelvinEnabled: true, kelvin: 2400, dimEnabled: false, dimAmount: 0)
        assert(warm != nil, "2400K should produce a warm overlay")
        if let warm = warm?.usingColorSpace(.sRGB) {
            assert(warm.redComponent > warm.greenComponent && warm.greenComponent > warm.blueComponent,
                   "2400K tint should have R > G > B")
            assert(warm.alphaComponent > 0.15 && warm.alphaComponent < 0.40,
                   "2400K alpha should be comfortable (got \(warm.alphaComponent))")
        }

        let cool = KelvinScience.overlayColor(kelvinEnabled: true, kelvin: 8500, dimEnabled: false, dimAmount: 0)
        assert(cool != nil, "8500K should produce a subtle cool overlay")
        if let cool = cool?.usingColorSpace(.sRGB) {
            assert(cool.blueComponent > cool.redComponent, "8500K tint should have B > R")
        }

        let dimOnly = KelvinScience.overlayColor(kelvinEnabled: false, kelvin: 2400, dimEnabled: true, dimAmount: 0.30)
        assert(dimOnly != nil, "Extra dim alone should produce overlay")
        if let d = dimOnly?.usingColorSpace(.sRGB) {
            assert(abs(d.alphaComponent - 0.30) < 0.01, "Extra dim alpha should match 0.30")
        }
    }

    // MARK: 1b. Hardware 256-Entry RGB LUT Color Grading (Pure Ink Blacks!)

    static func testColorGradeLUTs() {
        let neutral = ColorGradeEngine.buildTables(for: .usual)
        assert(neutral.isIdentity, "Usual display should produce identity RGB LUT")
        assert(neutral.r[0] == 0 && neutral.g[0] == 0 && neutral.b[0] == 0, "Identity black floor must be 0")

        for grade in ColorGrade.allCases {
            let prof = DisplayProfile(colorGrade: grade, kelvinEnabled: true, kelvin: 3000, contrast: 0.95, whiteSoftness: 0.15, extraDimEnabled: true, extraDim: 0.2)
            let lut = ColorGradeEngine.buildTables(for: prof)
            assert(lut.r.count == 256 && lut.g.count == 256 && lut.b.count == 256, "LUT must have 256 entries for \(grade.rawValue)")
            assert(lut.r[0] == 0 && lut.g[0] == 0 && lut.b[0] == 0, "Black floor MUST stay pure 0.0 for \(grade.rawValue) (zero muddy fog!)")
            assert(lut.r[255] > lut.r[0], "Highlight must exceed black floor for \(grade.rawValue)")
        }

        let darkroom = ColorGradeEngine.buildTables(for: DisplayProfile(colorGrade: .darkroomRed))
        assert(darkroom.r[255] > 0.8 && darkroom.b[255] < 0.1, "Darkroom Red must preserve red and suppress blue")

        let candle = ColorGradeEngine.buildTables(for: DisplayProfile(colorGrade: .candlelight, kelvinEnabled: true, kelvin: 2700))
        assert(candle.r[255] > candle.g[255] && candle.g[255] > candle.b[255], "Candlelight 2700K must have warm R > G > B")
    }

    // MARK: 2. Custom Hotkey Bindings

    static func testHotkeys() {
        assert(HotkeyBinding.defaultToggle.displayString == "⌃⇧⌘E", "Default toggle glyph should be ⌃⇧⌘E")
        assert(HotkeyBinding.defaultHUD.displayString == "⌃⇧⌘Space", "Default HUD glyph should be ⌃⇧⌘Space")
        let custom = HotkeyBinding(keyCode: UInt32(kVK_ANSI_R), modifiers: UInt32(optionKey | cmdKey))
        assert(custom.displayString == "⌥⌘R", "Custom hotkey glyph should be ⌥⌘R")
        assert(custom.isValid, "Hotkey with modifiers should be valid")
        let invalid = HotkeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: 0)
        assert(!invalid.isValid, "Unmodified key should be invalid as global hotkey")
    }

    // MARK: 3. v2 Migration & Persistence

    static func testV2MigrationAndPersistence() {
        let suiteName = "dev.superlowburn.TakeItEasy.HeadlessTest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Simulate a v2 "studio" payload
        let id1 = UUID(), id2 = UUID()
        let v2JSON = """
        {
          "scenes": [
            {
              "id": "\(id1.uuidString)",
              "name": "My V2 Cozy",
              "theme": 3,
              "setup": { "scale": true, "resolution": "1280 × 832", "brightness": true, "level": 0.35, "dim": true, "shade": 0.18, "warm": true, "warmth": 0.7, "appearance": true, "dark": true, "pointer": false, "size": 1.5 },
              "reading": { "family": "Georgia", "points": 22, "spacing": 8, "paper": "Night" },
              "hideIcons": true,
              "shortcut": 2,
              "enter": "Focus On",
              "leave": "Focus Off"
            },
            {
              "id": "\(id2.uuidString)",
              "name": "My V2 Work",
              "theme": 0,
              "setup": { "scale": false, "resolution": "", "brightness": false, "level": 0.6, "dim": false, "shade": 0, "warm": false, "warmth": 0, "appearance": false, "dark": false, "pointer": false, "size": 1.0 },
              "reading": { "family": "Helvetica Neue", "points": 16, "spacing": 4, "paper": "White" },
              "hideIcons": false,
              "shortcut": 0,
              "enter": "",
              "leave": ""
            }
          ],
          "favorite": "\(id1.uuidString)",
          "productive": "\(id2.uuidString)",
          "relaxed": "\(id1.uuidString)",
          "amount": 0.65,
          "rules": []
        }
        """
        defaults.set(Data(v2JSON.utf8), forKey: EnvironmentLibrary.legacyStorageKey)

        let migrated = EnvironmentLibrary.load(from: defaults)
        assert(migrated.scenes.count == 2, "Migrated library should have 2 scenes")
        assert(migrated.scenes[0].name == "My V2 Cozy", "Scene name preserved")
        assert(migrated.scenes[0].palette == .obsidian, "Legacy theme 3 maps to obsidian")
        assert(migrated.scenes[0].display.kelvinEnabled && migrated.scenes[0].display.kelvin < 4200, "Legacy warmth migrates to warm Kelvin")
        assert(migrated.scenes[0].hotkey == HotkeyBinding.numbered(2), "Legacy shortcut 2 migrates to HotkeyBinding")
        assert(migrated.scenes[0].focus.enterShortcut == "Focus On", "Legacy Focus shortcut preserved")

        // Verify v3 save & reload round-trip
        migrated.save(to: defaults)
        let reloaded = EnvironmentLibrary.load(from: defaults)
        assert(reloaded == migrated, "v3 library round-trip must be exact")
    }

    static func testStudioUpgradesAndSwitching() {
        let suiteName = "TakeItEasy.Upgrade.\(UUID())"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var library = EnvironmentLibrary.defaultLibrary()
        library.scenes.append(EnvironmentScene(name: "My couch", hotkey: .numbered(7)))
        library.scenes[1].subtitle = "My workspace"
        library.scenes[1].focus.autoHideMenuBar = false
        library.scenes[1].focus.hideDesktopIcons = true
        library.favoriteID = library.scenes.last!.id
        library.rules[0].target = library.favoriteID
        for key in ["studio_v3", "studio_v4", "studio_v5"] {
            defaults.removeObject(forKey: EnvironmentLibrary.storageKey)
            library.scenes[6].subtitle = key
            defaults.set(try! JSONEncoder().encode(library), forKey: key)
            assert(EnvironmentLibrary.load(from: defaults) == library, "\(key) preserves custom scenes, shortcuts, favorites and schedules")
        }
        let controller = AppController(defaults: defaults, headless: true)
        let menu = NSHostingView(rootView: MenuBarControlCenterView(app: controller))
        let menuSize = menu.fittingSize
        for _ in 0..<10 { _ = controller.addNewEnvironment() }
        let expandedSize = menu.fittingSize
        assert(menuSize.width == 348 && menuSize.height > 200 && expandedSize.height == menuSize.height, "The menu stays bounded as more vibes are added")
        controller.selectScene(controller.library.favoriteID)
        controller.setPreview(true)
        controller.applyBlendLive()
        assert(!controller.previewing && controller.isBlendingSelection, "A menu blend ends Studio preview and selects Blend")
        controller.library.productiveID = controller.library.scenes[2].id
        assert(controller.active == controller.blendedScene(), "Changing a live blend endpoint updates the active blend")
        controller.activate(controller.library.scenes[1])
        let captured = controller.captureCurrentSetup()
        assert(captured.display.colorGrade == controller.active?.display.colorGrade && captured.display.contrast == controller.active?.display.contrast, "Capture keeps the active color grade and contrast")
        assert(captured.focus.spotlightWarmTone == controller.active?.focus.spotlightWarmTone, "Capture keeps the active spotlight style")
        assert(!EnvironmentScene.starterLibrary().contains(where: { $0.appComfort.applyToEditors }), "Built-in vibes do not edit settings files without opt-in")
    }

    static func testEditorRecovery() {
        let suiteName = "TakeItEasy.Editor.\(UUID())"
        let defaults = UserDefaults(suiteName: suiteName)!
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName)
        let file = root.appendingPathComponent("Library/Application Support/Code/User/settings.json")
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: root)
        }
        func settings() -> [String: Int]? {
            guard let data = try? Data(contentsOf: file) else { return nil }
            return (try? JSONSerialization.jsonObject(with: data)) as? [String: Int]
        }
        try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data(#"{"editor.fontSize":14}"#.utf8).write(to: file)
        let editor = TypographyEngine(defaults: defaults, editorRoot: root)
        let boost = AppComfortProfile(applyToEditors: true, editorFontDelta: 2)
        editor.apply(profile: boost)
        assert(settings()?["editor.fontSize"] == 16, "Opt-in editor font boost applies")
        try! Data(#"{"editor.fontSize":18,"other":1}"#.utf8).write(to: file)
        editor.restoreAllSync()
        assert(settings() == ["editor.fontSize": 18, "other": 1], "Restore preserves a manual editor change")
        try! Data(#"{"other":2}"#.utf8).write(to: file)
        editor.apply(profile: boost)
        assert(settings()?["editor.fontSize"] != nil, "An unset font size can be boosted")
        let relaunched = TypographyEngine(defaults: defaults, editorRoot: root)
        relaunched.restoreAllSync()
        assert(settings() == ["other": 2], "Relaunch restores an unset font size without replacing other editor settings")
    }

    // MARK: 4. Productive ↔ Relaxed Blend Interpolation

    static func testBlendInterpolation() {
        var lib = EnvironmentLibrary.defaultLibrary()
        lib.blendAmount = 0.5
        let mid = lib.blend(usualBrightness: 0.8, usualPointer: 1.0, usualKeyboard: 0.5)
        assert(mid.id == EnvironmentScene.blendID, "Blend ID must match EnvironmentScene.blendID")
        assert(mid.display.kelvinEnabled, "Midpoint blend between Deep Work (6500K) and Evening (2600K) must enable Kelvin")
        assert(mid.display.kelvin > 4200 && mid.display.kelvin < 4900, "Midpoint Kelvin should be ~4550K (got \(mid.display.kelvin))")
        assert(mid.display.extraDimEnabled && abs(mid.display.extraDim - 0.09) < 0.02, "Midpoint dim should be ~0.09")
        for wp in StudioWallpaper.allCases {
            assert(wp.fileURL != nil, "Studio wallpaper \(wp.filename) must exist")
        }
        assert(mid.focus.spotlightEnabled, "Midpoint spotlight should stay active")
        assert(mid.focus.enterShortcut.isEmpty && mid.focus.leaveShortcut.isEmpty, "Blends never trigger Focus shortcuts")
    }

    // MARK: 5. Solar Schedule & Sleep Catch-Up

    static func testSolarScheduleAndCatchUp() {
        let cal = Calendar.current
        let today = Date()
        let solar = ScheduleRule.solarTimes(on: today)
        if let rise = solar.sunrise, let set = solar.sunset {
            assert(rise < set, "Sunrise must occur before sunset")
        }

        let idEvening = UUID()
        let idMorning = UUID()
        let rules = [
            ScheduleRule(trigger: .time, minutes: 22 * 60, target: idEvening, enabled: true),
            ScheduleRule(trigger: .time, minutes: 7 * 60, target: idMorning, enabled: true),
            ScheduleRule(trigger: .time, minutes: 8 * 60, target: nil, enabled: false),
        ]

        // Sleep from 21:00 yesterday until 09:00 today => latest missed enabled rule is 07:00 today (idMorning)
        let start = cal.date(bySettingHour: 21, minute: 0, second: 0, of: cal.date(byAdding: .day, value: -1, to: today)!)!
        let wake = cal.date(bySettingHour: 9, minute: 0, second: 0, of: today)!
        let caught = ScheduleRule.latest(in: rules, since: start, now: wake)
        assert(caught?.target == idMorning, "Sleep catch-up across midnight should fire latest missed enabled rule (7 AM)")
    }

    // MARK: 6. SessionEngine Transaction Safety, Manual Override Preservation & Crash Recovery

    static func testSessionSafetyAndCrashRecovery() {
        let suiteName = "dev.superlowburn.TakeItEasy.SessionTest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Mock hardware state
        var brightness: Float = 0.70
        var kb: Float = 0.60
        var pointer: Float = 1.0
        var dark = false
        var autoAppearance = false
        var motion = false
        var transparency = false
        var contrast = false
        var grayscale = false
        var trueTone = true
        var systemAccent = -999
        var dockHide = false
        var dockSize: Float = 0.35
        var menuHide = false
        var desktopHide = false
        var wallpaperPath = "/System/Library/Solar Gradients.heic"

        let mockBackend = ControlBackend(
            displayBrightness: { _, _ in HardwareControl(read: { brightness }, write: { brightness = $0 }) },
            keyboardBacklight: { HardwareControl(read: { kb }, write: { kb = $0 }) },
            pointerScale: { HardwareControl(read: { pointer }, write: { pointer = $0 }) },
            isAutoAppearance: { autoAppearance },
            darkMode: { HardwareControl(read: { autoAppearance ? nil : dark }, write: { if !autoAppearance { dark = $0 } }) },
            reduceMotion: { HardwareControl(read: { motion }, write: { motion = $0 }) },
            reduceTransparency: { HardwareControl(read: { transparency }, write: { transparency = $0 }) },
            increaseContrast: { HardwareControl(read: { contrast }, write: { contrast = $0 }) },
            eInkGrayscale: { HardwareControl(read: { grayscale }, write: { grayscale = $0 }) },
            trueTone: { HardwareControl(read: { trueTone }, write: { trueTone = $0 }) },
            systemAccent: { HardwareControl(read: { systemAccent }, write: { systemAccent = $0 }) },
            dockAutoHide: { HardwareControl(read: { dockHide }, write: { dockHide = $0 }) },
            dockTileSize: { HardwareControl(read: { dockSize }, write: { dockSize = $0 }) },
            menuBarAutoHide: { HardwareControl(read: { menuHide }, write: { menuHide = $0 }) },
            hideDesktopIcons: { HardwareControl(read: { desktopHide }, write: { desktopHide = $0 }) },
            desktopWallpapers: { [HardwareControls.builtInWallpaperKey: HardwareControl(read: { wallpaperPath }, write: { wallpaperPath = $0 })] }
        )

        let session = SessionEngine(defaults: defaults, storageKey: "restore_test", backend: mockBackend, allowDisplayModeSwitch: false)

        // Apply full environment
        let display = DisplayProfile(
            brightnessEnabled: true, brightness: 0.35,
            eInkMode: true, trueTone: false,
            keyboardBacklightEnabled: true, keyboardBacklight: 0.15,
            wallpaperEnabled: true, studioWallpaper: .velvetHorizon
        )
        let comfort = ComfortProfile(
            appearanceEnabled: true, darkMode: true,
            systemAccent: .purple,
            pointerEnabled: true, pointerScale: 1.8,
            reduceMotion: true, reduceTransparency: true, increaseContrast: true
        )
        let focus = FocusProfile(autoHideDock: true, dockSizeEnabled: true, dockTileSize: 0.65, autoHideMenuBar: true, hideDesktopIcons: true)

        session.apply(display: display, comfort: comfort, focus: focus, animated: false)
        assert(abs(brightness - 0.35) < 0.01 && abs(kb - 0.15) < 0.01 && abs(pointer - 1.8) < 0.01, "Continuous controls applied")
        assert(systemAccent == SystemAccent.purple.rawValue && abs(dockSize - 0.65) < 0.01, "System accent & Dock size applied")
        assert(wallpaperPath.hasSuffix("velvet_horizon.jpg"), "Desktop wallpaper applied")
        assert(dark && motion && transparency && contrast && grayscale && !trueTone && dockHide && menuHide && desktopHide, "All boolean controls applied")
        assert(session.hasChanges, "Session should track pending changes")

        // Simulate user manually overriding brightness outside Take It Easy
        brightness = 0.88

        // Simulate crash + relaunch with brand new SessionEngine reading persisted restore state!
        let recovered = SessionEngine(defaults: defaults, storageKey: "restore_test", backend: mockBackend, allowDisplayModeSwitch: false)
        assert(abs(brightness - 0.88) < 0.01, "Manual user override of brightness MUST be preserved on recovery")
        assert(abs(kb - 0.60) < 0.01 && abs(pointer - 1.0) < 0.01 && abs(dockSize - 0.35) < 0.01, "Unmodified continuous controls restored after crash")
        assert(systemAccent == -999, "System accent restored to Multicolor after crash")
        assert(wallpaperPath == "/System/Library/Solar Gradients.heic", "Original desktop wallpaper restored after crash")
        assert(!dark && !motion && !transparency && !contrast && !grayscale && trueTone && !dockHide && !menuHide && !desktopHide, "All boolean controls restored after crash")
        assert(!recovered.hasChanges, "Recovered session should be clean")

        var restricted = mockBackend
        restricted.canChangeAccessibility = { false }
        let restrictedSession = SessionEngine(defaults: defaults, storageKey: "restricted", backend: restricted, allowDisplayModeSwitch: false)
        let preferences = ComfortProfile(pointerEnabled: true, pointerScale: 1.5, reduceMotion: true, reduceTransparency: true, increaseContrast: true)
        restrictedSession.apply(display: .usual, comfort: preferences, focus: .usual, animated: false)
        assert(!motion && !transparency && !contrast && pointer == 1.5, "Blocked accessibility writes must not affect other controls")
        assert(restrictedSession.notes.contains { $0.contains("Accessibility") }, "Explain blocked accessibility settings")
        restrictedSession.restoreUsual()
        assert(pointer == 1 && !restrictedSession.hasChanges && defaults.data(forKey: "restricted") == nil, "No phantom accessibility changes after restore")

        var authorized = true
        restricted.canChangeAccessibility = { authorized }
        let revoked = SessionEngine(defaults: defaults, storageKey: "revoked", backend: restricted, allowDisplayModeSwitch: false)
        revoked.apply(display: .usual, comfort: ComfortProfile(reduceMotion: true), focus: .usual, animated: false)
        authorized = false
        revoked.restoreUsual()
        assert(motion && revoked.hasChanges && !revoked.notes.isEmpty, "Revoked access must keep the original setting for retry")
        authorized = true
        revoked.restoreUsual()
        assert(!motion && !revoked.hasChanges, "Retry restores the original setting when access returns")

        // Verify Auto Appearance is NEVER touched
        autoAppearance = true
        dark = false
        recovered.apply(display: .usual, comfort: ComfortProfile(appearanceEnabled: true, darkMode: true), focus: .usual, animated: false)
        assert(!dark, "Auto appearance must never be overridden")
        assert(recovered.notes.contains(where: { $0.contains("Auto appearance") }), "Should surface note when Auto appearance is preserved")

        let dim = DisplayProfile(brightnessEnabled: true, brightness: 0.25)
        recovered.apply(display: dim, comfort: .usual, focus: .usual, animated: false)
        brightness = 0.62
        for _ in 0..<2 {
            recovered.apply(display: dim, comfort: .usual, focus: .usual, animated: false)
        }
        assert(brightness == 0.62, "Repeated preview renders preserve a manual brightness change")
        recovered.restoreUsual()
        assert(!recovered.hasChanges && brightness == 0.62, "Ending the preview releases the manual override")

        var delayed = mockBackend
        let animator = SmoothFloatAnimator()
        delayed.finishBrightnessAnimation = animator.finish
        delayed.displayBrightness = { _, animated in
            HardwareControl(read: { brightness }, write: { target in
                if animated {
                    animator.animate(from: brightness, to: target, duration: 0.3, onStep: { brightness = $0 })
                } else {
                    animator.cancel()
                    brightness = target
                }
            })
        }
        let fading = SessionEngine(defaults: defaults, storageKey: "fade", backend: delayed, allowDisplayModeSwitch: false)
        fading.apply(display: dim, comfort: .usual, focus: .usual, animated: true)
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        fading.restoreUsual()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        assert(brightness == 0.62 && !fading.hasChanges, "Back to Usual mid-fade stops the animation and restores the baseline")
        fading.apply(display: dim, comfort: .usual, focus: .usual, animated: false)
        fading.restoreUsual()
        assert(brightness == 0.62, "An immediate quit after restore cannot leave an unfinished brightness fade")
        animator.cancel()

        let missing = DisplayProfile(wallpaperEnabled: true, customWallpaperPath: "/nonexistent/\(UUID()).jpg")
        recovered.apply(display: missing, comfort: .usual, focus: .usual, animated: false)
        assert(wallpaperPath == "/System/Library/Solar Gradients.heic" && !recovered.notes.isEmpty, "A missing custom image must not silently apply a bundled wallpaper")
        recovered.restoreUsual()
        var blocked = mockBackend
        var allowRestore = false
        blocked.desktopWallpapers = { [HardwareControls.builtInWallpaperKey: HardwareControl(read: { wallpaperPath }, write: { path in
            if allowRestore || path.hasSuffix(".jpg") { wallpaperPath = path }
        })] }
        let wallpaper = SessionEngine(defaults: defaults, storageKey: "wallpaper", backend: blocked, allowDisplayModeSwitch: false)
        wallpaper.apply(display: DisplayProfile(wallpaperEnabled: true), comfort: .usual, focus: .usual, animated: false)
        wallpaper.restoreUsual()
        assert(wallpaper.hasChanges && !wallpaper.notes.isEmpty, "A failed wallpaper restore remains retryable and visible")
        allowRestore = true
        wallpaper.restoreUsual()
        assert(!wallpaper.hasChanges && wallpaperPath == "/System/Library/Solar Gradients.heic", "A wallpaper restore retry recovers the original image")

        var external = "/Pictures/external.jpg"
        var connected = true
        var multiple = mockBackend
        multiple.desktopWallpapers = {
            var controls = mockBackend.desktopWallpapers()
            if connected { controls["external"] = HardwareControl(read: { external }, write: { external = $0 }) }
            return controls
        }
        let screens = SessionEngine(defaults: defaults, storageKey: "screens", backend: multiple, allowDisplayModeSwitch: false)
        var background = DisplayProfile(includeExternalDisplays: false, wallpaperEnabled: true)
        screens.apply(display: background, comfort: .usual, focus: .usual, animated: false)
        assert(external == "/Pictures/external.jpg" && wallpaperPath.hasSuffix("solstice_silk.jpg"), "Built-in only leaves the external wallpaper alone")
        background.includeExternalDisplays = true
        screens.apply(display: background, comfort: .usual, focus: .usual, animated: false)
        assert(external == wallpaperPath, "An opted-in display receives the wallpaper")
        connected = false
        screens.restoreUsual()
        assert(screens.hasChanges && wallpaperPath == "/System/Library/Solar Gradients.heic", "Unplugging a display keeps its pending wallpaper separate")
        connected = true
        let reconnected = SessionEngine(defaults: defaults, storageKey: "screens", backend: multiple, allowDisplayModeSwitch: false)
        assert(!reconnected.hasChanges && external == "/Pictures/external.jpg", "Relaunch restores each screen’s own image")
    }

    // MARK: 8. Read-Only Live Hardware Probe

    static func testLiveReadOnlyProbe() {
        let caps = SystemCapabilities.probe()
        let apps = TypographyEngine.detectInstalledApps()
        print("   Capabilities -> scale:\(caps.displayScale) bright:\(caps.brightness) kb:\(caps.keyboardBacklight) trueTone:\(caps.trueTone) nightShift:\(caps.nightShiftSupported)(active:\(caps.nightShiftActive)) eInk:\(caps.eInkGrayscale) dock:\(caps.dockAutoHide) extDisplays:\(caps.externalDisplayCount)")
        print("   Detected apps -> \(apps.map(\.name).joined(separator: ", "))")
        assert(caps.eInkGrayscale, "CoreGraphics grayscale control should be present on macOS")
        assert(caps.dockAutoHide, "CoreDock auto-hide control should be present on macOS")
        assert(UpdateEngine.isVersion("3.4", newerThan: "3.3"), "Semver 3.4 > 3.3")
        assert(UpdateEngine.isVersion("3.3.1", newerThan: "3.3"), "Semver 3.3.1 > 3.3")
        assert(!UpdateEngine.isVersion("3.3", newerThan: "3.3"), "Semver 3.3 == 3.3")
        assert(!UpdateEngine.isVersion("3.2.9", newerThan: "3.3"), "Semver 3.2.9 < 3.3")
    }

    // MARK: 9. Offscreen Visual QA Screenshots (Zero Windows, Zero Focus Steal!)

    static func renderOffscreenPreviews(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suiteName = "dev.superlowburn.TakeItEasy.VisualQA.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = AppController(defaults: defaults, headless: true)

        // 1. Creative Studio — Evening (Display tab)
        if let evening = controller.library.scenes.first(where: { $0.name == "Evening" }) {
            controller.selectScene(evening.id)
            controller.activate(evening)
        }
        saveSnapshot(
            CreativeStudioView(app: controller, animateMesh: false)
                .frame(width: 1020, height: 690)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 1020, height: 690),
            to: directory.appendingPathComponent("qa_01_studio_light_display.png")
        )

        // 2. Primary Screen — Productive ↔ Relaxed
        controller.selectBlend()
        controller.library.blendAmount = 0.62
        saveSnapshot(
            CreativeStudioView(app: controller, animateMesh: false)
                .frame(width: 1020, height: 690)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 1020, height: 690),
            to: directory.appendingPathComponent("qa_02_studio_blend.png")
        )

        // 3. Solar Schedule
        controller.selectSchedule()
        for idx in controller.library.rules.indices {
            controller.library.rules[idx].enabled = true
        }
        saveSnapshot(
            CreativeStudioView(app: controller, animateMesh: false)
                .frame(width: 1020, height: 690)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 1020, height: 690),
            to: directory.appendingPathComponent("qa_03_studio_schedule.png")
        )

        // 4. Apple HIG Menu Bar Control Center Popover
        if let evening = controller.library.scenes.first(where: { $0.name == "Evening" }) {
            controller.activate(evening)
        }
        saveSnapshot(
            MenuBarControlCenterView(app: controller)
                .frame(width: 348)
                .background(Color(hex: 0x1A1B22))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(16)
                .background(Color(hex: 0x0B0C12))
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 380, height: 368),
            to: directory.appendingPathComponent("qa_04_menubar_control_center.png")
        )

        // 5. Floating Quick-Switcher HUD
        saveSnapshot(
            QuickSwitcherHUDView(app: controller)
                .padding(20)
                .background(Color(hex: 0x080A12))
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 780, height: 274),
            to: directory.appendingPathComponent("qa_05_quick_switcher_hud.png")
        )

        print("   Rendered 5 offscreen QA previews to \(directory.path)")
    }

    static func saveSnapshot<V: View>(_ view: V, size: CGSize, dark: Bool = true, to url: URL) {
        // Render via an unshown offscreen NSWindow (never ordered front, app activationPolicy == .prohibited => ZERO focus steal!)
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        // Run a brief runloop pulse so SwiftUI finishes initial layout pass
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        hosting.layoutSubtreeIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            assert(false, "Failed to allocate bitmap rep for \(url.lastPathComponent)")
            return
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
            assert(png.count > 10_000, "Rendered snapshot \(url.lastPathComponent) should be non-trivial")
        } else {
            assert(false, "Failed to encode PNG for \(url.lastPathComponent)")
        }
        window.contentView = nil
    }
}
