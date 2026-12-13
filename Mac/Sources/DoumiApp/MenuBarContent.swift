import SwiftUI
import AppKit
import Foundation
import UniformTypeIdentifiers
import DoumiCore

struct MenuBarContent: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @State private var isDropTargeted = false

    private var enabledCount: Int { state.config.watch.filter(\.enabled).count }
    private var statusSubtitle: String {
        if state.isSnoozed { return "Snoozed (\(state.snoozeRemainingLabel ?? "soon"))" }
        if state.previewMode { return "Preview Mode · Dry Run" }
        if state.isRunning { return "Watching \(enabledCount) · \(state.todayOrganizedCount) today" }
        return state.config.watch.isEmpty ? "No folders configured" : "Paused"
    }
    private var statusColor: Color { state.isSnoozed ? .orange : state.previewMode ? .indigo : state.isRunning ? .green : .secondary.opacity(0.6) }
    private var pillLabel: String { state.isSnoozed ? (state.snoozeRemainingLabel ?? "Snoozed") : state.previewMode && state.isRunning ? "Preview" : state.isRunning ? "Active" : "Paused" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
            if let toast = state.statusToast { toastBanner(toast) }
            if !state.config.watch.isEmpty { dropZoneStrip }
            Divider()
            if state.config.watch.isEmpty { onboardingCard } else { watchedFoldersSection }
            if !state.activityLog.isEmpty { Divider(); recentActivitySection }
            Divider(); previewModeRow; Divider(); actionFooter
        }.frame(width: 310)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.indigo.opacity(0.14)).frame(width: 30, height: 30)
                Image(systemName: state.isSnoozed ? "moon.zzz.fill" : "folder.badge.gearshape.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(state.isSnoozed ? .orange : .indigo)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Doumi").font(.system(size: 13, weight: .semibold))
                Text(statusSubtitle).font(.system(size: 11)).foregroundStyle(state.previewMode ? .indigo : state.isSnoozed ? .orange : .secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Menu {
                if state.isSnoozed { Button("Resume Now") { state.cancelSnooze() } }
                else if state.isRunning { Button("Pause") { state.stopWatching() } }
                else { Button("Resume Now") { state.startWatching() } }
                Divider()
                Button("Snooze 15 min") { state.snooze(minutes: 15) }
                Button("Snooze 1 hour") { state.snooze(minutes: 60) }
                Button("Snooze Until Tomorrow") { state.snoozeUntilTomorrow() }
            } label: {
                HStack(spacing: 4) {
                    Circle().fill(statusColor).frame(width: 6, height: 6)
                    Text(pillLabel).font(.system(size: 11, weight: .medium))
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(statusColor.opacity(0.12)))
                .overlay(Capsule().strokeBorder(statusColor.opacity(0.25), lineWidth: 0.5))
            }.menuStyle(.borderlessButton).fixedSize().disabled(state.config.watch.isEmpty)
        }.padding(.horizontal, 12).padding(.vertical, 10)
    }

    private func toastBanner(_ msg: String) -> some View {
        HStack(spacing: 6) { Image(systemName: "checkmark.circle.fill").font(.caption2).foregroundStyle(.indigo); Text(msg).font(.caption).lineLimit(1); Spacer(minLength: 0) }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.indigo.opacity(0.08))).padding(.horizontal, 10).padding(.bottom, 6)
    }

    private var dropZoneStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isDropTargeted ? "tray.and.arrow.down.fill" : "arrow.down.doc")
                    .font(.system(size: 11)).foregroundStyle(isDropTargeted ? .indigo : .secondary)
                Text(isDropTargeted ? "Release to test matching rules" : "Drop files here to test or organize")
                    .font(.system(size: 11, weight: isDropTargeted ? .medium : .regular)).foregroundStyle(isDropTargeted ? .indigo : .secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isDropTargeted ? Color.indigo.opacity(0.12) : Color.primary.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .foregroundStyle(isDropTargeted ? Color.indigo : Color.primary.opacity(0.15)))
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { handleDrop($0) }

            if !state.lastDropPreviews.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.lastDropPreviews.prefix(3)) { m in
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles").font(.system(size: 9.5)).foregroundStyle(.indigo)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(m.sourceURL.lastPathComponent) → \(m.ruleName)").font(.system(size: 10.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                                Text(m.predictedDestination.map { RulePresentation.shortPath($0.path) } ?? m.actionSummaries.joined(separator: ", "))
                                    .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }; Spacer(minLength: 0)
                        }
                    }
                    if state.lastDropPreviews.count > 3 { Text("+\(state.lastDropPreviews.count - 3) more file(s)").font(.system(size: 10)).foregroundStyle(.secondary) }
                    HStack(spacing: 6) {
                        Button("Organize Now") { state.organizeDroppedFiles(state.lastDropPreviews.map(\.sourceURL)) }
                            .buttonStyle(.borderedProminent).tint(.indigo).controlSize(.mini)
                        Button("Clear") { state.clearDropPreviews() }.buttonStyle(.bordered).controlSize(.mini)
                        Spacer()
                    }.padding(.top, 2)
                }.padding(8).background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.indigo.opacity(0.06)))
            }
        }.padding(.horizontal, 10).padding(.bottom, 8)
    }

    private var onboardingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Ready to organize your Mac", systemImage: "sparkles").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.indigo)
            Text("Turn on curated rules for Downloads, Screenshots, and Installers in one click.").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Apply Clean Mac Essentials") { state.applyStarterPack() }.buttonStyle(.borderedProminent).tint(.indigo).frame(maxWidth: .infinity)
            Button("Browse Preset Packs…") { openMainWindow() }.buttonStyle(.bordered).controlSize(.small).frame(maxWidth: .infinity)
        }.padding(11).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.04))).padding(10)
    }

    private var watchedFoldersSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("FOLDERS").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary).kerning(0.4); Spacer()
                if state.config.watch.count > 5 { Button("All \(state.config.watch.count)…") { openMainWindow() }.buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary) }
            }.padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 3)
            ForEach(state.config.watch.prefix(5)) { w in
                MenuBarFolderRow(watcher: w, isActive: state.isRunning, isPreview: state.previewMode,
                    onSelect: { state.selectedWatcherID = w.id; openMainWindow() }, onRunNow: { state.runNow(watcher: w) }, onToggle: { state.toggleFolderEnabled(w.id) })
            }
        }.padding(.bottom, 6)
    }
    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text("RECENT ACTIVITY").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary).kerning(0.4); Spacer()
                if state.canUndoLastBatch { Button("Undo Batch") { state.undoLastBatch() }.buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.indigo) }
                Button("View All") { openMainWindow() }.buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary)
            }.padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 3)
            ForEach(state.activityLog.prefix(4)) { e in MenuBarActivityRow(item: e, onReveal: { state.revealInFinder($0) }, onUndo: { state.undoActivity(e) }) }
        }.padding(.bottom, 6)
    }
    private var previewModeRow: some View {
        HStack(spacing: 8) {
            Image(systemName: state.previewMode ? "eye.circle.fill" : "eye").font(.system(size: 12.5)).foregroundStyle(state.previewMode ? .indigo : .secondary).frame(width: 16)
            Text("Preview Mode (Dry Run)").font(.system(size: 12)); Spacer()
            Toggle("", isOn: Binding(get: { state.previewMode }, set: { if $0 != state.previewMode { state.togglePreviewMode() } })).toggleStyle(.switch).controlSize(.mini).labelsHidden()
        }.padding(.horizontal, 12).padding(.vertical, 8)
    }
    private var actionFooter: some View {
        VStack(alignment: .leading, spacing: 1) {
            footerRow("Open Doumi…", icon: "macwindow", shortcut: "⌘,") { openMainWindow() }
            footerRow("Run All Now", icon: "play.fill", shortcut: "⌘R") { state.runNow() }.disabled(enabledCount == 0)
            footerRow("Edit YAML", icon: "doc.text") { state.openConfigInEditor(); dismiss() }
            Divider().padding(.vertical, 4)
            footerRow("Quit Doumi", icon: "power", shortcut: "⌘Q") { NSApp.terminate(nil) }
        }.padding(5)
    }
    private func footerRow(_ title: String, icon: String, shortcut: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 11.5)).foregroundStyle(.secondary).frame(width: 15)
                Text(title).font(.system(size: 12.5)); Spacer()
                if let shortcut { Text(shortcut).font(.system(size: 11)).foregroundStyle(.tertiary) }
            }
        }.buttonStyle(MenuBarButtonStyle())
    }
    private func openMainWindow() { DoumiWindowRouter.openMainWindow(using: openWindow); dismiss() }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let valid = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !valid.isEmpty else { return false }
        let batch = DropBatch(remaining: valid.count)
        for p in valid {
            p.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }.map { ($0 as NSURL).filePathURL ?? $0 }
                Task { @MainActor in
                    if let url { batch.urls.append(url) }; batch.remaining -= 1
                    if batch.remaining == 0, !batch.urls.isEmpty { state.testDroppedFiles(batch.urls) }
                }
            }
        }
        return true
    }
}

