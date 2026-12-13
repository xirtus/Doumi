import Foundation
import SwiftUI
import AppKit
import DoumiCore

struct ActivityView: View {
    @Environment(AppState.self) private var state
    @State private var searchText = ""
    @State private var filter: ActivityFilter = .all

    enum ActivityFilter: String, CaseIterable, Identifiable {
        var id: String { rawValue }
        case all = "All", actions = "Actions", preview = "Preview", errors = "Errors"
    }

    private var filtered: [ActivityItem] {
        state.activityLog.filter { item in
            let matchesSearch = searchText.isEmpty ||
                item.message.localizedCaseInsensitiveContains(searchText) ||
                item.ruleName.localizedCaseInsensitiveContains(searchText) ||
                item.watcherName.localizedCaseInsensitiveContains(searchText) ||
                (item.sourceURL?.lastPathComponent.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (item.destinationURL?.path.localizedCaseInsensitiveContains(searchText) ?? false)
            let matchesFilter = switch filter {
            case .all: true
            case .actions: item.actionType != nil && item.succeeded && !item.dryRun
            case .preview: item.dryRun
            case .errors: !item.succeeded
            }
            return matchesSearch && matchesFilter
        }
    }

    private var subtitleText: String {
        guard !state.activityLog.isEmpty else { return "No recent events" }
        let undoable = state.activityLog.filter { $0.canUndo && !$0.undone }.count
        let base = "\(state.activityLog.count) event\(state.activityLog.count == 1 ? "" : "s")"
        return undoable > 0 ? "\(base) · \(undoable) undoable" : base
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar; Divider()
            if filtered.isEmpty { emptyState } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filtered, id: \.id) { item in
                            ActivityRow(entry: item, onReveal: { state.revealInFinder($0) }, onUndo: { state.undoActivity(item) })
                        }
                    }.padding(14)
                }
            }
        }
        .navigationTitle("Activity").navigationSubtitle(subtitleText)
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
                TextField("Filter by file, rule, or folder…", text: $searchText).textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary).font(.caption) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5))
            .frame(minWidth: 170, maxWidth: 250)

            Picker("Filter", selection: $filter) { ForEach(ActivityFilter.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
            Spacer()
            Button { state.undoLastBatch() } label: { Label("Undo Last Batch", systemImage: "arrow.uturn.backward.circle") }
                .buttonStyle(.bordered).tint(.orange).controlSize(.small).disabled(!state.canUndoLastBatch)
                .help("Undo the most recent batch of file moves or renames")
            Button { state.clearActivity() } label: { Label("Clear", systemImage: "trash") }
                .buttonStyle(.bordered).controlSize(.small).disabled(state.activityLog.isEmpty)
        }
        .padding(.horizontal, 14).padding(.vertical, 10).background(.bar)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            if !searchText.isEmpty || filter != .all {
                Image(systemName: "line.3.horizontal.decrease.circle").font(.system(size: 40)).foregroundStyle(.tertiary)
                Text("No matching activity").font(.title3.weight(.medium))
                Text("Try clearing your search query or switching back to All events.").foregroundStyle(.secondary)
                Button("Reset Filters") { searchText = ""; filter = .all }.buttonStyle(.bordered)
            } else {
                Image(systemName: state.previewMode ? "eye.circle" : "clock.arrow.circlepath").font(.system(size: 44))
                    .foregroundStyle(state.previewMode ? Color.indigo.opacity(0.6) : Color.secondary.opacity(0.45))
                Text(state.isRunning ? "Waiting for file events…" : "Doumi is currently paused").font(.title3.weight(.medium))
                Text(state.isRunning ? "File moves, renames, tags, and previews appear here with 1-click Reveal and Undo."
                                     : "Start watching or run your rules now to see live file activity.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
                HStack(spacing: 10) {
                    if !state.isRunning { Button("Start Watching") { state.startWatching() }.buttonStyle(.borderedProminent) }
                    if !state.config.watch.isEmpty { Button("Run Rules Now") { state.runNow() }.buttonStyle(.bordered) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(40)
    }
}

private struct ActivityRow: View {
    let entry: ActivityItem; let onReveal: (URL) -> Void; let onUndo: () -> Void
    @State private var isHovered = false

    private var revealURL: URL? {
        (entry.dryRun || entry.undone) ? (entry.sourceURL ?? entry.destinationURL) : (entry.destinationURL ?? entry.sourceURL)
    }
    private var iconColor: Color {
        if !entry.succeeded { return .red }; if entry.undone { return .secondary }; if entry.dryRun { return .indigo }
        return entry.actionType.map(RulePresentation.actionColor) ?? .secondary
    }
    private var rowBg: Color {
        if !entry.succeeded { return Color.red.opacity(0.06) }
        if entry.dryRun { return Color.indigo.opacity(isHovered ? 0.08 : 0.04) }
        return Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 1 : 0.65)
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(iconColor.opacity(0.14)).frame(width: 32, height: 32)
                Image(systemName: entry.actionIcon).font(.system(size: 13, weight: .semibold)).foregroundStyle(iconColor)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if !entry.ruleName.isEmpty {
                        Text(entry.ruleName).font(.system(size: 11, weight: .semibold)).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color(nsColor: .quaternaryLabelColor).opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                    }
                    if !entry.watcherName.isEmpty {
                        Label(RulePresentation.shortPath(entry.watcherName), systemImage: "folder")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if entry.dryRun { pill("Preview", .indigo) }
                    if entry.undone { pill("Undone", .secondary) }
                    if !entry.succeeded { pill("Error", .red) }
                    Spacer(minLength: 6)
                    Text(RulePresentation.relativeTime(entry.timestamp)).font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                }
                if let dest = entry.destinationURL {
                    HStack(spacing: 5) {
                        if let src = entry.sourceURL {
                            Text(src.lastPathComponent).font(.system(size: 12, weight: .medium))
                                .foregroundStyle(entry.undone ? .secondary : .primary).strikethrough(entry.undone).lineLimit(1)
                        }
                        Image(systemName: "arrow.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                        Text(RulePresentation.shortPath(dest.path)).font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(entry.undone ? .tertiary : .secondary).strikethrough(entry.undone).lineLimit(1).truncationMode(.middle)
                    }
                } else {
                    Text(cleanMessage(entry.message)).font(.system(size: 12))
                        .foregroundStyle(entry.undone ? Color.secondary : (!entry.succeeded ? Color.red : Color.primary))
                        .strikethrough(entry.undone).lineLimit(2)
                }
            }
            HStack(spacing: 6) {
                if let url = revealURL {
                    Button { onReveal(url) } label: { Image(systemName: "folder").font(.system(size: 12)) }
                        .buttonStyle(.bordered).controlSize(.small).help("Reveal in Finder").opacity(isHovered ? 1 : 0.7)
                }
                if entry.canUndo && !entry.undone {
                    Button(action: onUndo) { Label("Undo", systemImage: "arrow.uturn.backward").font(.system(size: 11, weight: .medium)) }
                        .buttonStyle(.bordered).tint(.orange).controlSize(.small).help("Move file back to original location")
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(rowBg, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(
            isHovered ? Color.accentColor.opacity(0.28) : (!entry.succeeded ? Color.red.opacity(0.25) : Color(nsColor: .separatorColor).opacity(0.45)),
            lineWidth: 0.75
        ))
        .opacity(entry.undone ? 0.68 : 1).onHover { isHovered = $0 }.animation(.easeInOut(duration: 0.12), value: isHovered)
    }

    private func pill(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 9, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2).background(color.opacity(0.14), in: Capsule())
    }
    private func cleanMessage(_ msg: String) -> String {
        msg.firstMatch(of: /^\[\d{2}:\d{2}:\d{2}\]\s+/).map { String(msg[$0.range.upperBound...]) } ?? msg
    }
}
