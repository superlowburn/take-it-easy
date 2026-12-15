import AppKit
import CoreGraphics
import QuartzCore

// MARK: - Pure Radial Edge Vignette Overlay (Zero Center Alpha-Fog — Hardware LUT Handles Color!)

final class EdgeVignetteView: NSView {
    private let vignetteLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        vignetteLayer.type = .radial
        vignetteLayer.frame = bounds
        vignetteLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        vignetteLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        vignetteLayer.endPoint = CGPoint(x: 1.08, y: 1.08)
        vignetteLayer.locations = [0.46, 0.80, 1.0]
        vignetteLayer.colors = [NSColor.clear.cgColor, NSColor.clear.cgColor, NSColor.clear.cgColor]

        layer?.addSublayer(vignetteLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func update(vignette: CGFloat, animated: Bool) {
        let v = min(max(vignette, 0), 0.7)
        let targetColors: [CGColor] = [
            NSColor.clear.cgColor,
            NSColor(srgbRed: 0.015, green: 0.015, blue: 0.02, alpha: v * 0.25).cgColor,
            NSColor(srgbRed: 0.01, green: 0.01, blue: 0.015, alpha: v * 0.82).cgColor,
        ]

        CATransaction.begin()
        CATransaction.setAnimationDuration(animated ? 0.28 : 0.0)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        vignetteLayer.colors = targetColors
        CATransaction.commit()
    }
}

// MARK: - Frosted Bokeh Spotlight View (Real Backdrop Blur + Translucent Veil Behind Active Window)

final class FrostedSpotlightView: NSView {
    private let blurView = NSVisualEffectView()
    private let tintView = NSView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        blurView.frame = bounds
        blurView.autoresizingMask = [.width, .height]
        blurView.blendingMode = .behindWindow
        blurView.material = .fullScreenUI
        blurView.state = .active

        tintView.frame = bounds
        tintView.autoresizingMask = [.width, .height]
        tintView.wantsLayer = true

        addSubview(blurView)
        addSubview(tintView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func configure(opacity: CGFloat, blurEnabled: Bool, warmTone: Bool) {
        blurView.isHidden = !blurEnabled
        blurView.alphaValue = blurEnabled ? min(1.0, 0.35 + opacity * 0.95) : 0
        let veilColor = warmTone
            ? NSColor(srgbRed: 0.06, green: 0.045, blue: 0.035, alpha: opacity * (blurEnabled ? 0.62 : 1.0))
            : NSColor(srgbRed: 0.02, green: 0.03, blue: 0.06, alpha: opacity * (blurEnabled ? 0.62 : 1.0))
        tintView.layer?.backgroundColor = veilColor.cgColor
    }
}

// MARK: - Overlay & Frosted Bokeh Adaptive Window Spotlight Engine

final class AtmosphereOverlayEngine {
    private var vignettePanels: [CGDirectDisplayID: (panel: NSPanel, view: EdgeVignetteView)] = [:]
    private var vignetteGeneration: Int = 0
    private var spotlightPanels: [CGDirectDisplayID: (panel: NSPanel, view: FrostedSpotlightView)] = [:]
    private var spotlightTimer: Timer?
    private var spotlightActive = false
    private var spotlightOpacity: CGFloat = 0
    private var spotlightBlur = true
    private var spotlightWarm = true
    private var workspaceObserver: NSObjectProtocol?

    init() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.repositionSpotlight()
        }
    }

    deinit {
        spotlightTimer?.invalidate()
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
    }

    @discardableResult
    func apply(scene: EnvironmentScene?, animated: Bool) -> String? {
        guard let scene else {
            hideAll(animated: animated)
            return nil
        }

        let targetScreens = BuiltInDisplay.targetScreens(includeExternal: scene.display.includeExternalDisplays)
        let vignette = scene.display.effectiveVignette
        let needsVignette = vignette > 0.005

        if targetScreens.isEmpty {
            hideAll(animated: false)
            return needsVignette || scene.focus.spotlightEnabled ? "Display effects need an active unmirrored display." : nil
        }

        let activeIDs = Set(targetScreens.map(\.displayID))
        for (id, entry) in vignettePanels where !activeIDs.contains(id) {
            entry.panel.orderOut(nil)
            vignettePanels.removeValue(forKey: id)
        }

        if needsVignette {
            vignetteGeneration &+= 1
            for screen in targetScreens {
                let id = screen.displayID
                let entry = vignettePanels[id] ?? makeVignettePanel(for: screen)
                vignettePanels[id] = entry
                entry.panel.setFrame(screen.frame, display: false)
                entry.view.frame = NSRect(origin: .zero, size: screen.frame.size)
                entry.view.update(vignette: vignette, animated: animated)
                if !entry.panel.isVisible {
                    entry.panel.orderFrontRegardless()
                }
            }
        } else {
            hideVignette(animated: animated)
        }

        // Sync Frosted Bokeh Adaptive Window Spotlight
        if scene.focus.spotlightEnabled && scene.focus.spotlightOpacity > 0.01 {
            spotlightActive = true
            spotlightOpacity = CGFloat(min(max(scene.focus.spotlightOpacity, 0), 0.78))
            spotlightBlur = scene.focus.spotlightBlur
            spotlightWarm = scene.focus.spotlightWarmTone
            showSpotlight(screens: targetScreens, animated: animated)
        } else {
            hideSpotlight(animated: animated)
        }

        return nil
    }

