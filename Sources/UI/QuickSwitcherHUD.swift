import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Flagship Surface #2: Calm Floating Quick-Switcher HUD

struct QuickSwitcherHUDView: View {
    @ObservedObject var app: AppController
    var onDismiss: () -> Void = {}

    @State private var focusedIndex: Int = 0
    @State private var keyMonitor: Any?

    private var scenes: [EnvironmentScene] { app.library.scenes }
    private var totalItems: Int { scenes.count + 1 }

    private var focusedPalette: ScenePalette {
        if focusedIndex == 0 { return .glacier }
        let idx = focusedIndex - 1
        return scenes.indices.contains(idx) ? scenes[idx].palette : .solstice
    }

    var body: some View {
        VStack(spacing: 14) {
            // Whisper-Quiet Header (Zero Hint Clutter)
            HStack(spacing: 8) {
                Image(systemName: "eye.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(focusedPalette.accent)
                Text("Take It Easy")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                if app.active != nil {
                    Text(app.activeSceneTitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(.white.opacity(0.10), in: Capsule())
                }
                Spacer()
                Text("⎋")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 4)

            // Primary #1 Control: Live Productive ↔ Relaxed Spectrum
            SpectrumBlendBar(
                leftScene: app.library.scene(app.library.productiveID),
                rightScene: app.library.scene(app.library.relaxedID),
                amount: Binding(
                    get: { app.library.blendAmount },
                    set: { next in
                        app.library.blendAmount = next
                        app.applyBlendLive()
                    }
                ),
                compact: true
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
            )

            // Clean Scannable Environment Carousel (No Sub-Text Noise)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        hudUsualCard(isFocused: focusedIndex == 0, isActive: app.active == nil)
                            .id(0)
                            .onTapGesture {
                                focusedIndex = 0
                                app.restoreUsual()
                                onDismiss()
                            }

                        ForEach(Array(scenes.enumerated()), id: \.element.id) { idx, scene in
                            let slot = idx + 1
                            hudSceneCard(
                                scene: scene,
                                number: slot,
                                isFocused: focusedIndex == slot,
                                isActive: app.active?.id == scene.id
                            )
                            .id(slot)
                            .onTapGesture {
                                focusedIndex = slot
                                app.activate(scene)
                                onDismiss()
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .onChange(of: focusedIndex) { _, newIdx in
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                        proxy.scrollTo(newIdx, anchor: .center)
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 740)
        .background {
            hudBackdrop
        }
        .shadow(color: .black.opacity(0.55), radius: 34, y: 16)
        .environment(\.colorScheme, .dark)
        .onAppear {
            syncInitialFocus()
            installKeyboardMonitor()
        }
        .onDisappear {
            removeKeyboardMonitor()
        }
    }

    @ViewBuilder
    private var hudBackdrop: some View {
        let base = ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(hex: 0x0D0F18, opacity: 0.80))
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [focusedPalette.accent.opacity(0.24), .clear],
                        center: .top,
                        startRadius: 10,
                        endRadius: 360
                    )
                )
        }
        let border = RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.26), .white.opacity(0.07), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )

