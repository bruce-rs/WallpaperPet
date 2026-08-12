//
//  AppDelegate.swift
//  wallpaper
//

import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var petWindowController: PetWindowController?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = PetWindowController()
        petWindowController = controller
        controller.start()

        settingsWindowController = SettingsWindowController()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showSettings),
            name: .showSettingsRequested,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self)
        petWindowController?.stop()
    }

    @objc
    private func showSettings() {
        settingsWindowController?.show()
    }
}
