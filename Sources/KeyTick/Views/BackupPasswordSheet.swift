//
//  BackupPasswordSheet.swift
//  KeyTick
//
//  AlpWare Studio — © 2026
//

import SwiftUI

struct BackupPasswordSheet: View {
    enum Mode {
        case create
        case open(filename: String)
    }

    let mode: Mode
    /// Throwing keeps the sheet open and shows the error.
    let onSubmit: (String) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirmation = ""
    @State private var errorMessage: String?

    private var isCreating: Bool {
        if case .create = mode { return true }
        return false
    }

    private var canSubmit: Bool {
        isCreating ? password.count >= 8 && password == confirmation : !password.isEmpty
    }

    private var hint: String? {
        guard isCreating else { return nil }
        if password.count < 8 { return "En az 8 karakter kullanın." }
        if password != confirmation { return "Parolalar eşleşmiyor." }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(isCreating ? "Yedek Parolası Belirle" : "Yedeğin Kilidini Aç")
                .font(.title3.weight(.bold))
            Group {
                switch mode {
                case .create:
                    Text("Yedek bu parolayla şifrelenir. Parolayı unutursanız yedek açılamaz.")
                case .open(let filename):
                    Text("“\(filename)” için belirlediğiniz parolayı girin.")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            SecureField("Parola", text: $password)
                .textFieldStyle(.roundedBorder)
            if isCreating {
                SecureField("Parola (tekrar)", text: $confirmation)
                    .textFieldStyle(.roundedBorder)
            }

            if let message = errorMessage ?? hint {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(errorMessage == nil ? Color.secondary : Color.red)
            }

            HStack {
                Spacer()
                Button("Vazgeç") { dismiss() }
                    .liquidGlassButton()
                    .keyboardShortcut(.cancelAction)
                Button(isCreating ? "Yedekle…" : "Aç") { submit() }
                    .liquidGlassButton(prominent: true)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onChange(of: password) { errorMessage = nil }
    }

    private func submit() {
        do {
            try onSubmit(password)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
