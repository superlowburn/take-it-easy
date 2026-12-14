import AppKit
import SwiftUI

// MARK: - Main macOS Application Delegate & Window Coordinator

@MainActor
final class TakeItEasyDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    private var app: AppController!
    private var hudController: QuickSwitcherPanelController!

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var popover = NSPopover()
    private var popoverHostingController: NSHostingController<MenuBarControlCenterView>?
    private var studioWindow: NSWindow?
    private var popoverEventMonitor: Any?
    private var reopenPopoverAfterScreenChange = false
    private var popoverReopenWorkItem: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController()
        self.app = controller
        self.hudController = QuickSwitcherPanelController(app: controller)

        controller.onStatusChanged = { [weak self] in self?.updateStatusItem() }
        controller.onWillChangeDisplayMode = { [weak self] in self?.handleWillChangeDisplayMode() }
        controller.onOpenStudio = { [weak self] in self?.openStudio() }
        controller.onToggleHUD = { [weak self] in self?.toggleHUD() }
        controller.onDismissHUD = { [weak self] in self?.hudController.dismiss() }
        controller.onQuit = { NSApp.terminate(nil) }

        setupMainMenu()
        setupStatusItem()
        setupPopover()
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
        if hudController.isVisible {
            hudController.reposition()
        }
        if popover.isShown {
            reopenPopoverAfterScreenChange = true
            closePopoverImmediatelyForReanchor()
        }
        if reopenPopoverAfterScreenChange {
            schedulePopoverReopen(delay: 0.22)
        }
    }

    private func handleWillChangeDisplayMode() {
        guard popover.isShown else { return }
        // Close synchronously BEFORE CGConfigureDisplayWithDisplayMode runs so the popover never flickers
        // or gets stranded at the pre-scale coordinates, then re-open anchored cleanly to the moved status icon.
        reopenPopoverAfterScreenChange = true
        closePopoverImmediatelyForReanchor()
        schedulePopoverReopen(delay: 0.42)
    }

    private func schedulePopoverReopen(delay: TimeInterval) {
        popoverReopenWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.reopenPopoverAnchoredToStatusItem()
            }
        }
        popoverReopenWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func closePopoverImmediatelyForReanchor() {
        let wasAnimated = popover.animates
        popover.animates = false
        popover.close()
        popover.animates = wasAnimated
        removePopoverClickMonitor()
    }

    private func reopenPopoverAnchoredToStatusItem() {
        popoverReopenWorkItem = nil
        guard reopenPopoverAfterScreenChange else { return }
        reopenPopoverAfterScreenChange = false

        guard let button = statusItem.button,
              let buttonWindow = button.window,
              buttonWindow.isVisible,
              let screen = buttonWindow.screen,
              buttonWindow.frame.width > 0,
              buttonWindow.frame.height > 0,
              screen.frame.intersects(buttonWindow.frame) else {
            return
        }

        // Rebuild NSPopover with the existing hosting controller so AppKit computes fresh window geometry
        // for the new display scale instead of reusing stale cached popover frame coordinates.
        let hosting = popoverHostingController ?? NSHostingController(
            rootView: MenuBarControlCenterView(app: app) { [weak self] in
                self?.closePopover()
            }
        )
        popoverHostingController = hosting
        popover.contentViewController = nil
        let freshPopover = NSPopover()
        freshPopover.behavior = .transient
        freshPopover.animates = false
        freshPopover.delegate = self
        freshPopover.contentViewController = hosting
        popover = freshPopover

        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.animates = true
        guard popover.isShown else { return }
        popover.contentViewController?.view.window?.makeKey()
        installPopoverClickMonitor()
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
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let content = MenuBarControlCenterView(app: app) { [weak self] in
            self?.closePopover()
        }
        let hosting = NSHostingController(rootView: content)
        popoverHostingController = hosting
        popover.contentViewController = hosting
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

    private func removePopoverClickMonitor() {
        if let monitor = popoverEventMonitor {
            NSEvent.removeMonitor(monitor)
            popoverEventMonitor = nil
        }
    }

    private func installPopoverClickMonitor() {
        removePopoverClickMonitor()
        popoverEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.closePopover() }
        }
    }

    private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else if let button = statusItem.button {
            reopenPopoverAfterScreenChange = false
            popoverReopenWorkItem?.cancel()
            popoverReopenWorkItem = nil
            app.refreshCapabilities()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            installPopoverClickMonitor()
        }
    }

    private func closePopover() {
        reopenPopoverAfterScreenChange = false
        popoverReopenWorkItem?.cancel()
        popoverReopenWorkItem = nil
        popover.performClose(nil)
        removePopoverClickMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        removePopoverClickMonitor()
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

    // MARK: - Status Icon

    private func updateStatusItem() {
        let isActive = app.active != nil || app.previewing
        let symbolName = isActive ? "eye.fill" : "eye"
        let tooltip = app.notes.first ?? (isActive ? "\(app.activeSceneTitle) · Click for Control Center" : "Take It Easy · Click for Control Center")
        let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: tooltip)
        img?.isTemplate = true
        statusItem.button?.image = img
        statusItem.button?.toolTip = tooltip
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
