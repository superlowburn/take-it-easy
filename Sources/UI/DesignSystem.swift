import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Brand Accent & Typography Tokens

enum EasyTokens {
    static let accent = Color(hex: 0x9B87F5)
    static let warmGold = Color(hex: 0xF5A864)
    static let coolSky = Color(hex: 0x67BFFF)
    static let cardRadius: CGFloat = 16
    static let smallRadius: CGFloat = 11
}

// MARK: - macOS 27 Liquid Glass Surface Helpers

extension View {
    /// Applies true macOS 26+ Liquid Glass when available, gracefully falling back to ultraThinMaterial on macOS 15 Sequoia.
    @ViewBuilder
    func liquidGlassSurface(
        cornerRadius: CGFloat = EasyTokens.cardRadius,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        if #available(macOS 26.0, *) {
            let baseGlass: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            self
                .glassEffect(baseGlass, in: .rect(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.24), .white.opacity(0.05), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                        .allowsHitTesting(false)
                )
        } else {
            self
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
                        .allowsHitTesting(false)
                )
        }
    }

    func glassPanelCard(cornerRadius: CGFloat = 15) -> some View {
        self
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.07), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.11), lineWidth: 0.75)
            )
    }
}

// MARK: - Living Atmospheric Mesh Canvas (Replaces Primitive Sine-Wave Mountains)

struct AtmosphereMesh: View {
    let palette: ScenePalette
    var secondaryPalette: ScenePalette? = nil
    var blendFactor: Double = 0
    var animated: Bool = true

    private static let basePoints: [SIMD2<Float>] = [
        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
        [0.0, 0.5], [0.52, 0.48], [1.0, 0.5],
        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0],
    ]

    var body: some View {
        let colors = interpolatedColors()
        if animated {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate * 0.35
                let dx = Float(sin(t) * 0.08)
                let dy = Float(cos(t * 0.8) * 0.07)
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5 + dx * 0.4, 0.0], [1.0, 0.0],
                        [0.0, 0.5 + dy * 0.4], [0.52 + dx, 0.48 + dy], [1.0, 0.5 - dy * 0.4],
                        [0.0, 1.0], [0.5 - dx * 0.5, 1.0], [1.0, 1.0],
                    ],
                    colors: colors,
                    smoothsColors: true
                )
            }
        } else {
            MeshGradient(
                width: 3,
                height: 3,
                points: Self.basePoints,
                colors: colors,
                smoothsColors: true
            )
        }
    }

    private func interpolatedColors() -> [Color] {
        let a = palette.meshColors
        guard let secondary = secondaryPalette, blendFactor > 0.001 else { return a }
        let b = secondary.meshColors
        let t = min(max(blendFactor, 0), 1)
        return zip(a, b).map { mixColor($0, $1, t: t) }
    }

    private func mixColor(_ c1: Color, _ c2: Color, t: Double) -> Color {
        let n1 = NSColor(c1).usingColorSpace(.sRGB) ?? .black
        let n2 = NSColor(c2).usingColorSpace(.sRGB) ?? .black
        let r = n1.redComponent + (n2.redComponent - n1.redComponent) * t
        let g = n1.greenComponent + (n2.greenComponent - n1.greenComponent) * t
        let b = n1.blueComponent + (n2.blueComponent - n1.blueComponent) * t
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}

// MARK: - Precision Tactile Slider (Custom Glowing Scrubber + Kelvin Spectrum)

