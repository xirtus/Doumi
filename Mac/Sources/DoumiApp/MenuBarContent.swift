import SwiftUI
import AppKit
import Foundation
import DoumiCore

struct MenuBarContent: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    private var enabledFolderCount: Int {
        state.config.watch.filter(\.enabled).count
    }

    private var enabledRuleCount: Int {
        state.config.watch
            .filter(\.enabled)
            .reduce(0) { $0 + $1.rules.filter(\.enabled).count }
    }

    private var statusSubtitle: String {
        if state.previewMode {
            return "Preview Mode · Dry Run"
        }
        if state.isRunning {
            let f = enabledFolderCount
            let r = enabledRuleCount
            return "Watching \(f) folder\(f == 1 ? "" : "s") · \(r) rule\(r == 1 ? "" : "s")"
        }
        if state.config.watch.isEmpty {
            return "No folders configured"
        }
        return "Paused"
    }

    private var statusDotColor: Color {
        if state.previewMode { return .indigo }
        if state.isRunning { return .green }
        return .secondary.opacity(0.6)
    }

    private var statusPillLabel: String {
        if state.previewMode && state.isRunning { return "Preview" }
        if state.isRunning { return "Active" }
        return "Paused"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection

            if let toast = state.statusToast {
                toastBanner(toast)
            }

            Divider()

            if state.config.watch.isEmpty {
                onboardingCard
            } else {
                watchedFoldersSection
            }

            if !state.activityLog.isEmpty {
                Divider()
                recentActivitySection
            }

            Divider()

            previewModeRow

            Divider()

            actionFooter
        }
        .frame(width: 300)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.indigo.opacity(0.14))
                    .frame(width: 30, height: 30)
                Image(systemName: "folder.badge.gearshape.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.indigo)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("Doumi")
                    .font(.system(size: 13, weight: .semibold))
                Text(statusSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(state.previewMode ? .indigo : .secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                if state.isRunning {
                    state.stopWatching()
                } else {
                    state.startWatching()
                }
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)
                    Text(statusPillLabel)
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(statusDotColor.opacity(0.12))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(statusDotColor.opacity(0.25), lineWidth: 0.5)
                )
            }
            .buttonStyle(.plain)
            .disabled(state.config.watch.isEmpty)
            .help(state.isRunning ? "Pause watching" : "Resume watching")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Toast Banner

    private func toastBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(.indigo)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.indigo.opacity(0.08))
        )
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    // MARK: - Onboarding Card (Empty State)

    private var onboardingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.indigo)
                Text("Ready to organize your Mac")
                    .font(.system(size: 12.5, weight: .semibold))
            }

            Text("Turn on curated rules for Downloads, Screenshots, and Installers in one click.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 6) {
                Button {
                    state.applyStarterPack()
                } label: {
                    Text("Apply Clean Mac Essentials")
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .controlSize(.regular)

                Button {
                    openMainWindow()
                } label: {
                    Text("Browse Preset Packs…")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.top, 2)
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
        )
        .padding(10)
    }

    // MARK: - Watched Folders Quick Section

    private var watchedFoldersSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("FOLDERS")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .kerning(0.4)
                Spacer()
                if state.config.watch.count > 5 {
                    Button("All \(state.config.watch.count)…") {
                        openMainWindow()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 3)

            ForEach(state.config.watch.prefix(5)) { watcher in
                MenuBarFolderRow(
                    watcher: watcher,
                    isAppRunning: state.isRunning,
                    isPreviewMode: state.previewMode,
                    onSelect: {
                        state.selectedWatcherID = watcher.id
                        openMainWindow()
                    },
                    onRunNow: {
                        state.runNow(watcher: watcher)
                    },
                    onToggleEnabled: {
                        state.toggleFolderEnabled(watcher.id)
                    }
                )
            }
        }
        .padding(.bottom, 6)
    }

    // MARK: - Recent Activity Section

    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("RECENT ACTIVITY")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .kerning(0.4)
                Spacer()
                Button("View All") {
                    openMainWindow()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 3)

            ForEach(state.activityLog.prefix(4)) { entry in
                MenuBarActivityRow(
                    item: entry,
                    onReveal: { url in
                        state.revealInFinder(url)
                    },
                    onUndo: {
                        state.undoActivity(entry)
                    }
                )
            }
        }
        .padding(.bottom, 6)
    }

    // MARK: - Preview Mode Row

    private var previewModeRow: some View {
        HStack(spacing: 8) {
            Image(systemName: state.previewMode ? "eye.circle.fill" : "eye")
                .font(.system(size: 12.5))
                .foregroundStyle(state.previewMode ? .indigo : .secondary)
                .frame(width: 16)
            Text("Preview Mode (Dry Run)")
                .font(.system(size: 12))
            Spacer()
            Toggle("", isOn: Binding(
                get: { state.previewMode },
                set: { newValue in
                    if newValue != state.previewMode {
                        state.togglePreviewMode()
                    }
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Action Footer

    private var actionFooter: some View {
        VStack(alignment: .leading, spacing: 1) {
            Button {
                openMainWindow()
            } label: {
                MenuBarActionLabel(title: "Open Doumi…", systemImage: "macwindow", shortcut: "⌘,")
            }
            .buttonStyle(MenuBarButtonStyle())

            Button {
                state.runNow()
            } label: {
                MenuBarActionLabel(title: "Run All Rules Now", systemImage: "play.fill", shortcut: "⌘R")
            }
            .buttonStyle(MenuBarButtonStyle())
            .disabled(enabledFolderCount == 0)

            Button {
                state.openConfigInEditor()
                dismiss()
            } label: {
                MenuBarActionLabel(title: "Edit YAML Config", systemImage: "doc.text")
            }
            .buttonStyle(MenuBarButtonStyle())

            Divider()
                .padding(.vertical, 4)

            Button {
                NSApp.terminate(nil)
            } label: {
                MenuBarActionLabel(title: "Quit Doumi", systemImage: "power", shortcut: "⌘Q")
            }
            .buttonStyle(MenuBarButtonStyle())
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 5)
    }

    // MARK: - Navigation Helper

    private func openMainWindow() {
        DoumiWindowRouter.openMainWindow(using: openWindow)
        dismiss()
    }
}

// MARK: - Folder Row

private struct MenuBarFolderRow: View {
    let watcher: WatcherConfig
    let isAppRunning: Bool
    let isPreviewMode: Bool
    let onSelect: () -> Void
    let onRunNow: () -> Void
    let onToggleEnabled: () -> Void

    @State private var isHovered = false

    private var folderTitle: String {
        if let name = watcher.name, !name.isEmpty {
            return name
        }
        return (watcher.path as NSString).lastPathComponent
    }

    private var dotColor: Color {
        guard watcher.enabled else { return .secondary.opacity(0.4) }
        if isPreviewMode && isAppRunning { return .indigo }
        if isAppRunning { return .green }
        return .orange.opacity(0.75)
    }

    var body: some View {
        HStack(spacing: 7) {
            Button(action: onSelect) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)

                    Text(folderTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(watcher.enabled ? .primary : .secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text("\(watcher.rules.count)")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onRunNow) {
                Image(systemName: "play.fill")
                    .font(.system(size: 9.5))
                    .foregroundStyle(isHovered ? .primary : .secondary)
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(isHovered ? Color.primary.opacity(0.08) : .clear)
                    )
            }
            .buttonStyle(.plain)
            .help("Run rules for \(folderTitle)")

            Toggle("", isOn: Binding(
                get: { watcher.enabled },
                set: { _ in onToggleEnabled() }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
            .help(watcher.enabled ? "Pause folder" : "Enable folder")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : .clear)
        )
        .padding(.horizontal, 4)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Activity Row

private struct MenuBarActivityRow: View {
    let item: ActivityItem
    let onReveal: (URL) -> Void
    let onUndo: () -> Void

    @State private var isHovered = false

    private var iconColor: Color {
        if !item.succeeded { return .red }
        if item.undone { return .secondary }
        if item.dryRun { return .indigo }
        return .secondary
    }

    private var primaryText: String {
        if let src = item.sourceURL {
            return src.lastPathComponent
        }
        return item.message
    }

    private var secondaryText: String? {
        if item.sourceURL != nil {
            if item.undone {
                return "Undone · \(item.ruleName)"
            }
            return item.ruleName.isEmpty ? item.message : "\(item.ruleName) · \(item.message)"
        }
        return item.ruleName.isEmpty ? nil : item.ruleName
    }

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: item.undone ? "arrow.uturn.backward.circle.fill" : item.actionIcon)
                .font(.system(size: 11.5))
                .foregroundStyle(iconColor)
                .frame(width: 14)

            VStack(alignment: .leading, spacing: 1) {
                Text(primaryText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(item.undone ? .secondary : .primary)
                    .strikethrough(item.undone)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let sub = secondaryText {
                    Text(sub)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 3) {
                if item.canUndo {
                    Button(action: onUndo) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.primary.opacity(isHovered ? 0.08 : 0.04))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Undo \(item.actionType?.rawValue ?? "action")")
                }

                if let revealURL = item.dryRun ? item.sourceURL : item.destinationURL {
                    Button {
                        onReveal(revealURL)
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.primary.opacity(isHovered ? 0.08 : 0.04))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Reveal in Finder")
                }

                Text(compactRelativeTime(item.timestamp))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .frame(minWidth: 22, alignment: .trailing)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.05) : .clear)
        )
        .padding(.horizontal, 4)
        .onHover { isHovered = $0 }
    }

    private func compactRelativeTime(_ date: Date) -> String {
        let elapsed = max(0, Int(Date().timeIntervalSince(date)))
        if elapsed < 10 { return "now" }
        if elapsed < 60 { return "\(elapsed)s" }
        let mins = elapsed / 60
        if mins < 60 { return "\(mins)m" }
        let hours = mins / 60
        if hours < 24 { return "\(hours)h" }
        let days = hours / 24
        return "\(days)d"
    }
}

// MARK: - Menu Bar Action Label & Hover Button Style

private struct MenuBarActionLabel: View {
    let title: String
    let systemImage: String
    var shortcut: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .frame(width: 15)
            Text(title)
                .font(.system(size: 12.5))
            Spacer()
            if let shortcut {
                Text(shortcut)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

struct MenuBarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverMenuRow(configuration: configuration)
    }

    private struct HoverMenuRow: View {
        let configuration: Configuration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .opacity(isEnabled ? 1.0 : 0.45)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(backgroundColor)
                )
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .onHover { hovering in
                    isHovered = hovering
                }
        }

        private var backgroundColor: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed {
                return Color.primary.opacity(0.14)
            }
            if isHovered {
                return Color.primary.opacity(0.08)
            }
            return .clear
        }
    }
}
