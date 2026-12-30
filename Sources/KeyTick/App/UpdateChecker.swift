//
//  UpdateChecker.swift
//  KeyTick
//
//  The only network request in KeyTick. It runs when the user presses the button, or
//  once a day if they turned automatic checks on (off by default).
//  AlpWare Studio — © 2026
//

import Foundation
import KeyTickCore

@MainActor
final class UpdateChecker: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case noRelease
        case failed
    }

    static let shared = UpdateChecker()

    @Published private(set) var state: State = .idle
    @Published private(set) var available: UpdateInfo?
    @Published var checksAutomatically: Bool {
        didSet {
            UserDefaults.standard.set(checksAutomatically, forKey: Keys.automatic)
            if checksAutomatically { Task { await checkIfDue() } }
        }
    }

    private enum Keys {
        static let automatic = "keytick.updates.automatic"
        static let lastCheck = "keytick.updates.lastCheck"
    }

    private init() {
        checksAutomatically = UserDefaults.standard.bool(forKey: Keys.automatic)
    }

    func checkIfDue() async {
        guard checksAutomatically else { return }
        let last = UserDefaults.standard.object(forKey: Keys.lastCheck) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 86_400 else { return }
        await check()
    }

    func check() async {
        guard state != .checking else { return }
        state = .checking
        UserDefaults.standard.set(Date(), forKey: Keys.lastCheck)

        // Ephemeral and with a plain User-Agent: no cookies, cache or system details are sent.
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: UpdateInfo.latestReleaseAPI, timeoutInterval: 15)
        request.setValue("KeyTick", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await session.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode else {
            state = .failed
            return
        }
        if status == 404 {
            state = .noRelease
            return
        }
        guard status == 200, let latest = UpdateInfo(releaseJSON: data) else {
            state = .failed
            return
        }
        available = latest.isNewer(than: AppBranding.version) ? latest : nil
        state = available == nil ? .upToDate : .idle
    }
}
