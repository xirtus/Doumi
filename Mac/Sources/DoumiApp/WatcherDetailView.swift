import Foundation
import SwiftUI
import AppKit
import DoumiCore

// MARK: - Natural-Language Quick Rule Bar

struct QuickRuleBar: View {
    @Environment(AppState.self) private var state
    let defaultFolder: String
    @State private var text = ""

    private var parsed: ParsedQuickRule? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : QuickRuleParser.parse(text, defaultFolder: defaultFolder)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(parsed != nil ? Color.indigo : Color.secondary)
                TextField("Quick Rule: e.g. move pdfs containing invoice to Documents/Finance/{year}/ tag Finance", text: $text)
                    .textFieldStyle(.plain).font(.system(size: 12.5)).onSubmit { submit() }
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary).font(.caption) }.buttonStyle(.plain)
                }
                Button("Add") { submit() }.buttonStyle(.borderedProminent).tint(.indigo).controlSize(.small).disabled(parsed == nil)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(parsed != nil ? Color.indigo.opacity(0.55) : Color(nsColor: .separatorColor).opacity(0.6), lineWidth: parsed != nil ? 1 : 0.75))
            if let p = parsed {
                Text("→ \(p.summary)").font(.system(size: 11, weight: .medium)).foregroundStyle(.indigo).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 9).padding(.vertical, 3).background(Color.indigo.opacity(0.1), in: Capsule())
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8).background(.bar).overlay(alignment: .bottom) { Divider() }
    }

    private func submit() {
        guard parsed != nil, state.addQuickRule(text, defaultFolder: defaultFolder) else { return }
        text = ""
    }
}

// MARK: - Watcher Detail View

struct WatcherDetailView: View {
    let watcher: WatcherConfig
    let ruleSearch: String
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    @State private var expandedRules: Set<UUID> = []
    @State private var showDisabled = true
    @State private var showRuleEditor = false
    @State private var editingRule: RuleConfig? = nil
    @State private var isDropTargeted = false

    private var expandedPath: String { (watcher.path as NSString).expandingTildeInPath }
    private var displayPath: String { RulePresentation.shortPath(watcher.path) }

