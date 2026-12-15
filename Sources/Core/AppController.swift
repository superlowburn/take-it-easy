import AppKit
import Combine
import SwiftUI

// MARK: - Navigation Destination inside Creative Studio

enum StudioSection: Equatable, Hashable {
    case scene(UUID)
    case blend
    case schedule
}

// MARK: - Central Reactive App Controller

@MainActor
final class AppController: ObservableObject {
    @Published var library: EnvironmentLibrary {
        didSet {
            guard !isBootstrapping else { return }
            library.save(to: defaults)
            let hotkeysChanged = oldValue.toggleHotkey != library.toggleHotkey ||
                oldValue.hudHotkey != library.hudHotkey ||
                oldValue.scenes.map(\.hotkey) != library.scenes.map(\.hotkey)
            if hotkeysChanged && !headlessMode {
                hotkeys.sync(library: library)
                refreshNotes()
            }
            if oldValue.rules != library.rules {
                lastScheduleTick = Date()
            }
            if previewing {
                queueLivePreview()
            } else if active?.id == EnvironmentScene.blendID,
                      oldValue.blendAmount != library.blendAmount ||
                      oldValue.scene(oldValue.productiveID) != library.scene(library.productiveID) ||
                      oldValue.scene(oldValue.relaxedID) != library.scene(library.relaxedID) {
                let blend = blendedScene()
                active = blend
                render(blend, animated: false)
                updateTypography(for: blend)
            }
            if oldValue.scenes.map(\.title) != library.scenes.map(\.title) {
                onStatusChanged?()
            }
        }
    }

    @Published var studioSection: StudioSection
    @Published private(set) var active: EnvironmentScene?
    @Published private(set) var previewing: Bool = false
    @Published private(set) var notes: [String] = []
    @Published private(set) var capabilities: SystemCapabilities
    @Published private(set) var detectedApps: [TypographyEngine.DetectedApp]
    @Published var isHUDVisible: Bool = false

    let session: SessionEngine
    let colorGrade: ColorGradeEngine
    let overlays: AtmosphereOverlayEngine
    let typography: TypographyEngine
    let focus: FocusShortcutsEngine
    let hotkeys: HotkeyManager
    let updater: UpdateEngine

    // Callbacks wired by AppDelegate
    var onStatusChanged: (() -> Void)?
    var onWillChangeDisplayMode: (() -> Void)?
    var onOpenStudio: (() -> Void)?
    var onToggleHUD: (() -> Void)?
    var onDismissHUD: (() -> Void)?
    var onQuit: (() -> Void)?

    private let defaults: UserDefaults
    private let headlessMode: Bool
    private var isBootstrapping = true
    private var previewWorkItem: DispatchWorkItem?
    private var typographyWorkItem: DispatchWorkItem?
    private var scheduleTimer: Timer?
    private var lastScheduleTick = Date()
    private var shown: EnvironmentScene?

    var needsRestore: Bool { session.hasChanges || typography.hasPendingFonts }
    var activeSceneTitle: String {
        if previewing { return "Previewing \(selectedScene.title)" }
        if let active {
            return title(for: active)
        }
        return needsRestore ? "Restore pending" : "Usual"
    }

    var isBlendingSelection: Bool {
        studioSection == .blend
    }

    var selectedScene: EnvironmentScene {
        get {
            switch studioSection {
            case .scene(let id):
                return library.scene(id)
            case .blend:
                return blendedScene()
            case .schedule:
                return library.scene(library.favoriteID)
            }
        }
        set {
            guard case .scene = studioSection,
                  let idx = library.scenes.firstIndex(where: { $0.id == newValue.id }) else { return }
            library.scenes[idx] = newValue
        }
    }

