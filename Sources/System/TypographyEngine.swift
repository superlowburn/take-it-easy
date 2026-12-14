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
    private var browserApplied = false
    private var editorBackups: [String: (path: URL, originalFontSize: Double?)] = [:]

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

        if wantEditors, let profile {
            applyToEditors(delta: profile.editorFontDelta)
        } else if !editorBackups.isEmpty {
            restoreEditors()
        }
    }

    func restoreAllSync() {
        if browserApplied {
            clearBrowserZoom(sync: true)
            browserApplied = false
        }
        if !editorBackups.isEmpty {
            restoreEditors()
        }
    }

    private func applyBrowserZoom(percent: Double) {
        let zoom = max(0.85, min(percent / 100.0, 1.8))
        let css = "html { zoom: \(String(format: "%.2f", zoom)) !important; }"
        let js = """
        (function(){
          var id='__take_it_easy_style__';
          var el=document.getElementById(id);
          if(!el){el=document.createElement('style');el.id=id;document.head.appendChild(el);}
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

        if sync { work() } else { queue.async(execute: work) }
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

    private func applyToEditors(delta: Int) {
        guard delta != 0 else { restoreEditors(); return }
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let editorPaths: [(key: String, url: URL)] = [
            ("vscode", home.appendingPathComponent("Library/Application Support/Code/User/settings.json")),
            ("cursor", home.appendingPathComponent("Library/Application Support/Cursor/User/settings.json")),
        ]

        for entry in editorPaths where fm.fileExists(atPath: entry.url.path) {
            guard let data = try? Data(contentsOf: entry.url),
                  var dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            let original: Double
            if let saved = editorBackups[entry.key] {
                original = saved.originalFontSize ?? 13.0
            } else {
                let existing = (dict["editor.fontSize"] as? NSNumber)?.doubleValue
                editorBackups[entry.key] = (entry.url, existing)
                original = existing ?? 13.0
            }
            dict["editor.fontSize"] = max(10, min(32, original + Double(delta)))
            if let out = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]) {
                try? out.write(to: entry.url, options: .atomic)
            }
        }
    }

    private func restoreEditors() {
        for (_, backup) in editorBackups {
            guard let data = try? Data(contentsOf: backup.path),
                  var dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            if let original = backup.originalFontSize {
                dict["editor.fontSize"] = original
            } else {
                dict.removeValue(forKey: "editor.fontSize")
            }
            if let out = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]) {
                try? out.write(to: backup.path, options: .atomic)
            }
        }
        editorBackups.removeAll()
    }
}