struct TactileSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var trackGradient: LinearGradient? = nil
    var fillColor: Color = EasyTokens.accent
    var height: CGFloat = 24
    var showDetent: Double? = nil

    @State private var isDragging = false

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            let trackWidth = max(geo.size.width, 1)
            let knobSize: CGFloat = height - 4
            let usable = max(trackWidth - knobSize, 1)
            let knobX = CGFloat(fraction) * usable

            ZStack(alignment: .leading) {
                // Track
                Capsule(style: .continuous)
                    .fill(
                        trackGradient.map { AnyShapeStyle($0) }
                            ?? AnyShapeStyle(Color.primary.opacity(0.11))
                    )
                    .frame(height: trackGradient != nil ? 10 : 7)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
                    )

                // Active Fill (for non-spectrum sliders)
                if trackGradient == nil {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [fillColor.opacity(0.75), fillColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(knobSize * 0.5 + knobX, 8), height: 7)
                }

                // Optional Center/Neutral Detent Marker
                if let detent = showDetent {
                    let df = min(max((detent - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
                    Capsule()
                        .fill(.white.opacity(0.65))
                        .frame(width: 2, height: 14)
                        .offset(x: knobSize * 0.5 + CGFloat(df) * usable - 1)
                }

                // Tactile Ceramic Thumb
                Circle()
                    .fill(.white)
                    .frame(width: knobSize, height: knobSize)
                    .shadow(color: .black.opacity(0.28), radius: isDragging ? 6 : 3, y: 1.5)
                    .overlay(
                        Circle()
                            .strokeBorder(fillColor.opacity(isDragging ? 0.55 : 0.18), lineWidth: isDragging ? 2 : 0.75)
                    )
                    .scaleEffect(isDragging ? 1.12 : 1.0)
                    .offset(x: knobX)
                    .animation(.spring(response: 0.22, dampingFraction: 0.72), value: isDragging)
            }
            .frame(height: height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        isDragging = true
                        let raw = Double((gesture.location.x - knobSize * 0.5) / usable)
                        let clamped = min(max(raw, 0), 1)
                        var next = range.lowerBound + clamped * (range.upperBound - range.lowerBound)
                        if let step, step > 0 {
                            next = (next / step).rounded() * step
                        }
                        value = min(max(next, range.lowerBound), range.upperBound)
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
        }
        .frame(height: height)
    }

    static var kelvinGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hex: 0xFF8333), // 1900K Candlelight
                Color(hex: 0xFFB86B), // 3200K Warm Paper
                Color(hex: 0xFFE8C8), // 4800K Soft Daylight
                Color(hex: 0xFFFFFF), // 6500K Neutral
                Color(hex: 0xB8DCFF), // 9000K Crisp Sky
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

// MARK: - Live Interactive MacBook Preview (Responds to Every Setting in Real Time!)

struct InteractiveMacPreview: View {
    let scene: EnvironmentScene
    var compact: Bool = false

    private var isDark: Bool {
        scene.comfort.appearanceEnabled ? scene.comfort.darkMode : true
    }

    private var zoomScale: CGFloat {
        guard scene.display.scaleEnabled else { return 1.0 }
        if scene.display.resolution.isEmpty { return 1.14 }
        // Heuristic: smaller width => larger UI text
        if let first = scene.display.resolution.split(separator: " ").first, let w = Double(first) {
            if w <= 1152 { return 1.24 }
            if w <= 1350 { return 1.14 }
            if w >= 1650 { return 0.90 }
        }
        return 1.05
    }

    private var brightnessFactor: Double {
        guard scene.display.brightnessEnabled else { return 1.0 }
        return 0.45 + Double(scene.display.brightness) * 0.65
    }

    private var spotlightAlpha: Double {
        scene.focus.spotlightEnabled ? Double(scene.focus.spotlightOpacity) : 0
    }

