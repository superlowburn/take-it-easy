import SwiftUI

// MARK: - Flagship Surface #1: Apple HIG Menu Bar Control Center
// Pure, zero-clutter remote control: Productive ↔ Relaxed + One-Click Vibes + Studio.

struct MenuBarControlCenterView: View {
    @ObservedObject var app: AppController
    @ObservedObject var updater: UpdateEngine
    var onClosePopover: () -> Void = {}

    init(app: AppController, onClosePopover: @escaping () -> Void = {}) {
        self.app = app
        self.updater = app.updater
        self.onClosePopover = onClosePopover
    }

    var body: some View {
        VStack(spacing: 14) {
            // Minimal Status Row
            HStack(spacing: 8) {
                Circle()
                    .fill(app.previewing ? Color.orange : (app.active != nil ? Color.green : Color.secondary.opacity(0.4)))
                    .frame(width: 7, height: 7)

                Text(app.activeSceneTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)

                Spacer()

                if app.active != nil || app.previewing || app.needsRestore {
                    Button("Back to Usual") {
                        app.restoreUsual()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button {
                    app.onQuit?()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("Quit Take It Easy")
            }

            // Primary Control: Productive ↔ Relaxed
            SpectrumBlendBar(
                leftScene: app.library.scene(app.library.productiveID),
                rightScene: app.library.scene(app.library.relaxedID),
                amount: Binding(
                    get: { app.library.blendAmount },
                    set: app.setLiveBlendAmount
                ),
                compact: true
            )
            .padding(12)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // One-Click Vibes (Clean 2-Column Control Center Grid)
            if app.library.scenes.count > 6 {
                ScrollView { vibeGrid }
                    .frame(height: 176)
            } else {
                vibeGrid
            }

            if let notice = app.notes.first {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(app.notes.joined(separator: "\n"))
            }

            Divider().opacity(0.4)

            // Single Quiet Footer Link + Version & Live Update Control
            HStack(spacing: 8) {
                Button {
                    onClosePopover()
                    app.onOpenStudio?()
                } label: {
                    Text("Open Studio…")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .buttonStyle(.plain)

                Spacer()

                Text(popoverVersionLabel)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                    .lineLimit(1)

                popoverUpdateButton
            }
            .padding(.horizontal, 2)
        }
        .padding(16)
        .frame(width: 348)
        .background(.regularMaterial)
    }

    private var vibeGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(app.library.scenes) { scene in
                ControlCenterVibeTile(scene: scene, isActive: !app.previewing && app.active?.id == scene.id) {
                    app.toggleScene(scene)
                }
            }
        }
    }

    private var popoverVersionLabel: String {
        switch updater.state {
        case .checking: return "Checking…"
        case .updating(let stage): return stage
        case .upToDate: return "v\(UpdateEngine.shortVersion) · Latest"
        case .failed(let msg): return msg
        default: return "v\(UpdateEngine.shortVersion)"
        }
    }

    @ViewBuilder
    private var popoverUpdateButton: some View {
        switch updater.state {
        case .checking, .updating:
            ProgressView().controlSize(.mini)
        case .localUpdateAvailable(_, let available, _):
            Button("Install \(available)") {
                updater.performUpdate()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)
        case .remoteUpdateAvailable(_, let available, let url):
            Button("Get \(available)") {
                onClosePopover()
                updater.openReleasePage(url)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)
        case .upToDate:
            if UpdateEngine.hasLocalSourceRepo {
                Button("Reinstall") {
                    updater.performUpdate()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            } else {
                Button("Check") { updater.checkForUpdates() }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        case .idle, .failed:
            Button("Update") {
                updater.checkForUpdates()
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .help("Check for updates")
        }
    }
}

private struct ControlCenterVibeTile: View {
    let scene: EnvironmentScene
    let isActive: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: scene.icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(isActive ? .white : scene.palette.accent)
                    .frame(width: 26, height: 26)
                    .background(
                        isActive ? Color.white.opacity(0.22) : scene.palette.accent.opacity(0.16),
                        in: Circle()
                    )

                Text(scene.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isActive ? .white : .primary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background {
                if isActive {
                    AtmosphereMesh(palette: scene.palette, animated: false)
                        .overlay(Color.black.opacity(0.24))
                } else {
                    Color.primary.opacity(isHovered ? 0.10 : 0.06)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(isActive ? Color.white.opacity(0.35) : Color.primary.opacity(0.06), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
