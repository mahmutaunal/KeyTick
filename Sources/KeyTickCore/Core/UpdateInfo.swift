//
//  UpdateInfo.swift
//  KeyTick
//
//  Reads the latest GitHub release. Nothing is downloaded or installed; the user is
//  only pointed to the release page.
//  AlpWare Studio — © 2026
//

import Foundation

public struct UpdateInfo: Equatable, Sendable {
    public let version: String
    public let pageURL: URL

    public static let repositoryURL = URL(string: "https://github.com/mahmutaunal/KeyTick")!
    public static let latestReleaseAPI = URL(string: "https://api.github.com/repos/mahmutaunal/KeyTick/releases/latest")!

    /// Parses GitHub's "latest release" response.
    public init?(releaseJSON data: Data) {
        struct Release: Decodable {
            let tag_name: String
            let html_url: String
        }
        guard let release = try? JSONDecoder().decode(Release.self, from: data) else { return nil }
        let version = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
        guard Self.components(version) != nil else { return nil }
        self.version = version
        // Only ever open this project's own pages, whatever the response says.
        let expected = Self.repositoryURL.absoluteString + "/releases/"
        pageURL = URL(string: release.html_url).flatMap { $0.absoluteString.hasPrefix(expected) ? $0 : nil }
            ?? Self.repositoryURL.appendingPathComponent("releases")
    }

    public func isNewer(than current: String) -> Bool {
        guard let new = Self.components(version), let old = Self.components(current) else { return false }
        for index in 0..<max(new.count, old.count) {
            let lhs = index < new.count ? new[index] : 0
            let rhs = index < old.count ? old[index] : 0
            if lhs != rhs { return lhs > rhs }
        }
        return false
    }

    private static func components(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        return parts.isEmpty || parts.contains(nil) ? nil : parts.compactMap { $0 }
    }
}
