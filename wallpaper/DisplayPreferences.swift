//
//  DisplayPreferences.swift
//  wallpaper
//

import AppKit
import ColorSync

struct DisplayOption: Identifiable {
    let id: String
    let name: String

    static var connected: [DisplayOption] {
        NSScreen.screens.compactMap { screen in
            guard let id = DisplayIdentity.identifier(for: screen) else { return nil }
            return DisplayOption(
                id: id,
                name: screen.localizedName
            )
        }
    }
}

@MainActor
enum DisplayIdentity {
    static func identifier(for screen: NSScreen) -> String? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let screenNumber = screen.deviceDescription[key] as? NSNumber else {
            return nil
        }

        guard let unmanagedUUID = CGDisplayCreateUUIDFromDisplayID(screenNumber.uint32Value) else {
            return nil
        }
        let uuid = unmanagedUUID.takeRetainedValue()
        return CFUUIDCreateString(kCFAllocatorDefault, uuid) as String
    }

    static func screen(with identifier: String) -> NSScreen? {
        NSScreen.screens.first { screen in
            self.identifier(for: screen) == identifier
        }
    }

    static var mainDisplayIdentifier: String? {
        NSScreen.main.flatMap(identifier(for:))
            ?? NSScreen.screens.first.flatMap(identifier(for:))
    }
}

extension Notification.Name {
    static let selectedDisplayDidChange = Notification.Name("selectedDisplayDidChange")
}
