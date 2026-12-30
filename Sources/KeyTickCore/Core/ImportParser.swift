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
        sourceLabel: String = String(localized: "Text"),
        existingSignatures: Set<DuplicateSignature> = []
    ) -> ImportBatchResult {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ImportBatchResult(entries: [], warnings: [String(localized: "There is no text to import.")])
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
                entries.append(.rejected(.invalid(reason: String(localized: "Unreadable link")), issuer: String(localized: "Line \(lineIndex + 1)"), sourceLabel: sourceLabel))
            }
        }

        if !matchedAnyURI {
            warnings.append(String(localized: "No valid otpauth:// or otpauth-migration:// link found in the text."))
        }

        return deduplicate(
            ImportBatchResult(entries: entries, warnings: warnings),
            existingSignatures: existingSignatures
        )
    }

    /// Parses a batch of decoded QR payloads (each string can be `otpauth://` or `otpauth-migration://`).
    public static func parsePayloads(
        _ payloads: [String],
        sourceLabel: String = String(localized: "QR code"),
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
                warnings: [String(localized: "\(filename) could not be read as text.")]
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
                        warnings: [String(localized: "The Google Authenticator export contains no accounts.")]
                    )
                }
                return ImportBatchResult(entries: decoded, warnings: [])
            } catch {
                return ImportBatchResult(
                    entries: [.rejected(.invalid(reason: error.localizedDescription), issuer: "Google Authenticator", sourceLabel: sourceLabel)],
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
                    entries: [.rejected(.skipped(reason: String(localized: "\(type.uppercased()) is not supported")), issuer: extractFallbackLabel(from: payload), sourceLabel: sourceLabel)],
                    warnings: []
                )
            } catch {
                return ImportBatchResult(
                    entries: [.rejected(.invalid(reason: error.localizedDescription), issuer: extractFallbackLabel(from: payload), sourceLabel: sourceLabel)],
                    warnings: []
                )
            }
        }

        return ImportBatchResult(
            entries: [],
            warnings: [String(localized: "Ignored a QR code with unsupported content.")]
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

        func text(_ value: Any?) -> String? {
            value as? String ?? (value as? NSNumber)?.stringValue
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
                entries.append(.rejected(.skipped(reason: String(localized: "\(type.uppercased()) is not supported")), issuer: issuer, accountName: account, sourceLabel: sourceLabel))
                continue
            }

            guard !rawSecret.isEmpty else { continue }

            do {
                _ = try Base32.decode(rawSecret)
                let parameters = try OTPAuthURI.codeParameters(
                    algorithm: text(item["algorithm"]), digits: text(item["digits"]), period: text(item["period"])
                )
                entries.append(
                    ImportedOTPEntry(
                        issuer: issuer.isEmpty ? account : issuer,
                        accountName: issuer.isEmpty ? "" : account,
                        secretBase32: Base32.normalize(rawSecret),
                        algorithm: parameters.algorithm,
                        digits: parameters.digits,
                        period: parameters.period,
                        sourceLabel: sourceLabel
                    )
                )
            } catch {
                entries.append(
                    .rejected(.invalid(reason: error.localizedDescription), issuer: issuer, accountName: account, sourceLabel: sourceLabel)
                )
            }
        }

        return ImportBatchResult(entries: entries, warnings: warnings)
    }

    static func deduplicate(
        _ result: ImportBatchResult,
        existingSignatures: Set<DuplicateSignature>
    ) -> ImportBatchResult {
        var seen = existingSignatures
        var updated: [ImportedOTPEntry] = []
        updated.reserveCapacity(result.entries.count)

        for var entry in result.entries {
            if entry.status == .ready {
                let signature = entry.signature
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
        guard let components = URLComponents(string: uri) else { return String(localized: "Unknown account") }
        let cleaned = components.path
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .removingPercentEncoding ?? ""
        return cleaned.isEmpty ? String(localized: "Unknown account") : cleaned
    }
}