    init(defaults: UserDefaults = .standard, headless: Bool = false) {
        self.defaults = defaults
        self.headlessMode = headless
        let loaded = EnvironmentLibrary.load(from: defaults)
        self.library = loaded
        self.studioSection = .blend
        self.capabilities = SystemCapabilities.probe()
        self.detectedApps = TypographyEngine.detectInstalledApps()

        self.session = SessionEngine(defaults: defaults, allowDisplayModeSwitch: !headless)
        self.colorGrade = ColorGradeEngine()
        self.overlays = AtmosphereOverlayEngine()
        self.typography = TypographyEngine(defaults: defaults)
        self.focus = FocusShortcutsEngine()
        self.hotkeys = HotkeyManager()
        self.updater = UpdateEngine()

        self.isBootstrapping = false

        self.session.onWillChangeDisplayMode = { [weak self] in
            self?.onWillChangeDisplayMode?()
        }

        self.focus.report = { [weak self] msg in
            Task { @MainActor in
                self?.notes.append(msg)
                self?.onStatusChanged?()
            }
        }

        if !headless {
            self.hotkeys.onTrigger = { [weak self] action in
                self?.handleHotkey(action)
            }
            self.hotkeys.sync(library: loaded)
            refreshNotes()
            startScheduler()
        }
    }

    func title(for scene: EnvironmentScene) -> String {
        if scene.id == EnvironmentScene.blendID { return scene.name }
        return library.scenes.first { $0.id == scene.id }?.title ?? scene.title
    }

    func blendedScene() -> EnvironmentScene {
        library.blend(
            usualBrightness: session.usualBrightness,
            usualPointer: session.usualPointer,
            usualKeyboard: session.usualKeyboardBacklight
        )
    }

    func refreshCapabilities() {
        capabilities = SystemCapabilities.probe()
        detectedApps = TypographyEngine.detectInstalledApps()
    }

    // MARK: - Library Mutations

    func selectScene(_ id: UUID) {
        setPreview(false)
        studioSection = .scene(id)
    }

    func selectBlend() {
        setPreview(false)
        studioSection = .blend
    }

    func selectSchedule() {
        setPreview(false)
        studioSection = .schedule
    }

    @discardableResult
    func addNewEnvironment() -> EnvironmentScene {
        let palettes = ScenePalette.allCases
        let palette = palettes[library.scenes.count % palettes.count]
        let created = EnvironmentScene(
            name: uniqueName("New Environment"),
            subtitle: "Custom comfort profile",
            palette: palette
        )
        library.scenes.append(created)
        selectScene(created.id)
        return created
    }

    @discardableResult
    func duplicateSelected() -> EnvironmentScene {
        var copy = selectedScene
        copy.id = UUID()
        copy.hotkey = nil
        let baseName = isBlendingSelection ? "Blended Mood" : "\(copy.title) Copy"
        copy.name = uniqueName(baseName)
        library.scenes.append(copy)
        selectScene(copy.id)
        return copy
    }

    @discardableResult
    func captureCurrentSetup() -> EnvironmentScene {
        var captured = EnvironmentScene(
            name: uniqueName("My Setup"),
            subtitle: "Captured from your Mac",
            palette: shown?.palette ?? .solstice
        )
        if let display = BuiltInDisplay() {
            captured.display.scaleEnabled = true
            captured.display.resolution = display.current.sizeLabel
            if let b = HardwareControls.brightness(display.id)?.read(), b >= 0.05 {
                captured.display.brightnessEnabled = true
                captured.display.brightness = b
            }
        }
        if let kb = HardwareControls.keyboardBacklight?.read() {
            captured.display.keyboardBacklightEnabled = true
            captured.display.keyboardBacklight = kb
        }
        if let tt = HardwareControls.trueTone?.read() {
            captured.display.trueTone = tt
        }
        if let gray = HardwareControls.eInkGrayscale?.read(), gray {
            captured.display.eInkMode = true
        }
        if !HardwareControls.isAutoAppearance, let dark = HardwareControls.darkMode?.read() {
            captured.comfort.appearanceEnabled = true
            captured.comfort.darkMode = dark
        }
        if let ptr = HardwareControls.pointerScale?.read() {
            captured.comfort.pointerEnabled = true
            captured.comfort.pointerScale = ptr
        }
        captured.comfort.reduceMotion = HardwareControls.reduceMotion?.read()
        captured.comfort.reduceTransparency = HardwareControls.reduceTransparency?.read()
        captured.comfort.increaseContrast = HardwareControls.increaseContrast?.read()
        captured.comfort.systemAccent = HardwareControls.systemAccent.read().flatMap(SystemAccent.init(rawValue:))
        captured.focus.autoHideDock = HardwareControls.dockAutoHide?.read()
        captured.focus.autoHideMenuBar = HardwareControls.menuBarAutoHide.read()
        if let size = HardwareControls.dockTileSize?.read() {
            captured.focus.dockSizeEnabled = true
            captured.focus.dockTileSize = size
        }
        if let path = HardwareControls.desktopWallpapers()[HardwareControls.builtInWallpaperKey]?.read() {
            captured.display.wallpaperEnabled = true
            if let bundled = StudioWallpaper.allCases.first(where: { $0.fileURL?.path == path }) {
                captured.display.studioWallpaper = bundled
            } else {
                captured.display.customWallpaperPath = path
            }
        }
        captured.display.includeExternalDisplays = false

        if let current = shown {
            captured.display.includeExternalDisplays = current.display.includeExternalDisplays && current.display.wallpaperEnabled
            captured.display.colorGrade = current.display.colorGrade
            captured.display.contrast = current.display.contrast
            captured.display.whiteSoftness = current.display.whiteSoftness
            captured.display.kelvinEnabled = current.display.kelvinEnabled
            captured.display.kelvin = current.display.kelvin
            captured.display.extraDimEnabled = current.display.extraDimEnabled
            captured.display.extraDim = current.display.extraDim
            captured.display.vignetteEnabled = current.display.vignetteEnabled
            captured.display.vignetteIntensity = current.display.vignetteIntensity
            captured.focus.spotlightEnabled = current.focus.spotlightEnabled
            captured.focus.spotlightOpacity = current.focus.spotlightOpacity
            captured.focus.spotlightWarmTone = current.focus.spotlightWarmTone
            captured.focus.spotlightBlur = current.focus.spotlightBlur
            captured.appComfort = current.appComfort
        }

        library.scenes.append(captured)
        selectScene(captured.id)
        onOpenStudio?()
        return captured
    }

