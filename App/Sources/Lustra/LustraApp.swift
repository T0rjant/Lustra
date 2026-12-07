import AppKit
import ServiceManagement
import SwiftUI

@main
struct LustraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var monitor = SystemMonitor()
    @StateObject private var cleanModel = CleanModel()
    @StateObject private var appsModel = AppsModel()
    @StateObject private var updatesModel = UpdatesModel()
    @AppStorage("showMenuBar") private var showMenuBar = true

    var body: some Scene {
        Window("Lustra", id: "main") {
            ContentView()
                .frame(minWidth: 940, minHeight: 620)
                .tint(Theme.accent)
                .environmentObject(monitor)
                .environmentObject(cleanModel)
                .environmentObject(appsModel)
                .environmentObject(updatesModel)
        }
        .defaultSize(width: 1080, height: 720)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra(isInserted: $showMenuBar) {
            MenuBarView()
                .environmentObject(monitor)
        } label: {
            MenuBarLabel()
                .environmentObject(monitor)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !UserDefaults.standard.bool(forKey: "showMenuBar")
    }
}

struct SettingsView: View {
    @AppStorage("showMenuBar") private var showMenuBar = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Toggle("Afficher le moniteur dans la barre des menus", isOn: $showMenuBar)
            Toggle("Ouvrir Lustra au démarrage du Mac", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        loginError = nil
                    } catch {
                        loginError = error.localizedDescription
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            if let loginError {
                Text(loginError).font(.caption).foregroundStyle(.red)
            }
            Divider()
            Button("Autoriser l'accès complet au disque...") { SystemLinks.open(.fullDiskAccess) }
            Text("Recommandé: sans cet accès, macOS empêche Lustra de nettoyer la corbeille et certains caches.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .padding()
    }
}

enum SystemLinks: String {
    case fullDiskAccess = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    case loginItems = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
    case storage = "x-apple.systempreferences:com.apple.settings.Storage"
    case privacy = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
    case fileVault = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?FileVault"
    case firewall = "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall"
    case softwareUpdate = "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"

    static func open(_ link: SystemLinks) {
        if let url = URL(string: link.rawValue) { NSWorkspace.shared.open(url) }
    }
}