    private var indexedRules: [(index: Int, rule: RuleConfig)] {
        watcher.rules.enumerated().compactMap { idx, r in
            let match = ruleSearch.isEmpty ||
                (r.name ?? "").localizedCaseInsensitiveContains(ruleSearch) ||
                r.conditions.contains { RulePresentation.conditionSummary($0).localizedCaseInsensitiveContains(ruleSearch) } ||
                r.actions.contains { RulePresentation.actionSummary($0).localizedCaseInsensitiveContains(ruleSearch) }
            return (match && (showDisabled || r.enabled)) ? (idx, r) : nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            folderInfoBar
            QuickRuleBar(defaultFolder: watcher.path)
            if !state.lastDropPreviews.isEmpty { dropPreviewBanner }
            if indexedRules.isEmpty { emptyState } else { ruleList }
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 10).strokeBorder(Color.indigo, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(Color.indigo.opacity(0.06), in: RoundedRectangle(cornerRadius: 10)).padding(6).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            state.testDroppedFiles(urls); return true
        } isTargeted: { isDropTargeted = $0 }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Button { state.toggleFolderEnabled(watcher.id) } label: { Label(watcher.enabled ? "Pause Folder" : "Resume Folder", systemImage: watcher.enabled ? "pause.circle" : "play.circle") }
                    Button { state.toggleFolderRecursive(watcher.id) } label: { Label(watcher.recursive ? "Disable Recursive" : "Enable Recursive", systemImage: "arrow.triangle.branch") }
                    Divider()
                    Button { state.revealInFinder(URL(filePath: expandedPath)) } label: { Label("Reveal in Finder", systemImage: "folder") }
                    Button { openWindow(id: "watcher-detail", value: watcher.id.uuidString) } label: { Label("Detach to Window", systemImage: "arrow.up.left.and.arrow.down.right") }
                    Divider()
                    Button(role: .destructive) { state.removeFolder(watcher.id) } label: { Label("Remove Folder", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }.menuIndicator(.hidden).help("Folder options")
            }
        }
        .navigationTitle(watcher.name ?? displayPath).navigationSubtitle(displayPath)
        .sheet(isPresented: $showRuleEditor) {
            RuleEditorView(initialFolderPath: watcher.path) { state.addRule($1, toFolderPath: $0) }.environment(state)
        }
        .sheet(item: $editingRule) { rule in
            RuleEditorView(initialFolderPath: watcher.path, editingRule: rule) { _, u in state.updateRule(u, inWatcher: watcher.id) }.environment(state)
        }
    }

    private var folderInfoBar: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: watcher.enabled ? "folder.fill" : "folder").font(.system(size: 26))
                    .foregroundStyle(watcher.enabled ? AnyShapeStyle(Color.blue.gradient) : AnyShapeStyle(Color.secondary))
                Circle().fill(watcher.enabled ? Color.green : Color.gray).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(displayPath).font(.headline).monospaced().lineLimit(1)
                HStack(spacing: 8) {
                    togglePill(watcher.enabled ? "Active" : "Paused", dot: watcher.enabled ? .green : .gray, active: watcher.enabled, color: .green) { state.toggleFolderEnabled(watcher.id) }
                    togglePill(watcher.recursive ? "Recursive" : "Top-level", icon: "arrow.triangle.branch", active: watcher.recursive, color: .blue) { state.toggleFolderRecursive(watcher.id) }
                    Label("\(watcher.rules.filter(\.enabled).count)/\(watcher.rules.count) rules", systemImage: "checklist").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            HStack(spacing: 6) {
                Button { state.revealInFinder(URL(filePath: expandedPath)) } label: { Image(systemName: "folder.badge.magnifyingglass") }
                    .buttonStyle(.bordered).controlSize(.small).help("Reveal in Finder")
                Button { promptTestFile() } label: { Label("Test File…", systemImage: "doc.viewfinder") }
                    .buttonStyle(.bordered).controlSize(.small).help("Test which rule matches a file (or drag & drop here)")
                Button { showRuleEditor = true } label: { Label("New Rule", systemImage: "plus.square.on.square") }.buttonStyle(.bordered).controlSize(.small)
                Button { state.runNow(watcher: watcher) } label: {
                    Label(state.previewMode ? "Preview Run" : "Run Now", systemImage: state.previewMode ? "eye.fill" : "play.fill")
                }.buttonStyle(.borderedProminent).tint(state.previewMode ? .indigo : .blue).controlSize(.small)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 11).background(.bar).overlay(alignment: .bottom) { Divider() }
    }

    private func togglePill(_ title: String, icon: String? = nil, dot: Color? = nil, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let dot { Circle().fill(dot).frame(width: 6, height: 6) }
                if let icon { Image(systemName: icon).font(.caption2) }
                Text(title).font(.caption2.weight(.medium))
            }
            .foregroundStyle(active ? color : .secondary).padding(.horizontal, 8).padding(.vertical, 3)
            .background((active ? color : Color.gray).opacity(active ? 0.12 : 0.08), in: Capsule())
        }.buttonStyle(.plain)
    }

    private var dropPreviewBanner: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label("Rule Test Preview (\(state.lastDropPreviews.count))", systemImage: "doc.viewfinder").font(.caption.weight(.semibold)).foregroundStyle(.indigo)
                Spacer()
                Button("Organize Now") { state.organizeDroppedFiles(state.lastDropPreviews.map(\.sourceURL)) }
                    .buttonStyle(.borderedProminent).tint(.indigo).controlSize(.mini)
                Button { state.clearDropPreviews() } label: { Image(systemName: "xmark").font(.caption2) }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            ForEach(state.lastDropPreviews) { preview in
                HStack(spacing: 6) {
                    Text(preview.sourceURL.lastPathComponent).font(.caption.weight(.medium)).lineLimit(1)
                    Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(.tertiary)
                    Text(preview.ruleName).font(.caption2.weight(.semibold)).foregroundStyle(.indigo)
                    Text(preview.predictedDestination.map { RulePresentation.shortPath($0.path) } ?? preview.actionSummaries.first ?? "")
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8).background(Color.indigo.opacity(0.07)).overlay(alignment: .bottom) { Divider() }
    }

    private var ruleList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("\(indexedRules.count) rule\(indexedRules.count == 1 ? "" : "s") · top to bottom · drop files to test").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle(isOn: $showDisabled) { Label("Show Disabled", systemImage: "eye.slash").font(.caption) }.toggleStyle(.button).controlSize(.mini).buttonStyle(.bordered)
                Button { expandedRules.removeAll() } label: { Image(systemName: "chevron.up.2").font(.caption) }.buttonStyle(.bordered).controlSize(.mini).help("Collapse all")
                Button { expandedRules = Set(indexedRules.map(\.rule.id)) } label: { Image(systemName: "chevron.down.2").font(.caption) }.buttonStyle(.bordered).controlSize(.mini).help("Expand all")
            }.padding(.horizontal, 14).padding(.vertical, 7).background(.bar)
            Divider()
            ScrollView {
                LazyVStack(spacing: 7) {
                    ForEach(indexedRules, id: \.rule.id) { item in
                        let canUp = ruleSearch.isEmpty && item.index > 0, canDown = ruleSearch.isEmpty && item.index < watcher.rules.count - 1
                        RuleCard(
                            rule: item.rule, orderNumber: item.index + 1, isExpanded: expandedRules.contains(item.rule.id),
                            canMoveUp: canUp, canMoveDown: canDown,
                            onToggle: { if expandedRules.contains(item.rule.id) { expandedRules.remove(item.rule.id) } else { expandedRules.insert(item.rule.id) } },
                            onEnabledToggle: { state.toggleRule(item.rule.id, inWatcher: watcher.id) },
                            onEdit: { editingRule = item.rule },
                            onDuplicate: { state.duplicateRule(item.rule.id, inWatcher: watcher.id) },
                            onMoveUp: { state.moveRule(item.rule.id, inWatcher: watcher.id, direction: -1) },
                            onMoveDown: { state.moveRule(item.rule.id, inWatcher: watcher.id, direction: 1) },
                            onDelete: { state.deleteRule(item.rule.id, inWatcher: watcher.id) }
                        )
                        .contextMenu {
                            Button { editingRule = item.rule } label: { Label("Edit Rule…", systemImage: "pencil") }
                            Button { state.duplicateRule(item.rule.id, inWatcher: watcher.id) } label: { Label("Duplicate Rule", systemImage: "plus.square.on.square") }
                            Divider()
                            Button { state.moveRule(item.rule.id, inWatcher: watcher.id, direction: -1) } label: { Label("Move Up", systemImage: "arrow.up") }.disabled(!canUp)
                            Button { state.moveRule(item.rule.id, inWatcher: watcher.id, direction: 1) } label: { Label("Move Down", systemImage: "arrow.down") }.disabled(!canDown)
                            Divider()
                            Button { state.toggleRule(item.rule.id, inWatcher: watcher.id) } label: { Label(item.rule.enabled ? "Disable Rule" : "Enable Rule", systemImage: item.rule.enabled ? "pause.circle" : "checkmark.circle") }
                            Divider()
                            Button(role: .destructive) { state.deleteRule(item.rule.id, inWatcher: watcher.id) } label: { Label("Delete Rule", systemImage: "trash") }
                        }
                    }
                }.padding(.horizontal, 14).padding(.vertical, 10)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            if ruleSearch.isEmpty {
                Image(systemName: "text.badge.plus").font(.system(size: 42)).foregroundStyle(.tertiary)
                Text("No rules in this folder yet").font(.title3.weight(.medium))
                Text("Type a Quick Rule above, create a custom rule, or install a Preset Pack for \(displayPath).")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
                HStack(spacing: 10) {
                    Button { showRuleEditor = true } label: { Label("New Rule", systemImage: "plus.square.on.square") }.buttonStyle(.borderedProminent).tint(.indigo)
                    Button("Open Config") { state.openConfigInEditor() }.buttonStyle(.bordered)
                }
            } else {
                Image(systemName: "magnifyingglass").font(.system(size: 36)).foregroundStyle(.tertiary)
                Text("No rules match \"\(ruleSearch)\"").foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(40)
    }

    private func promptTestFile() {
        let p = NSOpenPanel(); p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = true
        p.directoryURL = URL(filePath: expandedPath); p.prompt = "Test"
        if p.runModal() == .OK, !p.urls.isEmpty { state.testDroppedFiles(p.urls) }
    }
}

