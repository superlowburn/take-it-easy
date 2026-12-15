import AppKit
import Foundation
import ServiceManagement

// MARK: - App Version Metadata, Launch at Login & Hybrid Update Engine (Local Dev + Public GitHub Releases)

@MainActor
final class UpdateEngine: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate(version: String)
        case localUpdateAvailable(current: String, available: String, reason: String)
        case remoteUpdateAvailable(current: String, available: String, releaseURL: URL)
        case updating(stage: String)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published var launchAtLogin: Bool = false

    nonisolated static let githubLatestReleaseAPI = URL(string: "https://api.github.com/repos/superlowburn/take-it-easy/releases/latest")!
    nonisolated static let githubReleasesPage = URL(string: "https://github.com/superlowburn/take-it-easy/releases/latest")!
    nonisolated static let installedAppURL = URL(fileURLWithPath: "/Applications/Take It Easy.app")

    static var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.3.3"
    }

    static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "10"
    }

    static var displayVersion: String {
        "v\(shortVersion) (\(buildNumber))"
    }

    static var sourceDirectory: URL? {
        if let path = Bundle.main.object(forInfoDictionaryKey: "EasySourceDirectory") as? String,
           FileManager.default.isReadableFile(atPath: path + "/Scripts/install.swift"),
           FileManager.default.isReadableFile(atPath: path + "/Makefile") {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    static var hasLocalSourceRepo: Bool { sourceDirectory != nil }

    init() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    /// Checks local dev repo if present; otherwise checks public GitHub Releases API cleanly!
    func checkForUpdates() {
        switch state {
        case .checking, .updating: return
        default:
            state = .checking
            let currentShort = Self.shortVersion
            let currentBuild = Self.buildNumber
            let installedBinary = Bundle.main.executableURL
            let localRepo = Self.sourceDirectory

            Task.detached(priority: .userInitiated) {
                if let repo = localRepo {
                    let plistURL = repo.appendingPathComponent("Info.plist")
                    guard let sourcePlist = NSDictionary(contentsOf: plistURL),
                          sourcePlist["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
                          let repoShort = sourcePlist["CFBundleShortVersionString"] as? String,
                          let repoBuild = sourcePlist["CFBundleVersion"] as? String else {
                        await MainActor.run { self.state = .failed("Check workspace Info.plist.") }
                        return
                    }
                    let versionNewer = Self.isVersion(repoShort, newerThan: currentShort) ||
                        (repoShort == currentShort && (Int(repoBuild) ?? 0) > (Int(currentBuild) ?? 0))
                    let sourcesNewer = Self.areSourcesNewer(in: repo, than: installedBinary)

                    await MainActor.run {
                        if versionNewer {
                            self.state = .localUpdateAvailable(
                                current: "v\(currentShort) (\(currentBuild))",
                                available: "v\(repoShort) (\(repoBuild))",
                                reason: "New version ready"
                            )
                        } else if repoShort != currentShort || repoBuild != currentBuild {
                            self.state = .failed("Workspace version is older.")
                        } else if sourcesNewer {
                            self.state = .localUpdateAvailable(
                                current: "v\(currentShort) (\(currentBuild))",
                                available: "v\(repoShort) (\(repoBuild))",
                                reason: "Newer build in workspace"
                            )
                        } else {
                            self.state = .upToDate(version: "v\(currentShort) (\(currentBuild))")
                        }
                    }
                    return
                }

                // Public release mode: query GitHub Releases API
                await self.checkGitHubRelease(currentShort: currentShort, currentBuild: currentBuild)
            }
            return
        }
    }

    private nonisolated func checkGitHubRelease(currentShort: String, currentBuild: String) async {
        var req = URLRequest(url: Self.githubLatestReleaseAPI, timeoutInterval: 10)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("TakeItEasy/\(currentShort)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String else {
                await MainActor.run { self.state = .failed("Couldn’t check GitHub Releases.") }
                return
            }

            let htmlURL = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? Self.githubReleasesPage
            let remoteVersion = tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            let isNewer = Self.isVersion(remoteVersion, newerThan: currentShort)

            await MainActor.run {
                if isNewer {
                    self.state = .remoteUpdateAvailable(
                        current: "v\(currentShort)",
                        available: "v\(remoteVersion)",
                        releaseURL: htmlURL
                    )
                } else {
                    self.state = .upToDate(version: "v\(currentShort) (\(currentBuild))")
                }
            }
        } catch {
            await MainActor.run {
                self.state = .failed("Offline — couldn’t check updates.")
            }
        }
    }

    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").compactMap { Int($0) }
        let b = current.split(separator: ".").compactMap { Int($0) }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    func openReleasePage(_ url: URL = githubReleasesPage) {
        NSWorkspace.shared.open(url)
    }

    func performUpdate() {
        guard let repo = Self.sourceDirectory else {
            checkForUpdates()
            return
        }
        switch state {
        case .localUpdateAvailable, .upToDate: break
        default: return
        }
        state = .updating(stage: "Installing…")
        Task.detached(priority: .userInitiated) {
            let installer = Process()
            installer.executableURL = URL(fileURLWithPath: "/usr/bin/make")
            installer.arguments = ["install", "INSTALL_APP=\(Self.installedAppURL.path)"]
            installer.currentDirectoryURL = repo
            installer.standardInput = FileHandle.nullDevice
            do {
                try installer.run()
                installer.waitUntilExit()
                guard installer.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
            } catch {
                await MainActor.run { self.state = .failed("Install failed. Check workspace and permissions.") }
                return
            }

            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: "/bin/sh")
            helper.arguments = ["-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.15; done; exec /usr/bin/open "$2""#,
                                "relaunch", String(ProcessInfo.processInfo.processIdentifier), Self.installedAppURL.path]
            do {
                try helper.run()
                await MainActor.run { NSApp.terminate(nil) }
            } catch {
                await MainActor.run { self.state = .failed("Installed. Quit and reopen Take It Easy.") }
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

}
