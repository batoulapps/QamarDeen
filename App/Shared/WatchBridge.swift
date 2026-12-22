//
//  WatchBridge.swift
//  QamarDeen
//
//  Getting settings to the watch, and logged prayers back.
//

import Foundation
import Observation
import OSLog
import WatchConnectivity

/// The link between the phone app and the watch app.
///
/// **App groups do not span devices.** The group that lets the iOS widget read
/// the app's settings is shared storage within one phone; the watch is a
/// separate device with its own container and can see none of it. Everything
/// the watch needs has to be sent, which is what this does.
///
/// Two channels, chosen for two different jobs:
///
/// - Settings go by `updateApplicationContext`, which keeps only the latest
///   value. Losing an intermediate state does not matter — only the current
///   configuration does — and it costs nothing when nothing has changed.
/// - Logged prayers go by `transferUserInfo`, which queues and delivers in
///   order even when the counterpart is unreachable. A prayer logged on the
///   wrist with the phone in another room must not evaporate.
@MainActor
@Observable
final class WatchBridge: NSObject {

    static let shared = WatchBridge()

    /// The configuration last received from the phone. Watch side only.
    private(set) var receivedConfiguration: TransferredConfiguration?

    private(set) var isReachable = false
    private(set) var isPaired = false

    /// Called on the phone when the watch sends a logged prayer.
    var onPrayerLogged: ((_ dayKey: Int64, _ kind: PrayerKind, _ method: PrayerMethod) -> Void)?

    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "watch-bridge")

    private var session: WCSession? {
        WCSession.isSupported() ? .default : nil
    }

    private override init() {
        super.init()
    }

    func activate() {
        guard let session else {
            logger.notice("WatchConnectivity is not supported here")
            return
        }
        session.delegate = self
        session.activate()
    }

    // MARK: - Phone to watch

    /// Sends the current prayer configuration. Cheap to call often — the
    /// framework drops it if nothing changed.
    ///
    /// Safe to call before the session finishes activating. `activate()` is
    /// asynchronous, so a send issued immediately after it would be dropped —
    /// which is exactly what happened on launch, leaving the watch with no
    /// configuration until some later change happened to re-send it. Anything
    /// sent too early is held and flushed once activation completes.
    func sendConfiguration(_ settings: AppSettings) {
        let payload = TransferredConfiguration(
            methodKey: settings.calculationMethodKey,
            madhabRaw: settings.madhab.rawValue,
            hijriOffset: settings.hijriOffset,
            showsShuruq: settings.showsShuruq,
            latitude: settings.savedPlace?.latitude,
            longitude: settings.savedPlace?.longitude,
            placeName: settings.savedPlace?.name
        )

        guard let session, session.activationState == .activated else {
            pendingConfiguration = payload
            return
        }
        send(payload, over: session)
    }

    /// Held until the session is ready to take it.
    private var pendingConfiguration: TransferredConfiguration?

    private func send(_ payload: TransferredConfiguration, over session: WCSession) {
        do {
            try session.updateApplicationContext(payload.dictionary)
            pendingConfiguration = nil
        } catch {
            logger.error("Could not send configuration: \(error.localizedDescription)")
        }
    }

    /// Called once activation finishes, to release anything queued too early.
    fileprivate func flushPendingConfiguration() {
        guard let pendingConfiguration,
              let session,
              session.activationState == .activated
        else { return }
        send(pendingConfiguration, over: session)
    }

    // MARK: - Watch to phone

    /// Queues a logged prayer for the phone. Survives the phone being away.
    func sendLoggedPrayer(dayKey: Int64, kind: PrayerKind, method: PrayerMethod) {
        guard let session else { return }
        session.transferUserInfo(Self.payload(dayKey: dayKey, kind: kind, method: method))
    }

    /// The wire format for a logged prayer, kept beside its parser so the two
    /// cannot drift apart.
    nonisolated static func payload(
        dayKey: Int64, kind: PrayerKind, method: PrayerMethod
    ) -> [String: Any] {
        [
            Key.kind: "prayer",
            Key.dayKey: dayKey,
            Key.prayerKind: Int(kind.rawValue),
            Key.prayerMethod: Int(method.rawValue),
        ]
    }

    // MARK: - Payload keys

    fileprivate enum Key {
        static let kind = "kind"
        static let dayKey = "dayKey"
        static let prayerKind = "prayerKind"
        static let prayerMethod = "prayerMethod"
    }

    /// Applies an already-parsed log. Taking typed values rather than the raw
    /// dictionary is what lets the delegate hand this across actors: a
    /// `[String: Any]` is not `Sendable`, so the parsing has to happen on the
    /// delegate's side of the hop.
    fileprivate func applyLoggedPrayer(dayKey: Int64, kind: PrayerKind, method: PrayerMethod) {
        onPrayerLogged?(dayKey, kind, method)
    }

    fileprivate func apply(configuration: TransferredConfiguration) {
        receivedConfiguration = configuration
    }

    /// Pulls a logged prayer out of a payload. Nonisolated so the delegate can
    /// call it before crossing to the main actor.
    nonisolated static func parseLoggedPrayer(
        from userInfo: [String: Any]
    ) -> (dayKey: Int64, kind: PrayerKind, method: PrayerMethod)? {
        guard userInfo["kind"] as? String == "prayer",
              let dayKey = userInfo["dayKey"] as? Int64,
              let rawKind = userInfo["prayerKind"] as? Int,
              let rawMethod = userInfo["prayerMethod"] as? Int,
              let kind = PrayerKind(rawValue: Int16(rawKind)),
              let method = PrayerMethod(rawValue: Int16(rawMethod))
        else { return nil }

        return (dayKey, kind, method)
    }
}

