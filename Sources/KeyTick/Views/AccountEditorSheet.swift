//
//  AccountEditorSheet.swift
//  KeyTick
//
//  Liquid Glass manual add / edit sheet with live Base32 validation and TOTP preview.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct AccountEditorSheet: View {
    enum Mode {
        case add
        case edit(OTPAccount)

        var title: String {
            switch self {
            case .add: return "Yeni Hesap Ekle"
            case .edit: return "Hesabı Düzenle"
            }
        }

        var isEditing: Bool {
            if case .edit = self { return true }
            return false
        }
    }

    struct Draft {
        var customTitle = ""
        var issuer = ""
        var accountName = ""
        var secretBase32 = ""
        var groupID: UUID?
        var algorithm: OTPAlgorithm = .sha1
        var digits = 6
        var period = 30
    }

    let mode: Mode
    let groups: [OTPGroup]
    let onSave: (Draft) throws -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var customTitle: String = ""
    @State private var groupID: UUID?
    @State private var issuer: String = ""
    @State private var accountName: String = ""
    @State private var secretInput: String = ""
    @State private var algorithm: OTPAlgorithm = .sha1
    @State private var digits: Int = 6
    @State private var period: Int = 30
    @State private var errorMessage: String?

    init(
        mode: Mode,
        groups: [OTPGroup],
        onSave: @escaping (Draft) throws -> Void
    ) {
        self.mode = mode
        self.groups = groups
        self.onSave = onSave
        if case .edit(let account) = mode {
            _customTitle = State(initialValue: account.customTitle ?? "")
            _groupID = State(initialValue: groups.contains { $0.id == account.groupID } ? account.groupID : nil)
            _issuer = State(initialValue: account.issuer)
            _accountName = State(initialValue: account.accountName)
            _algorithm = State(initialValue: account.algorithm)
            _digits = State(initialValue: account.digits)
            _period = State(initialValue: account.period)
        }
    }

    private var previewCode: String? {
        let trimmed = secretInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let bytes = try? Base32.decode(trimmed) else {
            return nil
        }
        return TOTPGenerator.generateCode(
            secret: bytes,
            period: period,
            digits: digits,
            algorithm: algorithm
        )
    }

    private var canSave: Bool {
        let hasName = !issuer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !accountName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if mode.isEditing {
            let trimmedSecret = secretInput.trimmingCharacters(in: .whitespacesAndNewlines)
            return hasName && (trimmedSecret.isEmpty || previewCode != nil)
        }
        return hasName && previewCode != nil
    }

    var body: some View {
        ZStack {
            AmbientGlassBackdrop(intensity: 0.14)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                Text(mode.title)
                    .font(.title3.weight(.bold))

                Form {
                    TextField("Başlık", text: $customTitle, prompt: Text(issuer.isEmpty ? "İsteğe bağlı" : issuer))
                    Picker("Grup", selection: $groupID) {
                        Text("Yok").tag(UUID?.none)
                        ForEach(groups) { group in
                            Text(group.name).tag(Optional(group.id))
                        }
                    }
                    TextField("Servis Adı (ör. GitHub, Google)", text: $issuer)
                    TextField("Hesap / E-posta (opsiyonel)", text: $accountName)

                    SecureField(
                        mode.isEditing
                            ? "Yeni Gizli Anahtar (boş bırakılırsa değişmez)"
                            : "Base32 Gizli Anahtar (ör. JBSWY3DPEHPK3PXP)",
                        text: $secretInput
                    )

                    Picker("Algoritma", selection: $algorithm) {
                        ForEach(OTPAlgorithm.allCases) { algo in
                            Text(algo.displayName).tag(algo)
                        }
                    }

                    Picker("Hane Sayısı", selection: $digits) {
                        Text("6 hane").tag(6)
                        Text("7 hane").tag(7)
                        Text("8 hane").tag(8)
                    }

                    Stepper("Periyot: \(period) saniye", value: $period, in: 10...120, step: 5)
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)

                if let previewCode {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                        Text("Önizleme kodu:")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Text(TOTPGenerator.formattedCode(previewCode))
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .monospacedDigit()
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .liquidGlass(
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                        variant: .clear,
                        tint: Color.green.opacity(0.16),
                        rimHighlight: 0.30
                    )
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                LiquidGlassContainer(spacing: 8) {
                    HStack {
                        Spacer()
                        Button("Vazgeç") {
                            dismiss()
                        }
                        .liquidGlassButton(prominent: false)
                        .keyboardShortcut(.cancelAction)

                        Button(mode.isEditing ? "Kaydet" : "Ekle") {
                            save()
                        }
                        .liquidGlassButton(prominent: true)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSave)
                    }
                }
            }
            .padding(20)
        }
        .frame(width: 452)
    }

    private func save() {
        errorMessage = nil
        do {
            try onSave(
                Draft(
                    customTitle: customTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                    issuer: issuer.trimmingCharacters(in: .whitespacesAndNewlines),
                    accountName: accountName.trimmingCharacters(in: .whitespacesAndNewlines),
                    secretBase32: secretInput.trimmingCharacters(in: .whitespacesAndNewlines),
                    groupID: groupID,
                    algorithm: algorithm,
                    digits: digits,
                    period: period
                )
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
