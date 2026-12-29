//
//  ImportParser.swift
//  KeyTick
//
//  Unified bulk importer for Ente Auth (TXT/JSON), Google Authenticator
//  (otpauth-migration://), and standard otpauth://totp/... URIs.
//  AlpWare Studio — © 2026
//

import Foundation

public enum ImportParser {
    /// Parses arbitrary exported text content (Ente Auth TXT/JSON, Google Auth migration URIs,
    /// or mixed URI lists) and annotates duplicates against `existingSignatures`.
    public static func parseText(
        _ rawText: String,
        sourceLabel: String = "Metin",
        existingSignatures: Set<DuplicateSignature> = []
    ) -> ImportBatchResult {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ImportBatchResult(entries: [], warnings: ["İçe aktarılacak metin boş."])
        }

        // Try JSON export format first (Ente Auth / structured backups).
        if (trimmed.hasPrefix("{") || trimmed.hasPrefix("[")),
           let jsonData = trimmed.data(using: .utf8),
           let jsonResult = parseJSON(data: jsonData, sourceLabel: sourceLabel) {
            return deduplicate(jsonResult, existingSignatures: existingSignatures)
        }

        var entries: [ImportedOTPEntry] = []
        var warnings: [String] = []
        var matchedAnyURI = false

        let lines = trimmed.components(separatedBy: .newlines)
        for (lineIndex, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("//") {
                continue
            }

            let extractedURIs = extractURIs(from: line)
            if !extractedURIs.isEmpty {
                matchedAnyURI = true
                for uri in extractedURIs {
                    let parsed = parseSinglePayload(uri, sourceLabel: sourceLabel)
                    entries.append(contentsOf: parsed.entries)
                    warnings.append(contentsOf: parsed.warnings)
                }
            } else if line.contains("otpauth") {
                matchedAnyURI = true
                entries.append(
                    ImportedOTPEntry(
                        issuer: "Satır \(lineIndex + 1)",
                        accountName: "",
                        secretBase32: "",
                        sourceLabel: sourceLabel,
                        status: .invalid(reason: "Bağlantı biçimi okunamadı"),
                        isSelected: false
                    )
                )
            }
        }

        if !matchedAnyURI {
            warnings.append("Metin içinde geçerli bir otpauth:// veya otpauth-migration:// bağlantısı bulunamadı.")
        }

