import AppKit
import SwiftUI

// MARK: - Main macOS Application Delegate & Window Coordinator

@MainActor
final class TakeItEasyDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    private var app: AppController!
    private var hudController: QuickSwitcherPanelController!

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let fallbackButtonPanel = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 34, height: 30),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )

    private var studioWindow: NSWindow?
    private var popoverEventMonitor: Any?
    private var openedFromFallback = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController()
        self.app = controller
        self.hudController = QuickSwitcherPanelController(app: controller)

        controller.onStatusChanged = { [weak self] in self?.updateStatusItem() }
        controller.onOpenStudio = { [weak self] in self?.openStudio() }
        controller.onToggleHUD = { [weak self] in self?.toggleHUD() }
        controller.onDismissHUD = { [weak self] in self?.hudController.dismiss() }
        controller.onQuit = { NSApp.terminate(nil) }

        setupMainMenu()
        setupStatusItem()
        setupPopover()
        setupFallbackTrigger()
        updateStatusItem()

        if !UserDefaults.standard.bool(forKey: "openedStudio_v3") {
            openStudio()
            UserDefaults.standard.set(true, forKey: "openedStudio_v3")
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openStudio()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        app.handleTermination()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        app.handleScreenParametersChanged()
        updateFallbackTrigger()
        if hudController.isVisible {
            hudController.reposition()
        }
        guard popover.isShown else { return }
        // AppKit leaves an already-shown NSPopover stranded at stale coordinates when display scaling changes.
        // Close immediately without animation, then re-open anchored cleanly to the updated status bar button.
        let wasAnimated = popover.animates
        popover.animates = false
        closePopover()
        popover.animates = wasAnimated

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self else { return }
            self.updateFallbackTrigger()
            let wasAnim = self.popover.animates
            self.popover.animates = false
            self.positionPopover()
            self.popover.animates = wasAnim
            guard self.popover.isShown else { return }
            self.popover.contentViewController?.view.window?.makeKey()
            self.installPopoverClickMonitor()
        }
    }

    // MARK: - Menu Bar & Popover Setup

    private func setupMainMenu() {
        let main = NSMenu()
        let edit = NSMenu(title: "Edit")
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = main
    }

    private func setupStatusItem() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(updateFallbackTrigger),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: button.window
        )
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let content = MenuBarControlCenterView(app: app) { [weak self] in
            self?.closePopover()
        }
        let hosting = NSHostingController(rootView: content)
        popover.contentViewController = hosting
    }

    private func setupFallbackTrigger() {
        let button = NSButton(frame: fallbackButtonPanel.contentRect(forFrameRect: fallbackButtonPanel.frame))
        button.title = ""
        button.bezelStyle = .accessoryBarAction
        button.target = self
        button.action = #selector(togglePopoverFromFallback)
        fallbackButtonPanel.contentView = button
        fallbackButtonPanel.isOpaque = false
        fallbackButtonPanel.backgroundColor = .clear
        fallbackButtonPanel.hidesOnDeactivate = false
        fallbackButtonPanel.level = .statusBar
        fallbackButtonPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
    }

    @objc private func statusItemClicked(_ sender: AnyObject?) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp {
            showQuickContextMenu()
            return
        }
        togglePopover()
    }

    private func showQuickContextMenu() {
        closePopover()
        let menu = NSMenu()
        if app.active != nil || app.needsRestore {
            let item = menu.addItem(withTitle: "Back to Usual", action: #selector(restoreFromMenu), keyEquivalent: "")
            item.target = self
            menu.addItem(.separator())
        }
        let studioItem = menu.addItem(withTitle: "Open Environment Studio…", action: #selector(openStudio), keyEquivalent: ",")
        studioItem.target = self
        let hudItem = menu.addItem(withTitle: "Quick Switcher HUD", action: #selector(toggleHUD), keyEquivalent: "")
        hudItem.target = self
        let loginItem = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = app.updater.launchAtLogin ? .on : .off
        let updateItem = menu.addItem(withTitle: "Check for Updates (\(UpdateEngine.displayVersion))…", action: #selector(triggerUpdate), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Take It Easy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func restoreFromMenu() {
        app.restoreUsual()
    }

    @objc private func toggleLaunchAtLogin() {
        app.updater.setLaunchAtLogin(!app.updater.launchAtLogin)
    }

    @objc private func triggerUpdate() {
        if UpdateEngine.hasLocalSourceRepo {
            app.updater.performUpdate { [weak self] in
                self?.app.handleTermination()
            }
        } else {
            openStudio()
            app.updater.checkForUpdates()
        }
    }

    private func positionPopover() {
        let fallback = (openedFromFallback || NSApp.accessibilityExtrasMenuBar() == nil) && fallbackButtonPanel.isVisible
        guard let anchor = fallback ? fallbackButtonPanel.contentView : statusItem.button,
              let window = anchor.window, window.isVisible else {
            closePopover()
            return
        }
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: fallback ? .maxY : .minY)
    }

    private func installPopoverClickMonitor() {
        if let monitor = popoverEventMonitor {
            NSEvent.removeMonitor(monitor)
        }
        popoverEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.closePopover() }
        }
    }

    private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            app.refreshCapabilities()
            openedFromFallback = false
            positionPopover()
            guard popover.isShown else { return }
            popover.contentViewController?.view.window?.makeKey()
            installPopoverClickMonitor()
        }
    }

    @objc private func togglePopoverFromFallback() {
        if popover.isShown {
            closePopover()
        } else {
            app.refreshCapabilities()
            openedFromFallback = true
            positionPopover()
            if popover.isShown { installPopoverClickMonitor() }
        }
    }

    private func closePopover() {
        popover.performClose(nil)
        if let monitor = popoverEventMonitor {
            NSEvent.removeMonitor(monitor)
            popoverEventMonitor = nil
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let monitor = popoverEventMonitor {
            NSEvent.removeMonitor(monitor)
            popoverEventMonitor = nil
        }
    }

    // MARK: - Window Management

    @objc func toggleHUD() {
        closePopover()
        hudController.toggle()
    }

    @objc func openStudio() {
        closePopover()
        if studioWindow == nil {
            let hosting = NSHostingController(rootView: CreativeStudioView(app: app))
            let win = NSWindow(contentViewController: hosting)
            win.title = "Take It Easy"
            win.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
            win.titleVisibility = .hidden
            win.titlebarAppearsTransparent = true
            win.isMovableByWindowBackground = true
            win.isReleasedWhenClosed = false
            win.setContentSize(NSSize(width: 1080, height: 720))
            win.center()
            win.delegate = self
            studioWindow = win
        }
        app.refreshCapabilities()
        NSApp.activate(ignoringOtherApps: true)
        studioWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === studioWindow {
            app.setPreview(false)
        }
    }

    // MARK: - Status Icon & Occlusion Fallback

    private func updateStatusItem() {
        let isActive = app.active != nil || app.previewing
        let symbolName = isActive ? "eye.fill" : "eye"
        let tooltip = app.notes.first ?? (isActive ? "\(app.activeSceneTitle) · Click for Control Center" : "Take It Easy · Click for Control Center")
        let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: tooltip)
        img?.isTemplate = true
        statusItem.button?.image = img
        statusItem.button?.toolTip = tooltip
        (fallbackButtonPanel.contentView as? NSButton)?.image = img
        fallbackButtonPanel.contentView?.toolTip = tooltip
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.updateFallbackTrigger()
        }
    }

    @objc private func updateFallbackTrigger() {
        guard NSApp.accessibilityExtrasMenuBar() == nil,
              let screen = NSScreen.screens.first(where: \.isBuiltInDisplay) else {
            fallbackButtonPanel.orderOut(nil)
            return
        }
        fallbackButtonPanel.setFrameOrigin(NSPoint(x: screen.frame.maxX - 42, y: screen.frame.minY + 6))
        fallbackButtonPanel.orderFrontRegardless()
    }
}

@main
struct TakeItEasyLauncher {
    static func main() {
        let application = NSApplication.shared
        let delegate = TakeItEasyDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}
