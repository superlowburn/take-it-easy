import AppKit
import Carbon.HIToolbox
import Foundation

// MARK: - Custom Global Hotkey Manager

enum HotkeyAction: Hashable {
    case toggleFavorite
    case toggleHUD
    case scene(UUID)
}

final class HotkeyManager {
    private static let signature: OSType = 0x54494533 // "TIE3"
    private var handlerInstalled = false
    private var nextID: UInt32 = 1
    private var registeredRefs: [UInt32: EventHotKeyRef] = [:]
    private var idToAction: [UInt32: HotkeyAction] = [:]
    private var activeActions: Set<HotkeyAction> = []

    var onTrigger: ((HotkeyAction) -> Void)?
    private(set) var conflicts: [String] = []

    private static weak var sharedInstance: HotkeyManager?

    init() {
        Self.sharedInstance = self
        installHandlerIfNeeded()
    }

    deinit {
        unregisterAll()
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                var hotKeyID = EventHotKeyID()
                guard let event,
                      GetEventParameter(
                        event,
                        EventParamName(kEventParamDirectObject),
                        EventParamType(typeEventHotKeyID),
                        nil,
                        MemoryLayout<EventHotKeyID>.size,
                        nil,
                        &hotKeyID
                      ) == noErr,
                      hotKeyID.signature == HotkeyManager.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                let triggeredID = hotKeyID.id
                DispatchQueue.main.async {
                    guard let mgr = HotkeyManager.sharedInstance,
                          let action = mgr.idToAction[triggeredID] else { return }
                    mgr.onTrigger?(action)
                }
                return noErr
            },
            1,
            &spec,
            nil,
            nil
        )
        handlerInstalled = (status == noErr)
    }

    func unregisterAll() {
        for (_, ref) in registeredRefs {
            UnregisterEventHotKey(ref)
        }
        registeredRefs.removeAll()
        idToAction.removeAll()
        activeActions.removeAll()
    }

    func sync(library: EnvironmentLibrary) {
        unregisterAll()
        conflicts = []
        guard handlerInstalled else {
            conflicts = ["Global shortcuts unavailable. Use the menu bar."]
            return
        }

        var wanted: [(action: HotkeyAction, binding: HotkeyBinding)] = []
        if library.toggleHotkey.isValid {
            wanted.append((.toggleFavorite, library.toggleHotkey))
        }
        if library.hudHotkey.isValid {
            if library.hudHotkey == library.toggleHotkey {
                conflicts.append("\(library.hudHotkey.displayString) already toggles your favorite. Choose another Quick Switcher shortcut.")
            } else {
                wanted.append((.toggleHUD, library.hudHotkey))
            }
        }
        var seenBindings = Set(wanted.map(\.binding))
        for scene in library.scenes {
            guard let binding = scene.hotkey, binding.isValid else { continue }
            if seenBindings.insert(binding).inserted {
                wanted.append((.scene(scene.id), binding))
            } else {
                conflicts.append("\(binding.displayString) already in use. Choose another shortcut for \(scene.title).")
            }
        }

        for entry in wanted {
            var ref: EventHotKeyRef?
            let numericID = nextID
            nextID &+= 1
            let hkID = EventHotKeyID(signature: Self.signature, id: numericID)
            let status = RegisterEventHotKey(
                entry.binding.keyCode,
                entry.binding.modifiers,
                hkID,
                GetApplicationEventTarget(),
                UInt32(kEventHotKeyExclusive),
                &ref
            )
            if status == noErr, let ref {
                registeredRefs[numericID] = ref
                idToAction[numericID] = entry.action
                activeActions.insert(entry.action)
            } else {
                conflicts.append("\(entry.binding.displayString) unavailable (used by another app).")
            }
        }
    }

    func isRegistered(_ action: HotkeyAction) -> Bool {
        activeActions.contains(action)
    }
}

// MARK: - Apple Shortcuts Focus Bridge

final class FocusShortcutsEngine {
    private let queue = DispatchQueue(label: "TakeItEasy.FocusShortcuts")
    private var currentPair: (enter: String, leave: String)?
    var report: ((String) -> Void)?

    func switchTo(_ scene: EnvironmentScene?) {
        let enter = scene?.focus.enterShortcut ?? ""
        let leave = scene?.focus.leaveShortcut ?? ""
        guard currentPair?.enter != enter || currentPair?.leave != leave else { return }
        if let prev = currentPair {
            runShortcut(prev.leave)
        }
        currentPair = nil
        if !enter.isEmpty && !leave.isEmpty {
            currentPair = (enter, leave)
            runShortcut(enter)
        }
    }

    func quit() {
        guard let prev = currentPair else { return }
        let process = Self.makeProcess(["run", prev.leave])
        try? process.run()
    }

    func listShortcuts(completion: @escaping ([String]) -> Void) {
        queue.async {
            let process = Self.makeProcess(["list"])
            let pipe = Pipe()
            process.standardOutput = pipe
            do {
                try process.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let names = String(decoding: data, as: UTF8.self)
                    .split(separator: "\n")
                    .map(String.init)
                let sorted = Array(Set(names)).sorted()
                DispatchQueue.main.async { completion(sorted) }
            } catch {
                DispatchQueue.main.async { completion([]) }
            }
        }
    }

    private static func makeProcess(_ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    private func runShortcut(_ name: String) {
        queue.async {
            let process = Self.makeProcess(["run", name])
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus == 0 { return }
            } catch {}
            DispatchQueue.main.async {
                self.report?("Couldn’t run Apple Shortcut “\(name)”.")
            }
        }
    }
}
