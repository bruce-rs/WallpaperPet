//
//  PetSelectionGrid.swift
//  wallpaper
//

import SpriteKit
import SwiftUI

struct PetSelectionGrid: View {
    @Binding var selection: String

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 12),
        count: 3
    )

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(PetKind.allCases) { pet in
                PetSelectionCard(
                    pet: pet,
                    isSelected: selection == pet.rawValue
                ) {
                    selection = pet.rawValue
                }
            }
        }
    }
}

private struct PetSelectionCard: View {
    let pet: PetKind
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PetThumbnail(pet: pet)
                    .frame(width: 72, height: 58)

                Text(pet.displayName)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.24)
                            : Color(nsColor: .controlBackgroundColor)
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.18),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(pet.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PetThumbnail: View {
    let pet: PetKind

    var body: some View {
        Image(
            decorative: thumbnailTexture.cgImage(),
            scale: 1,
            orientation: .up
        )
        .resizable()
        .interpolation(.none)
        .scaledToFit()
    }

    private var thumbnailTexture: SKTexture {
        let atlas = SKTextureAtlas(named: pet.atlasName)
        let texture = atlas.textureNamed("cat_idle_0")
        texture.filteringMode = .nearest
        return texture
    }
}
