//
//  QRScanSession.swift
//  KeyTick
//
//  Accumulates QR payloads seen by the live camera and tracks the progress of
//  multi-part Google Authenticator exports.
//  AlpWare Studio — © 2026
//

import Foundation

public struct QRScanSession: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case added
        case alreadyScanned
        case unsupported
    }

    public private(set) var payloads: [String] = []
    public private(set) var accountCount: Int = 0
    /// Scanned part indexes and total parts of each Google export, keyed by batch ID.
    private var batches: [UInt64: Batch] = [:]
    private var hasStandaloneCode = false

    private struct Batch: Equatable, Sendable {
        var size: Int
        var scanned: Set<Int>
    }

    public init() {}

    public var scannedParts: Int { batches.values.reduce(0) { $0 + $1.scanned.count } }
    public var totalParts: Int { batches.values.reduce(0) { $0 + $1.size } }

    /// True once every part of a Google export was read, so the scanner can close itself.
    /// Standalone codes never finish the session: the user may want to scan more.
    public var isGoogleExportComplete: Bool {
        !batches.isEmpty && !hasStandaloneCode && scannedParts >= totalParts
    }

    public mutating func ingest(_ rawPayload: String) -> Outcome {
        let payload = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payloads.contains(payload) else { return .alreadyScanned }

        if GoogleAuthMigrationDecoder.isMigrationURI(payload) {
            guard let batch = try? GoogleAuthMigrationDecoder.decodeBatch(uri: payload),
                  !batch.entries.isEmpty,
                  // Real exports have a handful of parts; the numbers come straight from the code.
                  (1...1000).contains(batch.batchSize),
                  (0..<batch.batchSize).contains(batch.batchIndex) else { return .unsupported }
            var known = batches[batch.batchID] ?? Batch(size: batch.batchSize, scanned: [])
            guard known.scanned.insert(batch.batchIndex).inserted else { return .alreadyScanned }
            batches[batch.batchID] = known
            accountCount += batch.entries.count
        } else if payload.lowercased().hasPrefix("otpauth://") {
            hasStandaloneCode = true
            accountCount += 1
        } else {
            return .unsupported
        }

        payloads.append(payload)
        return .added
    }
}
