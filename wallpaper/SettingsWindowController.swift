//
//  SettingsWindowController.swift
//  wallpaper
//

import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
    private enum Constants {
        static let defaultSize = NSSize(width: 576, height: 384)
        static let minimumSize = NSSize(width: 480, height: 320)
    }

    init() {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Constants.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Desktop Pet Settings"
        window.contentMinSize = Constants.minimumSize
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView())
        window.center()
        window.setFrameAutosaveName("DesktopPetSettingsWindow")

        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

extension Notification.Name {
    static let showSettingsRequested = Notification.Name("showSettingsRequested")
}
