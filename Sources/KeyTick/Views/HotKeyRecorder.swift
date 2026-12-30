//
//  HotKeyRecorder.swift
//  KeyTick
//
//  AlpWare Studio — © 2026
//

import AppKit
import Carbon.HIToolbox
import SwiftUI

struct HotKeyRecorder: View {
    @ObservedObject private var center = HotKeyCenter.shared
    @State private var monitor: Any?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Open KeyTick from anywhere")
                Spacer()
                Button {
                    if isRecording { stop() } else { start() }
                } label: {
                    Text(isRecording ? String(localized: "Press a shortcut…") : center.hotKey?.displayText ?? String(localized: "Set Shortcut"))
                        .monospacedDigit()
                        .frame(minWidth: 90)
                }
                if center.hotKey != nil, !isRecording {
                    Button {
                        center.set(nil)
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Remove shortcut")
                }
            }
            if center.isUnavailable {
                Text("Another app already uses this shortcut. Choose a different one.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if isRecording {
                Text("Use ⌘, ⌃ or ⌥ with another key. Esc cancels.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        center.pause()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                stop()
            } else if let hotKey = HotKey(event: event) {
                stop()
                center.set(hotKey)
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        center.register()
    }
}
