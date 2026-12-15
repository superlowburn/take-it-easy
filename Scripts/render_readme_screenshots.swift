import AppKit
import SwiftUI

// Renders 4 crisp @2x Retina macOS desktop showcase screenshots directly from the real SwiftUI views
// into assets/screenshots/ — completely offscreen (activationPolicy = .prohibited, ZERO focus steal,
// ZERO private user windows exposed).

@MainActor
@main
struct ReadmeScreenshotter {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let suiteName = "dev.superlowburn.TakeItEasy.ReadmeShot.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = AppController(defaults: defaults, headless: true)

        // 1. Menu Bar Control Center on macOS Desktop (Velvet Horizon)
        if let evening = controller.library.scenes.first(where: { $0.name == "Evening" }) {
            controller.activate(evening)
        }
        controller.library.blendAmount = 0.62
        save(
            desktopCanvas(wallpaper: .velvetHorizon, size: CGSize(width: 960, height: 560), highlightEye: true) {
                VStack(alignment: .trailing, spacing: 0) {
                    TriangleCaret()
                        .fill(Color(hex: 0x1D1E26))
                        .frame(width: 18, height: 9)
                        .padding(.trailing, 186)
                    MenuBarControlCenterView(app: controller)
                        .background(Color(hex: 0x1D1E26, opacity: 0.94))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(.white.opacity(0.16), lineWidth: 0.75)
                        )
                        .shadow(color: .black.opacity(0.55), radius: 30, y: 14)
                        .padding(.trailing, 24)
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 30)
            },
            size: CGSize(width: 960, height: 560),
            to: outDir.appendingPathComponent("menubar-control-center.png")
        )

        // 2. Studio — Primary Productive ↔ Relaxed Screen (Solstice Silk Desktop)
        controller.selectBlend()
        save(
            desktopCanvas(wallpaper: .solsticeSilk, size: CGSize(width: 1120, height: 730), highlightEye: true) {
                macWindowFrame {
                    CreativeStudioView(app: controller, animateMesh: false)
                        .frame(width: 960, height: 640)
                }
                .padding(.top, 24)
            },
            size: CGSize(width: 1120, height: 730),
            to: outDir.appendingPathComponent("studio-blend.png")
        )

        // 3. Studio — Apple HIG Environment Editor: Evening (Velvet Horizon Desktop)
        if let evening = controller.library.scenes.first(where: { $0.name == "Evening" }) {
            controller.selectScene(evening.id)
            controller.activate(evening)
        }
        save(
            desktopCanvas(wallpaper: .velvetHorizon, size: CGSize(width: 1120, height: 730), highlightEye: true) {
                macWindowFrame {
                    CreativeStudioView(app: controller, animateMesh: false)
                        .frame(width: 960, height: 640)
                }
                .padding(.top, 24)
            },
            size: CGSize(width: 1120, height: 730),
            to: outDir.appendingPathComponent("studio-evening.png")
        )

        // 4. Floating Quick-Switcher HUD over Desktop (Glacier Monolith Desktop)
        save(
            desktopCanvas(wallpaper: .glacierMonolith, size: CGSize(width: 1040, height: 520), highlightEye: true) {
                QuickSwitcherHUDView(app: controller)
                    .padding(.top, 18)
            },
            size: CGSize(width: 1040, height: 520),
            to: outDir.appendingPathComponent("quick-switcher-hud.png")
        )

        // 5. All 6 Individual Vibes — Each Rendered With Its Exact Desktop Wallpaper, Color Grade, Vignette & Appearance!
        let vibeSlugs: [(name: String, slug: String)] = [
            ("Take it easy", "vibe-take-it-easy.png"),
            ("Deep Work", "vibe-deep-work.png"),
            ("Reading", "vibe-reading.png"),
            ("Evening", "vibe-evening.png"),
            ("Paper & Ink", "vibe-paper-and-ink.png"),
            ("Darkroom", "vibe-darkroom.png"),
        ]

        for item in vibeSlugs {
            guard let scene = controller.library.scenes.first(where: { $0.name == item.name }) else { continue }
            controller.selectScene(scene.id)
            controller.activate(scene)
            let isLight = scene.comfort.appearanceEnabled && !scene.comfort.darkMode
            let tables = ColorGradeEngine.buildTables(for: scene.display)
            let multiply = Color(
                .sRGB,
                red: max(0.32, Double(tables.r.last ?? 1.0)),
                green: max(0.20, Double(tables.g.last ?? 1.0)),
                blue: max(0.14, Double(tables.b.last ?? 1.0)),
                opacity: 1.0
            )
            let vignette = Double(scene.display.effectiveVignette)

            save(
                ZStack {
                    desktopCanvas(
                        wallpaper: scene.display.studioWallpaper,
                        size: CGSize(width: 1120, height: 730),
                        highlightEye: true,
                        darkChrome: !isLight
                    ) {
                        macWindowFrame(dark: !isLight) {
                            CreativeStudioView(app: controller, animateMesh: false)
                                .frame(width: 960, height: 640)
                                .environment(\.colorScheme, isLight ? .light : .dark)
                        }
                        .padding(.top, 24)
                    }

                    // Show the vibe's actual radial edge vignette
                    if vignette > 0.01 {
                        RadialGradient(
                            colors: [.clear, .clear, .black.opacity(vignette * 0.85)],
                            center: .center,
                            startRadius: 240,
                            endRadius: 720
                        )
                        .allowsHitTesting(false)
                    }
                }
                .colorMultiply(multiply)
                .saturation(scene.display.effectiveEInk ? 0.0 : 1.0)
                .contrast(Double(scene.display.contrast)),
                size: CGSize(width: 1120, height: 730),
                dark: !isLight,
                to: outDir.appendingPathComponent(item.slug)
            )
        }

        print("Rendered 10 README desktop screenshots (including all 6 vibes) to \(outDir.path)")
    }

    // MARK: - macOS Desktop Frame Helpers

    static func desktopCanvas<Content: View>(
        wallpaper: StudioWallpaper,
        size: CGSize,
        highlightEye: Bool,
        darkChrome: Bool = true,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            // Real Bundled Retina Studio Wallpaper constrained strictly to canvas size
            if let url = wallpaper.fileURL, let img = NSImage(contentsOf: url) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                Color(hex: 0x121420)
            }

            // Authentic macOS Menu Bar
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 13))
                    Text("Take It Easy")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("File")
                    Text("Edit")
                    Text("View")
                    Text("Window")
                    Spacer()
                    HStack(spacing: 14) {
                        Image(systemName: highlightEye ? "eye.fill" : "eye")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                highlightEye ? (darkChrome ? Color.white.opacity(0.20) : Color.black.opacity(0.12)) : .clear,
                                in: RoundedRectangle(cornerRadius: 5)
                            )
                        Image(systemName: "wifi")
                            .font(.system(size: 12))
                        Image(systemName: "battery.100percent")
                            .font(.system(size: 13))
                        Text("Mon Dec 14  5:12 PM")
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .font(.system(size: 12.5))
                .foregroundStyle(darkChrome ? .white.opacity(0.92) : .black.opacity(0.85))
                .padding(.horizontal, 16)
                .frame(height: 28)
                .background(darkChrome ? Color.black.opacity(0.28) : Color.white.opacity(0.45))
                .background(.ultraThinMaterial)

                Spacer()
            }

            // Main Foreground Showcase Content
            content()
        }
        .clipped()
        .environment(\.colorScheme, darkChrome ? .dark : .light)
    }

    static func macWindowFrame<Content: View>(dark: Bool = true, @ViewBuilder content: () -> Content) -> some View {
        ZStack(alignment: .topLeading) {
            content()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(dark ? .white.opacity(0.16) : .black.opacity(0.12), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(dark ? 0.55 : 0.28), radius: 34, y: 18)

            // Native macOS Traffic Lights
            HStack(spacing: 8) {
                Circle().fill(Color(hex: 0xFF5F57)).frame(width: 12, height: 12)
                Circle().fill(Color(hex: 0xFEBC2E)).frame(width: 12, height: 12)
                Circle().fill(Color(hex: 0x28C840)).frame(width: 12, height: 12)
            }
            .padding(.top, 13)
            .padding(.leading, 14)
        }
    }

    static func save<V: View>(_ view: V, size: CGSize, dark: Bool = true, to url: URL) {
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
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        hosting.layoutSubtreeIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            fatalError("Failed to allocate bitmap rep for \(url.lastPathComponent)")
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let png = rep.representation(using: .png, properties: [:])!
        try? png.write(to: url)
        window.contentView = nil
    }
}

private struct TriangleCaret: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
