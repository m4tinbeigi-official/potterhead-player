import AppKit
import PotterheadCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct PotterheadPlayerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var env = AppEnvironment()

    init() {
        FontLoader.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup("Potterhead Player") {
            RootView()
                .environment(env)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1024, minHeight: 660)
                .background(CinemaTheme.obsidian)
                .task {
                    await env.auth.bootstrapSession()
                    if env.auth.isAuthenticated {
                        env.prefs.syncThemeFromUser(env.auth.currentUser)
                        await env.syncQueue.flush()
                        await env.catalog.loadHome()
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandMenu("پاترهد") {
                Button("خانه") {
                    env.selectedSection = .home
                    env.navPath.removeAll()
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("فیلم‌ها") {
                    env.selectedSection = .movies
                    env.navPath.removeAll()
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("سریال‌ها") {
                    env.selectedSection = .series
                    env.navPath.removeAll()
                }
                .keyboardShortcut("3", modifiers: .command)

                Button("جست‌وجو") {
                    env.selectedSection = .search
                    env.navPath.removeAll()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("دانلودها") {
                    env.selectedSection = .downloads
                    env.navPath.removeAll()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Divider()

                Button("پروفایل و تم هاگوارتز") {
                    if env.auth.isAuthenticated {
                        env.showProfileSheet = true
                    }
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
