//
//  wallpaperApp.swift
//  wallpaper
//
//  Created by Bruce on 10/08/26.
//

import SwiftUI

@main
struct WallpaperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self)
    private var appDelegate

    var body: some Scene {
        MenuBarExtra("Desktop Pet", systemImage: "pawprint.fill") {
            Button {
                NotificationCenter.default.post(name: .showSettingsRequested, object: nil)
            } label: {
                Label("Settings…", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)

            Button {
                NotificationCenter.default.post(name: .petShowcaseRequested, object: nil)
            } label: {
                Label("Play Showcase", systemImage: "play.rectangle")
            }

            Divider()

            Button("Quit Desktop Pet") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

struct SettingsView: View {
    @AppStorage(PetPreferences.selectedPetKey)
    private var selectedPet = PetKind.cat1.rawValue
    @AppStorage(PetPreferences.screenCrossingDurationKey)
    private var screenCrossingDuration = PetPreferences.defaultScreenCrossingDuration
    @AppStorage(PetPreferences.movementRouteKey)
    private var movementRoute = MovementRoute.freeRoam.rawValue
    @AppStorage(PetPreferences.stretchDurationKey)
    private var stretchDuration = PetPreferences.defaultStretchDuration
    @AppStorage(PetPreferences.sleepDurationKey)
    private var sleepDuration = PetPreferences.defaultSleepDuration
    @AppStorage(PetPreferences.selectedDisplayKey)
    private var selectedDisplay = ""
    @State private var connectedDisplays = DisplayOption.connected

    var body: some View {
        Form {
            Section("Pet") {
                PetSelectionGrid(selection: $selectedPet)
            }

            Section("Movement") {
                Picker("Route", selection: $movementRoute) {
                    ForEach(MovementRoute.allCases) { route in
                        Text(route.displayName)
                            .tag(route.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Text(
                    movementRoute == MovementRoute.bottomPath.rawValue
                        ? "The pet walks horizontally about 100 points above the bottom edge."
                        : "The pet chooses randomized destinations across the screen."
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                HStack {
                    Text("Screen crossing time")
                    Spacer()
                    Text("\(screenCrossingDuration, specifier: "%.0f") seconds")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Slider(
                    value: $screenCrossingDuration,
                    in: PetPreferences.minimumScreenCrossingDuration...PetPreferences.maximumScreenCrossingDuration,
                    step: PetPreferences.screenCrossingDurationStep
                )

                Text("The approximate time the pet takes to travel one screen width.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Rest Behaviors") {
                durationSlider(
                    title: "Stretching",
                    value: $stretchDuration,
                    range: 2...5
                )

                durationSlider(
                    title: "Sleeping",
                    value: $sleepDuration,
                    range: 5...10
                )
            }

            Section("Display") {
                Picker("Monitor", selection: $selectedDisplay) {
                    ForEach(connectedDisplays) { display in
                        Text(display.name)
                            .tag(display.id)
                    }

                    if isSelectedDisplayDisconnected {
                        Text("Selected display (disconnected)")
                            .tag(selectedDisplay)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            screenCrossingDuration = PetPreferences.normalizedScreenCrossingDuration(
                screenCrossingDuration
            )
            refreshConnectedDisplays()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: NSApplication.didChangeScreenParametersNotification
            )
        ) { _ in
            refreshConnectedDisplays()
        }
        .onChange(of: selectedPet) {
            NotificationCenter.default.post(name: .selectedPetDidChange, object: nil)
        }
        .onChange(of: screenCrossingDuration) {
            NotificationCenter.default.post(name: .petMovementSpeedDidChange, object: nil)
        }
        .onChange(of: movementRoute) {
            NotificationCenter.default.post(name: .petMovementRouteDidChange, object: nil)
        }
        .onChange(of: stretchDuration) {
            NotificationCenter.default.post(name: .petRestDurationsDidChange, object: nil)
        }
        .onChange(of: sleepDuration) {
            NotificationCenter.default.post(name: .petRestDurationsDidChange, object: nil)
        }
        .onChange(of: selectedDisplay) {
            NotificationCenter.default.post(name: .selectedDisplayDidChange, object: nil)
        }
    }

    @ViewBuilder
    private func durationSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(value.wrappedValue, specifier: "%.0f") seconds")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }

        Slider(value: value, in: range, step: 1)
    }

    private var isSelectedDisplayDisconnected: Bool {
        !selectedDisplay.isEmpty
            && !connectedDisplays.contains { $0.id == selectedDisplay }
    }

    private func refreshConnectedDisplays() {
        connectedDisplays = DisplayOption.connected

        // Only fill in a missing choice. A disconnected display stays selected so
        // the pet can return to it.
        if selectedDisplay.isEmpty {
            selectedDisplay = DisplayIdentity.mainDisplayIdentifier ?? ""
        }
    }
}
