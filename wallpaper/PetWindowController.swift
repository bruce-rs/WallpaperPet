//
//  PetWindowController.swift
//  wallpaper
//

import AppKit
import SpriteKit

@MainActor
final class PetWindowController: NSWindowController {
    private enum Constants {
        static let windowSize = NSSize(width: 128, height: 128)
        static let showcaseWindowSize = NSSize(width: 256, height: 256)
        static let destinationTolerance: CGFloat = 3
        static let minimumPause: TimeInterval = 0.4
        static let maximumPause: TimeInterval = 1.5
        static let framesPerSecond: TimeInterval = 60
        static let bottomPathHeight: CGFloat = 100
        static let specialBehaviorInterval: TimeInterval = 10
        static let minimumSprintInterval: TimeInterval = 15
        static let maximumSprintInterval: TimeInterval = 30
        static let minimumSprintDuration: TimeInterval = 2
        static let maximumSprintDuration: TimeInterval = 4
        static let sprintSpeedMultiplier: CGFloat = 2.5
    }

    private struct ShowcaseStep {
        let animation: PetScene.AnimationState
        let duration: TimeInterval
        let horizontalSpeed: CGFloat
    }

    private static let showcaseSteps = [
        ShowcaseStep(animation: .idle, duration: 1, horizontalSpeed: 0),
        ShowcaseStep(animation: .walking, duration: 2, horizontalSpeed: 90),
        ShowcaseStep(animation: .running, duration: 1, horizontalSpeed: 220),
        ShowcaseStep(animation: .hovered, duration: 1.5, horizontalSpeed: 0),
        ShowcaseStep(animation: .stretching, duration: 2, horizontalSpeed: 0),
        ShowcaseStep(animation: .sleeping, duration: 2, horizontalSpeed: 0),
        ShowcaseStep(animation: .walking, duration: 1, horizontalSpeed: 90),
    ]

    private var movementTimer: Timer?
    private var lastUpdateTime = ProcessInfo.processInfo.systemUptime
    private var pauseUntil = ProcessInfo.processInfo.systemUptime
    private var destination = NSPoint.zero
    private var petPosition = NSPoint.zero
    private var currentScreen: NSScreen?
    private var isFacingRight = true
    private var isHovered = false
    private var screenCrossingDuration = PetPreferences.screenCrossingDuration
    private var movementRoute = PetPreferences.movementRoute
    private var nextSpecialBehaviorTime = TimeInterval.infinity
    private var specialBehaviorEndTime = TimeInterval.infinity
    private var activeSpecialBehavior: PetScene.AnimationState?
    private var nextSprintTime = TimeInterval.infinity
    private var sprintEndTime = TimeInterval.infinity
    private var isSprinting = false
    private var stretchDuration = PetPreferences.stretchDuration
    private var sleepDuration = PetPreferences.sleepDuration
    private var isShowcaseActive = false
    private var showcaseStepIndex = 0
    private var showcaseStepEndTime = TimeInterval.infinity
    private let petScene = PetScene(size: Constants.windowSize)