    var body: some View {
        VStack(spacing: 0) {
            // Sleek Aluminum Display Bezel
            ZStack {
                // Real Mode Desktop Wallpaper Backdrop (or serene default studio gradient)
                Group {
                    if let wpURL = scene.display.resolvedWallpaperURL, let nsImg = NSImage(contentsOf: wpURL) {
                        Image(nsImage: nsImg)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(
                            colors: isDark
                                ? [Color(hex: 0x161A29), Color(hex: 0x242A42), Color(hex: 0x1B1F33)]
                                : [Color(hex: 0xDCE6F2), Color(hex: 0xEFF4FA), Color(hex: 0xD3DFEE)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }

                // Background Distraction Windows (dimmed & softly blurred by Frosted Bokeh Spotlight!)
                ZStack {
                    // Left Background Code/Terminal Window
                    miniWindow(
                        title: "Terminal",
                        bg: isDark ? Color(hex: 0x1A1D26) : Color(hex: 0xF5F6F8),
                        fg: isDark ? .white : .black,
                        lines: 4,
                        accent: .green
                    )
                    .frame(width: compact ? 105 : 138, height: compact ? 64 : 84)
                    .offset(x: compact ? -62 : -84, y: compact ? -10 : -14)

                    // Right Background Chat/Mail Window
                    miniWindow(
                        title: "Messages",
                        bg: isDark ? Color(hex: 0x1F222E) : Color(hex: 0xFFFFFF),
                        fg: isDark ? .white : .black,
                        lines: 3,
                        accent: scene.comfort.systemAccent?.color ?? .blue
                    )
                    .frame(width: compact ? 96 : 124, height: compact ? 60 : 78)
                    .offset(x: compact ? 68 : 92, y: compact ? 12 : 16)

                    // Desktop Icons (disappear smoothly when Hide Desktop Icons is enabled!)
                    if !scene.focus.hideDesktopIcons {
                        VStack(spacing: 5) {
                            ForEach(0..<3, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 2.5)
                                    .fill(.white.opacity(isDark ? 0.25 : 0.7))
                                    .frame(width: 9, height: 11)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 20)
                        .padding(.trailing, 8)
                        .transition(.opacity)
                    }
                }
                .blur(radius: (spotlightAlpha > 0.01 && scene.focus.spotlightBlur) ? CGFloat(1.5 + spotlightAlpha * 5.0) : 0)
                .animation(.easeInOut(duration: 0.22), value: scene.focus.hideDesktopIcons)
                .animation(.easeInOut(duration: 0.22), value: scene.focus.spotlightBlur)

                // Adaptive Window Spotlight Veil (Sits right behind the foreground window!)
                if spotlightAlpha > 0.01 {
                    (scene.focus.spotlightWarmTone
                        ? Color(hex: 0x15100B, opacity: spotlightAlpha * 0.92)
                        : Color(hex: 0x060A14, opacity: spotlightAlpha * 0.92))
                        .animation(.easeInOut(duration: 0.22), value: spotlightAlpha)
                }

                // Foreground Active Reading / Working Window (Always Crisp & Luminous Above Spotlight!)
                VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                    HStack(spacing: 4) {
                        Circle().fill(Color(hex: 0xFF5F56)).frame(width: 5, height: 5)
                        Circle().fill(Color(hex: 0xFFBD2E)).frame(width: 5, height: 5)
                        Circle().fill(Color(hex: 0x27C93F)).frame(width: 5, height: 5)
                        Spacer()
                        Text(scene.appComfort.applyToBrowsers ? "Browser · \(Int(scene.appComfort.browserZoomPercent))%" : "Active Window")
                            .font(.system(size: 7, weight: .medium))
                            .foregroundStyle(windowForeground.opacity(0.55))
                    }
                    Text("Comfortable focus.")
                        .font(.system(size: (compact ? 9.5 : 11.5) * zoomScale, weight: .semibold, design: .rounded))
                        .foregroundStyle(windowForeground)
                        .lineLimit(1)
                    Text("Your display scale, warmth, and spotlight adapt in one click.")
                        .font(.system(size: (compact ? 7.2 : 8.4) * zoomScale))
                        .foregroundStyle(windowForeground.opacity(0.75))
                        .lineSpacing(2)
                        .lineLimit(3)
                }
                .padding(compact ? 8 : 11)
                .frame(width: compact ? 156 : 198, height: compact ? 82 : 106, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(windowBackground)
                        .shadow(color: .black.opacity(0.38), radius: 12, y: 6)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.white.opacity(isDark ? 0.14 : 0.4), lineWidth: 0.6)
                )

                // Miniature Pointer Cursor (Reflects Pointer Size!)
                let cursorScale = scene.comfort.pointerEnabled ? CGFloat(scene.comfort.pointerScale) : 1.0
                Image(systemName: "cursorarrow")
                    .font(.system(size: 9 * min(cursorScale, 2.6), weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1)
                    .offset(x: compact ? 50 : 66, y: compact ? 22 : 28)
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: cursorScale)

                // macOS Menu Bar (Hides smoothly if Auto-Hide Menu Bar is On!)
                if scene.focus.autoHideMenuBar != true {
                    HStack(spacing: 5) {
                        Circle().fill(.white.opacity(0.85)).frame(width: 4, height: 4)
                        RoundedRectangle(cornerRadius: 1).fill(.white.opacity(0.55)).frame(width: 20, height: 3)
                        Spacer()
                        Image(systemName: "eye.fill").font(.system(size: 5.5)).foregroundStyle(scene.comfort.systemAccent?.color ?? scene.palette.accent)
                        RoundedRectangle(cornerRadius: 1).fill(.white.opacity(0.6)).frame(width: 14, height: 3)
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 11)
                    .background(.black.opacity(isDark ? 0.45 : 0.18))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                // macOS Dock (Reflects Dock Size & Slides Away When Auto-Hide is On!)
                if scene.focus.autoHideDock != true {
                    let dockIconSize: CGFloat = scene.focus.dockSizeEnabled ? CGFloat(5.5 + Double(scene.focus.dockTileSize) * 7.5) : 8
                    HStack(spacing: 4) {
                        ForEach([scene.comfort.systemAccent?.color ?? Color.blue, .orange, .green, .purple, .pink], id: \.self) { c in
                            RoundedRectangle(cornerRadius: 2.5)
                                .fill(c.gradient)
                                .frame(width: dockIconSize, height: dockIconSize)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                    .padding(.bottom, 4)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Live Cinematic Edge Vignette Preview
                if scene.display.effectiveVignette > 0.01 {
                    let v = Double(scene.display.effectiveVignette)
                    RadialGradient(
                        colors: [.clear, .clear, .black.opacity(v * 0.9)],
                        center: .center,
                        startRadius: compact ? 38 : 54,
                        endRadius: compact ? 132 : 178
                    )
                    .allowsHitTesting(false)
                }
            }
            // True Black-Preserving Multiplicative Color Grade Preview (Matches Hardware RGB LUT!)
            .colorMultiply(previewMultiplyColor)
            .saturation(scene.display.effectiveEInk ? 0.0 : 1.0)
            .contrast(Double(scene.display.contrast) * (scene.comfort.increaseContrast == true ? 1.12 : 1.0))
            .brightness((brightnessFactor - 1.0) * 0.40)
            .frame(width: compact ? 236 : 302, height: compact ? 142 : 182)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(5)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(hex: 0x0C0D12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.32), .white.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
            )
            .shadow(color: .black.opacity(0.45), radius: 18, y: 10)

            // Subtle Aluminum Laptop Lip
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.25), Color.white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: compact ? 260 : 332, height: 5)
                .offset(y: -1)
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: scene.focus.autoHideDock)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: scene.focus.autoHideMenuBar)
        .animation(.easeInOut(duration: 0.22), value: scene.display.eInkMode)
    }

    private var previewMultiplyColor: Color {
        let tables = ColorGradeEngine.buildTables(for: scene.display)
        let r = Double(tables.r.last ?? 1.0)
        let g = Double(tables.g.last ?? 1.0)
        let b = Double(tables.b.last ?? 1.0)
        return Color(.sRGB, red: max(0.25, r), green: max(0.18, g), blue: max(0.12, b), opacity: 1.0)
    }

    private var windowBackground: Color {
        isDark ? Color(hex: 0x202432) : Color(hex: 0xFFFFFF)
    }

    private var windowForeground: Color {
        isDark ? Color(hex: 0xF2F3F7) : Color(hex: 0x1D1E24)
    }

    private func miniWindow(title: String, bg: Color, fg: Color, lines: Int, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3) {
                Circle().fill(accent.opacity(0.75)).frame(width: 4, height: 4)
                Text(title).font(.system(size: 6.5, weight: .semibold)).foregroundStyle(fg.opacity(0.6))
                Spacer()
            }
            ForEach(0..<lines, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(fg.opacity(i == 0 ? 0.30 : 0.16))
                    .frame(width: i == lines - 1 ? 52 : nil, height: 3.5)
            }
            Spacer(minLength: 0)
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }
}

