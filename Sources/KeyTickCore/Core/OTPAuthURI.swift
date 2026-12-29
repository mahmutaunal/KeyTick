//
//  OTPAuthURI.swift
//  KeyTick
//
//  Parses and formats standard otpauth://totp/... URIs (RFC/Key URI format,
//  compatible with Ente Auth, 1Password, Bitwarden, Authy, etc.).
//  AlpWare Studio — © 2026
//

import Foundation

public enum OTPAuthURIError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case unsupportedScheme(String)
    case unsupportedType(String)
    case missingSecret
    case invalidSecret(String)
    case unsupportedAlgorithm(String)
    case invalidDigits(String)
    case invalidPeriod(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Geçersiz otpauth bağlantısı."
        case .unsupportedScheme(let scheme):
            return "Desteklenmeyen bağlantı şeması: \(scheme)."
        case .unsupportedType(let type):
            return "\(type.uppercased()) türü henüz desteklenmiyor (yalnızca TOTP desteklenir)."
        case .missingSecret:
            return "Gizli anahtar (secret) parametresi eksik."
        case .invalidSecret(let detail):
            return detail
        case .unsupportedAlgorithm(let algo):
            return "Desteklenmeyen algoritma: \(algo)."
        case .invalidDigits(let digits):
            return "Geçersiz hane sayısı: \(digits)."
        case .invalidPeriod(let period):
            return "Geçersiz periyot değeri: \(period)."
        }
    }
}

public enum OTPAuthURI {
    public static func parse(_ rawURI: String, sourceLabel: String = "URI") throws -> ImportedOTPEntry {
        let trimmed = rawURI.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed) else {
            throw OTPAuthURIError.invalidURL
        }

        let scheme = (components.scheme ?? "").lowercased()
        guard scheme == "otpauth" else {
            throw OTPAuthURIError.unsupportedScheme(scheme.isEmpty ? "yok" : scheme)
        }

        let otpType = (components.host ?? "").lowercased()
        guard otpType == "totp" else {
            throw OTPAuthURIError.unsupportedType(otpType.isEmpty ? "bilinmeyen" : otpType)
        }

        var params: [String: String] = [:]
        for item in components.queryItems ?? [] {
            let key = item.name.lowercased()
            if let value = item.value {
                params[key] = value
            }
        }

        guard let rawSecret = params["secret"], !rawSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OTPAuthURIError.missingSecret
        }

        let normalizedSecret = Base32.normalize(rawSecret)
        do {
            _ = try Base32.decode(normalizedSecret)
        } catch {
            throw OTPAuthURIError.invalidSecret(error.localizedDescription)
        }

        var algorithm: OTPAlgorithm = .sha1
        if let rawAlgo = params["algorithm"], !rawAlgo.isEmpty {
            guard let parsedAlgo = OTPAlgorithm(parsing: rawAlgo) else {
                throw OTPAuthURIError.unsupportedAlgorithm(rawAlgo)
            }
            algorithm = parsedAlgo
        }

        var digits = 6
        if let rawDigits = params["digits"], !rawDigits.isEmpty {
            guard let parsedDigits = Int(rawDigits), (6...8).contains(parsedDigits) else {
                throw OTPAuthURIError.invalidDigits(rawDigits)
            }
            digits = parsedDigits
        }

        var period = 30
        if let rawPeriod = params["period"], !rawPeriod.isEmpty {
            guard let parsedPeriod = Int(rawPeriod), (10...120).contains(parsedPeriod) else {
                throw OTPAuthURIError.invalidPeriod(rawPeriod)
            }
            period = parsedPeriod
        }

        let (labelIssuer, labelAccount) = splitLabel(components.path)
        let paramIssuer = params["issuer"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let finalIssuer = !paramIssuer.isEmpty ? paramIssuer : labelIssuer
        let finalAccount = labelAccount

        return ImportedOTPEntry(
            issuer: finalIssuer.isEmpty ? finalAccount : finalIssuer,
            accountName: finalIssuer.isEmpty ? "" : finalAccount,
            secretBase32: normalizedSecret,
            algorithm: algorithm,
            digits: digits,
            period: period,
            sourceLabel: sourceLabel,
            status: .ready,
            isSelected: true
        )
    }

    /// Generates an Ente Auth & RFC-compatible `otpauth://totp/...` URI for export.
    public static func makeURI(for account: OTPAccount, secretBase32: String) -> String {
        let issuer = account.issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        let accountName = account.accountName.trimmingCharacters(in: .whitespacesAndNewlines)

        let rawLabel: String
        if !issuer.isEmpty && !accountName.isEmpty {
            rawLabel = "\(issuer):\(accountName)"
        } else {
            rawLabel = !issuer.isEmpty ? issuer : accountName
        }

        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        let encodedLabel = rawLabel.addingPercentEncoding(withAllowedCharacters: allowed) ?? rawLabel

        var components = URLComponents()
        components.scheme = "otpauth"
        components.host = "totp"
        components.percentEncodedPath = "/\(encodedLabel)"

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "secret", value: Base32.normalize(secretBase32))
        ]
        if !issuer.isEmpty {
            queryItems.append(URLQueryItem(name: "issuer", value: issuer))
        }
        if account.algorithm != .sha1 {
            queryItems.append(URLQueryItem(name: "algorithm", value: account.algorithm.rawValue))
        }
        if account.digits != 6 {
            queryItems.append(URLQueryItem(name: "digits", value: String(account.digits)))
        }
        if account.period != 30 {
            queryItems.append(URLQueryItem(name: "period", value: String(account.period)))
        }

        components.queryItems = queryItems
        return components.string ?? "otpauth://totp/\(encodedLabel)?secret=\(Base32.normalize(secretBase32))"
    }

    private static func splitLabel(_ path: String) -> (issuer: String, account: String) {
        var cleaned = path
        if cleaned.hasPrefix("/") {
            cleaned.removeFirst()
        }
        cleaned = cleaned.removingPercentEncoding ?? cleaned
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        if let colonIndex = cleaned.firstIndex(of: ":") {
            let issuer = String(cleaned[..<colonIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            let account = String(cleaned[cleaned.index(after: colonIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (issuer, account)
        }
        return ("", cleaned)
    }
}