@MainActor private final class DropBatch { var urls: [URL] = []; var remaining: Int; init(remaining: Int) { self.remaining = remaining } }

private struct MenuBarFolderRow: View {
    let watcher: WatcherConfig; let isActive: Bool; let isPreview: Bool
    let onSelect: () -> Void; let onRunNow: () -> Void; let onToggle: () -> Void
    @State private var hovered = false
    private var title: String { watcher.name.flatMap { $0.isEmpty ? nil : $0 } ?? RulePresentation.leafPath(watcher.path) }
    private var dotColor: Color { watcher.enabled ? (isActive ? (isPreview ? .indigo : .green) : .orange.opacity(0.75)) : .secondary.opacity(0.4) }
    var body: some View {
        HStack(spacing: 7) {
            Button(action: onSelect) {
                HStack(spacing: 7) {
                    Circle().fill(dotColor).frame(width: 6, height: 6)
                    Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(watcher.enabled ? .primary : .secondary).lineLimit(1)
                    Text("\(watcher.rules.count)").font(.system(size: 10, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(Color.primary.opacity(0.07)))
                    Spacer(minLength: 4)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button(action: onRunNow) { Image(systemName: "play.fill").font(.system(size: 9.5)).foregroundStyle(hovered ? .primary : .secondary).frame(width: 20, height: 20) }
                .buttonStyle(.plain).help("Run rules for \(title)")
            Toggle("", isOn: Binding(get: { watcher.enabled }, set: { _ in onToggle() })).toggleStyle(.switch).controlSize(.mini).labelsHidden()
        }.padding(.horizontal, 8).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovered ? Color.primary.opacity(0.06) : .clear))
        .padding(.horizontal, 4).onHover { hovered = $0 }
    }
}

private struct MenuBarActivityRow: View {
    let item: ActivityItem; let onReveal: (URL) -> Void; let onUndo: () -> Void
    @State private var hovered = false
    private var sub: String? {
        guard item.sourceURL != nil else { return item.ruleName.isEmpty ? nil : item.ruleName }
        return item.undone ? "Undone · \(item.ruleName)" : (item.ruleName.isEmpty ? item.message : "\(item.ruleName) · \(item.message)")
    }
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: item.undone ? "arrow.uturn.backward.circle.fill" : item.actionIcon)
                .font(.system(size: 11.5)).foregroundStyle(!item.succeeded ? .red : item.dryRun ? .indigo : .secondary).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.sourceURL?.lastPathComponent ?? item.message).font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(item.undone ? .secondary : .primary).strikethrough(item.undone).lineLimit(1).truncationMode(.middle)
                if let sub { Text(sub).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1) }
            }; Spacer(minLength: 4)
            if item.canUndo { Button(action: onUndo) { Image(systemName: "arrow.uturn.backward").font(.system(size: 10)).foregroundStyle(.secondary).frame(width: 18, height: 18) }.buttonStyle(.plain).help("Undo") }
            if let url = item.dryRun ? item.sourceURL : item.destinationURL {
                Button { onReveal(url) } label: { Image(systemName: "arrow.up.forward.app").font(.system(size: 10)).foregroundStyle(.secondary).frame(width: 18, height: 18) }.buttonStyle(.plain).help("Reveal in Finder")
            }
            Text(RulePresentation.relativeTime(item.timestamp)).font(.system(size: 10).monospacedDigit()).foregroundStyle(.tertiary).frame(minWidth: 20, alignment: .trailing)
        }.padding(.horizontal, 8).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovered ? Color.primary.opacity(0.05) : .clear))
        .padding(.horizontal, 4).onHover { hovered = $0 }
    }
}

struct MenuBarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }
    private struct Row: View {
        let configuration: Configuration; @State private var hovered = false; @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 5).opacity(enabled ? 1 : 0.45)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(!enabled ? .clear : configuration.isPressed ? Color.primary.opacity(0.14) : hovered ? Color.primary.opacity(0.08) : .clear))
                .contentShape(Rectangle()).onHover { hovered = $0 }
        }
    }
}