    func removeSelected() {
        guard case .scene(let id) = studioSection, library.scenes.count > 2 else { return }
        if active?.id == id { restoreUsual() } else { setPreview(false) }
        var updated = library
        updated.scenes.removeAll { $0.id == id }
        updated.rules.removeAll { $0.target == id }
        if updated.favoriteID == id { updated.favoriteID = updated.scenes[0].id }
        if updated.productiveID == id {
            updated.productiveID = updated.scenes.first { $0.id != updated.relaxedID }?.id ?? updated.scenes[0].id
        }
        if updated.relaxedID == id {
            updated.relaxedID = updated.scenes.first { $0.id != updated.productiveID }?.id ?? updated.scenes[0].id
        }
        library = updated
        studioSection = .scene(updated.favoriteID)
    }

    private func uniqueName(_ base: String) -> String {
        var candidate = base
        var n = 2
        while library.scenes.contains(where: { $0.title.caseInsensitiveCompare(candidate) == .orderedSame }) {
            candidate = "\(base) \(n)"
            n += 1
        }
        return candidate
    }

    // MARK: - Live Preview, Activation & Quick Adjustments

    func setPreview(_ enabled: Bool) {
        guard previewing != enabled else { return }
        previewWorkItem?.cancel()
        previewWorkItem = nil
        previewing = enabled
        render(enabled ? selectedScene : active, animated: false)
    }

