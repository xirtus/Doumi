import Foundation
import SwiftUI
import AppKit
import DoumiCore

// MARK: - Category Presentation Helpers

private extension PresetCategory {
    var displayName: String { rawValue }

    var icon: String {
        switch self {
        case .essentials: return "sparkles"
        case .finance:    return "banknote.fill"
        case .media:      return "photo.stack.fill"
        case .developer:  return "chevron.left.forwardslash.chevron.right"
        case .work:       return "briefcase.fill"
        case .cleanup:    return "trash.fill"
        case .renaming:   return "pencil.and.outline"
        }
    }

    var color: Color {
        switch self {
        case .essentials: return .indigo
        case .finance:    return .green
        case .media:      return .purple
        case .developer:  return .orange
        case .work:       return .blue
        case .cleanup:    return .red
        case .renaming:   return .teal
        }
    }
}

private func packAccentColor(_ name: String) -> Color {
    switch name.lowercased() {
    case "indigo": return .indigo
    case "blue":   return .blue
    case "green":  return .green
    case "mint":   return .mint
    case "teal":   return .teal
    case "cyan":   return .cyan
    case "purple": return .purple
    case "pink":   return .pink
    case "orange": return .orange
    case "red":    return .red
    case "yellow": return .yellow
    case "gray", "grey": return .gray
    default:       return .indigo
    }
}

private struct PresetSelection: Identifiable {
    let preset: RulePreset
    var id: String { preset.id }
}

// MARK: - Preset Studio View

struct RuleTemplatesView: View {
    @Environment(AppState.self) private var state
    @State private var mode: StudioMode = .packs
    @State private var selectedCategory: PresetCategory? = nil
    @State private var searchText = ""
    @State private var addingPreset: PresetSelection? = nil
    @State private var expandedPresets: Set<String> = []
    @State private var expandedPacks: Set<String> = []

    enum StudioMode: String, CaseIterable, Identifiable {
        var id: String { rawValue }
        case packs = "Preset Packs"
        case rules = "Individual Rules"
    }

    private var filteredPacks: [PresetPack] {
        let all = PresetLibrary.allPacks
        guard !searchText.isEmpty else { return all }
        let q = searchText.lowercased()
        return all.filter { pack in
            pack.name.lowercased().contains(q) ||
            pack.tagline.lowercased().contains(q) ||
            pack.description.lowercased().contains(q) ||
            pack.presets.contains { $0.name.lowercased().contains(q) }
        }
    }

    private var filteredPresets: [RulePreset] {
        let base: [RulePreset]
        if let cat = selectedCategory {
            base = PresetLibrary.presets(in: cat)
        } else {
            base = PresetLibrary.allPresets
        }
        guard !searchText.isEmpty else { return base }
        let q = searchText.lowercased()
        return base.filter { p in
            p.name.lowercased().contains(q) ||
            p.description.lowercased().contains(q) ||
            p.category.displayName.lowercased().contains(q) ||
            p.destinationPreview.lowercased().contains(q) ||
            p.suggestedPath.lowercased().contains(q)
        }
    }

    private let packColumns = [
        GridItem(.flexible(minimum: 280), spacing: 14, alignment: .top),
        GridItem(.flexible(minimum: 280), spacing: 14, alignment: .top),
    ]

    var body: some View {
        VStack(spacing: 0) {
            studioHeaderBar
            if mode == .rules {
                categoryFilterStrip
            }
            Divider()
            contentArea
        }
        .navigationTitle("Preset Packs & Library")
        .navigationSubtitle("\(PresetLibrary.allPacks.count) packs · \(PresetLibrary.allPresets.count) rules")
        .searchable(text: $searchText, prompt: "Search packs, rules, or folders…")
        .sheet(item: $addingPreset) { selection in
            AddPresetSheet(preset: selection.preset)
                .environment(state)
        }
    }

    // MARK: - Top Studio Header

