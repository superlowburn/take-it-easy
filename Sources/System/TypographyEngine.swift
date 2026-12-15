import AppKit
import Foundation

// MARK: - Reversible Browser Zoom & Editor Font Comfort Engine

final class TypographyEngine {
    struct DetectedApp: Identifiable, Hashable {
        let id: String
        let name: String
        let kind: Kind
        enum Kind { case browser, editor, terminal }
    }

    private let queue = DispatchQueue(label: "TakeItEasy.AppComfort", qos: .userInitiated)
    private let defaults: UserDefaults
    private let editorRoot: URL
    private var browserApplied = false
    private struct FontChange: Codable {
        let original: Double?
        let applied: Double
    }
    private var editorBackups: [String: FontChange] = [:] {
        didSet {
            defaults.set(editorBackups.isEmpty ? nil : try? JSONEncoder().encode(editorBackups), forKey: "editorRestore")
        }
    }

    var hasPendingFonts: Bool { !editorBackups.isEmpty }
    private(set) var editorNotes: [String] = []

    init(defaults: UserDefaults = .standard, editorRoot: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.defaults = defaults
        self.editorRoot = editorRoot
        if let data = defaults.data(forKey: "editorRestore"),
           let saved = try? JSONDecoder().decode([String: FontChange].self, from: data) {
            editorBackups = saved
            updateEditors(delta: 0)
        }
    }

    static func detectInstalledApps() -> [DetectedApp] {
        var found: [DetectedApp] = []
        let fm = FileManager.default
        let checks: [(id: String, name: String, path: String, kind: DetectedApp.Kind)] = [
            ("chrome", "Google Chrome", "/Applications/Google Chrome.app", .browser),
            ("safari", "Safari", "/Applications/Safari.app", .browser),
            ("arc", "Arc", "/Applications/Arc.app", .browser),
            ("vscode", "VS Code", "/Applications/Visual Studio Code.app", .editor),
            ("cursor", "Cursor", "/Applications/Cursor.app", .editor),
            ("terminal", "Terminal", "/System/Applications/Utilities/Terminal.app", .terminal),
        ]
        for c in checks where fm.fileExists(atPath: c.path) {
            found.append(DetectedApp(id: c.id, name: c.name, kind: c.kind))
        }
        return found
    }

    func apply(profile: AppComfortProfile?) {
        let wantBrowsers = profile?.applyToBrowsers == true
        let wantEditors = profile?.applyToEditors == true

        if wantBrowsers, let profile {
            applyBrowserZoom(percent: profile.browserZoomPercent)
            browserApplied = true
        } else if browserApplied {
            clearBrowserZoom(sync: false)
            browserApplied = false
        }

        updateEditors(delta: wantEditors ? profile?.editorFontDelta ?? 0 : 0)
    }

    func restoreAllSync() {
        if browserApplied {
            clearBrowserZoom(sync: true)
            browserApplied = false
        }
        queue.sync {}
        updateEditors(delta: 0)
    }

    private func applyBrowserZoom(percent: Double) {
        let zoom = max(0.85, min(percent / 100.0, 1.8))
        let css = "html { zoom: \(String(format: "%.2f", zoom)) !important; }"
        let js = """
        (function(){
          var id='__take_it_easy_style__';
          var el=document.getElementById(id);
          if(!el){
            el=document.createElement('style');el.id=id;document.head.appendChild(el);
            document.addEventListener('visibilitychange',function(){if(document.hidden)el.remove();},{once:true});
          }
          el.textContent="\(css)";
        })();
        """
        runOnRunningBrowsers(javascript: js, sync: false)
    }

    private func clearBrowserZoom(sync: Bool) {
        let js = "(function(){var el=document.getElementById('__take_it_easy_style__');if(el)el.remove();})();"
        runOnRunningBrowsers(javascript: js, sync: sync)
    }

    private func runOnRunningBrowsers(javascript: String, sync: Bool) {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let escapedJS = javascript
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")

        let work = {
            if running.contains("com.google.Chrome") {
                let script = """
                tell application "Google Chrome"
                    if (count of windows) > 0 then
                        execute active tab of front window javascript "\(escapedJS)"
                    end if
                end tell
                """
                _ = Self.runAppleScript(script)
            }
            if running.contains("com.apple.Safari") {
                let script = """
                tell application "Safari"
                    if (count of windows) > 0 then
                        do JavaScript "\(escapedJS)" in current tab of front window
                    end if
                end tell
                """
                _ = Self.runAppleScript(script)
            }
            if running.contains("company.thebrowser.Browser") {
                let script = """
                tell application "Arc"
                    if (count of windows) > 0 then
                        execute active tab of front window javascript "\(escapedJS)"
                    end if
                end tell
                """
                _ = Self.runAppleScript(script)
            }
        }

        if sync { queue.sync(execute: work) } else { queue.async(execute: work) }
    }

    @discardableResult
    private static func runAppleScript(_ source: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func updateEditors(delta: Int) {
        editorNotes = []
        for editor in ["Code", "Cursor"] {
            let prior = editorBackups[editor]
            guard delta != 0 || prior != nil else { continue }
            let file = editorRoot.appendingPathComponent("Library/Application Support/\(editor)/User/settings.json")
            if prior == nil && !FileManager.default.fileExists(atPath: file.path) { continue }
            guard (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
                  let data = try? Data(contentsOf: file),
                  var settings = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                editorNotes.append("Couldn’t read \(editor) settings. Check permissions and JSON format.")
                continue
            }
            let current = settings["editor.fontSize"] as? Double
            if let prior, current != prior.applied {
                if delta == 0 { editorBackups[editor] = nil }
                editorNotes.append("Kept your manual \(editor) font size.")
                continue
            }
            guard settings["editor.fontSize"] == nil || current != nil else { continue }
            let original = prior == nil ? current : prior?.original
            let target = delta == 0 ? original : max(10, min(32, (original ?? 13) + Double(delta)))
            guard target != current else { continue }
            settings["editor.fontSize"] = target
            if let target, delta != 0 {
                editorBackups[editor] = FontChange(original: original, applied: target)
            }
            do {
                let updated = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])
                guard try Data(contentsOf: file) == data else { throw CocoaError(.fileWriteFileExists) }
                try updated.write(to: file, options: .atomic)
                if delta == 0 { editorBackups[editor] = nil }
            } catch {
                editorBackups[editor] = prior
                editorNotes.append("Couldn’t write \(editor) font size. Check settings and try again.")
            }
        }
    }
}
