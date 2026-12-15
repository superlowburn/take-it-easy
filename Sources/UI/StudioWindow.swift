import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Apple HIG Studio Window (Tab-Free, Grouped Clarity, Progressive Disclosure)

struct CreativeStudioView: View {
    @ObservedObject var app: AppController
    @ObservedObject var updater: UpdateEngine
    var animateMesh: Bool = true

    init(app: AppController, animateMesh: Bool = true) {
        self.app = app
        self.updater = app.updater
        self.animateMesh = animateMesh
    }

    @State private var isEditingName = false
    @State private var showDeleteConfirm = false
    @State private var showResetConfirm = false
    @State private var showFineTune = false
    @State private var showAppleFocus = false
    @State private var appleShortcuts: [String]? = nil
    @State private var loadingShortcuts = false
    @FocusState private var nameFocused: Bool

    private var scene: EnvironmentScene { app.selectedScene }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 218)
                .background(.ultraThinMaterial)

            Divider()

            VStack(spacing: 0) {
                Group {
                    switch app.studioSection {
                    case .blend:
                        blendWorkspace
                    case .schedule:
                        scheduleWorkspace
                    case .scene:
                        sceneWorkspace
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                footerBar
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 880, idealWidth: 960, minHeight: 600, idealHeight: 660)
        .tint(scene.palette.accent)
        .onChange(of: nameFocused) { _, focused in
            if !focused { isEditingName = false }
        }
        .onChange(of: app.studioSection) { _, _ in
            isEditingName = false
            showFineTune = false
        }
        .alert("Delete “\(scene.title)”?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { app.removeSelected() }
        } message: {
            Text("Its schedules will also be removed. Your usual Mac settings stay safe.")
        }
        .alert("Replace all environments?", isPresented: $showResetConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Replace All", role: .destructive) { app.resetToCuratedVibes() }
        } message: {
            Text("This replaces your custom environments, their shortcuts, favorite, blend and schedules with the six curated vibes and default schedules. This can’t be undone.")
        }
    }

    // MARK: - Native macOS Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer().frame(height: 24) // Clean breathing room below traffic lights

            // #1 Primary Control
            sidebarItem(
                title: "Productive ↔ Relaxed",
                icon: "slider.horizontal.3",
                selected: app.studioSection == .blend,
                active: app.active?.id == EnvironmentScene.blendID
            ) {
                app.selectBlend()
            }

            Divider().padding(.vertical, 4)

            HStack {
                Text("Environments")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button {
                        _ = app.addNewEnvironment()
                        focusTitleField()
                    } label: {
                        Label("New Environment", systemImage: "plus")
                    }
                    Button {
                        _ = app.captureCurrentSetup()
                        focusTitleField()
                    } label: {
                        Label("Capture Current Mac", systemImage: "camera")
                    }
                    Divider()
                    Button {
                        showResetConfirm = true
                    } label: {
                        Label("Reset to Curated Vibes…", systemImage: "sparkles")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Add, capture, or load curated vibes")
            }
            .padding(.horizontal, 10)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 2) {
                    ForEach(app.library.scenes) { entry in
                        sidebarItem(
                            title: entry.title,
                            icon: entry.icon,
                            selected: app.studioSection == .scene(entry.id),
                            active: app.active?.id == entry.id,
                            favorite: app.library.favoriteID == entry.id
                        ) {
                            app.selectScene(entry.id)
                        }
                    }
                }
            }

            Divider().padding(.vertical, 4)

            sidebarItem(
                title: "Schedule",
                icon: "sun.and.horizon",
                selected: app.studioSection == .schedule
            ) {
                app.selectSchedule()
            }

            Divider().padding(.vertical, 4)

            // Version Number & One-Click Update Control (Apple HIG quiet utility row)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(UpdateEngine.displayVersion)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer()
                    updateButton
                }
                if let statusLine = updateStatusSubtitle {
                    Text(statusLine)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 2)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var updateButton: some View {
        switch updater.state {
        case .checking, .updating:
            ProgressView()
                .controlSize(.mini)
        case .localUpdateAvailable(_, let available, _):
            Button("Install \(available)") {
                updater.performUpdate()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)
        case .remoteUpdateAvailable(_, let available, let url):
            Button("Get \(available)") {
                updater.openReleasePage(url)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)
        case .upToDate:
            if UpdateEngine.hasLocalSourceRepo {
                Button("Reinstall") {
                    updater.performUpdate()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Rebuild from workspace and reinstall to /Applications")
            } else {
                Button("Check") {
                    updater.checkForUpdates()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        case .idle, .failed:
            Button("Update") {
                updater.checkForUpdates()
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .help("Check for updates")
        }
    }

    private var updateStatusSubtitle: String? {
        switch updater.state {
        case .idle: return nil
        case .checking: return "Checking for updates…"
        case .upToDate: return "Up to date"
        case .localUpdateAvailable(_, _, let reason): return reason
        case .remoteUpdateAvailable(_, let available, _): return "\(available) on GitHub"
        case .updating(let stage): return stage
        case .failed(let message): return message
        }
    }

    private func sidebarItem(
        title: String,
        icon: String,
        selected: Bool,
        active: Bool = false,
        favorite: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                    .frame(width: 18)

                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if favorite && !active {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
                if active {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 6.5, height: 6.5)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.primary.opacity(0.10) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - #1 Primary Screen: Productive ↔ Relaxed (Pure Simplicity)

    private var blendWorkspace: some View {
        let leftScene = app.library.scene(app.library.productiveID)
        let rightScene = app.library.scene(app.library.relaxedID)

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 24) {
                // Clean Atmospheric Preview Stage
                previewStage(blending: true)

                // Single Grouped Control Card
                higGroup {
                    HStack(spacing: 12) {
                        Picker("Productive", selection: $app.library.productiveID) {
                            ForEach(app.library.scenes.filter { $0.id != app.library.relaxedID }) {
                                Text($0.title).tag($0.id)
                            }
                        }
                        .frame(maxWidth: .infinity)

                        Button {
                            var lib = app.library
                            (lib.productiveID, lib.relaxedID) = (lib.relaxedID, lib.productiveID)
                            app.library = lib
                        } label: {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Swap environments")

                        Picker("Relaxed", selection: $app.library.relaxedID) {
                            ForEach(app.library.scenes.filter { $0.id != app.library.productiveID }) {
                                Text($0.title).tag($0.id)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    Divider()

                    SpectrumBlendBar(
                        leftScene: leftScene,
                        rightScene: rightScene,
                        amount: $app.library.blendAmount,
                        compact: false
                    )
                    .padding(.vertical, 4)

                    Divider()

                    HStack {
                        Text("Turn on Live Preview below to feel your Mac glide as you slide.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Save as Environment") {
                            _ = app.duplicateSelected()
                            focusTitleField()
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Tab-Free Apple HIG Environment Editor (4 Calm Essentials + Single Advanced Disclosure)

    private var sceneWorkspace: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Clean Preview + Title Stage
                previewStage(blending: false)

                // 2. Look (One Click Sets the Full Color Science Recipe)
                higSection("Look") {
                    higGroup {
                        HStack(spacing: 6) {
                            ForEach(ColorGrade.allCases) { grade in
                                let selected = scene.display.colorGrade == grade
                                Button {
                                    applyColorGradePreset(grade)
                                } label: {
                                    VStack(spacing: 5) {
                                        Circle()
                                            .fill(grade.swatch)
                                            .frame(width: 22, height: 22)
                                            .overlay(
                                                Circle().strokeBorder(.white, lineWidth: selected ? 2.2 : 0)
                                            )
                                            .shadow(color: selected ? grade.swatch.opacity(0.55) : .clear, radius: 5)
                                        Text(grade.rawValue)
                                            .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                            .foregroundStyle(selected ? .primary : .secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(selected ? Color.primary.opacity(0.09) : .clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Divider()

                        higRow("Softness & Dimming") {
                            HStack(spacing: 10) {
                                Slider(
                                    value: Binding(
                                        get: { scene.display.extraDimEnabled ? Double(scene.display.extraDim) : 0 },
                                        set: { val in
                                            app.selectedScene.display.extraDim = Float(val)
                                            app.selectedScene.display.extraDimEnabled = val > 0.005
                                        }
                                    ),
                                    in: 0...0.55
                                )
                                .frame(width: 180)
                                Text(scene.display.extraDimEnabled ? "\(Int((scene.display.extraDim * 100).rounded()))%" : "Off")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .frame(width: 36, alignment: .trailing)
                            }
                        }

                        Divider()

                        higRow("Desktop Image") {
                            HStack(spacing: 8) {
                                Picker("Wallpaper", selection: Binding<StudioWallpaper?>(
                                    get: { scene.display.customWallpaperPath == nil ? scene.display.studioWallpaper : nil },
                                    set: { wallpaper in
                                        guard let wallpaper else { return }
                                        var display = scene.display
                                        display.studioWallpaper = wallpaper
                                        display.customWallpaperPath = nil
                                        app.selectedScene.display = display
                                    }
                                )) {
                                    if let path = scene.display.customWallpaperPath {
                                        Text(URL(fileURLWithPath: path).lastPathComponent).tag(StudioWallpaper?.none)
                                    }
                                    ForEach(StudioWallpaper.allCases) { wp in
                                        Text(wp.displayName).tag(Optional(wp))
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 152)
                                .disabled(!scene.display.wallpaperEnabled)
                                .opacity(scene.display.wallpaperEnabled ? 1 : 0.42)

                                Button("Choose…") {
                                    let panel = NSOpenPanel()
                                    panel.allowedContentTypes = [.image]
                                    if panel.runModal() == .OK, let url = panel.url {
                                        app.selectedScene.display.customWallpaperPath = url.path
                                        app.selectedScene.display.wallpaperEnabled = true
                                    }
                                }
                                .controlSize(.small)
                                .disabled(!scene.display.wallpaperEnabled)

                                Toggle("", isOn: $app.selectedScene.display.wallpaperEnabled)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }
                        }
                    }
                }

                // 3. Comfort & Focus (Just 4 Simple Native Controls)
                higSection("Comfort & Focus") {
                    higGroup {
                        higRow("Built-in Display Scale") {
                            let sizes = BuiltInDisplay()?.compatible.map(\.sizeLabel) ?? []
                            Picker("Display Scale", selection: displayScaleBinding) {
                                Text("Usual").tag(String?.none)
                                Text("One step larger").tag(Optional(""))
                                Divider()
                                if scene.display.scaleEnabled && !scene.display.resolution.isEmpty && !sizes.contains(scene.display.resolution) {
                                    Text("\(scene.display.resolution) (unavailable)").tag(Optional(scene.display.resolution))
                                }
                                ForEach(sizes, id: \.self) { size in
                                    Text(size).tag(Optional(size))
                                }
                            }
                            .labelsHidden()
                            .frame(width: 210)
                        }

                        Divider()

                        higRow(app.capabilities.autoAppearanceActive ? "Appearance (Auto)" : "Appearance") {
                            Picker("Appearance", selection: appearanceTriState) {
                                Text("Usual").tag(0)
                                Text("Light").tag(1)
                                Text("Dark").tag(2)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 210)
                        }

                        Divider()

                        higRow("Spotlight Active Window", subtitle: "Blurs and softens everything behind your active window") {
                            Toggle("", isOn: $app.selectedScene.focus.spotlightEnabled)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }

                        Divider()

                        higRow("Hide Dock") {
                            Picker("Hide Dock", selection: $app.selectedScene.focus.autoHideDock) {
                                Text("Usual").tag(Bool?.none)
                                Text("Show").tag(Optional(false))
                                Text("Hide").tag(Optional(true))
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 210)
                        }
                    }
                }

                // 4. Shortcut (Single Clean Row)
                higSection("Shortcut") {
                    higGroup {
                        higRow("Switch to “\(scene.title)”") {
                            HotkeyRecorderButton(binding: $app.selectedScene.hotkey, placeholder: "Record…")
                        }
                    }
                }

                // 5. Progressive Disclosure: Fine-Tune & Hardware (All 15 Deep Knobs Tucked Calmly Away!)
                higGroup {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showFineTune.toggle() }
                    } label: {
                        HStack {
                            Text("Fine-Tune & Hardware")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Text("Warmth, Contrast, Accent, Keyboard, Apps, Global Shortcuts")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(showFineTune ? 90 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showFineTune {
                        Divider().padding(.vertical, 4)
                        fineTuneDetails
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Progressive Disclosure: Deep Hardware & App Controls

    @ViewBuilder
    private var fineTuneDetails: some View {
        VStack(spacing: 12) {
            higRow("Color Temperature", subtitle: scene.display.kelvinEnabled ? KelvinScience.label(for: scene.display.kelvin) : "Off") {
                HStack(spacing: 10) {
                    TactileSlider(
                        value: $app.selectedScene.display.kelvin,
                        range: KelvinScience.minKelvin...KelvinScience.maxKelvin,
                        step: 50,
                        trackGradient: TactileSlider.kelvinGradient,
                        fillColor: EasyTokens.warmGold,
                        height: 18,
                        showDetent: KelvinScience.neutral
                    )
                    .frame(width: 170)
                    .disabled(!scene.display.kelvinEnabled)
                    .opacity(scene.display.kelvinEnabled ? 1 : 0.35)
                    Toggle("", isOn: $app.selectedScene.display.kelvinEnabled).labelsHidden().toggleStyle(.switch)
                }
            }

            Divider()

            higRow("Contrast") {
                HStack(spacing: 8) {
                    Slider(value: floatBinding($app.selectedScene.display.contrast), in: 0.75...1.30).frame(width: 160)
                    Text("\(Int((scene.display.contrast * 100).rounded()))%").font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit().frame(width: 38, alignment: .trailing)
                }
            }

            higRow("White Softness") {
                HStack(spacing: 8) {
                    Slider(value: floatBinding($app.selectedScene.display.whiteSoftness), in: 0...0.35).frame(width: 160)
                    Text("\(Int((scene.display.whiteSoftness * 100).rounded()))%").font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit().frame(width: 38, alignment: .trailing)
                }
            }

            higRow("Brightness") {
                HStack(spacing: 10) {
                    Slider(value: floatBinding($app.selectedScene.display.brightness), in: 0.05...1.0)
                        .frame(width: 140)
                        .disabled(!scene.display.brightnessEnabled || !app.capabilities.brightness)
                    Toggle("", isOn: $app.selectedScene.display.brightnessEnabled).labelsHidden().toggleStyle(.switch).disabled(!app.capabilities.brightness)
                }
            }

            higRow("Edge Vignette") {
                HStack(spacing: 10) {
                    Slider(value: floatBinding($app.selectedScene.display.vignetteIntensity), in: 0...0.65)
                        .frame(width: 140)
                        .disabled(!scene.display.vignetteEnabled)
                    Toggle("", isOn: $app.selectedScene.display.vignetteEnabled).labelsHidden().toggleStyle(.switch)
                }
            }

            higRow("Spotlight Strength & Blur") {
                HStack(spacing: 10) {
                    Slider(value: floatBinding($app.selectedScene.focus.spotlightOpacity), in: 0.12...0.78)
                        .frame(width: 120)
                        .disabled(!scene.focus.spotlightEnabled)
                    Toggle("Blur", isOn: $app.selectedScene.focus.spotlightBlur)
                        .controlSize(.small)
                        .disabled(!scene.focus.spotlightEnabled)
                }
            }

            Divider()

            higRow("macOS Accent Color") {
                HStack(spacing: 6) {
                    Button("Usual") { app.selectedScene.comfort.systemAccent = nil }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    ForEach(SystemAccent.allCases) { accent in
                        let picked = scene.comfort.systemAccent == accent
                        Button { app.selectedScene.comfort.systemAccent = accent } label: {
                            Circle()
                                .fill(accent.color)
                                .frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(.white, lineWidth: picked ? 1.8 : 0))
                        }
                        .buttonStyle(.plain)
                        .help(accent.displayName)
                    }
                }
            }

            higRow("Keyboard Backlight") {
                HStack(spacing: 10) {
                    Slider(value: floatBinding($app.selectedScene.display.keyboardBacklight), in: 0...1.0)
                        .frame(width: 140)
                        .disabled(!scene.display.keyboardBacklightEnabled || !app.capabilities.keyboardBacklight)
                    Toggle("", isOn: $app.selectedScene.display.keyboardBacklightEnabled).labelsHidden().toggleStyle(.switch).disabled(!app.capabilities.keyboardBacklight)
                }
            }

            higRow("True Tone") {
                triStatePicker($app.selectedScene.display.trueTone).disabled(!app.capabilities.trueTone)
            }

            higRow("External Displays", subtitle: "Include in color, overlays and wallpaper") {
                Toggle("", isOn: $app.selectedScene.display.includeExternalDisplays).labelsHidden().toggleStyle(.switch)
            }

            Divider()

            higRow("Dock Size") {
                HStack(spacing: 10) {
                    Slider(value: floatBinding($app.selectedScene.focus.dockTileSize), in: 0.12...0.85)
                        .frame(width: 140)
                        .disabled(!scene.focus.dockSizeEnabled || !app.capabilities.dockTileSize)
                    Toggle("", isOn: $app.selectedScene.focus.dockSizeEnabled).labelsHidden().toggleStyle(.switch).disabled(!app.capabilities.dockTileSize)
                }
            }

            higRow("Auto-Hide Menu Bar") {
                triStatePicker($app.selectedScene.focus.autoHideMenuBar)
            }

            higRow("Hide Desktop Icons", subtitle: "Restarts Finder when toggled") {
                Toggle("", isOn: $app.selectedScene.focus.hideDesktopIcons).labelsHidden().toggleStyle(.switch)
            }

            higRow("Pointer Size") {
                HStack(spacing: 10) {
                    Slider(value: floatBinding($app.selectedScene.comfort.pointerScale), in: 1.0...4.0)
                        .frame(width: 120)
                        .disabled(!scene.comfort.pointerEnabled)
                    Text(String(format: "%.1f×", scene.comfort.pointerScale)).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit().frame(width: 30)
                    Toggle("", isOn: $app.selectedScene.comfort.pointerEnabled).labelsHidden().toggleStyle(.switch)
                }
            }

            if !app.capabilities.reduceMotion || !app.capabilities.reduceTransparency || !app.capabilities.increaseContrast {
                Text("Unavailable settings are skipped. Check System Settings → Privacy & Security → Accessibility.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            higRow("Reduce Motion") { triStatePicker($app.selectedScene.comfort.reduceMotion) }
                .disabled(!app.capabilities.reduceMotion)
            higRow("Reduce Transparency") { triStatePicker($app.selectedScene.comfort.reduceTransparency) }
                .disabled(!app.capabilities.reduceTransparency)
            higRow("Increase Contrast") { triStatePicker($app.selectedScene.comfort.increaseContrast) }
                .disabled(!app.capabilities.increaseContrast)

            Divider()

            higRow("Browser Zoom (Chrome / Safari / Arc)", subtitle: "Requires browser automation and JavaScript access") {
                HStack(spacing: 8) {
                    if scene.appComfort.applyToBrowsers {
                        Stepper("\(Int(scene.appComfort.browserZoomPercent))%", value: $app.selectedScene.appComfort.browserZoomPercent, in: 100...160, step: 5)
                            .font(.system(size: 12))
                    }
                    Toggle("", isOn: $app.selectedScene.appComfort.applyToBrowsers).labelsHidden().toggleStyle(.switch)
                }
            }

            higRow("Editor Font Boost (VS Code / Cursor)", subtitle: "Edits each editor’s settings.json file") {
                HStack(spacing: 8) {
                    if scene.appComfort.applyToEditors {
                        Stepper("+\(scene.appComfort.editorFontDelta) pt", value: $app.selectedScene.appComfort.editorFontDelta, in: 1...6)
                            .font(.system(size: 12))
                    }
                    Toggle("", isOn: $app.selectedScene.appComfort.applyToEditors).labelsHidden().toggleStyle(.switch)
                }
            }

            Divider()

            higRow("Launch at Login") {
                Toggle("", isOn: Binding(
                    get: { updater.launchAtLogin },
                    set: { updater.setLaunchAtLogin($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }

            Divider()

            higRow("Global Toggle Shortcut") {
                HotkeyRecorderButton(
                    binding: Binding(get: { app.library.toggleHotkey }, set: { if let v = $0 { app.library.toggleHotkey = v } }),
                    placeholder: "Record",
                    allowClear: false
                )
            }
            higRow("Quick-Switcher HUD Shortcut") {
                HotkeyRecorderButton(
                    binding: Binding(get: { app.library.hudHotkey }, set: { if let v = $0 { app.library.hudHotkey = v } }),
                    placeholder: "Record",
                    allowClear: false
                )
            }
            higRow("Apple Focus Shortcuts") {
                Button(loadingShortcuts ? "Loading…" : (showAppleFocus ? "Hide" : "Configure…")) {
                    showAppleFocus.toggle()
                    if showAppleFocus && appleShortcuts == nil {
                        loadingShortcuts = true
                        app.focus.listShortcuts { list in
                            appleShortcuts = list
                            loadingShortcuts = false
                        }
                    }
                }
                .controlSize(.small)
            }
            if showAppleFocus {
                higRow("On Apply") { shortcutMenu($app.selectedScene.focus.enterShortcut) }
                higRow("On Return") { shortcutMenu($app.selectedScene.focus.leaveShortcut) }
            }
        }
    }

    // MARK: - Quiet Atmospheric Preview Stage

    private func previewStage(blending: Bool) -> some View {
        let leftScene = app.library.scene(app.library.productiveID)
        let rightScene = app.library.scene(app.library.relaxedID)

        return ZStack {
            if blending {
                AtmosphereMesh(
                    palette: leftScene.palette,
                    secondaryPalette: rightScene.palette,
                    blendFactor: app.library.blendAmount,
                    animated: animateMesh
                )
            } else {
                AtmosphereMesh(palette: scene.palette, animated: animateMesh)
            }
            LinearGradient(
                colors: [.black.opacity(0.50), .black.opacity(0.22)],
                startPoint: .leading,
                endPoint: .trailing
            )

            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    if blending {
                        Text("Productive ↔ Relaxed")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Slide between \(leftScene.title) and \(rightScene.title).")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.78))
                    } else {
                        if isEditingName {
                            TextField("Name", text: $app.selectedScene.name)
                                .textFieldStyle(.plain)
                                .focused($nameFocused)
                                .font(.system(size: 25, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .onSubmit { nameFocused = false }
                                .onAppear { nameFocused = true }
                        } else {
                            Button { focusTitleField() } label: {
                                HStack(spacing: 7) {
                                    Text(scene.title)
                                        .font(.system(size: 25, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Image(systemName: "pencil")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                            }
                            .buttonStyle(.plain)
                        }

                        Text(scene.display.colorGrade.shortNote)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.76))

                        Spacer(minLength: 4)

                        HStack(spacing: 8) {
                            Button {
                                app.library.favoriteID = scene.id
                            } label: {
                                Image(systemName: app.library.favoriteID == scene.id ? "star.fill" : "star")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(app.library.favoriteID == scene.id ? EasyTokens.warmGold : .white.opacity(0.8))
                                    .frame(width: 26, height: 26)
                                    .background(.black.opacity(0.26), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Default shortcut (\(app.library.toggleHotkey.displayString))")

                            Menu {
                                Menu("Card Atmosphere") {
                                    ForEach(ScenePalette.allCases) { p in
                                        Button(p.displayName) { app.selectedScene.palette = p }
                                    }
                                }
                                Button("Rename") { focusTitleField() }
                                Button("Duplicate") { _ = app.duplicateSelected(); focusTitleField() }
                                Divider()
                                Button("Delete…", role: .destructive) { showDeleteConfirm = true }
                                    .disabled(app.library.scenes.count <= 2)
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .frame(width: 26, height: 26)
                                    .background(.black.opacity(0.26), in: Circle())
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                InteractiveMacPreview(scene: scene, compact: true)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .environment(\.colorScheme, .dark)
        }
        .frame(height: 176)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Schedule Workspace

    private var scheduleWorkspace: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Schedule")
                        .font(.system(size: 22, weight: .bold))
                    Spacer()
                    Button {
                        app.library.rules.append(ScheduleRule(target: app.library.favoriteID, enabled: true))
                    } label: {
                        Label("Add Time", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }

                SolarArcView(
                    rules: app.library.rules,
                    sceneLookup: { id in app.library.scenes.first { $0.id == id } }
                )

                higGroup {
                    if app.library.rules.isEmpty {
                        Text("No scheduled shifts yet. Add Sunrise and Sunset to switch automatically.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 16)
                    } else {
                        ForEach(Array(app.library.rules.indices), id: \.self) { idx in
                            if idx > 0 { Divider() }
                            let binding = $app.library.rules[idx]
                            HStack(spacing: 12) {
                                Toggle("", isOn: binding.enabled).labelsHidden().toggleStyle(.switch)
                                Picker("When", selection: binding.trigger) {
                                    ForEach(ScheduleRule.Trigger.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .labelsHidden()
                                .frame(width: 104)

                                Group {
                                    if binding.wrappedValue.trigger == .time {
                                        DatePicker("", selection: Binding(
                                            get: { binding.wrappedValue.occurrence(on: Date()) ?? Date() },
                                            set: { date in
                                                let cal = Calendar.current
                                                binding.wrappedValue.minutes = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
                                            }
                                        ), displayedComponents: .hourAndMinute).labelsHidden()
                                    } else {
                                        Text(binding.wrappedValue.occurrence(on: Date())?.formatted(date: .omitted, time: .shortened) ?? "Est.")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(width: 84, alignment: .leading)

                                Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(.tertiary)

                                Picker("Environment", selection: binding.target) {
                                    Text("Back to Usual").tag(UUID?.none)
                                    ForEach(app.library.scenes) { Text($0.title).tag(Optional($0.id)) }
                                }
                                .labelsHidden()

                                Spacer()

                                Button {
                                    let id = app.library.rules[idx].id
                                    app.library.rules.removeAll { $0.id == id }
                                } label: {
                                    Image(systemName: "trash").foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Native Footer Bar

    private var footerBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(app.previewing ? Color.orange : (app.active != nil ? Color.green : Color.secondary.opacity(0.4)))
                        .frame(width: 7, height: 7)
                    Text(app.activeSceneTitle)
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                    if !app.notes.isEmpty {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .help(app.notes.joined(separator: "\n"))
                            .accessibilityLabel(app.notes.joined(separator: ", "))
                    }
                }

                Spacer()

                if app.studioSection != .schedule {
                    Toggle("Live Preview", isOn: Binding(get: { app.previewing }, set: { app.setPreview($0) }))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                if app.active != nil || app.previewing || app.needsRestore {
                    Button("Back to Usual") { app.restoreUsual() }
                }

                if app.studioSection != .schedule {
                    Button(app.previewing ? "Keep" : "Apply") { app.applySelected() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(.bar)
    }

    // MARK: - Smart Apple-Style Preset Actions & Native Group Helpers

    private func applyColorGradePreset(_ grade: ColorGrade) {
        app.selectedScene.display.colorGrade = grade
        switch grade {
        case .natural:
            app.selectedScene.display.kelvinEnabled = false
            app.selectedScene.display.contrast = 1.0
            app.selectedScene.display.whiteSoftness = 0.0
            app.selectedScene.display.eInkMode = false
        case .candlelight:
            app.selectedScene.display.kelvinEnabled = true
            app.selectedScene.display.kelvin = 3600
            app.selectedScene.display.contrast = 0.96
            app.selectedScene.display.whiteSoftness = 0.12
            app.selectedScene.display.eInkMode = false
        case .warmPaper:
            app.selectedScene.display.kelvinEnabled = true
            app.selectedScene.display.kelvin = 3400
            app.selectedScene.display.contrast = 0.90
            app.selectedScene.display.whiteSoftness = 0.20
            app.selectedScene.display.eInkMode = false
        case .velvetDusk:
            app.selectedScene.display.kelvinEnabled = true
            app.selectedScene.display.kelvin = 2700
            app.selectedScene.display.contrast = 0.96
            app.selectedScene.display.whiteSoftness = 0.18
            app.selectedScene.display.eInkMode = false
        case .nordicDaylight:
            app.selectedScene.display.kelvinEnabled = true
            app.selectedScene.display.kelvin = 6500
            app.selectedScene.display.contrast = 1.08
            app.selectedScene.display.whiteSoftness = 0.0
            app.selectedScene.display.eInkMode = false
        case .darkroomRed:
            app.selectedScene.display.kelvinEnabled = true
            app.selectedScene.display.kelvin = 2200
            app.selectedScene.display.contrast = 1.0
            app.selectedScene.display.whiteSoftness = 0.15
            app.selectedScene.display.eInkMode = false
        case .eInkMatte:
            app.selectedScene.display.kelvinEnabled = false
            app.selectedScene.display.contrast = 1.12
            app.selectedScene.display.whiteSoftness = 0.14
            app.selectedScene.display.eInkMode = true
        }
    }

    private var displayScaleBinding: Binding<String?> {
        Binding(
            get: { scene.display.scaleEnabled ? scene.display.resolution : nil },
            set: { resolution in
                var display = scene.display
                display.scaleEnabled = resolution != nil
                display.resolution = resolution ?? ""
                app.selectedScene.display = display
            }
        )
    }

    private var appearanceTriState: Binding<Int> {
        Binding(
            get: {
                guard scene.comfort.appearanceEnabled else { return 0 }
                return scene.comfort.darkMode ? 2 : 1
            },
            set: { choice in
                switch choice {
                case 0: app.selectedScene.comfort.appearanceEnabled = false
                case 1:
                    app.selectedScene.comfort.appearanceEnabled = true
                    app.selectedScene.comfort.darkMode = false
                default:
                    app.selectedScene.comfort.appearanceEnabled = true
                    app.selectedScene.comfort.darkMode = true
                }
            }
        )
    }

    private func higSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            content()
        }
    }

    private func higGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    private func higRow<Content: View>(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            content()
        }
    }

    private func triStatePicker(_ value: Binding<Bool?>) -> some View {
        Picker("", selection: value) {
            Text("Usual").tag(Bool?.none)
            Text("Off").tag(Optional(false))
            Text("On").tag(Optional(true))
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(width: 174)
    }

    private func shortcutMenu(_ value: Binding<String>) -> some View {
        Picker("", selection: value) {
            Text("None").tag("")
            ForEach(Array(Set((appleShortcuts ?? []) + [value.wrappedValue])).filter { !$0.isEmpty }.sorted(), id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden()
        .frame(width: 200)
    }

    private func floatBinding(_ source: Binding<Float>) -> Binding<Double> {
        Binding(get: { Double(source.wrappedValue) }, set: { source.wrappedValue = Float($0) })
    }

    private func focusTitleField() {
        DispatchQueue.main.async { isEditingName = true }
    }
}