// MARK: - Rule Card

struct RuleCard: View {
    let rule: RuleConfig; let orderNumber: Int; let isExpanded: Bool; let canMoveUp: Bool; let canMoveDown: Bool
    let onToggle: () -> Void; let onEnabledToggle: () -> Void; let onEdit: () -> Void
    let onDuplicate: () -> Void; let onMoveUp: () -> Void; let onMoveDown: () -> Void; let onDelete: () -> Void
    @State private var isHovered = false

    private var continues: Bool { !rule.stop || rule.actions.contains { $0.type == .continueMatching } }
    private var accent: Color { rule.actions.first.map { RulePresentation.actionColor($0.type) } ?? .gray }

    var body: some View {
        VStack(spacing: 0) {
            header
            if isExpanded { Divider().padding(.horizontal, 10); details }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 1 : 0.7), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isHovered ? Color.accentColor.opacity(0.32) : Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 0.75))
        .opacity(rule.enabled ? 1 : 0.58).onHover { isHovered = $0 }.animation(.easeInOut(duration: 0.14), value: isHovered)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                HStack(spacing: 9) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary).frame(width: 10)
                    RoundedRectangle(cornerRadius: 2).fill(accent.opacity(0.85)).frame(width: 3, height: 22)
                    Text("#\(orderNumber)").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.tertiary).frame(minWidth: 18, alignment: .trailing)
                    Text(rule.name ?? "Unnamed Rule").font(.system(size: 13, weight: .medium)).foregroundStyle(rule.enabled ? .primary : .secondary).lineLimit(1)
                    if continues {
                        Text("Continues").font(.system(size: 9, weight: .medium)).foregroundStyle(.cyan)
                            .padding(.horizontal, 5).padding(.vertical, 1.5).background(Color.cyan.opacity(0.12), in: Capsule())
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 6) {
                        chip("questionmark.circle.fill", "\(rule.conditions.count)", .blue)
                        Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(.tertiary)
                        chip(rule.actions.first.map { RulePresentation.actionIcon($0.type) } ?? "questionmark.circle.fill",
                             rule.actions.first.map(RulePresentation.actionLabel) ?? "No Action", accent)
                        if rule.actions.count > 1 {
                            Text("+\(rule.actions.count - 1)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                                .padding(.horizontal, 5).padding(.vertical, 1.5).background(.quinary, in: Capsule())
                        }
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)

            HStack(spacing: 4) {
                if isHovered {
                    Button(action: onMoveUp) { Image(systemName: "chevron.up").font(.system(size: 10, weight: .semibold)).frame(width: 20, height: 20) }.buttonStyle(.borderless).disabled(!canMoveUp)
                    Button(action: onMoveDown) { Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).frame(width: 20, height: 20) }.buttonStyle(.borderless).disabled(!canMoveDown)
                    Button(action: onEdit) { Image(systemName: "pencil").font(.system(size: 11, weight: .medium)).frame(width: 22, height: 20) }.buttonStyle(.borderless)
                }
                Menu {
                    Button(action: onEdit) { Label("Edit Rule…", systemImage: "pencil") }
                    Button(action: onDuplicate) { Label("Duplicate Rule", systemImage: "plus.square.on.square") }
                    Divider()
                    Button(action: onMoveUp) { Label("Move Up", systemImage: "arrow.up") }.disabled(!canMoveUp)
                    Button(action: onMoveDown) { Label("Move Down", systemImage: "arrow.down") }.disabled(!canMoveDown)
                    Divider()
                    Button(action: onEnabledToggle) { Label(rule.enabled ? "Disable Rule" : "Enable Rule", systemImage: rule.enabled ? "pause.circle" : "checkmark.circle") }
                    Divider()
                    Button(role: .destructive, action: onDelete) { Label("Delete Rule", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).frame(width: 22, height: 20) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Button(action: onEnabledToggle) {
                    Image(systemName: rule.enabled ? "power.circle.fill" : "power.circle").font(.system(size: 15)).foregroundStyle(rule.enabled ? Color.green : Color.gray.opacity(0.5))
                }.buttonStyle(.plain).help(rule.enabled ? "Disable rule" : "Enable rule")
            }
        }.padding(.horizontal, 12).padding(.vertical, 10)
    }

    private func chip(_ icon: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 10)).foregroundStyle(color)
            Text(text).font(.caption2.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 20) {
                if !rule.conditions.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("IF \(rule.match.rawValue.uppercased())", systemImage: "questionmark.circle.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(.blue)
                        ForEach(Array(rule.conditions.enumerated()), id: \.offset) { _, c in
                            HStack(spacing: 5) {
                                Image(systemName: RulePresentation.conditionIcon(c.type)).font(.system(size: 11)).foregroundStyle(.blue).frame(width: 14)
                                Text(RulePresentation.conditionSummary(c)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                if !rule.conditions.isEmpty && !rule.actions.isEmpty { Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary).padding(.top, 20) }
                if !rule.actions.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("THEN", systemImage: "bolt.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(accent)
                        ForEach(Array(rule.actions.enumerated()), id: \.offset) { _, a in
                            HStack(spacing: 5) {
                                Image(systemName: RulePresentation.actionIcon(a.type)).font(.system(size: 11)).foregroundStyle(RulePresentation.actionColor(a.type)).frame(width: 14)
                                Text(RulePresentation.actionSummary(a)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Divider().opacity(0.6)
            HStack(spacing: 8) {
                Label(continues ? "Continues matching subsequent rules" : "Stops after matching", systemImage: continues ? "arrow.down.circle" : "hand.raised")
                    .font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                Button(action: onDuplicate) { Label("Duplicate", systemImage: "plus.square.on.square").font(.caption) }.buttonStyle(.bordered).controlSize(.mini)
                Button(action: onEdit) { Label("Edit Rule", systemImage: "pencil").font(.caption) }.buttonStyle(.borderedProminent).controlSize(.mini)
            }
        }.padding(12)
    }
}
