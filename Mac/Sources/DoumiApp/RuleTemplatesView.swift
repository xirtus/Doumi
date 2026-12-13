import Foundation
import SwiftUI
import AppKit
import DoumiCore

private struct PresetSelection: Identifiable { let preset: RulePreset; var id: String { preset.id } }

struct RuleTemplatesView: View {
    @Environment(AppState.self) private var state
    @State private var mode: StudioMode = .packs
    @State private var selectedCategory: PresetCategory? = nil
    @State private var searchText = ""
    @State private var addingPreset: PresetSelection? = nil
    @State private var expandedPresets: Set<String> = []
    @State private var expandedPacks: Set<String> = []

    enum StudioMode: String, CaseIterable, Identifiable { var id: String { rawValue }; case packs = "Preset Packs", rules = "Individual Rules" }

    private var filteredPacks: [PresetPack] {
        guard !searchText.isEmpty else { return PresetLibrary.allPacks }
        let q = searchText.lowercased()
        return PresetLibrary.allPacks.filter {
            $0.name.lowercased().contains(q) || $0.tagline.lowercased().contains(q) ||
            $0.description.lowercased().contains(q) || $0.presets.contains { $0.name.lowercased().contains(q) }
        }
    }

    private var filteredPresets: [RulePreset] {
        let base = selectedCategory.map { PresetLibrary.presets(in: $0) } ?? PresetLibrary.allPresets
        guard !searchText.isEmpty else { return base }
        let q = searchText.lowercased()
        return base.filter {
            $0.name.lowercased().contains(q) || $0.description.lowercased().contains(q) ||
            $0.category.rawValue.lowercased().contains(q) || $0.destinationPreview.lowercased().contains(q) || $0.suggestedPath.lowercased().contains(q)
        }
    }

