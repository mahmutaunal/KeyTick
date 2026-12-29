//
//  CountdownRingView.swift
//  KeyTick
//
//  Luminous Liquid Glass circular 30-second countdown indicator.
//  AlpWare Studio — © 2026
//

import SwiftUI

struct CountdownRingView: View {
    let fraction: Double
    let remainingSeconds: Int
    let showNumber: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var clampedFraction: CGFloat {
        CGFloat(max(0.0, min(1.0, fraction)))
    }

    private var primaryTint: Color {
        if remainingSeconds <= 5 {
            return Color(red: 1.0, green: 0.28, blue: 0.34)
        } else if remainingSeconds <= 10 {
            return Color(red: 1.0, green: 0.62, blue: 0.16)
        } else {
            return Color(red: 0.20, green: 0.78, blue: 0.98)
        }
    }

    private var secondaryTint: Color {
        if remainingSeconds <= 5 {
            return Color(red: 1.0, green: 0.48, blue: 0.32)
        } else if remainingSeconds <= 10 {
            return Color(red: 1.0, green: 0.80, blue: 0.28)
        } else {
            return Color(red: 0.40, green: 0.56, blue: 1.0)
        }
    }

    var body: some View {
        ZStack {
            // Subtle optical glass inner lens
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            primaryTint.opacity(colorScheme == .dark ? 0.14 : 0.10),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 1,
                        endRadius: 15
                    )
                )

            // Recessed glass track
            Circle()
                .stroke(
                    Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.11),
                    lineWidth: 2.6
                )

            // Glowing progress arc
            Circle()
                .trim(from: 0, to: clampedFraction)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [secondaryTint, primaryTint, secondaryTint]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 2.75, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: primaryTint.opacity(remainingSeconds <= 5 ? 0.55 : 0.32), radius: 3)
                .animation(.linear(duration: 0.25), value: clampedFraction)

            if showNumber {
                Text("\(remainingSeconds)")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(remainingSeconds <= 5 ? primaryTint : Color.primary.opacity(0.72))
                    .contentTransition(.numericText(countsDown: true))
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(remainingSeconds) saniye kaldı")
    }
}