        return deduplicate(
            ImportBatchResult(entries: entries, warnings: warnings),
            existingSignatures: existingSignatures
        )
    }

    /// Parses a batch of decoded QR payloads (each string can be `otpauth://` or `otpauth-migration://`).
    public static func parsePayloads(
        _ payloads: [String],
        sourceLabel: String = "QR Kod",
        existingSignatures: Set<DuplicateSignature> = []
    ) -> ImportBatchResult {
        var entries: [ImportedOTPEntry] = []
        var warnings: [String] = []

        for payload in payloads {
            let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let result = parseSinglePayload(trimmed, sourceLabel: sourceLabel)
            entries.append(contentsOf: result.entries)
            warnings.append(contentsOf: result.warnings)
        }

        return deduplicate(
            ImportBatchResult(entries: entries, warnings: warnings),
            existingSignatures: existingSignatures
        )
    }

    public static func parseFile(
        at url: URL,
        existingSignatures: Set<DuplicateSignature> = []
    ) throws -> ImportBatchResult {
        let data = try Data(contentsOf: url)
        let filename = url.lastPathComponent

        if url.pathExtension.lowercased() == "json",
           let jsonResult = parseJSON(data: data, sourceLabel: filename) {
            return deduplicate(jsonResult, existingSignatures: existingSignatures)
        }

        guard let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1) else {
            return ImportBatchResult(
                entries: [],
                warnings: ["\(filename) dosyası metin olarak okunamadı."]
            )
        }

        return parseText(text, sourceLabel: filename, existingSignatures: existingSignatures)
    }

    private static func parseSinglePayload(_ payload: String, sourceLabel: String) -> ImportBatchResult {
        if GoogleAuthMigrationDecoder.isMigrationURI(payload) {
            do {
                let decoded = try GoogleAuthMigrationDecoder.decode(uri: payload, sourceLabel: "Google Auth")
                if decoded.isEmpty {
                    return ImportBatchResult(
                        entries: [],
                        warnings: ["Google Authenticator aktarım verisinde hesap bulunamadı."]
                    )
                }
                return ImportBatchResult(entries: decoded, warnings: [])
            } catch {
                return ImportBatchResult(
                    entries: [
                        ImportedOTPEntry(
                            issuer: "Google Authenticator",
                            accountName: "",
                            secretBase32: "",
                            sourceLabel: sourceLabel,
                            status: .invalid(reason: error.localizedDescription),
                            isSelected: false
                        )
                    ],
                    warnings: [error.localizedDescription]
                )
            }
        }

        if payload.lowercased().hasPrefix("otpauth://") {
            do {
                let entry = try OTPAuthURI.parse(payload, sourceLabel: sourceLabel)
                return ImportBatchResult(entries: [entry], warnings: [])
            } catch OTPAuthURIError.unsupportedType(let type) {
                return ImportBatchResult(
                    entries: [
                        ImportedOTPEntry(
                            issuer: extractFallbackLabel(from: payload),
                            accountName: "",
                            secretBase32: "",
                            sourceLabel: sourceLabel,
                            status: .skipped(reason: "\(type.uppercased()) desteklenmiyor"),
                            isSelected: false
                        )
                    ],
                    warnings: []
                )
            } catch {
                return ImportBatchResult(
                    entries: [
                        ImportedOTPEntry(
                            issuer: extractFallbackLabel(from: payload),
                            accountName: "",
                            secretBase32: "",
                            sourceLabel: sourceLabel,
                            status: .invalid(reason: error.localizedDescription),
                            isSelected: false
                        )
                    ],
                    warnings: []
                )
            }
        }

        return ImportBatchResult(
            entries: [],
            warnings: ["Desteklenmeyen QR içeriği yoksayıldı."]
        )
    }

    private static func parseJSON(data: Data, sourceLabel: String) -> ImportBatchResult? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }

        var entries: [ImportedOTPEntry] = []
        var warnings: [String] = []

        func extractArray(from root: Any) -> [[String: Any]] {
            if let array = root as? [[String: Any]] {
                return array
            }
            if let dict = root as? [String: Any] {
                for key in ["items", "accounts", "entries", "tokens", "otps", "data"] {
                    if let nested = dict[key] as? [[String: Any]] {
                        return nested
                    }
                }
                if dict["secret"] != nil || dict["uri"] != nil {
                    return [dict]
                }
            }
            return []
        }

        let items = extractArray(from: object)
        guard !items.isEmpty else { return nil }

        for item in items {
            if let uri = (item["uri"] as? String) ?? (item["otpauth"] as? String), !uri.isEmpty {
                let parsed = parseSinglePayload(uri, sourceLabel: sourceLabel)
                entries.append(contentsOf: parsed.entries)
                warnings.append(contentsOf: parsed.warnings)
                continue
            }

            let rawSecret = (item["secret"] as? String) ?? ""
            let issuer = (item["issuer"] as? String) ?? (item["service"] as? String) ?? ""
            let account = (item["account"] as? String) ?? (item["name"] as? String) ?? (item["user"] as? String) ?? ""

            if let type = (item["type"] as? String)?.lowercased(), !type.isEmpty, type != "totp" {
                entries.append(
                    ImportedOTPEntry(
                        issuer: issuer.isEmpty ? account : issuer,
                        accountName: issuer.isEmpty ? "" : account,
                        secretBase32: "",
                        sourceLabel: sourceLabel,
                        status: .skipped(reason: "\(type.uppercased()) desteklenmiyor"),
                        isSelected: false
                    )
                )
                continue
            }

            guard !rawSecret.isEmpty else { continue }

            let normalizedSecret = Base32.normalize(rawSecret)
            do {
                _ = try Base32.decode(normalizedSecret)
            } catch {
                entries.append(
                    ImportedOTPEntry(
                        issuer: issuer.isEmpty ? account : issuer,
                        accountName: issuer.isEmpty ? "" : account,
                        secretBase32: "",
                        sourceLabel: sourceLabel,
                        status: .invalid(reason: error.localizedDescription),
                        isSelected: false
                    )
                )
                continue
            }

            let algorithm = OTPAlgorithm(parsing: item["algorithm"] as? String) ?? .sha1
            let digits = max(6, min(8, (item["digits"] as? Int) ?? 6))
            let period = max(10, min(120, (item["period"] as? Int) ?? 30))

            entries.append(
                ImportedOTPEntry(
                    issuer: issuer.isEmpty ? account : issuer,
                    accountName: issuer.isEmpty ? "" : account,
                    secretBase32: normalizedSecret,
                    algorithm: algorithm,
                    digits: digits,
                    period: period,
                    sourceLabel: sourceLabel,
                    status: .ready,
                    isSelected: true
                )
            )
        }

        return ImportBatchResult(entries: entries, warnings: warnings)
    }

    private static func deduplicate(
        _ result: ImportBatchResult,
        existingSignatures: Set<DuplicateSignature>
    ) -> ImportBatchResult {
        var seen = existingSignatures
        var updated: [ImportedOTPEntry] = []
        updated.reserveCapacity(result.entries.count)

        for var entry in result.entries {
            if entry.status == .ready {
                let signature = DuplicateSignature(
                    secretBase32: entry.secretBase32,
                    issuer: entry.issuer,
                    accountName: entry.accountName
                )
                if seen.contains(signature) {
                    entry.status = .duplicate
                    entry.isSelected = false
                } else {
                    seen.insert(signature)
                }
            }
            updated.append(entry)
        }

        return ImportBatchResult(entries: updated, warnings: result.warnings)
    }

    private static func extractURIs(from line: String) -> [String] {
        let pattern = #"otpauth(?:-migration)?://[^\s"'<>]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex.matches(in: line, range: range).compactMap { match in
            guard let swiftRange = Range(match.range, in: line) else { return nil }
            return String(line[swiftRange])
        }
    }

    private static func extractFallbackLabel(from uri: String) -> String {
        guard let components = URLComponents(string: uri) else { return "Bilinmeyen Hesap" }
        let cleaned = components.path
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .removingPercentEncoding ?? ""
        return cleaned.isEmpty ? "Bilinmeyen Hesap" : cleaned
    }
}
