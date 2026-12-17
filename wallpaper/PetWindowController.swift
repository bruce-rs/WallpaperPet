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
        /// Area the cat actually covers inside the window. Sprites are 50x50 with
        /// transparent margins; this bounds the opaque pixels of every frame and is
        /// horizontally centered, so it holds for both facing directions.
        static let visiblePetRect = NSRect(
            x: windowSize.width * 0.2,
            y: windowSize.height * 0.36,
            width: windowSize.width * 0.6,
            height: windowSize.height * 0.34
        )
        static let showcaseWindowSize = NSSize(width: 256, height: 256)
        static let destinationTolerance: CGFloat = 3
        static let minimumPause: TimeInterval = 0.4
        static let maximumPause: TimeInterval = 1.5
        /// Update rate while the pet stands still: enough to notice hover quickly.
        static let restingFrameRate = CAFrameRateRange(minimum: 8, maximum: 12, preferred: 10)
        /// Sprite animations run at 15 fps or less, so 30 fps renders them fully.
        static let spriteFramesPerSecond = 30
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

    private enum PauseReason {
        case displaysAsleep
        case screenLocked
        case sessionInactive
    }

    private var displayLink: CADisplayLink?
    /// True while the display link runs at the display's full rate.
    private var isAtFullFrameRate = true
    private var pauseReasons: Set<PauseReason> = []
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
    private let spriteView = SKView(frame: NSRect(origin: .zero, size: Constants.windowSize))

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

        spriteView.allowsTransparency = true
        spriteView.preferredFramesPerSecond = Constants.spriteFramesPerSecond
        spriteView.presentScene(petScene)
        panel.contentView = spriteView
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func start() {
        guard displayLink == nil, let window else { return }

        let screen = resolveScreen()
        currentScreen = screen

        if let screen {
            let frame = movementFrame(for: screen)
            let initialY = movementRoute == .bottomPath
                ? bottomPathOriginY(in: frame)
                : frame.minY
            setPetPosition(
                NSPoint(x: frame.midX, y: initialY),
                on: window
            )
            chooseNewDestination(in: frame)
        }

        window.orderFrontRegardless()
        lastUpdateTime = ProcessInfo.processInfo.systemUptime
        nextSpecialBehaviorTime = lastUpdateTime + Constants.specialBehaviorInterval
        scheduleNextSprint(after: lastUpdateTime)

        let link = spriteView.displayLink(target: self, selector: #selector(displayLinkDidFire))
        link.add(to: .main, forMode: .common)
        displayLink = link
        isAtFullFrameRate = true
        updateFrameRate()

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
        observePauseConditions()
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        close()
    }

    @objc
    private func displayLinkDidFire() {
        updateMovement()
        updateFrameRate()
    }

    /// Runs at the display's full rate only while the pet moves on screen.
    private func updateFrameRate() {
        let isMoving = isShowcaseActive
            || petScene.animationState == .walking
            || petScene.animationState == .running
        guard let displayLink, isMoving != isAtFullFrameRate else { return }

        isAtFullFrameRate = isMoving
        displayLink.preferredFrameRateRange = isMoving ? .default : Constants.restingFrameRate
    }

    private func updateMovement() {
        guard let window, let screen = currentScreen ?? NSScreen.main else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let deltaTime = min(now - lastUpdateTime, 0.1)
        lastUpdateTime = now

        if isShowcaseActive {
            updateShowcase(at: now, deltaTime: deltaTime)
            return
        }

        let mouseIsInsidePet = Constants.visiblePetRect
            .offsetBy(dx: window.frame.minX, dy: window.frame.minY)
            .contains(NSEvent.mouseLocation)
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
        // A tick at the resting rate covers up to 0.1 s; moving by all of it would make
        // the pet jump. Start walking in place and move from the next full-rate tick.
        let movementDeltaTime = isAtFullFrameRate ? deltaTime : 0
        let step = min(pointsPerSecond * speedMultiplier * movementDeltaTime, distance)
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

        // Pick up any display change made while the showcase was playing.
        currentScreen = resolveScreen()
        if let screen = currentScreen {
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

    /// Allowed window origins. The window may overhang the screen edges by its
    /// transparent margins so that the visible cat can reach them.
    private func movementFrame(for screen: NSScreen) -> NSRect {
        let visibleFrame = screen.visibleFrame
        return NSRect(
            x: visibleFrame.minX - Constants.visiblePetRect.minX,
            y: visibleFrame.minY - Constants.visiblePetRect.minY,
            width: max(0, visibleFrame.width - Constants.visiblePetRect.width),
            height: max(0, visibleFrame.height - Constants.visiblePetRect.height)
        )
    }

    private func bottomPathOriginY(in movementFrame: NSRect) -> CGFloat {
        let desiredOrigin = movementFrame.minY
            + Constants.visiblePetRect.minY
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

    /// The chosen display if connected, otherwise a temporary fallback. The fallback
    /// is never saved, so the pet returns when the chosen display is reconnected.
    private func resolveScreen() -> NSScreen? {
        if let selectedScreen = selectedDisplay() {
            return selectedScreen
        }
        if let currentIdentifier = currentScreen.flatMap(DisplayIdentity.identifier(for:)),
           let connectedScreen = DisplayIdentity.screen(with: currentIdentifier) {
            return connectedScreen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func observePauseConditions() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let workspaceObservations: [(Notification.Name, Selector)] = [
            (NSWorkspace.screensDidSleepNotification, #selector(displaysDidSleep)),
            (NSWorkspace.screensDidWakeNotification, #selector(displaysDidWake)),
            (NSWorkspace.sessionDidResignActiveNotification, #selector(sessionDidResignActive)),
            (NSWorkspace.sessionDidBecomeActiveNotification, #selector(sessionDidBecomeActive)),
        ]
        for (name, selector) in workspaceObservations {
            workspaceCenter.addObserver(self, selector: selector, name: name, object: nil)
        }

        let distributedCenter = DistributedNotificationCenter.default()
        distributedCenter.addObserver(
            self,
            selector: #selector(screenDidLock),
            name: Notification.Name("com.apple.screenIsLocked"),
            object: nil
        )
        distributedCenter.addObserver(
            self,
            selector: #selector(screenDidUnlock),
            name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )
    }

    @objc private func displaysDidSleep() { setPaused(true, for: .displaysAsleep) }
    @objc private func displaysDidWake() { setPaused(false, for: .displaysAsleep) }
    @objc private func screenDidLock() { setPaused(true, for: .screenLocked) }
    @objc private func screenDidUnlock() { setPaused(false, for: .screenLocked) }
    @objc private func sessionDidResignActive() { setPaused(true, for: .sessionInactive) }
    @objc private func sessionDidBecomeActive() { setPaused(false, for: .sessionInactive) }

    /// Stops updates and rendering while any reason applies, such as a locked screen.
    private func setPaused(_ paused: Bool, for reason: PauseReason) {
        if paused {
            pauseReasons.insert(reason)
        } else {
            pauseReasons.remove(reason)
        }

        let shouldPause = !pauseReasons.isEmpty
        guard displayLink?.isPaused != shouldPause else { return }

        displayLink?.isPaused = shouldPause
        spriteView.isPaused = shouldPause
        if !shouldPause {
            lastUpdateTime = ProcessInfo.processInfo.systemUptime
        }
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

        // finishShowcase() applies the new route.
        guard !isShowcaseActive else { return }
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
        // finishShowcase() moves the pet to the new display.
        guard !isShowcaseActive else { return }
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

        // The showcase's screen may be gone or resized, so end it and reposition.
        guard !isShowcaseActive else {
            finishShowcase(at: ProcessInfo.processInfo.systemUptime)
            return
        }

        currentScreen = resolveScreen()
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