// MARK: - Transferred configuration

/// What the watch needs in order to compute prayer times by itself.
///
/// Sent as a plain dictionary rather than encoded data: `WCSession` only
/// accepts property-list types, and keeping it flat means a future field can
/// arrive at an older build without failing to decode the whole payload.
struct TransferredConfiguration: Equatable, Sendable {

    var methodKey: String?
    var madhabRaw: Int
    var hijriOffset: Int
    var showsShuruq: Bool
    var latitude: Double?
    var longitude: Double?
    var placeName: String?

    var dictionary: [String: Any] {
        var result: [String: Any] = [
            "madhab": madhabRaw,
            "hijriOffset": hijriOffset,
            "showsShuruq": showsShuruq,
        ]
        result["method"] = methodKey
        result["latitude"] = latitude
        result["longitude"] = longitude
        result["placeName"] = placeName
        return result
    }

    init(
        methodKey: String?,
        madhabRaw: Int,
        hijriOffset: Int,
        showsShuruq: Bool,
        latitude: Double?,
        longitude: Double?,
        placeName: String?
    ) {
        self.methodKey = methodKey
        self.madhabRaw = madhabRaw
        self.hijriOffset = hijriOffset
        self.showsShuruq = showsShuruq
        self.latitude = latitude
        self.longitude = longitude
        self.placeName = placeName
    }

    init(dictionary: [String: Any]) {
        methodKey = dictionary["method"] as? String
        madhabRaw = dictionary["madhab"] as? Int ?? 1
        hijriOffset = dictionary["hijriOffset"] as? Int ?? 0
        showsShuruq = dictionary["showsShuruq"] as? Bool ?? false
        latitude = dictionary["latitude"] as? Double
        longitude = dictionary["longitude"] as? Double
        placeName = dictionary["placeName"] as? String
    }
}

// MARK: - WCSessionDelegate

/// Every callback here arrives on `WCSession`'s own background queue, never the
/// main thread. That rules out `MainActor.assumeIsolated`, which asserts it is
/// already on the main actor and traps outright when it is not — the app
/// crashed on launch before this was a `Task { @MainActor in }` hop.
///
/// Values are parsed on this side of the hop because `[String: Any]` is not
/// `Sendable` and cannot cross it.
extension WatchBridge: WCSessionDelegate {

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith state: WCSessionActivationState,
        error: (any Error)?
    ) {
        let reachable = session.isReachable
        #if os(iOS)
        let paired = session.isPaired
        #else
        let paired = true
        #endif
        // The context that arrived while this side was not yet listening.
        let raw = session.receivedApplicationContext
        let pending = raw.isEmpty ? nil : TransferredConfiguration(dictionary: raw)

        let message = error?.localizedDescription

        Task { @MainActor in
            self.isReachable = reachable
            self.isPaired = paired
            if let pending { self.apply(configuration: pending) }
            // Release anything queued before the session was ready.
            self.flushPendingConfiguration()
            if let message {
                self.logger.error("Activation failed: \(message)")
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let parsed = TransferredConfiguration(dictionary: context)
        Task { @MainActor in self.apply(configuration: parsed) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let log = Self.parseLoggedPrayer(from: userInfo) else {
            logger.error("Unrecognised payload from the watch")
            return
        }
        Task { @MainActor in
            self.applyLoggedPrayer(dayKey: log.dayKey, kind: log.kind, method: log.method)
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in self.isReachable = reachable }
    }

    #if os(iOS)
    // Required on iOS so the session can be handed to a newly paired watch.
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
    #endif
}