// MARK: - Interactive Custom Hotkey Recorder

struct HotkeyRecorderButton: View {
    @Binding var binding: HotkeyBinding?
    var placeholder: String = "Record Shortcut"
    var allowClear: Bool = true

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if isRecording { stopRecording() } else { startRecording() }
            } label: {
                HStack(spacing: 6) {
                    if isRecording {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 6, height: 6)
                        Text("Press shortcut…")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                    } else if let binding {
                        Text(binding.displayString)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    } else {
                        Text(placeholder)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isRecording ? EasyTokens.accent.opacity(0.24) : Color.primary.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isRecording ? EasyTokens.accent : Color.primary.opacity(0.14), lineWidth: isRecording ? 1.5 : 0.75)
                )
            }
            .buttonStyle(.plain)

            if allowClear, binding != nil, !isRecording {
                Button {
                    binding = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear shortcut")
            }
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let keyCode = UInt32(event.keyCode)
            if Int(keyCode) == kVK_Escape {
                stopRecording()
                return nil
            }
            if allowClear && (Int(keyCode) == kVK_Delete || Int(keyCode) == kVK_ForwardDelete) && event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                binding = nil
                stopRecording()
                return nil
            }
            let modifiers = HotkeyBinding.carbonModifiers(from: event.modifierFlags)
            // Require at least one modifier key (⌘, ⌃, ⌥, or ⇧) so we never hijack plain typing
            guard modifiers != 0 else { return nil }
            binding = HotkeyBinding(keyCode: keyCode, modifiers: modifiers)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