    private var studioHeaderBar: some View {
        HStack(spacing: 12) {
            Picker("View", selection: $mode) {
                Text("Preset Packs (\(PresetLibrary.allPacks.count))").tag(StudioMode.packs)
                Text("Individual Rules (\(PresetLibrary.allPresets.count))").tag(StudioMode.rules)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 320)

            Spacer()

            let installedCount = PresetLibrary.allPresets.filter {
                PresetLibrary.isPresetInstalled($0, in: state.config)
            }.count
            if installedCount > 0 {
                Label("\(installedCount) installed", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.1), in: Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - Category Filter Strip

    private var categoryFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(nil, label: "All", icon: "square.grid.2x2.fill", color: .secondary)
                ForEach(PresetCategory.allCases) { cat in
                    categoryChip(cat, label: cat.displayName, icon: cat.icon, color: cat.color)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
        .background(.bar)
    }

    private func categoryChip(_ cat: PresetCategory?, label: String, icon: String, color: Color) -> some View {
        let selected = selectedCategory == cat
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                selectedCategory = cat
            }
        } label: {
            Label(label, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? .white : color)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selected ? color : color.opacity(0.11), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Content Area

    @ViewBuilder
    private var contentArea: some View {
        switch mode {
        case .packs:
            packsContent
        case .rules:
            rulesContent
        }
    }

    private var packsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if searchText.isEmpty {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("One-Click Automation Packs")
                                .font(.title3)
                                .fontWeight(.semibold)
                            Text("Curated rule bundles with clean, predictable folder layouts — install in one click, edit anytime.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            withAnimation { mode = .rules }
                        } label: {
                            Label("Browse All \(PresetLibrary.allPresets.count) Rules", systemImage: "arrow.right")
                                .font(.caption)
                                .fontWeight(.medium)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                if filteredPacks.isEmpty && filteredPresets.isEmpty {
                    emptySearch
                } else {
                    if !filteredPacks.isEmpty {
                        LazyVGrid(columns: packColumns, spacing: 14) {
                            ForEach(filteredPacks, id: \.id) { pack in
                                PresetPackCard(
                                    pack: pack,
                                    isInstalled: PresetLibrary.isPackInstalled(pack, in: state.config),
                                    isRulesExpanded: expandedPacks.contains(pack.id),
                                    onToggleRules: { togglePackExpand(pack.id) },
                                    onInstall: { state.installPack(pack) }
                                )
                            }
                        }
                    }

                    // When searching from the Packs tab, also surface matching individual presets
                    if !searchText.isEmpty && !filteredPresets.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Matching Individual Rules (\(filteredPresets.count))")
                                .font(.headline)
                                .padding(.top, 6)
                            LazyVStack(spacing: 8) {
                                ForEach(filteredPresets, id: \.id) { preset in
                                    PresetRowCard(
                                        preset: preset,
                                        isInstalled: PresetLibrary.isPresetInstalled(preset, in: state.config),
                                        isExpanded: expandedPresets.contains(preset.id),
                                        onToggle: { togglePresetExpand(preset.id) },
                                        onAdd: { addingPreset = PresetSelection(preset: preset) }
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private var rulesContent: some View {
        Group {
            if filteredPresets.isEmpty {
                emptySearch
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredPresets, id: \.id) { preset in
                            PresetRowCard(
                                preset: preset,
                                isInstalled: PresetLibrary.isPresetInstalled(preset, in: state.config),
                                isExpanded: expandedPresets.contains(preset.id),
                                onToggle: { togglePresetExpand(preset.id) },
                                onAdd: { addingPreset = PresetSelection(preset: preset) }
                            )
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private var emptySearch: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 36))
                .foregroundStyle(.tertiary)
            Text("No presets match \"\(searchText)\"")
                .foregroundStyle(.secondary)
            Button("Clear Search") {
                searchText = ""
                selectedCategory = nil
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .padding(40)
    }

    private func togglePresetExpand(_ id: String) {
        if expandedPresets.contains(id) { expandedPresets.remove(id) }
        else { expandedPresets.insert(id) }
    }

    private func togglePackExpand(_ id: String) {
        if expandedPacks.contains(id) { expandedPacks.remove(id) }
        else { expandedPacks.insert(id) }
    }
}

// MARK: - Preset Pack Card

private struct PresetPackCard: View {
    let pack: PresetPack
    let isInstalled: Bool
    let isRulesExpanded: Bool
    let onToggleRules: () -> Void
    let onInstall: () -> Void

    @State private var isHovered = false

    private var accent: Color { packAccentColor(pack.accentColorName) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.22), accent.opacity(0.1)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 42, height: 42)
                    Image(systemName: pack.icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(pack.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if pack.recommended {
                            Label("Recommended", systemImage: "star.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(accent.gradient, in: Capsule())
                        }
                    }

                    Text(pack.tagline)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)
            }

            Text(pack.description)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // File Tree Preview
            if !pack.folderTreePreview.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.badge.gearshape")
                            .font(.system(size: 10))
                            .foregroundStyle(accent)
                        Text("FOLDER STRUCTURE")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.tertiary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(pack.folderTreePreview.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.85))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
                )
            }

            // Collapsible rule list preview
            if !pack.presets.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Button(action: onToggleRules) {
                        HStack(spacing: 5) {
                            Image(systemName: isRulesExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.tertiary)
                            Text("Includes \(pack.presets.count) rule\(pack.presets.count == 1 ? "" : "s")")
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isRulesExpanded {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(pack.presets, id: \.id) { preset in
                                HStack(spacing: 6) {
                                    Image(systemName: preset.category.icon)
                                        .font(.system(size: 9))
                                        .foregroundStyle(preset.category.color)
                                        .frame(width: 12)
                                    Text(preset.name)
                                        .font(.caption2)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text(preset.destinationPreview)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }
                        }
                        .padding(.leading, 8)
                    }
                }
            }

            Divider().opacity(0.6)

            // Footer CTA
            HStack {
                Text("\(pack.presets.count) rule\(pack.presets.count == 1 ? "" : "s")")
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accent.opacity(0.11), in: Capsule())

                Spacer()

                if isInstalled {
                    Label("Installed ✓", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.12), in: Capsule())
                } else {
                    Button(action: onInstall) {
                        Label("Install Pack", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(
            isHovered
                ? Color(nsColor: .controlBackgroundColor)
                : Color(nsColor: .controlBackgroundColor).opacity(0.72)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    isInstalled
                        ? Color.green.opacity(0.35)
                        : (isHovered ? accent.opacity(0.45) : Color(nsColor: .separatorColor).opacity(0.55)),
                    lineWidth: isHovered || isInstalled ? 1 : 0.75
                )
        )
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.14), value: isHovered)
    }
}

// MARK: - Individual Preset Row Card

private struct PresetRowCard: View {
    let preset: RulePreset
    let isInstalled: Bool
    let isExpanded: Bool
    let onToggle: () -> Void
    let onAdd: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 0) {
            // Header row
            HStack(spacing: 12) {
                Button(action: onToggle) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(preset.category.color.opacity(0.14))
                                .frame(width: 34, height: 34)
                            Image(systemName: preset.category.icon)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(preset.category.color)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(preset.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if isInstalled {
                                    Label("Added", systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.green)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Color.green.opacity(0.12), in: Capsule())
                                }
                            }

                            HStack(spacing: 6) {
                                Text(preset.category.displayName)
                                    .font(.caption2)
                                    .fontWeight(.medium)
                                    .foregroundStyle(preset.category.color)

                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(.quaternary)

                                Text(preset.destinationPreview)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }

                        Spacer(minLength: 8)

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button(action: onAdd) {
                    Text(isInstalled ? "Add Again…" : "Add…")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .tint(isInstalled ? .secondary : preset.category.color)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if isExpanded {
                Divider().padding(.horizontal, 10)

                VStack(alignment: .leading, spacing: 12) {
                    Text(preset.description)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .top, spacing: 16) {
                        if !preset.rule.conditions.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Label(
                                    "IF \(preset.rule.match == .all ? "ALL" : preset.rule.match == .any ? "ANY" : "NONE")",
                                    systemImage: "questionmark.circle.fill"
                                )
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.blue)

                                ForEach(Array(preset.rule.conditions.enumerated()), id: \.offset) { _, c in
                                    HStack(spacing: 4) {
                                        Image(systemName: condIcon(c.type))
                                            .font(.system(size: 10))
                                            .foregroundStyle(.blue)
                                            .frame(width: 12)
                                        Text(condSummary(c))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Image(systemName: "arrow.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 14)

                        if !preset.rule.actions.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("THEN", systemImage: "bolt.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(preset.category.color)

                                ForEach(Array(preset.rule.actions.enumerated()), id: \.offset) { _, a in
                                    HStack(spacing: 4) {
                                        Image(systemName: actionIcon(a.type))
                                            .font(.system(size: 10))
                                            .foregroundStyle(preset.category.color)
                                            .frame(width: 12)
                                        Text(actionSummary(a))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    HStack {
                        Label("Watches: \(preset.suggestedPath)", systemImage: "folder")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Button(action: onAdd) {
                            Label("Add to Folder…", systemImage: "plus.circle.fill")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(preset.category.color)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .padding(.top, 8)
            }
        }
        .background(
            isHovered
                ? Color(nsColor: .controlBackgroundColor)
                : Color(nsColor: .controlBackgroundColor).opacity(0.7)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    isHovered
                        ? preset.category.color.opacity(0.35)
                        : Color(nsColor: .separatorColor).opacity(0.5),
                    lineWidth: 0.75
                )
        )
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.12), value: isHovered)
    }

    private func condIcon(_ t: ConditionType) -> String {
        switch t {
        case .name, .fullName:       return "textformat.characters"
        case .ext:                   return "doc.badge.ellipsis"
        case .size:                  return "scalemass"
        case .age, .currentTime:     return "clock"
        case .kind:                  return "folder"
        case .script, .passesAppleScript, .passesJavaScript: return "terminal"
        case .tags:                  return "tag"
        case .colorLabel:            return "paintpalette"
        case .comment:               return "text.bubble"
        case .locked:                return "lock"
        case .contents:              return "doc.text.magnifyingglass"
        case .sourceURL:             return "link"
        case .subfolderDepth:        return "arrow.down.right"
        case .subItemCount:          return "number.square"
        case .anyFile:               return "asterisk"
        }
    }

    private func condSummary(_ c: Condition) -> String {
        switch c.type {
        case .name, .fullName:
            if let s = c.contains   { return "name contains \"\(s)\"" }
            if let g = c.glob       { return "name matches \"\(g)\"" }
            if let g = c.notGlob    { return "name does not match \"\(g)\"" }
            if let r = c.regex      { return "name ~ /\(r)/" }
            if let s = c.startsWith { return "name starts with \"\(s)\"" }
            if let s = c.endsWith   { return "name ends with \"\(s)\"" }
            if let e = c.equals     { return "name is \"\(e)\"" }
            return "name condition"
        case .ext:
            if let l = c.oneOf      { return "ext in [\(l.joined(separator: ", "))]" }
            if let e = c.equals     { return "ext is .\(e)" }
            if let n = c.not        { return "ext ≠ .\(n)" }
            return "extension condition"
        case .age:
            if let s = c.olderThan  { return "older than \(s)" }
            if let s = c.newerThan  { return "within last \(s)" }
            return "age condition"
        case .kind:
            if let n = c.not        { return "is not a \(n)" }
            return "is a \(c.equals ?? "file")"
        case .script, .passesAppleScript, .passesJavaScript:
            return "script condition"
        case .size:
            if let s = c.lte        { return "size ≤ \(s)" }
            if let s = c.gt         { return "size > \(s)" }
            if let s = c.gte        { return "size ≥ \(s)" }
            if let s = c.lt         { return "size < \(s)" }
            return "size condition"
        case .tags:
            return "tags: \(c.oneOf?.joined(separator: ", ") ?? c.equals ?? "any")"
        case .sourceURL:
            if let s = c.contains   { return "downloaded from \"\(s)\"" }
            return "source URL condition"
        case .contents:
            if let s = c.contains   { return "contents contain \"\(s)\"" }
            if let r = c.regex      { return "contents ~ /\(r)/" }
            return "contents condition"
        case .subItemCount:
            if let n = c.fileCount  { return "contains \(n) items" }
            return "sub-item count condition"
        default:
            return "\(c.type.rawValue) condition"
        }
    }

    private func actionIcon(_ t: ActionType) -> String {
        switch t {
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

    private func actionSummary(_ a: Action) -> String {
        switch a.type {
        case .move:              return "Move → \(a.to.map { shortPath($0) } ?? "?")"
        case .fileCopy:          return "Copy → \(a.to.map { shortPath($0) } ?? "?")"
        case .rename:            return "Rename → \(a.to ?? "?")"
        case .trash:             return "Move to Trash"
        case .delete:            return "Delete permanently"
        case .run:               return "Run: \((a.command ?? "").prefix(44))"
        case .runJavaScript:     return "Run JavaScript"
        case .runAutomator:      return "Run Automator"
        case .notify:            return "Notify: \(a.message ?? "")"
        case .log:               return "Log: \(a.message ?? "file path")"
        case .openWith:          return a.with.map { "Open with \($0)" } ?? "Open"
        case .addTags:           return "Add tags: \(a.tags?.joined(separator: ", ") ?? a.message ?? "")"
        case .removeTags:        return "Remove tags: \(a.tags?.joined(separator: ", ") ?? a.message ?? "")"
        case .setColorLabel:     return "Set color label"
        case .addComment:        return "Add comment: \(a.message ?? "")"
        case .toggleExtension:   return "Toggle extension visibility"
        case .toggleLock:        return "Toggle lock"
        case .makeAlias:         return "Make alias → \(a.to.map { shortPath($0) } ?? "same folder")"
        case .showInFinder:      return "Show in Finder"
        case .archive:           return "Archive to zip"
        case .unarchive:         return "Unarchive"
        case .importMusic:       return "Import into Music"
        case .importPhotos:      return "Import into Photos"
        case .importTV:          return "Import into TV"
        case .continueMatching:  return "Continue matching rules"
        }
    }

    private func shortPath(_ p: String) -> String {
        p.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
    }
}

// MARK: - Add Preset Sheet

private struct AddPresetSheet: View {
    let preset: RulePreset
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPath: String = ""

    private var commonFolders: [(name: String, path: String)] {
        var list: [(String, String)] = []
        let candidates = [
            ("Desktop", "~/Desktop"),
            ("Downloads", "~/Downloads"),
            ("Documents", "~/Documents"),
            ("Developer", "~/Developer"),
            ("Pictures", "~/Pictures"),
            ("Movies", "~/Movies"),
        ]
        for f in candidates {
            if !state.config.watch.contains(where: { $0.path == f.1 }) &&
                FileManager.default.fileExists(atPath: (f.1 as NSString).expandingTildeInPath) {
                list.append(f)
            }
        }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(preset.category.color.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: preset.category.icon)
                        .font(.system(size: 20))
                        .foregroundStyle(preset.category.color)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name).font(.headline)
                    Text(preset.category.displayName)
                        .font(.caption)
                        .foregroundStyle(preset.category.color)
                }
            }

            Text(preset.description)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Image(systemName: "arrow.right.circle.fill")
                    .font(.caption)
                    .foregroundStyle(preset.category.color)
                Text(preset.destinationPreview)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 7))

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Watch folder for this rule:")
                    .font(.system(size: 13, weight: .medium))

                HStack(spacing: 8) {
                    Picker("", selection: $selectedPath) {
                        if !state.config.watch.isEmpty {
                            Section("Watched Folders") {
                                ForEach(state.config.watch) { w in
                                    Text(shortPath(w.path)).tag(w.path)
                                }
                            }
                        }
                        Section("Common Folders") {
                            ForEach(commonFolders, id: \.1) { name, path in
                                Text(name).tag(path)
                            }
                        }
                        if !selectedPath.isEmpty &&
                            !state.config.watch.contains(where: { $0.path == selectedPath }) &&
                            !commonFolders.contains(where: { $0.1 == selectedPath }) {
                            Section("Selected") {
                                Text(shortPath(selectedPath)).tag(selectedPath)
                            }
                        }
                    }
                    .frame(width: 240)

                    Button("Browse…") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = false
                        panel.canChooseDirectories = true
                        panel.prompt = "Select"
                        if panel.runModal() == .OK, let url = panel.url {
                            let home = FileManager.default.homeDirectoryForCurrentUser.path
                            selectedPath = url.path.hasPrefix(home + "/")
                                ? "~" + String(url.path.dropFirst(home.count))
                                : url.path
                        }
                    }
                    .buttonStyle(.bordered)
                }

                Text("Adds the rule to this folder's watcher (or creates a new watcher automatically).")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add Rule") {
                    state.installPreset(preset, toFolderPath: selectedPath)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(preset.category.color)
                .keyboardShortcut(.defaultAction)
                .disabled(selectedPath.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 480, height: 390)
        .onAppear {
            let suggested = preset.suggestedPath
            selectedPath = state.config.watch.first(where: { $0.path == suggested })?.path ?? suggested
        }
    }

    private func shortPath(_ p: String) -> String {
        p.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
    }
}
