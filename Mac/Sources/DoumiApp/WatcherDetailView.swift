import Foundation
import SwiftUI
import AppKit
import DoumiCore

struct WatcherDetailView: View {
    let watcher: WatcherConfig
    let ruleSearch: String
    @Environment(AppState.self) private var state
    @State private var expandedRules: Set<UUID> = []
    @State private var showDisabled = true
    @State private var showRuleEditor = false
    @State private var editingRule: RuleConfig? = nil
    @Environment(\.openWindow) private var openWindow

    private var expandedPath: String {
        (watcher.path as NSString).expandingTildeInPath
    }

    private var displayPath: String {
        watcher.path.replacingOccurrences(
            of: FileManager.default.homeDirectoryForCurrentUser.path,
            with: "~"
        )
    }

    private var indexedFilteredRules: [(index: Int, rule: RuleConfig)] {
        watcher.rules.enumerated().compactMap { index, rule in
            let matchesSearch = ruleSearch.isEmpty ||
                (rule.name ?? "").localizedCaseInsensitiveContains(ruleSearch) ||
                rule.conditions.contains { c in conditionSearchText(c).localizedCaseInsensitiveContains(ruleSearch) } ||
                rule.actions.contains { a in actionSearchText(a).localizedCaseInsensitiveContains(ruleSearch) }
            let matchesFilter = showDisabled || rule.enabled
            return (matchesSearch && matchesFilter) ? (index, rule) : nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            folderInfoBar
            if indexedFilteredRules.isEmpty {
                emptyState
            } else {
                ruleList
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Button {
                        state.toggleFolderEnabled(watcher.id)
                    } label: {
                        Label(
                            watcher.enabled ? "Pause Folder" : "Resume Folder",
                            systemImage: watcher.enabled ? "pause.circle" : "play.circle"
                        )
                    }

                    Button {
                        state.toggleFolderRecursive(watcher.id)
                    } label: {
                        Label(
                            watcher.recursive ? "Disable Recursive" : "Enable Recursive",
                            systemImage: "arrow.triangle.branch"
                        )
                    }

                    Divider()

                    Button {
                        state.revealInFinder(URL(filePath: expandedPath))
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }

                    Button {
                        openWindow(id: "watcher-detail", value: watcher.id.uuidString)
                    } label: {
                        Label("Detach to Window", systemImage: "arrow.up.left.and.arrow.down.right")
                    }

                    Divider()

                    Button(role: .destructive) {
                        state.removeFolder(watcher.id)
                    } label: {
                        Label("Remove Folder", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuIndicator(.hidden)
                .help("Folder options")
            }
        }
        .navigationTitle(watcher.name ?? displayPath)
        .navigationSubtitle(displayPath)
        .sheet(isPresented: $showRuleEditor) {
            RuleEditorView(initialFolderPath: watcher.path) { folderPath, rule in
                state.addRule(rule, toFolderPath: folderPath)
            }
            .environment(state)
        }
        .sheet(item: $editingRule) { rule in
            RuleEditorView(initialFolderPath: watcher.path, editingRule: rule) { _, updated in
                state.updateRule(updated, inWatcher: watcher.id)
            }
            .environment(state)
        }
    }

    // MARK: - Folder info bar

    private var folderInfoBar: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: watcher.enabled ? "folder.fill" : "folder")
                    .font(.system(size: 28))
                    .foregroundStyle(watcher.enabled ? AnyShapeStyle(Color.blue.gradient) : AnyShapeStyle(Color.secondary))
                Circle()
                    .fill(watcher.enabled ? Color.green : Color.gray)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(displayPath)
                    .font(.headline)
                    .monospaced()
                    .lineLimit(1)

                HStack(spacing: 8) {
                    statusTogglePill
                    recursiveTogglePill
                    metaBadge(
                        "\(watcher.rules.filter(\.enabled).count)/\(watcher.rules.count) rules",
                        icon: "checklist",
                        color: .secondary
                    )
                }
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    state.revealInFinder(URL(filePath: expandedPath))
                } label: {
                    Image(systemName: "folder.badge.magnifyingglass")
                        .imageScale(.medium)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Reveal in Finder")

                Button {
                    showRuleEditor = true
                } label: {
                    Label("New Rule", systemImage: "plus.square.on.square")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Create a new rule for this folder")

                Button {
                    state.runNow(watcher: watcher)
                } label: {
                    Label(state.previewMode ? "Preview Run" : "Run Now", systemImage: state.previewMode ? "eye.fill" : "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(state.previewMode ? .indigo : .blue)
                .controlSize(.small)
                .help(state.previewMode
                    ? "Preview what rules would do on existing files"
                    : "Apply rules to all existing files right now")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var statusTogglePill: some View {
        Button {
            state.toggleFolderEnabled(watcher.id)
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(watcher.enabled ? Color.green : Color.gray)
                    .frame(width: 6, height: 6)
                Text(watcher.enabled ? "Active" : "Paused")
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(watcher.enabled ? .green : .secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                (watcher.enabled ? Color.green : Color.gray).opacity(0.12),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help(watcher.enabled ? "Click to pause this folder" : "Click to resume this folder")
    }

    private var recursiveTogglePill: some View {
        Button {
            state.toggleFolderRecursive(watcher.id)
        } label: {
            Label(
                watcher.recursive ? "Recursive" : "Top-level",
                systemImage: "arrow.triangle.branch"
            )
            .font(.caption2)
            .fontWeight(.medium)
            .foregroundStyle(watcher.recursive ? .blue : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                (watcher.recursive ? Color.blue : Color.gray).opacity(watcher.recursive ? 0.12 : 0.08),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help(watcher.recursive ? "Watching subfolders too — click for top-level only" : "Watching top-level only — click to include subfolders")
    }

    private func metaBadge(_ text: String, icon: String, color: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.caption2)
            .foregroundStyle(color)
    }

    // MARK: - Rule list

    private var ruleList: some View {
        VStack(spacing: 0) {
            ruleListControls
            Divider()
            ScrollView {
                LazyVStack(spacing: 7) {
                    ForEach(indexedFilteredRules, id: \.rule.id) { item in
                        let isFirst = item.index == 0
                        let isLast = item.index == watcher.rules.count - 1
                        let canReorder = ruleSearch.isEmpty

                        RuleCard(
                            rule: item.rule,
                            orderNumber: item.index + 1,
                            isExpanded: expandedRules.contains(item.rule.id),
                            canMoveUp: canReorder && !isFirst,
                            canMoveDown: canReorder && !isLast,
                            onToggle: { toggleExpand(item.rule.id) },
                            onEnabledToggle: { state.toggleRule(item.rule.id, inWatcher: watcher.id) },
                            onEdit: { editingRule = item.rule },
                            onDuplicate: { state.duplicateRule(item.rule.id, inWatcher: watcher.id) },
                            onMoveUp: { state.moveRule(item.rule.id, inWatcher: watcher.id, direction: -1) },
                            onMoveDown: { state.moveRule(item.rule.id, inWatcher: watcher.id, direction: 1) },
                            onDelete: { state.deleteRule(item.rule.id, inWatcher: watcher.id) }
                        )
                        .contextMenu {
                            ruleContextMenu(
                                rule: item.rule,
                                canMoveUp: canReorder && !isFirst,
                                canMoveDown: canReorder && !isLast
                            )
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
    }

    private var ruleListControls: some View {
        HStack(spacing: 8) {
            Text("\(indexedFilteredRules.count) rule\(indexedFilteredRules.count == 1 ? "" : "s") · evaluated top to bottom")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Toggle(isOn: $showDisabled) {
                Label("Show Disabled", systemImage: "eye.slash")
                    .font(.caption)
            }
            .toggleStyle(.button)
            .controlSize(.mini)
            .buttonStyle(.bordered)
            .help("Show or hide disabled rules")

            Button {
                expandedRules.removeAll()
            } label: {
                Image(systemName: "chevron.up.2")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .help("Collapse all rules")

            Button {
                expandedRules = Set(indexedFilteredRules.map(\.rule.id))
            } label: {
                Image(systemName: "chevron.down.2")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .help("Expand all rules")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
    }

    @ViewBuilder
    private func ruleContextMenu(rule: RuleConfig, canMoveUp: Bool, canMoveDown: Bool) -> some View {
        Button {
            editingRule = rule
        } label: {
            Label("Edit Rule…", systemImage: "pencil")
        }

        Button {
            state.duplicateRule(rule.id, inWatcher: watcher.id)
        } label: {
            Label("Duplicate Rule", systemImage: "plus.square.on.square")
        }

        Divider()

        Button {
            state.moveRule(rule.id, inWatcher: watcher.id, direction: -1)
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
        .disabled(!canMoveUp)

        Button {
            state.moveRule(rule.id, inWatcher: watcher.id, direction: 1)
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        .disabled(!canMoveDown)

        Divider()

        Button {
            state.toggleRule(rule.id, inWatcher: watcher.id)
        } label: {
            Label(
                rule.enabled ? "Disable Rule" : "Enable Rule",
                systemImage: rule.enabled ? "pause.circle" : "checkmark.circle"
            )
        }

        Button {
            withAnimation { toggleExpand(rule.id) }
        } label: {
            Label(
                expandedRules.contains(rule.id) ? "Collapse Details" : "Expand Details",
                systemImage: expandedRules.contains(rule.id) ? "chevron.up.circle" : "chevron.down.circle"
            )
        }

        Divider()

        Button(role: .destructive) {
            state.deleteRule(rule.id, inWatcher: watcher.id)
        } label: {
            Label("Delete Rule", systemImage: "trash")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            if ruleSearch.isEmpty {
                Image(systemName: "text.badge.plus")
                    .font(.system(size: 44))
                    .foregroundStyle(.tertiary)
                Text("No rules in this folder yet")
                    .font(.title3)
                    .fontWeight(.medium)
                Text("Create a custom rule or install a preset pack from the sidebar to start automating \(displayPath).")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
                HStack(spacing: 10) {
                    Button {
                        showRuleEditor = true
                    } label: {
                        Label("New Rule", systemImage: "plus.square.on.square")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)

                    Button("Open Config") {
                        state.openConfigInEditor()
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 36))
                    .foregroundStyle(.tertiary)
                Text("No rules match \"\(ruleSearch)\"")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private func toggleExpand(_ id: UUID) {
        if expandedRules.contains(id) { expandedRules.remove(id) }
        else { expandedRules.insert(id) }
    }

    private func conditionSearchText(_ c: Condition) -> String {
        var parts: [String] = [c.type.rawValue]
        for s in [c.glob, c.notGlob, c.regex, c.equals, c.not, c.contains, c.startsWith, c.endsWith, c.run, c.olderThan, c.newerThan] {
            if let s { parts.append(s) }
        }
        if let list = c.oneOf { parts.append(contentsOf: list) }
        if let list = c.notOneOf { parts.append(contentsOf: list) }
        return parts.joined(separator: " ")
    }

    private func actionSearchText(_ a: Action) -> String {
        var parts: [String] = [a.type.rawValue]
        for s in [a.to, a.command, a.message, a.title, a.with] {
            if let s { parts.append(s) }
        }
        if let tags = a.tags { parts.append(contentsOf: tags) }
        return parts.joined(separator: " ")
    }
}

// MARK: - Rule Card

struct RuleCard: View {
    let rule: RuleConfig
    let orderNumber: Int
    let isExpanded: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onToggle: () -> Void
    let onEnabledToggle: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    private var continuesMatching: Bool {
        !rule.stop || rule.actions.contains(where: { $0.type == .continueMatching })
    }

    var body: some View {
        VStack(spacing: 0) {
            cardHeader
            if isExpanded {
                Divider().padding(.horizontal, 10)
                cardBody
            }
        }
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    isHovered
                        ? Color.accentColor.opacity(0.32)
                        : Color(nsColor: .separatorColor).opacity(0.55),
                    lineWidth: 0.75
                )
        )
        .opacity(rule.enabled ? 1 : 0.58)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.14), value: isHovered)
    }

    private var cardBackground: Color {
        isHovered
            ? Color(nsColor: .controlBackgroundColor)
            : Color(nsColor: .controlBackgroundColor).opacity(0.7)
    }

    private var cardHeader: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                HStack(spacing: 9) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.tertiary)
                        .frame(width: 10)

                    RoundedRectangle(cornerRadius: 2)
                        .fill(ruleAccentColor.opacity(0.85))
                        .frame(width: 3, height: 22)

                    Text("#\(orderNumber)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .frame(minWidth: 18, alignment: .trailing)

                    Text(rule.name ?? "Unnamed Rule")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(rule.enabled ? .primary : .secondary)
                        .lineLimit(1)

                    if continuesMatching {
                        Text("Continues")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.cyan)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.cyan.opacity(0.12), in: Capsule())
                    }

                    Spacer(minLength: 8)

                    summaryChips
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Quick CRUD action buttons
            HStack(spacing: 4) {
                if isHovered {
                    Button(action: onMoveUp) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canMoveUp)
                    .help("Move rule up")

                    Button(action: onMoveDown) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canMoveDown)
                    .help("Move rule down")

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 22, height: 20)
                    }
                    .buttonStyle(.borderless)
                    .help("Edit rule")
                }

                Menu {
                    Button(action: onEdit) {
                        Label("Edit Rule…", systemImage: "pencil")
                    }
                    Button(action: onDuplicate) {
                        Label("Duplicate Rule", systemImage: "plus.square.on.square")
                    }
                    Divider()
                    Button(action: onMoveUp) {
                        Label("Move Up", systemImage: "arrow.up")
                    }
                    .disabled(!canMoveUp)
                    Button(action: onMoveDown) {
                        Label("Move Down", systemImage: "arrow.down")
                    }
                    .disabled(!canMoveDown)
                    Divider()
                    Button(action: onEnabledToggle) {
                        Label(
                            rule.enabled ? "Disable Rule" : "Enable Rule",
                            systemImage: rule.enabled ? "pause.circle" : "checkmark.circle"
                        )
                    }
                    Divider()
                    Button(role: .destructive, action: onDelete) {
                        Label("Delete Rule", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 20)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More rule actions")

                Button(action: onEnabledToggle) {
                    Image(systemName: rule.enabled ? "power.circle.fill" : "power.circle")
                        .font(.system(size: 15))
                        .foregroundStyle(rule.enabled ? Color.green : Color.gray.opacity(0.5))
                }
                .buttonStyle(.plain)
                .help(rule.enabled ? "Click to disable rule" : "Click to enable rule")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var ruleAccentColor: Color {
        guard let first = rule.actions.first else { return .gray }
        return actionColor(first.type)
    }

    private func actionColor(_ type: ActionType) -> Color {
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

    private var summaryChips: some View {
        HStack(spacing: 6) {
            chipLabel(
                icon: "questionmark.circle.fill",
                text: "\(rule.conditions.count)",
                color: .blue
            )
            Image(systemName: "arrow.right")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
            chipLabel(
                icon: primaryActionIcon,
                text: primaryActionLabel,
                color: ruleAccentColor
            )
            if rule.actions.count > 1 {
                Text("+\(rule.actions.count - 1)")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(.quinary, in: Capsule())
            }
        }
    }

    private var primaryActionIcon: String {
        guard let first = rule.actions.first else { return "questionmark.circle.fill" }
        return actionIcon(first.type)
    }

    private func actionIcon(_ type: ActionType) -> String {
        switch type {
        case .move:              return "arrow.right.circle.fill"
        case .fileCopy:          return "doc.on.doc.fill"
        case .rename:            return "pencil.circle.fill"
        case .trash:             return "trash.circle.fill"
        case .delete:            return "xmark.circle.fill"
        case .run, .runJavaScript, .runAutomator: return "terminal.fill"
        case .notify:            return "bell.fill"
        case .log:               return "doc.text.fill"
        case .openWith:          return "arrow.up.forward.app.fill"
        case .addTags:           return "tag.fill"
        case .removeTags:        return "tag.slash.fill"
        case .setColorLabel:     return "paintpalette.fill"
        case .addComment:        return "text.bubble.fill"
        case .toggleExtension:   return "eye.slash.fill"
        case .toggleLock:        return "lock.fill"
        case .makeAlias:         return "link.badge.plus"
        case .showInFinder:      return "magnifyingglass.circle.fill"
        case .archive:           return "archivebox.fill"
        case .unarchive:         return "archivebox"
        case .importMusic:       return "music.note"
        case .importPhotos:      return "photo.fill"
        case .importTV:          return "tv.fill"
        case .continueMatching:  return "arrow.down.circle.fill"
        }
    }

    private var primaryActionLabel: String {
        guard let a = rule.actions.first else { return "No Action" }
        switch a.type {
        case .move:              return a.to.map { shortPath($0) } ?? "Move"
        case .fileCopy:          return a.to.map { shortPath($0) } ?? "Copy"
        case .rename:            return a.to ?? "Rename"
        case .trash:             return "Trash"
        case .delete:            return "Delete"
        case .run:               return "Script"
        case .runJavaScript:     return "JavaScript"
        case .runAutomator:      return "Automator"
        case .notify:            return "Notify"
        case .log:               return "Log"
        case .openWith:          return a.with ?? "Open"
        case .addTags:           return a.tags.map { "Tag: \($0.joined(separator: ", "))" } ?? "Add Tags"
        case .removeTags:        return "Remove Tags"
        case .setColorLabel:     return "Label: \(colorLabelName(a.colorLabel))"
        case .addComment:        return "Comment"
        case .toggleExtension:   return "Ext Toggle"
        case .toggleLock:        return "Lock Toggle"
        case .makeAlias:         return a.to.map { "Alias → \(shortPath($0))" } ?? "Make Alias"
        case .showInFinder:      return "Show in Finder"
        case .archive:           return "Archive"
        case .unarchive:         return "Unarchive"
        case .importMusic:       return "→ Music"
        case .importPhotos:      return "→ Photos"
        case .importTV:          return "→ TV"
        case .continueMatching:  return "Continue"
        }
    }

    private func chipLabel(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundStyle(color)
            Text(text)
                .font(.caption2)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    // MARK: - Expanded body

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 20) {
                if !rule.conditions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        rowSectionHeader(
                            "IF \(rule.match == .all ? "ALL" : rule.match == .any ? "ANY" : "NONE")",
                            icon: "questionmark.circle.fill",
                            color: .blue
                        )
                        ForEach(Array(rule.conditions.enumerated()), id: \.offset) { _, c in
                            conditionRow(c)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !rule.conditions.isEmpty && !rule.actions.isEmpty {
                    Image(systemName: "arrow.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 20)
                }

                if !rule.actions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        rowSectionHeader("THEN", icon: "bolt.fill", color: ruleAccentColor)
                        ForEach(Array(rule.actions.enumerated()), id: \.offset) { _, a in
                            actionRow(a)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Divider().opacity(0.6)

            HStack(spacing: 8) {
                Label(
                    continuesMatching ? "Continues matching subsequent rules" : "Stops after matching",
                    systemImage: continuesMatching ? "arrow.down.circle" : "hand.raised"
                )
                .font(.caption2)
                .foregroundStyle(.tertiary)

                Spacer()

                Button {
                    onDuplicate()
                } label: {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    onEdit()
                } label: {
                    Label("Edit Rule", systemImage: "pencil")
                        .font(.caption)
                }
                .buttonStyle(.borderedProminent)
                .tint(.accentColor)
                .controlSize(.mini)
            }
        }
        .padding(12)
    }

    private func rowSectionHeader(_ text: String, icon: String, color: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .textCase(.uppercase)
    }

    private func conditionRow(_ c: Condition) -> some View {
        HStack(spacing: 5) {
            Image(systemName: conditionIcon(c.type))
                .font(.system(size: 11))
                .foregroundStyle(.blue)
                .frame(width: 14)
            Text(conditionDescription(c))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private func actionRow(_ a: Action) -> some View {
        HStack(spacing: 5) {
            Image(systemName: actionIcon(a.type))
                .font(.system(size: 11))
                .foregroundStyle(actionColor(a.type))
                .frame(width: 14)
            Text(actionDescription(a))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    // MARK: - Helpers

    private func shortPath(_ p: String) -> String {
        let s = p.replacingOccurrences(
            of: FileManager.default.homeDirectoryForCurrentUser.path,
            with: "~"
        )
        let parts = s.split(separator: "/")
        return parts.last.map(String.init) ?? s
    }

    private func colorLabelName(_ index: Int?) -> String {
        switch index {
        case 1: return "Gray"
        case 2: return "Green"
        case 3: return "Purple"
        case 4: return "Blue"
        case 5: return "Yellow"
        case 6: return "Red"
        case 7: return "Orange"
        default: return "None"
        }
    }

    private func conditionIcon(_ t: ConditionType) -> String {
        switch t {
        case .name, .fullName:        return "textformat.characters"
        case .ext:                    return "doc.badge.ellipsis"
        case .size:                   return "scalemass"
        case .age, .currentTime:      return "clock"
        case .kind:                   return "folder"
        case .script, .passesAppleScript, .passesJavaScript: return "terminal"
        case .tags:                   return "tag"
        case .colorLabel:             return "paintpalette"
        case .comment:                return "text.bubble"
        case .locked:                 return "lock"
        case .contents:               return "doc.text.magnifyingglass"
        case .sourceURL:              return "link"
        case .subfolderDepth:         return "arrow.down.right"
        case .subItemCount:           return "number.square"
        case .anyFile:                return "asterisk"
        }
    }

    private func conditionDescription(_ c: Condition) -> String {
        switch c.type {
        case .name, .fullName:
            let label = c.type == .fullName ? "full name" : "name"
            if let g = c.glob       { return "\(label) matches \"\(g)\"" }
            if let g = c.notGlob    { return "\(label) does not match \"\(g)\"" }
            if let r = c.regex      { return "\(label) ~ /\(r)/" }
            if let e = c.equals     { return "\(label) is \"\(e)\"" }
            if let n = c.not        { return "\(label) is not \"\(n)\"" }
            if let s = c.startsWith { return "\(label) starts with \"\(s)\"" }
            if let s = c.endsWith   { return "\(label) ends with \"\(s)\"" }
            if let s = c.contains   { return "\(label) contains \"\(s)\"" }
            if let l = c.oneOf      { return "\(label) in [\(l.joined(separator: ", "))]" }
            if let l = c.notOneOf   { return "\(label) not in [\(l.joined(separator: ", "))]" }
            if c.isBlank == true    { return "\(label) is blank" }
            if c.isBlank == false   { return "\(label) is not blank" }
            return "\(label) condition"
        case .ext:
            if let e = c.equals     { return "extension is .\(e)" }
            if let l = c.oneOf      { return "extension in [\(l.joined(separator: ", "))]" }
            if let n = c.not        { return "extension ≠ .\(n)" }
            if let l = c.notOneOf   { return "extension not in [\(l.joined(separator: ", "))]" }
            return "extension condition"
        case .size:
            let sizeParts = [
                c.gt.map { "> \($0)" }, c.lt.map { "< \($0)" },
                c.gte.map { "≥ \($0)" }, c.lte.map { "≤ \($0)" },
            ].compactMap { $0 }
            return sizeParts.isEmpty ? "size condition" : "size " + sizeParts.joined(separator: " & ")
        case .age:
            let basisStr: String = {
                switch c.basis ?? .modified {
                case .modified:   return "modified"
                case .created:    return "created"
                case .added:      return "added"
                case .lastOpened: return "last opened"
                }
            }()
            let parts = [
                c.olderThan.map { "older than \($0)" },
                c.newerThan.map { "within last \($0)" },
                c.beforeDate.map { "before \($0)" },
                c.afterDate.map { "after \($0)" },
            ].compactMap { $0 }
            return parts.isEmpty ? "\(basisStr) date condition" : "\(basisStr): " + parts.joined(separator: ", ")
        case .kind:
            if let notK = c.not { return "is not a \(notK)" }
            if let k = c.equals { return "is a \(k)" }
            if let l = c.oneOf  { return "kind in [\(l.joined(separator: ", "))]" }
            return "kind condition"
        case .script, .passesAppleScript, .passesJavaScript:
            return "script: \(c.run ?? "")"
        case .tags:
            if let l = c.oneOf { return "has tags: \(l.joined(separator: ", "))" }
            if let e = c.equals { return "has tag: \(e)" }
            return "tags condition"
        case .colorLabel:
            let negated = c.not != nil && c.not?.lowercased() != "false"
            let name = colorLabelName(c.colorLabelValue)
            return negated ? "color label is not \(name)" : "color label is \(name)"
        case .comment:
            if let s = c.contains { return "comment contains \"\(s)\"" }
            if c.isBlank == true  { return "comment is blank" }
            return "comment condition"
        case .locked:
            return c.locked == true ? "is locked" : "is not locked"
        case .contents:
            if let s = c.contains { return "contents contain \"\(s)\"" }
            if let r = c.regex    { return "contents ~ /\(r)/" }
            return "contents condition"
        case .sourceURL:
            if let s = c.contains { return "source URL contains \"\(s)\"" }
            if let s = c.startsWith { return "source URL starts with \"\(s)\"" }
            return "source URL condition"
        case .subfolderDepth:
            if let d = c.depth  { return "subfolder depth = \(d)" }
            if let v = c.gt     { return "subfolder depth > \(v)" }
            if let v = c.lt     { return "subfolder depth < \(v)" }
            if let v = c.gte    { return "subfolder depth ≥ \(v)" }
            if let v = c.lte    { return "subfolder depth ≤ \(v)" }
            return "subfolder depth condition"
        case .subItemCount:
            if let n = c.fileCount { return "item count = \(n)" }
            if let v = c.gt        { return "item count > \(v)" }
            if let v = c.lt        { return "item count < \(v)" }
            if let v = c.gte       { return "item count ≥ \(v)" }
            if let v = c.lte       { return "item count ≤ \(v)" }
            return "item count condition"
        case .anyFile:
            return "any file"
        case .currentTime:
            if let t = c.atTime     { return "current time is \(t)" }
            if let t = c.beforeTime { return "current time before \(t)" }
            if let t = c.afterTime  { return "current time after \(t)" }
            return "current time condition"
        }
    }

    private func actionDescription(_ a: Action) -> String {
        switch a.type {
        case .move:             return "Move → \(a.to ?? "(no destination)")"
        case .fileCopy:         return "Copy → \(a.to ?? "(no destination)")"
        case .rename:           return "Rename → \"\(a.to ?? "(no template)")\""
        case .trash:            return "Move to Trash"
        case .delete:           return "Delete permanently"
        case .run:              return "Run: \(a.command ?? "")"
        case .runJavaScript:    return "Run JavaScript"
        case .runAutomator:     return "Run Automator: \(a.command ?? "")"
        case .notify:           return "Notify: \"\(a.message ?? "")\""
        case .log:              return "Log: \(a.message ?? "file path")"
        case .openWith:         return a.with.map { "Open with \($0)" } ?? "Open with default app"
        case .addTags:
            let list = a.tags?.joined(separator: ", ") ?? a.message ?? ""
            return "Add tags: \(list)"
        case .removeTags:
            let list = a.tags?.joined(separator: ", ") ?? a.message ?? ""
            return "Remove tags: \(list)"
        case .setColorLabel:    return "Set color label → \(colorLabelName(a.colorLabel))"
        case .addComment:       return "Add comment: \"\(a.message ?? "")\""
        case .toggleExtension:  return "Toggle extension visibility"
        case .toggleLock:       return "Toggle lock"
        case .makeAlias:        return "Make alias → \(a.to ?? "same folder")"
        case .showInFinder:     return "Show in Finder"
        case .archive:          return a.to.map { "Archive → \($0)" } ?? "Archive to zip"
        case .unarchive:        return a.to.map { "Unarchive → \($0)" } ?? "Unarchive"
        case .importMusic:      return "Import into Music"
        case .importPhotos:     return "Import into Photos"
        case .importTV:         return "Import into TV"
        case .continueMatching: return "Continue matching rules"
        }
    }
}
