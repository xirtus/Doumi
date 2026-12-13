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
        case all     = "All"
        case actions = "Moved & Actions"
        case preview = "Preview (Dry Run)"
        case errors  = "Errors"
    }

    private var filtered: [ActivityItem] {
        state.activityLog.filter { item in
            let matchesSearch: Bool
            if searchText.isEmpty {
                matchesSearch = true
            } else {
                matchesSearch =
                    item.message.localizedCaseInsensitiveContains(searchText) ||
                    item.ruleName.localizedCaseInsensitiveContains(searchText) ||
                    item.watcherName.localizedCaseInsensitiveContains(searchText) ||
                    (item.sourceURL?.lastPathComponent.localizedCaseInsensitiveContains(searchText) ?? false) ||
                    (item.destinationURL?.path.localizedCaseInsensitiveContains(searchText) ?? false)
            }

            let matchesFilter: Bool
            switch filter {
            case .all:
                matchesFilter = true
            case .actions:
                matchesFilter = item.actionType != nil && item.succeeded && !item.dryRun
            case .preview:
                matchesFilter = item.dryRun
            case .errors:
                matchesFilter = !item.succeeded
            }
            return matchesSearch && matchesFilter
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()
            if filtered.isEmpty {
                emptyState
            } else {
                activityList
            }
        }
        .navigationTitle("Activity")
        .navigationSubtitle(subtitleText)
    }

    private var subtitleText: String {
        if state.activityLog.isEmpty { return "No recent events" }
        let undoable = state.activityLog.filter { $0.canUndo && !$0.undone }.count
        if undoable > 0 {
            return "\(state.activityLog.count) event\(state.activityLog.count == 1 ? "" : "s") · \(undoable) undoable"
        }
        return "\(state.activityLog.count) event\(state.activityLog.count == 1 ? "" : "s")"
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("Filter by file, rule, or folder…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.body)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5)
            )
            .frame(minWidth: 180, maxWidth: 280)

            Picker("Filter", selection: $filter) {
                ForEach(ActivityFilter.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 420)

            Spacer()

            Button {
                state.clearActivity()
            } label: {
                Label("Clear", systemImage: "trash")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(state.activityLog.isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var activityList: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(filtered, id: \.id) { item in
                    ActivityRow(
                        entry: item,
                        onReveal: { url in state.revealInFinder(url) },
                        onUndo: { state.undoActivity(item) }
                    )
                }
            }
            .padding(14)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            if !searchText.isEmpty || filter != .all {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 42))
                    .foregroundStyle(.tertiary)
                Text("No matching activity")
                    .font(.title3)
                    .fontWeight(.medium)
                Text("Try clearing your search query or switching back to All events.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Button("Reset Filters") {
                    searchText = ""
                    filter = .all
                }
                .buttonStyle(.bordered)
            } else {
                Image(systemName: state.previewMode ? "eye.circle" : "clock.arrow.circlepath")
                    .font(.system(size: 46))
                    .foregroundStyle(state.previewMode ? Color.indigo.opacity(0.6) : Color.secondary.opacity(0.45))
                Text(state.isRunning ? "Waiting for file events…" : "Doumi is currently paused")
                    .font(.title3)
                    .fontWeight(.medium)
                Text(state.isRunning
                     ? "File moves, renames, tags, and previews will appear here with 1-click Finder reveal and Undo."
                     : "Start watching or run your rules now to see live file activity.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
                HStack(spacing: 10) {
                    if !state.isRunning {
                        Button("Start Watching") { state.startWatching() }
                            .buttonStyle(.borderedProminent)
                    }
                    if !state.config.watch.isEmpty {
                        Button("Run Rules Now") { state.runNow() }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

// MARK: - Activity Row

private struct ActivityRow: View {
    let entry: ActivityItem
    let onReveal: (URL) -> Void
    let onUndo: () -> Void

    @State private var isHovered = false

    private var revealURL: URL? {
        if entry.dryRun || entry.undone {
            return entry.sourceURL ?? entry.destinationURL
        }
        return entry.destinationURL ?? entry.sourceURL
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            // Semantic icon badge
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(iconColor.opacity(0.14))
                    .frame(width: 32, height: 32)
                Image(systemName: entry.actionIcon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(iconColor)
            }

            // Main info
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if !entry.ruleName.isEmpty {
                        Text(entry.ruleName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(nsColor: .quaternaryLabelColor).opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                    }

                    if !entry.watcherName.isEmpty {
                        Label(shortPath(entry.watcherName), systemImage: "folder")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if entry.dryRun {
                        statusPill("Preview", color: .indigo)
                    }
                    if entry.undone {
                        statusPill("Undone", color: .secondary)
                    }
                    if !entry.succeeded {
                        statusPill("Error", color: .red)
                    }

                    Spacer(minLength: 6)

                    Text(relativeTime(entry.timestamp))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                // Source → Destination or message
                if let dest = entry.destinationURL {
                    HStack(spacing: 5) {
                        if let src = entry.sourceURL {
                            Text(src.lastPathComponent)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(entry.undone ? .secondary : .primary)
                                .strikethrough(entry.undone)
                                .lineLimit(1)
                        }
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        Text(shortPath(dest.path))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(entry.undone ? .tertiary : .secondary)
                            .strikethrough(entry.undone)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                } else {
                    Text(cleanMessage(entry.message))
                        .font(.system(size: 12))
                        .foregroundStyle(entry.undone ? Color.secondary : (!entry.succeeded ? Color.red : Color.primary))
                        .strikethrough(entry.undone)
                        .lineLimit(2)
                }
            }

            // Action buttons (Reveal in Finder + Undo)
            HStack(spacing: 6) {
                if let url = revealURL {
                    Button {
                        onReveal(url)
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Reveal in Finder")
                    .opacity(isHovered ? 1 : 0.7)
                }

                if entry.canUndo && !entry.undone {
                    Button {
                        onUndo()
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                    .controlSize(.small)
                    .help("Move file back to its original location")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(rowBackground)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(
                    isHovered
                        ? Color.accentColor.opacity(0.28)
                        : (!entry.succeeded ? Color.red.opacity(0.25) : Color(nsColor: .separatorColor).opacity(0.45)),
                    lineWidth: 0.75
                )
        )
        .opacity(entry.undone ? 0.68 : 1)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.12), value: isHovered)
    }

    private func statusPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var iconColor: Color {
        if !entry.succeeded { return .red }
        if entry.undone { return .secondary }
        if entry.dryRun { return .indigo }
        guard let type = entry.actionType else { return .secondary }
        switch type {
        case .move, .rename:                                     return .blue
        case .fileCopy, .makeAlias:                              return .teal
        case .trash, .delete:                                    return .red
        case .run, .runJavaScript, .runAutomator:                return .orange
        case .notify:                                            return .purple
        case .log:                                               return .gray
        case .openWith, .showInFinder:                           return .green
        case .addTags, .removeTags, .setColorLabel, .addComment,
             .toggleExtension, .toggleLock, .archive, .unarchive: return .indigo
        case .importMusic, .importPhotos, .importTV:             return .pink
        case .continueMatching:                                  return .cyan
        }
    }

    private var rowBackground: Color {
        if !entry.succeeded { return Color.red.opacity(0.06) }
        if entry.dryRun { return Color.indigo.opacity(isHovered ? 0.08 : 0.04) }
        return isHovered
            ? Color(nsColor: .controlBackgroundColor)
            : Color(nsColor: .controlBackgroundColor).opacity(0.65)
    }

    private func shortPath(_ p: String) -> String {
        p.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
    }

    private func cleanMessage(_ msg: String) -> String {
        if let m = msg.firstMatch(of: /^\[\d{2}:\d{2}:\d{2}\]\s+/) {
            return String(msg[m.range.upperBound...])
        }
        return msg
    }

    private func relativeTime(_ date: Date) -> String {
        let diff = Date().timeIntervalSince(date)
        if diff < 10   { return "just now" }
        if diff < 60   { return "\(Int(diff))s ago" }
        if diff < 3600 { return "\(Int(diff / 60))m ago" }
        return date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
    }
}
