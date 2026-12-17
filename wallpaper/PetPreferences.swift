//
//  PetPreferences.swift
//  wallpaper
//

import Foundation

enum MovementRoute: String, CaseIterable, Identifiable {
    case freeRoam
    case bottomPath

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .freeRoam: "Free roam"
        case .bottomPath: "Bottom path"
        }
    }
}

enum PetKind: String, CaseIterable, Identifiable {
    case cat1
    case cat2
    case cat3
    case cat4
    case cat5
    case cat6

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cat1: "Cat 1"
        case .cat2: "Cat 2"
        case .cat3: "Cat 3"
        case .cat4: "Cat 4"
        case .cat5: "Cat 5"
        case .cat6: "Cat 6"
        }
    }

    var atlasName: String {
        switch self {
        case .cat1: "Cat1"
        case .cat2: "Cat2"
        case .cat3: "Cat3"
        case .cat4: "Cat4"
        case .cat5: "Cat5"
        case .cat6: "Cat6"
        }
    }
}

enum PetPreferences {
    static let selectedPetKey = "selectedPet"
    static let screenCrossingDurationKey = "screenCrossingDuration"
    static let movementRouteKey = "movementRoute"
    static let stretchDurationKey = "stretchDuration"
    static let sleepDurationKey = "sleepDuration"
    static let selectedDisplayKey = "selectedDisplay"
    static let defaultScreenCrossingDuration = 10.0
    static let minimumScreenCrossingDuration = 10.0
    static let maximumScreenCrossingDuration = 120.0
    static let screenCrossingDurationStep = 10.0
    static let defaultStretchDuration = 5.0
    static let defaultSleepDuration = 10.0

    static var selectedPet: PetKind {
        let storedValue = UserDefaults.standard.string(forKey: selectedPetKey)
        return PetKind(rawValue: storedValue ?? "") ?? .cat1
    }

    static var screenCrossingDuration: TimeInterval {
        let storedValue = UserDefaults.standard.double(forKey: screenCrossingDurationKey)
        let value = storedValue > 0 ? storedValue : defaultScreenCrossingDuration
        return normalizedScreenCrossingDuration(value)
    }

    static func normalizedScreenCrossingDuration(_ value: TimeInterval) -> TimeInterval {
        let clampedValue = min(
            max(value, minimumScreenCrossingDuration),
            maximumScreenCrossingDuration
        )
        return (clampedValue / screenCrossingDurationStep).rounded()
            * screenCrossingDurationStep
    }

    static var movementRoute: MovementRoute {
        let storedValue = UserDefaults.standard.string(forKey: movementRouteKey)
        return MovementRoute(rawValue: storedValue ?? "") ?? .freeRoam
    }

    static var stretchDuration: TimeInterval {
        let storedValue = UserDefaults.standard.double(forKey: stretchDurationKey)
        return min(max(storedValue > 0 ? storedValue : defaultStretchDuration, 2), 5)
    }

    static var sleepDuration: TimeInterval {
        let storedValue = UserDefaults.standard.double(forKey: sleepDurationKey)
        return min(max(storedValue > 0 ? storedValue : defaultSleepDuration, 5), 10)
    }

    /// The display the user chose, or nil if none has been saved yet.
    static var selectedDisplayIdentifier: String? {
        let storedValue = UserDefaults.standard.string(forKey: selectedDisplayKey)
        return storedValue?.isEmpty == false ? storedValue : nil
    }
}

extension Notification.Name {
    static let selectedPetDidChange = Notification.Name("selectedPetDidChange")
    static let petMovementSpeedDidChange = Notification.Name("petMovementSpeedDidChange")
    static let petMovementRouteDidChange = Notification.Name("petMovementRouteDidChange")
    static let petRestDurationsDidChange = Notification.Name("petRestDurationsDidChange")
}
