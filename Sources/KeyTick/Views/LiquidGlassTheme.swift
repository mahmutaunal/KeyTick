//
//  LiquidGlassTheme.swift
//  KeyTick
//
//  Adaptive Apple Liquid Glass design system.
//  Uses native macOS 26+ Liquid Glass APIs (`glassEffect`, `GlassEffectContainer`,
//  `.glass` / `.glassProminent` button styles) with a layered optical-glass
//  fallback for macOS 14 (Sonoma) and macOS 15 (Sequoia).
//  AlpWare Studio — © 2026
//

import SwiftUI

/// Lets neighbouring glass shapes render together, which is cheaper than one by one.
struct LiquidGlassContainer<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing, content: content)
        } else {
            content()
        }
    }
}

extension View {
    /// Liquid Glass on macOS 26, a plain material before that.
    @ViewBuilder
    func liquidGlass<S: InsettableShape>(in shape: S, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular.tint(tint), in: shape)
        } else {
            background {
                shape.fill(.regularMaterial)
                    .overlay { shape.fill(tint ?? .clear) }
                    .overlay { shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75) }
            }
        }
    }

    @ViewBuilder
    func liquidGlassButton(prominent: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent).tint(tint)
            } else {
                buttonStyle(.glass).tint(tint)
            }
        } else if prominent {
            buttonStyle(.borderedProminent).tint(tint)
        } else {
            buttonStyle(.bordered).tint(tint)
        }
    }

    /// Flat stand-in for `liquidGlass` on repeated list rows. Real glass re-samples what is
    /// behind it on every frame, which makes long lists stutter while scrolling.
    func cardSurface(cornerRadius: CGFloat = 14, tint: Color? = nil, isHighlighted: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background {
            shape
                .fill(Color.primary.opacity(isHighlighted ? 0.11 : 0.06))
                .overlay { shape.fill(tint ?? .clear) }
                .overlay { shape.strokeBorder(Color.primary.opacity(isHighlighted ? 0.20 : 0.10), lineWidth: 0.75) }
        }
    }

    /// macOS 26 already draws glass behind a `MenuBarExtra` window.
    @ViewBuilder
    func popoverBackdrop() -> some View {
        if #available(macOS 26.0, *) {
            self
        } else {
            background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}