    init() {
        let panel = PetPanel(
            contentRect: NSRect(origin: .zero, size: Constants.windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        super.init(window: panel)

        let spriteView = SKView(frame: NSRect(origin: .zero, size: Constants.windowSize))
        spriteView.allowsTransparency = true
        spriteView.presentScene(petScene)
        panel.contentView = spriteView
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func start() {
        guard movementTimer == nil, let window else { return }

        let screen = selectedDisplay()
            ?? NSScreen.main
            ?? NSScreen.screens.first
        currentScreen = screen

        if let screen {
            let frame = movementFrame(for: screen)
            let initialY = movementRoute == .bottomPath
                ? bottomPathOriginY(in: frame)
                : frame.minY
            setPetPosition(
                NSPoint(x: frame.midX - Constants.windowSize.width / 2, y: initialY),
                on: window
            )
            chooseNewDestination(in: frame)
        }

        window.orderFrontRegardless()
        lastUpdateTime = ProcessInfo.processInfo.systemUptime
        nextSpecialBehaviorTime = lastUpdateTime + Constants.specialBehaviorInterval
        scheduleNextSprint(after: lastUpdateTime)

        let timer = Timer(
            timeInterval: 1 / Constants.framesPerSecond,
            target: self,
            selector: #selector(updateMovement),
            userInfo: nil,
            repeats: true
        )
        movementTimer = timer
        RunLoop.main.add(timer, forMode: .common)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenConfigurationDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(selectedDisplayDidChange),
            name: .selectedDisplayDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(petRestDurationsDidChange),
            name: .petRestDurationsDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(petMovementRouteDidChange),
            name: .petMovementRouteDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(selectedPetDidChange),
            name: .selectedPetDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(petMovementSpeedDidChange),
            name: .petMovementSpeedDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(startShowcase),
            name: .petShowcaseRequested,
            object: nil
        )
    }

    func stop() {
        movementTimer?.invalidate()
        movementTimer = nil
        NotificationCenter.default.removeObserver(self)
        close()
    }

    @objc
    private func updateMovement() {
        guard let window, let screen = currentScreen ?? NSScreen.main else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let deltaTime = min(now - lastUpdateTime, 0.1)
        lastUpdateTime = now

        if isShowcaseActive {
            updateShowcase(at: now, deltaTime: deltaTime)
            return
        }

        let mouseIsInsidePet = window.frame.contains(NSEvent.mouseLocation)
        if mouseIsInsidePet != isHovered {
            isHovered = mouseIsInsidePet
            if isHovered {
                petScene.play(.hovered)
            } else {
                pauseUntil = now + .random(in: Constants.minimumPause...Constants.maximumPause)
                petScene.play(.idle)
            }
        }

        guard !isHovered else { return }

        if let activeSpecialBehavior {
            if now < specialBehaviorEndTime {
                petScene.play(activeSpecialBehavior)
                return
            }

            self.activeSpecialBehavior = nil
            nextSpecialBehaviorTime = now + Constants.specialBehaviorInterval
            pauseUntil = now + .random(in: Constants.minimumPause...Constants.maximumPause)
            petScene.play(.idle)
        } else if now >= nextSpecialBehaviorTime {
            beginRandomSpecialBehavior(at: now)
            return
        }

        guard now >= pauseUntil else {
            petScene.play(.idle)
            return
        }

        updateSprintState(at: now)

        let frame = movementFrame(for: screen)
        let origin = petPosition
        let deltaX = destination.x - origin.x
        let deltaY = destination.y - origin.y
        let distance = hypot(deltaX, deltaY)

        guard distance > Constants.destinationTolerance else {
            finishSprint(at: now)
            pauseUntil = now + .random(in: Constants.minimumPause...Constants.maximumPause)
            petScene.play(.idle)
            chooseNewDestination(in: frame)
            return
        }

        petScene.play(isSprinting ? .running : .walking)
        let pointsPerSecond = frame.width / CGFloat(max(screenCrossingDuration, 1))
        let speedMultiplier = isSprinting ? Constants.sprintSpeedMultiplier : 1
        let step = min(pointsPerSecond * speedMultiplier * deltaTime, distance)
        let nextOrigin = NSPoint(
            x: origin.x + (deltaX / distance) * step,
            y: origin.y + (deltaY / distance) * step
        )
        setPetPosition(nextOrigin, on: window)
    }

    @objc
    private func startShowcase() {
        guard let window, let screen = selectedDisplay() ?? currentScreen ?? NSScreen.main else {
            return
        }

        let now = ProcessInfo.processInfo.systemUptime
        currentScreen = screen
        isShowcaseActive = true
        showcaseStepIndex = 0
        showcaseStepEndTime = now + Self.showcaseSteps[0].duration
        activeSpecialBehavior = nil
        isSprinting = false
        isHovered = false

        let visibleFrame = screen.visibleFrame
        let startOrigin = NSPoint(
            x: min(
                max(visibleFrame.midX - 350, visibleFrame.minX),
                visibleFrame.maxX - Constants.showcaseWindowSize.width
            ),
            y: min(
                visibleFrame.minY + 40,
                visibleFrame.maxY - Constants.showcaseWindowSize.height
            )
        )
        window.setFrame(
            NSRect(origin: startOrigin, size: Constants.showcaseWindowSize),
            display: true
        )
        petPosition = startOrigin
        isFacingRight = true
        petScene.face(right: true)
        petScene.play(Self.showcaseSteps[0].animation)
        window.orderFrontRegardless()
    }

    private func updateShowcase(at time: TimeInterval, deltaTime: TimeInterval) {
        guard let window, let screen = currentScreen else {
            finishShowcase(at: time)
            return
        }

        while time >= showcaseStepEndTime {
            showcaseStepIndex += 1
            guard showcaseStepIndex < Self.showcaseSteps.count else {
                finishShowcase(at: time)
                return
            }

            showcaseStepEndTime += Self.showcaseSteps[showcaseStepIndex].duration
            petScene.play(Self.showcaseSteps[showcaseStepIndex].animation)
        }

        let speed = Self.showcaseSteps[showcaseStepIndex].horizontalSpeed
        guard speed > 0 else { return }

        let maximumX = screen.visibleFrame.maxX - window.frame.width
        let nextPosition = NSPoint(
            x: min(petPosition.x + speed * deltaTime, maximumX),
            y: petPosition.y
        )
        setPetPosition(nextPosition, on: window)
    }

    private func finishShowcase(at time: TimeInterval) {
        guard isShowcaseActive, let window else { return }

        isShowcaseActive = false
        showcaseStepEndTime = .infinity
        window.setContentSize(Constants.windowSize)

        if let screen = currentScreen ?? NSScreen.main {
            let frame = movementFrame(for: screen)
            let y = movementRoute == .bottomPath
                ? bottomPathOriginY(in: frame)
                : frame.midY
            setPetPosition(NSPoint(x: frame.midX, y: y), on: window)
            chooseNewDestination(in: frame)
        }

        pauseUntil = time + 0.5
        nextSpecialBehaviorTime = time + Constants.specialBehaviorInterval
        scheduleNextSprint(after: time)
        petScene.play(.idle)
    }

    private func beginRandomSpecialBehavior(at time: TimeInterval) {
        finishSprint(at: time)

        if Bool.random() {
            activeSpecialBehavior = .stretching
            specialBehaviorEndTime = time + stretchDuration
            petScene.play(.stretching)
        } else {
            activeSpecialBehavior = .sleeping
            specialBehaviorEndTime = time + sleepDuration
            petScene.play(.sleeping)
        }
    }

    private func updateSprintState(at time: TimeInterval) {
        if isSprinting {
            if time >= sprintEndTime {
                finishSprint(at: time)
            }
        } else if time >= nextSprintTime {
            isSprinting = true
            sprintEndTime = time + .random(
                in: Constants.minimumSprintDuration...Constants.maximumSprintDuration
            )
        }
    }

    private func finishSprint(at time: TimeInterval) {
        guard isSprinting else { return }
        isSprinting = false
        scheduleNextSprint(after: time)
    }

    private func scheduleNextSprint(after time: TimeInterval) {
        nextSprintTime = time + .random(
            in: Constants.minimumSprintInterval...Constants.maximumSprintInterval
        )
    }

    private func chooseNewDestination(in frame: NSRect) {
        guard frame.width > 0, frame.height > 0 else { return }

        let destinationY: CGFloat
        switch movementRoute {
        case .freeRoam:
            destinationY = .random(in: frame.minY...frame.maxY)
        case .bottomPath:
            destinationY = bottomPathOriginY(in: frame)
        }

        destination = NSPoint(
            x: .random(in: frame.minX...frame.maxX),
            y: destinationY
        )

        let shouldFaceRight = destination.x >= petPosition.x
        if shouldFaceRight != isFacingRight {
            isFacingRight = shouldFaceRight
            petScene.face(right: isFacingRight)
        }
    }

    private func movementFrame(for screen: NSScreen) -> NSRect {
        let visibleFrame = screen.visibleFrame
        return NSRect(
            x: visibleFrame.minX,
            y: visibleFrame.minY,
            width: max(0, visibleFrame.width - Constants.windowSize.width),
            height: max(0, visibleFrame.height - Constants.windowSize.height)
        )
    }

    private func bottomPathOriginY(in movementFrame: NSRect) -> CGFloat {
        let desiredOrigin = movementFrame.minY
            + Constants.bottomPathHeight
            - Constants.windowSize.height / 2
        return min(max(desiredOrigin, movementFrame.minY), movementFrame.maxY)
    }

    private func setPetPosition(_ position: NSPoint, on window: NSWindow) {
        petPosition = position
        window.setFrameOrigin(position)
    }

    private func screenContainingMouse() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouseLocation) }
    }

    private func selectedDisplay() -> NSScreen? {
        guard let identifier = PetPreferences.selectedDisplayIdentifier else { return nil }
        return DisplayIdentity.screen(with: identifier)
    }

    @objc
    private func selectedPetDidChange() {
        petScene.selectPet(PetPreferences.selectedPet)
    }

    @objc
    private func petMovementSpeedDidChange() {
        screenCrossingDuration = PetPreferences.screenCrossingDuration
    }

    @objc
    private func petMovementRouteDidChange() {
        movementRoute = PetPreferences.movementRoute

        guard let window, let screen = currentScreen ?? NSScreen.main else { return }
        let frame = movementFrame(for: screen)

        if movementRoute == .bottomPath {
            setPetPosition(
                NSPoint(x: petPosition.x, y: bottomPathOriginY(in: frame)),
                on: window
            )
        }

        chooseNewDestination(in: frame)
    }

    @objc
    private func petRestDurationsDidChange() {
        stretchDuration = PetPreferences.stretchDuration
        sleepDuration = PetPreferences.sleepDuration
    }

    @objc
    private func selectedDisplayDidChange() {
        guard let window, let screen = selectedDisplay() else { return }

        currentScreen = screen
        let frame = movementFrame(for: screen)
        let targetY = movementRoute == .bottomPath
            ? bottomPathOriginY(in: frame)
            : frame.midY
        setPetPosition(
            NSPoint(x: frame.midX, y: targetY),
            on: window
        )
        chooseNewDestination(in: frame)
        pauseUntil = ProcessInfo.processInfo.systemUptime
        window.orderFrontRegardless()
    }

    @objc
    private func screenConfigurationDidChange() {
        guard let window else { return }

        if let selectedScreen = selectedDisplay() {
            currentScreen = selectedScreen
        } else {
            currentScreen = NSScreen.main ?? NSScreen.screens.first
            if let fallbackIdentifier = currentScreen.flatMap(DisplayIdentity.identifier(for:)) {
                UserDefaults.standard.set(
                    fallbackIdentifier,
                    forKey: PetPreferences.selectedDisplayKey
                )
            }
        }

        guard let currentScreen else { return }
        let frame = movementFrame(for: currentScreen)
        let origin = petPosition
        let adjustedY = movementRoute == .bottomPath
            ? bottomPathOriginY(in: frame)
            : min(max(origin.y, frame.minY), frame.maxY)
        setPetPosition(
            NSPoint(
                x: min(max(origin.x, frame.minX), frame.maxX),
                y: adjustedY
            ),
            on: window
        )
        chooseNewDestination(in: frame)
    }
}

private final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

extension Notification.Name {
    static let petShowcaseRequested = Notification.Name("petShowcaseRequested")
}