        if #available(macOS 26.0, *) {
            base
                .glassEffect(.regular.tint(focusedPalette.accent.opacity(0.10)), in: .rect(cornerRadius: 24))
                .overlay(border)
        } else {
            base.overlay(border)
        }
    }

    private func syncInitialFocus() {
        if let active = app.active, let idx = scenes.firstIndex(where: { $0.id == active.id }) {
            focusedIndex = idx + 1
        } else {
            focusedIndex = 1
        }
    }

    private func hudUsualCard(isFocused: Bool, isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: 26, height: 26)
                    .background(.white.opacity(0.12), in: Circle())
                Spacer()
                Text("0")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }
            Spacer()
            Text("Usual")
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(12)
        .frame(width: 112, height: 86, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(isFocused ? 0.14 : 0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(isFocused ? .white.opacity(0.85) : .white.opacity(0.16), lineWidth: isFocused ? 2 : 0.75)
        )
        .scaleEffect(isFocused ? 1.035 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isFocused)
    }

    private func hudSceneCard(scene: EnvironmentScene, number: Int, isFocused: Bool, isActive: Bool) -> some View {
        ZStack(alignment: .bottomLeading) {
            AtmosphereMesh(palette: scene.palette, animated: isFocused)
            LinearGradient(
                colors: [.black.opacity(0.08), .black.opacity(0.58)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: scene.icon)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(.white.opacity(0.20), in: Circle())
                    Spacer()
                    if isActive {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13.5))
                            .foregroundStyle(.white)
                    } else if number <= 9 {
                        Text("\(number)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
                Spacer()
                Text(scene.title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(12)
        }
        .frame(width: 154, height: 86)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(
                    isFocused ? .white.opacity(0.95) : .white.opacity(0.16),
                    lineWidth: isFocused ? 2 : 0.75
                )
        )
        .shadow(color: isFocused ? scene.palette.accent.opacity(0.45) : .clear, radius: 10, y: 3)
        .scaleEffect(isFocused ? 1.035 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isFocused)
    }

    private func installKeyboardMonitor() {
        removeKeyboardMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch Int(event.keyCode) {
            case kVK_Escape:
                onDismiss()
                return nil
            case kVK_LeftArrow:
                focusedIndex = max(0, focusedIndex - 1)
                return nil
            case kVK_RightArrow:
                focusedIndex = min(totalItems - 1, focusedIndex + 1)
                return nil
            case kVK_Return, kVK_ANSI_KeypadEnter:
                commitFocused()
                return nil
            case kVK_ANSI_0, kVK_Delete:
                app.restoreUsual()
                onDismiss()
                return nil
            case kVK_ANSI_LeftBracket:
                app.library.blendAmount = max(0, app.library.blendAmount - 0.1)
                app.applyBlendLive()
                return nil
            case kVK_ANSI_RightBracket:
                app.library.blendAmount = min(1, app.library.blendAmount + 0.1)
                app.applyBlendLive()
                return nil
            default:
                let numberKeys = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
                if let idx = numberKeys.firstIndex(of: Int(event.keyCode)), scenes.indices.contains(idx) {
                    app.activate(scenes[idx])
                    onDismiss()
                    return nil
                }
                return event
            }
        }
    }

    private func removeKeyboardMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func commitFocused() {
        if focusedIndex == 0 {
            app.restoreUsual()
        } else {
            let idx = focusedIndex - 1
            if scenes.indices.contains(idx) {
                app.activate(scenes[idx])
            }
        }
        onDismiss()
    }
}

// MARK: - Floating Non-Jarring Glass HUD Panel Controller

final class QuickSwitcherPanelController {
    private var panel: NSPanel?
    private var globalClickMonitor: Any?
    private weak var app: AppController?

    init(app: AppController) {
        self.app = app
    }

    var isVisible: Bool { panel?.isVisible == true }

    @MainActor
    func toggle() {
        if isVisible { dismiss() } else { show() }
    }

    @MainActor
    func show() {
        guard let app else { return }
        if panel == nil {
            let p = HUDPanel(
                contentRect: NSRect(x: 0, y: 0, width: 760, height: 250),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.level = .popUpMenu
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            p.hidesOnDeactivate = false
            panel = p
        }

        guard let panel else { return }
        let rootView = QuickSwitcherHUDView(app: app) { [weak self] in
            self?.dismiss()
        }
        let hosting = NSHostingView(rootView: rootView)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting
        let fitting = hosting.fittingSize
        panel.setContentSize(NSSize(width: max(740, fitting.width), height: max(224, fitting.height)))

        reposition()

        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        app.isHUDVisible = true

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
    }

    @MainActor
    func reposition() {
        guard let panel else { return }
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouseLoc) } ?? NSScreen.main ?? NSScreen.screens.first
        if let screen {
            let frame = screen.visibleFrame
            let x = frame.midX - panel.frame.width / 2
            let y = frame.midY - panel.frame.height / 2 + frame.height * 0.08
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
    }

    @MainActor
    func dismiss() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        guard let panel, panel.isVisible else { return }
        app?.isHUDVisible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }
}

private final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
