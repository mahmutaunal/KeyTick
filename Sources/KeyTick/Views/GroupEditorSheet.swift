//
//  GroupEditorSheet.swift
//  KeyTick
//
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct GroupEditorSheet: View {
    let group: OTPGroup?
    let onSave: (_ name: String, _ colorIndex: Int) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var colorIndex: Int
    @State private var errorMessage: String?
    @FocusState private var isNameFocused: Bool

    init(group: OTPGroup?, suggestedColor: Int = 0, onSave: @escaping (String, Int) throws -> Void) {
        self.group = group
        self.onSave = onSave
        _name = State(initialValue: group?.name ?? "")
        _colorIndex = State(initialValue: group?.colorIndex ?? suggestedColor % OTPGroup.colorCount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(group == nil ? String(localized: "New Group") : String(localized: "Edit Group"))
                .font(.title3.weight(.bold))

            TextField("Group name (e.g. Work, Personal, Finance)", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isNameFocused)

            HStack(spacing: 10) {
                ForEach(AccentPalette.colors.indices, id: \.self) { index in
                    Button {
                        colorIndex = index
                    } label: {
                        Circle()
                            .fill(AccentPalette.color(index))
                            .frame(width: 24, height: 24)
                            .overlay {
                                if index == colorIndex {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .heavy))
                                        .foregroundStyle(.white)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AccentPalette.names[index])
                    .accessibilityAddTraits(index == colorIndex ? .isSelected : [])
                }
            }

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .liquidGlassButton()
                    .keyboardShortcut(.cancelAction)
                Button(group == nil ? String(localized: "Create") : String(localized: "Save")) {
                    do {
                        try onSave(name, colorIndex)
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .liquidGlassButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(OTPAccount.normalizedTitle(name) == nil)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear { isNameFocused = true }
    }
}