    private let packColumns = [GridItem(.flexible(minimum: 280), spacing: 14, alignment: .top), GridItem(.flexible(minimum: 280), spacing: 14, alignment: .top)]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("View", selection: $mode) {
                    Text("Preset Packs (\(PresetLibrary.allPacks.count))").tag(StudioMode.packs)
                    Text("Individual Rules (\(PresetLibrary.allPresets.count))").tag(StudioMode.rules)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 320)
                Spacer()
                let installed = PresetLibrary.allPresets.filter { PresetLibrary.isPresetInstalled($0, in: state.config) }.count
                if installed > 0 {
                    Label("\(installed) installed", systemImage: "checkmark.circle.fill").font(.caption.weight(.medium))
                        .foregroundStyle(.green).padding(.horizontal, 9).padding(.vertical, 4).background(Color.green.opacity(0.1), in: Capsule())
                }
            }.padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
            if mode == .rules {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(nil, "All", "square.grid.2x2.fill", .secondary)
                        ForEach(PresetCategory.allCases) { c in categoryChip(c, c.rawValue, RulePresentation.categoryIcon(c), RulePresentation.categoryColor(c)) }
                    }.padding(.horizontal, 16).padding(.bottom, 10)
                }.background(.bar)
            }
            Divider()
            if mode == .packs { packsContent } else if filteredPresets.isEmpty { emptySearch } else { ScrollView { presetStack(filteredPresets).padding(16) } }
        }
        .navigationTitle("Preset Packs & Library").navigationSubtitle("\(PresetLibrary.allPacks.count) packs · \(PresetLibrary.allPresets.count) rules")
        .searchable(text: $searchText, prompt: "Search packs, rules, or folders…")
        .sheet(item: $addingPreset) { AddPresetSheet(preset: $0.preset).environment(state) }
    }

    private func categoryChip(_ cat: PresetCategory?, _ label: String, _ icon: String, _ color: Color) -> some View {
        let on = selectedCategory == cat
        return Button { withAnimation(.easeInOut(duration: 0.14)) { selectedCategory = cat } } label: {
            Label(label, systemImage: icon).font(.system(size: 12, weight: .medium)).foregroundStyle(on ? .white : color)
                .padding(.horizontal, 10).padding(.vertical, 5).background(on ? color : color.opacity(0.11), in: Capsule())
        }.buttonStyle(.plain)
    }

    private var packsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if searchText.isEmpty {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("One-Click Automation Packs").font(.title3.weight(.semibold))
                            Text("Curated rule bundles with clean, predictable folder layouts — install in one click, edit anytime.").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { withAnimation { mode = .rules } } label: {
                            Label("Browse All \(PresetLibrary.allPresets.count) Rules", systemImage: "arrow.right").font(.caption.weight(.medium))
                        }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
                if filteredPacks.isEmpty && filteredPresets.isEmpty { emptySearch } else {
                    if !filteredPacks.isEmpty {
                        LazyVGrid(columns: packColumns, spacing: 14) {
                            ForEach(filteredPacks, id: \.id) { pack in
                                PresetPackCard(pack: pack, isInstalled: PresetLibrary.isPackInstalled(pack, in: state.config),
                                               isRulesExpanded: expandedPacks.contains(pack.id),
                                               onToggleRules: { toggle(&expandedPacks, pack.id) }, onInstall: { state.installPack(pack) })
                            }
                        }
                    }
                    if !searchText.isEmpty && !filteredPresets.isEmpty {
                        Text("Matching Individual Rules (\(filteredPresets.count))").font(.headline).padding(.top, 4)
                        presetStack(filteredPresets)
                    }
                }
            }.padding(16)
        }
    }

    private func presetStack(_ presets: [RulePreset]) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(presets, id: \.id) { preset in
                PresetRowCard(preset: preset, isInstalled: PresetLibrary.isPresetInstalled(preset, in: state.config),
                              isExpanded: expandedPresets.contains(preset.id), onToggle: { toggle(&expandedPresets, preset.id) },
                              onAdd: { addingPreset = PresetSelection(preset: preset) })
            }
        }
    }

    private var emptySearch: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 36)).foregroundStyle(.tertiary)
            Text("No presets match \"\(searchText)\"").foregroundStyle(.secondary)
            Button("Clear Search") { searchText = ""; selectedCategory = nil }.buttonStyle(.bordered).controlSize(.small)
        }.frame(maxWidth: .infinity, minHeight: 260).padding(40)
    }

    private func toggle(_ set: inout Set<String>, _ id: String) { if set.contains(id) { set.remove(id) } else { set.insert(id) } }
}