// MARK: - Interactive Productive ↔ Relaxed Spectrum Bar

struct SpectrumBlendBar: View {
    let leftScene: EnvironmentScene
    let rightScene: EnvironmentScene
    @Binding var amount: Double
    var compact: Bool = false

    var body: some View {
        VStack(spacing: compact ? 6 : 10) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: leftScene.icon)
                        .font(.system(size: compact ? 10.5 : 12, weight: .semibold))
                        .foregroundStyle(leftScene.palette.accent)
                    Text(leftScene.title)
                        .font(.system(size: compact ? 11.5 : 13, weight: .semibold))
                        .lineLimit(1)
                }
                Spacer()
                Text("\(Int((amount * 100).rounded()))% Relaxed")
                    .font(.system(size: compact ? 11 : 12.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.72))
                Spacer()
                HStack(spacing: 5) {
                    Text(rightScene.title)
                        .font(.system(size: compact ? 11.5 : 13, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: rightScene.icon)
                        .font(.system(size: compact ? 10.5 : 12, weight: .semibold))
                        .foregroundStyle(rightScene.palette.accent)
                }
            }

            TactileSlider(
                value: $amount,
                range: 0...1,
                step: 0.01,
                trackGradient: LinearGradient(
                    colors: [leftScene.palette.accent, EasyTokens.accent, rightScene.palette.accent],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                fillColor: rightScene.palette.accent,
                height: compact ? 22 : 28,
                showDetent: 0.5
            )
        }
    }
}

// MARK: - 24-Hour Interactive Solar Arc Visualization (Schedule Studio)

struct SolarArcView: View {
    let rules: [ScheduleRule]
    let sceneLookup: (UUID) -> EnvironmentScene?
    var now: Date = Date()