    func hideAll(animated: Bool) {
        hideVignette(animated: animated)
        hideSpotlight(animated: animated)
    }

    // MARK: Vignette Panel Management

    private func makeVignettePanel(for screen: NSScreen) -> (panel: NSPanel, view: EdgeVignetteView) {
        let panel = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        let view = EdgeVignetteView(frame: NSRect(origin: .zero, size: screen.frame.size))
        panel.contentView = view
        return (panel, view)
    }

    private func hideVignette(animated: Bool) {
        vignetteGeneration &+= 1
        let gen = vignetteGeneration
        for (_, entry) in vignettePanels {
            if animated && entry.panel.isVisible {
                entry.view.update(vignette: 0, animated: true)
                let panel = entry.panel
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
                    guard let self, self.vignetteGeneration == gen else { return }
                    panel.orderOut(nil)
                }
            } else {
                entry.view.update(vignette: 0, animated: false)
                entry.panel.orderOut(nil)
            }
        }
    }

    // MARK: Frosted Bokeh Adaptive Window Spotlight

    private func makeSpotlightPanel(for screen: NSScreen) -> (panel: NSPanel, view: FrostedSpotlightView) {
        let panel = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .normal
        panel.alphaValue = 0
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary]

        let view = FrostedSpotlightView(frame: NSRect(origin: .zero, size: screen.frame.size))
        panel.contentView = view
        return (panel, view)
    }

    private func showSpotlight(screens: [NSScreen], animated: Bool) {
        let activeIDs = Set(screens.map(\.displayID))
        for (id, entry) in spotlightPanels where !activeIDs.contains(id) {
            entry.panel.orderOut(nil)
            spotlightPanels.removeValue(forKey: id)
        }

        for screen in screens {
            let id = screen.displayID
            let entry = spotlightPanels[id] ?? makeSpotlightPanel(for: screen)
            spotlightPanels[id] = entry
            entry.panel.setFrame(screen.frame, display: false)
            entry.view.frame = NSRect(origin: .zero, size: screen.frame.size)
            entry.view.configure(opacity: spotlightOpacity, blurEnabled: spotlightBlur, warmTone: spotlightWarm)

            if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.28
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    entry.panel.animator().alphaValue = 1.0
                }
            } else {
                entry.panel.alphaValue = 1.0
            }
        }

        repositionSpotlight()

        if spotlightTimer == nil {
            let timer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
                self?.repositionSpotlight()
            }
            RunLoop.main.add(timer, forMode: .common)
            spotlightTimer = timer
        }
    }

    private func hideSpotlight(animated: Bool) {
        spotlightActive = false
        spotlightTimer?.invalidate()
        spotlightTimer = nil

        for (_, entry) in spotlightPanels {
            let panel = entry.panel
            if animated && panel.isVisible {
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.25
                    panel.animator().alphaValue = 0
                }, completionHandler: {
                    if !self.spotlightActive {
                        panel.orderOut(nil)
                    }
                })
            } else {
                panel.alphaValue = 0
                panel.orderOut(nil)
            }
        }
    }

    private func repositionSpotlight() {
        guard spotlightActive else { return }
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return }
        let frontPID = frontApp.processIdentifier
        let myPID = ProcessInfo.processInfo.processIdentifier

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return }

        var targetWindowNumber: Int?
        var targetBounds: CGRect?

        for info in infoList {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let alpha = info[kCGWindowAlpha as String] as? Double,
                  let num = info[kCGWindowNumber as String] as? Int,
                  layer == 0, alpha > 0.01 else { continue }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width >= 120, bounds.height >= 90 else { continue }

            if pid == frontPID {
                if pid == myPID {
                    let isOverlay = spotlightPanels.values.contains { $0.panel.windowNumber == num } ||
                        vignettePanels.values.contains { $0.panel.windowNumber == num }
                    if isOverlay { continue }
                }
                targetWindowNumber = num
                targetBounds = bounds
                break
            }
        }

        for (id, entry) in spotlightPanels {
            guard let screen = NSScreen.screens.first(where: { $0.displayID == id }) else { continue }
            entry.panel.setFrame(screen.frame, display: false)
            if let winNum = targetWindowNumber {
                if let bounds = targetBounds, screenContains(screen: screen, cgRect: bounds) {
                    entry.panel.order(.below, relativeTo: winNum)
                } else {
                    entry.panel.orderFront(nil)
                }
            } else {
                entry.panel.orderBack(nil)
            }
        }
    }

    private func screenContains(screen: NSScreen, cgRect: CGRect) -> Bool {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return true }
        let cocoaY = primaryHeight - cgRect.origin.y - cgRect.height
        let cocoaRect = CGRect(x: cgRect.origin.x, y: cocoaY, width: cgRect.width, height: cgRect.height)
        return screen.frame.intersects(cocoaRect)
    }
}
