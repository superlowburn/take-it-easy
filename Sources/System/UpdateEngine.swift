import AppKit
import Foundation

// MARK: - App Version Metadata & Self-Update Engine

@MainActor
final class UpdateEngine: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate(version: String)
        case updateAvailable(current: String, available: String, reason: String)
        case updating(stage: String)
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    static var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.2"
    }

    static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "5"
    }

    static var displayVersion: String {
        "v\(shortVersion) (\(buildNumber))"
    }

    static var sourceDirectory: URL? {
        if let path = Bundle.main.object(forInfoDictionaryKey: "EasySourceDirectory") as? String,
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        let fallback = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".t3/projects/easy-man")
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    nonisolated static let installedAppURL = URL(fileURLWithPath: "/Applications/Take It Easy.app")

    func checkForUpdates() {
        guard case .updating = state else {
            state = .checking
            let currentShort = Self.shortVersion
            let currentBuild = Self.buildNumber
            let installedBinary = Bundle.main.executableURL

            Task.detached(priority: .userInitiated) {
                guard let repo = await Self.sourceDirectory else {
                    await MainActor.run {
                        self.state = .upToDate(version: "v\(currentShort) (\(currentBuild))")
                    }
                    return
                }

                let plistURL = repo.appendingPathComponent("Info.plist")
                let sourcePlist = NSDictionary(contentsOf: plistURL)
                let repoShort = sourcePlist?["CFBundleShortVersionString"] as? String ?? currentShort
                let repoBuild = sourcePlist?["CFBundleVersion"] as? String ?? currentBuild

                let versionNewer = (Int(repoBuild) ?? 0) > (Int(currentBuild) ?? 0) || repoShort != currentShort
                let sourcesNewer = Self.areSourcesNewer(in: repo, than: installedBinary)

                await MainActor.run {
                    if versionNewer {
                        self.state = .updateAvailable(
                            current: "v\(currentShort) (\(currentBuild))",
                            available: "v\(repoShort) (\(repoBuild))",
                            reason: "New version ready"
                        )
                    } else if sourcesNewer {
                        self.state = .updateAvailable(
                            current: "v\(currentShort) (\(currentBuild))",
                            available: "v\(repoShort) (\(repoBuild))",
                            reason: "Newer build in workspace"
                        )
                    } else {
                        self.state = .upToDate(version: "v\(currentShort) (\(currentBuild))")
                    }
                }
            }
            return
        }
    }

    /// Rebuilds from source, installs into /Applications/Take It Easy.app, and cleanly relaunches.
    func installUpdate(beforeRelaunch: @escaping () -> Void) {
        guard let repo = Self.sourceDirectory else {
            state = .failed("Source folder not found.")
            return
        }
        state = .updating(stage: "Building update…")

        Task.detached(priority: .userInitiated) {
            // 1. Run `make build` cleanly in the repo
            let buildOK = Self.runShell("/usr/bin/make build", in: repo)
            guard buildOK else {
                await MainActor.run { self.state = .failed("Build failed. Check workspace.") }
                return
            }

            await MainActor.run { self.state = .updating(stage: "Installing to /Applications…") }

            let builtApp = repo.appendingPathComponent(".build/Easy.app")
            let targetApp = Self.installedAppURL
            let pid = ProcessInfo.processInfo.processIdentifier

            // 2. Restore system state cleanly right before replacing & relaunching
            await MainActor.run { beforeRelaunch() }

            // 3. Detached updater script waits for this process to exit, swaps /Applications/Take It Easy.app, and relaunches
            let script = """
            while kill -0 \(pid) 2>/dev/null; do sleep 0.15; done
            rm -rf "\(targetApp.path)"
            cp -R "\(builtApp.path)" "\(targetApp.path)"
            codesign --force --sign - "\(targetApp.path)" >/dev/null 2>&1 || true
            open "\(targetApp.path)"
            """

            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: "/bin/sh")
            helper.arguments = ["-c", script]
            helper.standardInput = FileHandle.nullDevice
            helper.standardOutput = FileHandle.nullDevice
            helper.standardError = FileHandle.nullDevice
            do {
                try helper.run()
                await MainActor.run {
                    NSApp.terminate(nil)
                }
            } catch {
                await MainActor.run {
                    self.state = .failed("Couldn’t start installer.")
                }
            }
        }
    }

    private nonisolated static func areSourcesNewer(in repo: URL, than binary: URL?) -> Bool {
        guard let binary,
              let binDate = (try? FileManager.default.attributesOfItem(atPath: binary.path)[.modificationDate]) as? Date else {
            return false
        }
        let sourcesURL = repo.appendingPathComponent("Sources")
        guard let enumerator = FileManager.default.enumerator(at: sourcesURL, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return false
        }
        for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
            if let mod = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
               mod > binDate.addingTimeInterval(2) {
                return true
            }
        }
        return false
    }

    private nonisolated static func runShell(_ command: String, in directory: URL) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        p.currentDirectoryURL = directory
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0
        } catch {
            return false
        }
    }
}
