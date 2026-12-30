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

    private var tint: Color {
        if remainingSeconds <= 5 { return .red }
        return remainingSeconds <= 10 ? .orange : .accentColor
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.14), lineWidth: 2.6)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: 2.75, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(remainingSeconds, format: .number)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(remainingSeconds <= 5 ? tint : Color.primary.opacity(0.72))
        }
        .frame(width: 28, height: 28)
    }
}
