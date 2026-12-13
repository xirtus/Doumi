import SwiftUI
import AppKit
import Foundation
import DoumiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

enum DoumiWindowRouter {
    @MainActor
    static func openMainWindow(using openWindow: OpenWindowAction) {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        bringMainWindowToFront()
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true); bringMainWindowToFront() }
    }

    @MainActor
    static func bringMainWindowToFront() {
        guard let win = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" || $0.title == "Doumi" }) else { return }
        if win.isMiniaturized { win.deminiaturize(nil) }
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }
}

@main
struct DoumiMainApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()

    private var menuBarIconName: String {
        if appState.isSnoozed { return "moon.zzz.fill" }
        if appState.previewMode { return "eye.circle.fill" }
        return appState.isRunning ? "folder.badge.gearshape" : "pause.circle"
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent().environment(appState)
        } label: {
            Image(systemName: menuBarIconName).imageScale(.medium).accessibilityLabel("Doumi")
        }
        .menuBarExtraStyle(.window)

        Window("Doumi", id: "main") {
            ContentView().environment(appState)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 920, height: 600)
        .commands {
            CommandGroup(replacing: .appSettings) { OpenMainWindowCommand() }
            CommandGroup(after: .appSettings) {
                Button("Run Rules Now") { appState.runNow() }.keyboardShortcut("r", modifiers: .command)
                Button("Reload Config") { appState.restart() }.keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Toggle Preview Mode") { appState.togglePreviewMode() }.keyboardShortcut("p", modifiers: [.command, .shift])
                Button("Undo Last Batch") { appState.undoLastBatch() }
                    .keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!appState.canUndoLastBatch)
                Divider()
                Button("Edit Config in Editor") { appState.openConfigInEditor() }.keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }

        WindowGroup("Watcher", id: "watcher-detail", for: String.self) { $watcherID in
            DetachedWatcherView(watcherID: watcherID ?? "").environment(appState)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 620, height: 540)
    }
}

private struct OpenMainWindowCommand: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Settings & Rules…") { DoumiWindowRouter.openMainWindow(using: openWindow) }
            .keyboardShortcut(",", modifiers: .command)
    }
}

struct DetachedWatcherView: View {
    let watcherID: String
    @Environment(AppState.self) private var state
    var body: some View {
        if let w = state.config.watch.first(where: { $0.id.uuidString == watcherID }) {
            WatcherDetailView(watcher: w, ruleSearch: "")
        } else {
            Text("Folder not found").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
