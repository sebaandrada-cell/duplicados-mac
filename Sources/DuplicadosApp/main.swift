import AppKit
import DuplicadosUI
import SwiftUI

/// Sin .app empaquetado (fase 5), macOS no le da Dock ni foco a un ejecutable; esto lo arregla.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct DuplicadosApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Duplicados", id: "main") {
            ContentView(initialFolders: Self.foldersFromArguments())
        }
        .windowToolbarStyle(.unified)
    }

    static func foldersFromArguments() -> [URL] {
        CommandLine.arguments.dropFirst().compactMap { arg in
            var isDir: ObjCBool = false
            let path = (arg as NSString).expandingTildeInPath
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return nil }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
    }
}

DuplicadosApp.main()