private struct PresetPackCard: View {
    let pack: PresetPack; let isInstalled: Bool; let isRulesExpanded: Bool; let onToggleRules: () -> Void; let onInstall: () -> Void
    @State private var isHovered = false
    private var accent: Color { RulePresentation.accentColor(for: pack.accentColorName) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [accent.opacity(0.22), accent.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 42, height: 42)
                    Image(systemName: pack.icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(pack.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        if pack.recommended {
                            Label("Recommended", systemImage: "star.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2).background(accent.gradient, in: Capsule())
                        }
                    }
                    Text(pack.tagline).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 4)
            }
            Text(pack.description).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !pack.folderTreePreview.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.badge.gearshape").font(.system(size: 10)).foregroundStyle(accent)
                        Text("FOLDER STRUCTURE").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                    }
                    ForEach(Array(pack.folderTreePreview.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(size: 11, design: .monospaced)).foregroundStyle(.primary.opacity(0.85)).lineLimit(1)
                    }
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5))
            }
            if !pack.presets.isEmpty {
                Button(action: onToggleRules) {
                    HStack(spacing: 5) {
                        Image(systemName: isRulesExpanded ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                        Text("Includes \(pack.presets.count) rule\(pack.presets.count == 1 ? "" : "s")").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                if isRulesExpanded {
                    ForEach(pack.presets, id: \.id) { p in
                        HStack(spacing: 6) {
                            Image(systemName: RulePresentation.categoryIcon(p.category)).font(.system(size: 9))
                                .foregroundStyle(RulePresentation.categoryColor(p.category)).frame(width: 12)
                            Text(p.name).font(.caption2).lineLimit(1); Spacer(minLength: 4)
                            Text(p.destinationPreview).font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                        }.padding(.leading, 8)
                    }
                }
            }
            Divider().opacity(0.6)
            HStack {
                Text("\(pack.presets.count) rule\(pack.presets.count == 1 ? "" : "s")").font(.caption2.weight(.medium)).foregroundStyle(accent)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(accent.opacity(0.11), in: Capsule())
                Spacer()
                if isInstalled {
                    Label("Installed ✓", systemImage: "checkmark.circle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.green)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(Color.green.opacity(0.12), in: Capsule())
                } else {
                    Button(action: onInstall) { Label("Install Pack", systemImage: "arrow.down.circle.fill").font(.system(size: 12, weight: .semibold)) }
                        .buttonStyle(.borderedProminent).tint(accent).controlSize(.small)
                }
            }
        }
        .padding(14).background(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 1 : 0.72), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isInstalled ? Color.green.opacity(0.35) : (isHovered ? accent.opacity(0.45) : Color(nsColor: .separatorColor).opacity(0.55)), lineWidth: isHovered || isInstalled ? 1 : 0.75))
        .onHover { isHovered = $0 }.animation(.easeInOut(duration: 0.14), value: isHovered)
    }
}