    var body: some View {
        let solar = ScheduleRule.solarTimes(on: now)
        let nowMinutes = ScheduleRule.minutesSinceMidnight(for: now)
        let sunriseMin = solar.sunrise.map(ScheduleRule.minutesSinceMidnight) ?? (7 * 60)
        let sunsetMin = solar.sunset.map(ScheduleRule.minutesSinceMidnight) ?? (17.5 * 60)

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let horizonY = h * 0.62

            ZStack {
                // Twilight-to-Daylight Atmospheric Backdrop
                LinearGradient(
                    colors: [
                        Color(hex: 0x0E142D),
                        Color(hex: 0x1D284D),
                        Color(hex: 0x2A365C),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Subtle Daylight Glow Between Sunrise & Sunset
                let xRise = w * (sunriseMin / 1440.0)
                let xSet = w * (sunsetMin / 1440.0)
                RadialGradient(
                    colors: [Color(hex: 0xF5B567, opacity: 0.28), .clear],
                    center: UnitPoint(x: ((xRise + xSet) / 2) / max(w, 1), y: 0.45),
                    startRadius: 10,
                    endRadius: max(xSet - xRise, 80) * 0.75
                )

                // Horizon Line
                Path { p in
                    p.move(to: CGPoint(x: 16, y: horizonY))
                    p.addLine(to: CGPoint(x: w - 16, y: horizonY))
                }
                .stroke(.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                // Solar Sinusoid Curve
                Path { p in
                    for step in 0...144 {
                        let frac = Double(step) / 144.0
                        let x = 16 + (w - 32) * frac
                        let y = arcY(fraction: frac, height: h, horizonY: horizonY)
                        if step == 0 { p.move(to: CGPoint(x: x, y: y)) }
                        else { p.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(
                    LinearGradient(
                        colors: [Color(hex: 0x5E6AD2), Color(hex: 0xF5A864), Color(hex: 0xFFE39E), Color(hex: 0xF58964), Color(hex: 0x5E6AD2)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                )

                // Current Time Sun/Moon Orb
                let nowFrac = nowMinutes / 1440.0
                let nowX = 16 + (w - 32) * nowFrac
                let nowY = arcY(fraction: nowFrac, height: h, horizonY: horizonY)
                let isDay = nowMinutes >= sunriseMin && nowMinutes <= sunsetMin
                Circle()
                    .fill(isDay ? Color(hex: 0xFFE49E) : Color(hex: 0xB8C7FF))
                    .frame(width: 12, height: 12)
                    .shadow(color: isDay ? Color(hex: 0xF5A864) : Color(hex: 0x899CFF), radius: 8)
                    .position(x: nowX, y: nowY)

                // Plotted Enabled Rule Pins with Clean Anchor Stems
                ForEach(rules.filter(\.enabled)) { rule in
                    if let date = rule.occurrence(on: now) {
                        let frac = ScheduleRule.minutesSinceMidnight(for: date) / 1440.0
                        let px = 16 + (w - 32) * frac
                        let py = arcY(fraction: frac, height: h, horizonY: horizonY)
                        let pinY = max(28, py - 34)
                        let scene = rule.target.flatMap(sceneLookup)
                        let accent = scene?.palette.accent ?? Color.white.opacity(0.7)

                        // Vertical stem + exact curve dot
                        Path { p in
                            p.move(to: CGPoint(x: px, y: pinY + 12))
                            p.addLine(to: CGPoint(x: px, y: py))
                        }
                        .stroke(.white.opacity(0.35), lineWidth: 1)

                        Circle()
                            .fill(accent)
                            .frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 1))
                            .position(x: px, y: py)

                        HStack(spacing: 4) {
                            Image(systemName: scene?.icon ?? "arrow.uturn.backward.circle.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.white)
                            Text(scene?.title ?? "Usual")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.32), in: Capsule())
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.75))
                        .position(x: min(max(px, 64), w - 64), y: pinY)
                    }
                }

                // Bottom Time Markers
                HStack {
                    Text("12 AM")
                    Spacer()
                    if let r = solar.sunrise {
                        Label(r.formatted(date: .omitted, time: .shortened), systemImage: "sunrise.fill")
                            .foregroundStyle(Color(hex: 0xF5B567))
                    }
                    Spacer()
                    Text("12 PM")
                    Spacer()
                    if let s = solar.sunset {
                        Label(s.formatted(date: .omitted, time: .shortened), systemImage: "sunset.fill")
                            .foregroundStyle(Color(hex: 0xF58964))
                    }
                    Spacer()
                    Text("12 AM")
                }
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.62))
                .padding(.horizontal, 18)
                .padding(.bottom, 10)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(height: 158)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
        )
    }

    private func arcY(fraction: Double, height: CGFloat, horizonY: CGFloat) -> CGFloat {
        // Peak at 12:00 (0.5), trough at 00:00 / 24:00
        let wave = -cos(fraction * 2 * Double.pi) // -1 at midnight, +1 at noon
        return horizonY - CGFloat(wave) * (height * 0.34)
    }
}
