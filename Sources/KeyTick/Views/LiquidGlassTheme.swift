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

enum LiquidGlassVariant {
    case regular
    case clear
}

struct LiquidGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

private struct LiquidGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let variant: LiquidGlassVariant
    let tint: Color?
    let interactive: Bool
    let strokeOpacity: Double

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .glassEffect(resolvedGlass, in: shape)
                .overlay {
                    if let strokeColor = subtleFocusRimColor {
                        shape.strokeBorder(strokeColor, lineWidth: 0.75)
                    }
                }
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(variant == .clear ? .ultraThinMaterial : .regularMaterial)
                        if let tint {
                            shape.fill(tint)
                        }
                        shape.fill(specularWashGradient)
                    }
                }
                .overlay {
                    shape.strokeBorder(specularBorderGradient, lineWidth: 0.9)
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08),
                    radius: interactive ? 6 : 4,
                    y: 2
                )
        }
    }

    @available(macOS 26.0, *)
    private var resolvedGlass: Glass {
        var glass: Glass = (variant == .clear) ? .clear : .regular
        if let tint {
            glass = glass.tint(tint)
        }
        if interactive {
            glass = glass.interactive()
        }
        return glass
    }

    private var subtleFocusRimColor: Color? {
        guard strokeOpacity > 0 else { return nil }
        return Color.white.opacity(colorScheme == .dark ? strokeOpacity * 0.65 : strokeOpacity)
    }

    private var specularWashGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(colorScheme == .dark ? 0.14 : 0.42),
                Color.white.opacity(colorScheme == .dark ? 0.02 : 0.08),
                Color.clear
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var specularBorderGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(colorScheme == .dark ? 0.28 : 0.72),
                Color.white.opacity(colorScheme == .dark ? 0.08 : 0.22),
                Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct LiquidGlassButtonStyleModifier: ViewModifier {
    let prominent: Bool
    let tint: Color?

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                if let tint {
                    content.buttonStyle(.glassProminent).tint(tint)
                } else {
                    content.buttonStyle(.glassProminent)
                }
            } else {
                if let tint {
                    content.buttonStyle(.glass).tint(tint)
                } else {
                    content.buttonStyle(.glass)
                }
            }
        } else {
            if prominent {
                if let tint {
                    content.buttonStyle(.borderedProminent).tint(tint)
                } else {
                    content.buttonStyle(.borderedProminent)
                }
            } else {
                content.buttonStyle(.bordered)
            }
        }
    }
}

private struct PopoverGlassBackdropModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            // Native MenuBarExtra(.window) already renders inside macOS Liquid Glass chrome.
            // Layer only a whisper-subtle ambient refraction tint beneath our floating cards.
            content.background(AmbientGlassBackdrop(intensity: colorScheme == .dark ? 0.18 : 0.11))
        } else {
            content
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.regularMaterial)
                        AmbientGlassBackdrop(intensity: colorScheme == .dark ? 0.16 : 0.10)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(colorScheme == .dark ? 0.28 : 0.70),
                                    Color.white.opacity(0.06),
                                    Color.primary.opacity(0.10)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
        }
    }
}

/// Soft ambient luminance orbs that give Liquid Glass subtle optical depth and warmth.
struct AmbientGlassBackdrop: View {
    var intensity: Double = 0.16

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.24, green: 0.68, blue: 1.0).opacity(intensity),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: max(geo.size.width, 200) * 0.65
                        )
                    )
                    .frame(width: geo.size.width * 0.95, height: geo.size.width * 0.95)
                    .position(x: geo.size.width * 0.18, y: geo.size.height * 0.08)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.45, green: 0.36, blue: 0.98).opacity(intensity * 0.85),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: max(geo.size.width, 200) * 0.60
                        )
                    )
                    .frame(width: geo.size.width * 0.88, height: geo.size.width * 0.88)
                    .position(x: geo.size.width * 0.86, y: geo.size.height * 0.78)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.18, green: 0.86, blue: 0.72).opacity(intensity * 0.45),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: max(geo.size.width, 200) * 0.45
                        )
                    )
                    .frame(width: geo.size.width * 0.60, height: geo.size.width * 0.60)
                    .position(x: geo.size.width * 0.78, y: geo.size.height * 0.14)
            }
            .allowsHitTesting(false)
        }
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        variant: LiquidGlassVariant = .regular,
        tint: Color? = nil,
        interactive: Bool = false,
        rimHighlight: Double = 0.0
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                shape: shape,
                variant: variant,
                tint: tint,
                interactive: interactive,
                strokeOpacity: rimHighlight
            )
        )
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

    func liquidGlassButton(prominent: Bool = false, tint: Color? = nil) -> some View {
        modifier(LiquidGlassButtonStyleModifier(prominent: prominent, tint: tint))
    }

    func popoverGlassBackdrop() -> some View {
        modifier(PopoverGlassBackdropModifier())
    }
}