private struct PresetRowCard: View {
    let preset: RulePreset; let isInstalled: Bool; let isExpanded: Bool; let onToggle: () -> Void; let onAdd: () -> Void
    @State private var isHovered = false
    private var catColor: Color { RulePresentation.categoryColor(preset.category) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onToggle) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8).fill(catColor.opacity(0.14)).frame(width: 34, height: 34)
                            Image(systemName: RulePresentation.categoryIcon(preset.category)).font(.system(size: 14, weight: .medium)).foregroundStyle(catColor)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(preset.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                if isInstalled {
                                    Label("Added", systemImage: "checkmark.circle.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(.green)
                                        .padding(.horizontal, 6).padding(.vertical, 1.5).background(Color.green.opacity(0.12), in: Capsule())
                                }
                            }
                            HStack(spacing: 6) {
                                Text(preset.category.rawValue).font(.caption2.weight(.medium)).foregroundStyle(catColor)
                                Text("·").font(.caption2).foregroundStyle(.quaternary)
                                Text(preset.destinationPreview).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                        }
                        Spacer(minLength: 8)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Button(action: onAdd) { Text(isInstalled ? "Add Again…" : "Add…").font(.system(size: 11, weight: .medium)) }
                    .buttonStyle(.bordered).tint(isInstalled ? .secondary : catColor).controlSize(.small)
            }.padding(.horizontal, 14).padding(.vertical, 10)
            if isExpanded {
                Divider().padding(.horizontal, 10)
                VStack(alignment: .leading, spacing: 10) {
                    Text(preset.description).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: 16) {
                        if !preset.rule.conditions.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("IF \(preset.rule.match.rawValue.uppercased())", systemImage: "questionmark.circle.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(.blue)
                                ForEach(Array(preset.rule.conditions.enumerated()), id: \.offset) { _, c in
                                    HStack(spacing: 4) {
                                        Image(systemName: RulePresentation.conditionIcon(c.type)).font(.system(size: 10)).foregroundStyle(.blue).frame(width: 12)
                                        Text(RulePresentation.conditionSummary(c)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.tertiary).padding(.top, 14)
                        if !preset.rule.actions.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("THEN", systemImage: "bolt.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(catColor)
                                ForEach(Array(preset.rule.actions.enumerated()), id: \.offset) { _, a in
                                    HStack(spacing: 4) {
                                        Image(systemName: RulePresentation.actionIcon(a.type)).font(.system(size: 10)).foregroundStyle(catColor).frame(width: 12)
                                        Text(RulePresentation.actionSummary(a)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack {
                        Label("Watches: \(preset.suggestedPath)", systemImage: "folder").font(.caption2).foregroundStyle(.tertiary); Spacer()
                        Button(action: onAdd) { Label("Add to Folder…", systemImage: "plus.circle.fill").font(.system(size: 12, weight: .medium)) }
                            .buttonStyle(.borderedProminent).tint(catColor).controlSize(.small)
                    }
                }.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 12)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 1 : 0.7), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isHovered ? catColor.opacity(0.35) : Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.75))
        .onHover { isHovered = $0 }.animation(.easeInOut(duration: 0.12), value: isHovered)
    }
}

private struct AddPresetSheet: View {
    let preset: RulePreset; @Environment(AppState.self) private var state; @Environment(\.dismiss) private var dismiss
    @State private var selectedPath = ""
    private var catColor: Color { RulePresentation.categoryColor(preset.category) }
    private var commonFolders: [(String, String)] {
        [("Desktop", "~/Desktop"), ("Downloads", "~/Downloads"), ("Documents", "~/Documents"), ("Developer", "~/Developer"), ("Pictures", "~/Pictures"), ("Movies", "~/Movies")]
            .filter { f in !state.config.watch.contains { $0.path == f.1 } && FileManager.default.fileExists(atPath: (f.1 as NSString).expandingTildeInPath) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(catColor.opacity(0.15)).frame(width: 44, height: 44)
                    Image(systemName: RulePresentation.categoryIcon(preset.category)).font(.system(size: 20)).foregroundStyle(catColor)
                }
                VStack(alignment: .leading, spacing: 2) { Text(preset.name).font(.headline); Text(preset.category.rawValue).font(.caption).foregroundStyle(catColor) }
            }
            Text(preset.description).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Image(systemName: "arrow.right.circle.fill").font(.caption).foregroundStyle(catColor)
                Text(preset.destinationPreview).font(.system(size: 11, design: .monospaced))
            }.padding(.horizontal, 10).padding(.vertical, 6).background(Color(nsColor: .textBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
            Divider()
            Text("Watch folder for this rule:").font(.system(size: 13, weight: .medium))
            HStack(spacing: 8) {
                Picker("", selection: $selectedPath) {
                    if !state.config.watch.isEmpty { Section("Watched Folders") { ForEach(state.config.watch) { Text(RulePresentation.shortPath($0.path)).tag($0.path) } } }
                    Section("Common Folders") { ForEach(commonFolders, id: \.1) { Text($0.0).tag($0.1) } }
                    if !selectedPath.isEmpty && !state.config.watch.contains(where: { $0.path == selectedPath }) && !commonFolders.contains(where: { $0.1 == selectedPath }) {
                        Section("Selected") { Text(RulePresentation.shortPath(selectedPath)).tag(selectedPath) }
                    }
                }.frame(width: 240)
                Button("Browse…") {
                    let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true; p.prompt = "Select"
                    if p.runModal() == .OK, let u = p.url { selectedPath = RulePresentation.shortPath(u.path) }
                }.buttonStyle(.bordered)
            }
            Text("Adds the rule to this folder's watcher (or creates a new watcher automatically).").font(.caption).foregroundStyle(.tertiary)
            Spacer()
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction); Spacer()
                Button("Add Rule") { state.installPreset(preset, toFolderPath: selectedPath); dismiss() }
                    .buttonStyle(.borderedProminent).tint(catColor).keyboardShortcut(.defaultAction).disabled(selectedPath.isEmpty)
            }
        }
        .padding(24).frame(width: 480, height: 370)
        .onAppear { selectedPath = state.config.watch.first { $0.path == preset.suggestedPath }?.path ?? preset.suggestedPath }
    }
}
