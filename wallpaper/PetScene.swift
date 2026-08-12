//
//  PetScene.swift
//  wallpaper
//

import SpriteKit

@MainActor
final class PetScene: SKScene {
    enum AnimationState {
        case idle
        case walking
        case running
        case hovered
        case stretching
        case sleeping
    }

    private enum Constants {
        static let animationKey = "petAnimation"
        static let idleFrameCount = 10
        static let walkFrameCount = 8
        static let runFrameCount = 8
        static let hoverFrameCount = 5
        static let stretchFrameCount = 13
        static let sleepFrameCount = 2
    }

    private let pet = SKSpriteNode()
    private var idleFrames: [SKTexture] = []
    private var walkFrames: [SKTexture] = []
    private var runFrames: [SKTexture] = []
    private var hoverFrames: [SKTexture] = []
    private var stretchFrames: [SKTexture] = []
    private var sleepFrames: [SKTexture] = []
    private var selectedPet = PetKind.cat1

    private(set) var animationState: AnimationState = .idle

    override init(size: CGSize) {
        super.init(size: size)

        scaleMode = .resizeFill
        backgroundColor = .clear

        pet.position = CGPoint(x: size.width / 2, y: size.height / 2)
        pet.size = size
        addChild(pet)

        loadTextures(for: PetPreferences.selectedPet)
        play(.idle)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        pet.position = CGPoint(x: size.width / 2, y: size.height / 2)
        pet.size = size
    }

    func play(_ state: AnimationState) {
        guard state != animationState || pet.action(forKey: Constants.animationKey) == nil else {
            return
        }

        animationState = state
        pet.removeAction(forKey: Constants.animationKey)

        let action: SKAction
        switch state {
        case .idle:
            action = loopingAnimation(frames: idleFrames, secondsPerFrame: 0.14)
        case .walking:
            action = loopingAnimation(frames: walkFrames, secondsPerFrame: 0.09)
        case .running:
            action = loopingAnimation(frames: runFrames, secondsPerFrame: 0.065)
        case .hovered:
            action = loopingAnimation(frames: hoverFrames, secondsPerFrame: 0.13)
        case .stretching:
            action = loopingAnimation(frames: stretchFrames, secondsPerFrame: 0.11)
        case .sleeping:
            action = loopingAnimation(frames: sleepFrames, secondsPerFrame: 0.65)
        }

        pet.run(action, withKey: Constants.animationKey)
    }

    func face(right: Bool) {
        pet.xScale = right ? 1 : -1
    }

    func selectPet(_ newPet: PetKind) {
        guard newPet != selectedPet else { return }

        let stateToResume = animationState
        pet.removeAction(forKey: Constants.animationKey)
        loadTextures(for: newPet)
        play(stateToResume)
    }

    private func loadTextures(for newPet: PetKind) {
        let atlas = SKTextureAtlas(named: newPet.atlasName)
        idleFrames = Self.frames(
            in: atlas,
            prefix: "cat_idle",
            count: Constants.idleFrameCount
        )
        walkFrames = Self.frames(
            in: atlas,
            prefix: "cat_walk",
            count: Constants.walkFrameCount
        )
        runFrames = Self.frames(
            in: atlas,
            prefix: "cat_run",
            count: Constants.runFrameCount
        )
        hoverFrames = Self.frames(
            in: atlas,
            prefix: "cat_hover",
            count: Constants.hoverFrameCount
        )
        stretchFrames = Self.frames(
            in: atlas,
            prefix: "cat_stretch",
            count: Constants.stretchFrameCount
        )
        sleepFrames = Self.frames(
            in: atlas,
            prefix: "cat_sleep",
            count: Constants.sleepFrameCount
        )
        selectedPet = newPet
    }

    private func loopingAnimation(frames: [SKTexture], secondsPerFrame: TimeInterval) -> SKAction {
        SKAction.repeatForever(
            SKAction.animate(
                with: frames,
                timePerFrame: secondsPerFrame,
                resize: false,
                restore: false
            )
        )
    }

    private static func frames(
        in atlas: SKTextureAtlas,
        prefix: String,
        count: Int
    ) -> [SKTexture] {
        return (0..<count).map { index in
            let texture = atlas.textureNamed("\(prefix)_\(index)")
            texture.filteringMode = .nearest
            return texture
        }
    }
}