    private func queueLivePreview() {
        guard previewWorkItem == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, self.previewing else { return }
                self.previewWorkItem = nil
                self.render(self.selectedScene, animated: false)
            }
        }
        previewWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    func applySelected() {
        activate(selectedScene)
    }

    func applyBlendLive() {
        activate(blendedScene(), animated: false)
    }

    func setLiveBlendAmount(_ amount: Double) {
        let alreadyBlending = !previewing && active?.id == EnvironmentScene.blendID
        library.blendAmount = min(1, max(0, amount))
        if !alreadyBlending { applyBlendLive() }
    }

    func activate(_ scene: EnvironmentScene?, animated: Bool? = nil) {
        lastScheduleTick = Date()
        previewWorkItem?.cancel()
        previewWorkItem = nil
        previewing = false
        active = scene
        if let scene {
            if scene.id == EnvironmentScene.blendID {
                studioSection = .blend
            } else {
                studioSection = .scene(scene.id)
            }
        }
        render(scene, animated: animated ?? library.smoothTransitions)
        if !headlessMode {
            focus.switchTo(scene)
            updateTypography(for: scene)
        }
    }

    private func updateTypography(for scene: EnvironmentScene?) {
        guard !headlessMode else { return }
        typographyWorkItem?.cancel()
        guard let scene, scene.id == EnvironmentScene.blendID,
              scene.appComfort.applyToBrowsers || scene.appComfort.applyToEditors else {
            typography.apply(profile: scene?.appComfort)
            refreshNotes()
            return
        }
        let work = DispatchWorkItem { [weak self] in
            self?.typography.apply(profile: scene.appComfort)
            self?.refreshNotes()
        }
        typographyWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func toggleScene(_ scene: EnvironmentScene) {
        if active?.id == scene.id {
            restoreUsual()
        } else {
            activate(scene)
        }
    }

    func restoreUsual() {
        activate(nil)
    }

    func resetToCuratedVibes() {
        restoreUsual()
        let fresh = EnvironmentLibrary.defaultLibrary()
        var next = library
        next.scenes = fresh.scenes
        next.favoriteID = fresh.favoriteID
        next.productiveID = fresh.productiveID
        next.relaxedID = fresh.relaxedID
        next.blendAmount = 0.5
        next.rules = fresh.rules
        library = next
        studioSection = .blend
    }

    /// Direct instant micro-adjustment from the Menu Bar Control Center popover.
    func quickAdjust(
        colorGrade: ColorGrade? = nil,
        kelvin: Double? = nil,
        extraDim: Float? = nil,
        contrast: Float? = nil,
        spotlight: Float? = nil,
        brightness: Float? = nil
    ) {
        var target = active ?? library.scene(library.favoriteID)
        if let colorGrade {
            target.display.colorGrade = colorGrade
        }
        if let kelvin {
            target.display.kelvinEnabled = abs(kelvin - KelvinScience.neutral) > 60
            target.display.kelvin = kelvin
        }
        if let extraDim {
            target.display.extraDimEnabled = extraDim > 0.005
            target.display.extraDim = extraDim
        }
        if let contrast {
            target.display.contrast = contrast
        }
        if let spotlight {
            target.focus.spotlightEnabled = spotlight > 0.015
            target.focus.spotlightOpacity = spotlight
        }
        if let brightness {
            target.display.brightnessEnabled = true
            target.display.brightness = brightness
        }
        if let idx = library.scenes.firstIndex(where: { $0.id == target.id }) {
            library.scenes[idx] = target
        }
        active = target
        render(target, animated: false)
    }

    func handleTermination() {
        previewWorkItem?.cancel()
        typographyWorkItem?.cancel()
        colorGrade.restore(animated: false)
        overlays.hideAll(animated: false)
        session.restoreUsual(animated: false)
        if !headlessMode {
            typography.restoreAllSync()
            focus.quit()
        }
    }

    func handleScreenParametersChanged() {
        refreshCapabilities()
        if !headlessMode {
            colorGrade.apply(display: shown?.display, animated: false)
            _ = overlays.apply(scene: shown, animated: false)
        }
    }

    // MARK: - Hotkeys & Scheduler

    private func handleHotkey(_ action: HotkeyAction) {
        switch action {
        case .toggleFavorite:
            if active != nil || previewing || needsRestore {
                restoreUsual()
            } else {
                activate(library.scene(library.favoriteID))
            }
        case .toggleHUD:
            onToggleHUD?()
        case .scene(let id):
            if active?.id == id {
                restoreUsual()
            } else if let found = library.scenes.first(where: { $0.id == id }) {
                activate(found)
            }
        }
    }

    private func startScheduler() {
        scheduleTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkSchedule() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.checkSchedule() }
        }
    }

    func checkSchedule(now: Date = Date()) {
        let matched = ScheduleRule.latest(in: library.rules, since: lastScheduleTick, now: now)
        lastScheduleTick = now
        guard let matched else { return }
        if let id = matched.target, let scene = library.scenes.first(where: { $0.id == id }) {
            activate(scene)
        } else {
            restoreUsual()
        }
    }

    private func render(_ scene: EnvironmentScene?, animated: Bool) {
        shown = scene
        guard !headlessMode else { return }
        session.apply(scene: scene, animated: animated)
        colorGrade.apply(display: scene?.display, animated: animated)
        overlayNote = overlays.apply(scene: scene, animated: animated)
        refreshNotes()
    }

    private var overlayNote: String?

    private func refreshNotes() {
        notes = session.notes + typography.editorNotes + hotkeys.conflicts + [overlayNote].compactMap { $0 }
        onStatusChanged?()
    }
}
