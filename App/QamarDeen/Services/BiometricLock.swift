//
//  BiometricLock.swift
//  QamarDeen
//

import LocalAuthentication
import OSLog

/// Face ID / Touch ID / passcode gate for the optional app lock.
///
/// The 2010 app kept a four-digit code in `Settings.plist` in the clear and
/// compared it in the app delegate. This hands the whole problem to the system
/// instead — nothing secret is stored, so there is nothing to leak.
enum BiometricLock {

    private static let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "lock")

    /// Whether the device can authenticate at all. If it can't — no passcode
    /// set — the caller should let the user straight in rather than locking
    /// them out of their own history permanently.
    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            logger.notice("No authentication available; unlocking")
            return true
        }

        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            logger.notice("Authentication failed: \(error.localizedDescription)")
            return false
        }
    }
}
