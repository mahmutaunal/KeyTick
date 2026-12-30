//
//  Localization.swift
//  KeyTick
//
//  Source strings are English; translations live in Resources/<language>.lproj.
//  AlpWare Studio — © 2026
//

import Foundation

/// "1 account" / "5 accounts", for use inside longer sentences.
public func accountCountText(_ count: Int) -> String {
    count == 1 ? String(localized: "1 account") : String(localized: "\(count) accounts")
}
