//
//  SettingsSync.swift
//  QamarDeen
//
//  Carrying preferences between a user's devices.
//

import Foundation
import OSLog

/// Mirrors settings into iCloud's key-value store.
///
/// Separate from the Core Data sync, which carries the *history*. Preferences
/// are a handful of small values that every device wants the newest of, which is
/// exactly what `NSUbiquitousKeyValueStore` is for — using CloudKit records for
/// them would be heavier and slower for no gain.
///
/// Two rules, both learned from what these values are:
///
/// - The local store stays the source of truth for reading. iCloud is a mirror,
///   so a device with no iCloud account behaves normally rather than losing its
///   settings.
/// - Some keys are deliberately **not** synced. The saved location is the
///   obvious one: a phone in Amman and an iPad in London should not fight over
///   which city computes prayer times, and silently moving someone's prayer
///   times to another country would be worse than not syncing at all.
@MainActor
final class SettingsSync {

    static let shared = SettingsSync()

    private let cloud = NSUbiquitousKeyValueStore.default
    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "settings-sync")
    private var observer: NSObjectProtocol?

    /// The store being mirrored, held so the notification handler does not have
    /// to capture it — `UserDefaults` is not `Sendable` and cannot cross into
    /// the actor from the notification queue.
    private var mirrored: UserDefaults?

    /// Called when iCloud brings in a change, so the app can reload.
    var onRemoteChange: (() -> Void)?

    private init() {}

    /// Keys that follow the user between devices.
    ///
    /// Everything about *how* things are calculated and displayed, and nothing
    /// about *where* this particular device is.
    static let syncedKeys: Set<String> = [
        "IsMale", "IsSevenDays", "ArabicMode", "QuranApp", "ProtectionEnabled",
        "PrayerCalculationMethod", "PrayerMadhab", "PrayerHighLatitudeRule",
        "PrayerAdjustments", "PrayerReminderDelayMinutes",
        "HijriOffset", "RemindersEnabled", "PrayerRemindersEnabled",
        "PrayerReminderTimes", "DailyReviewEnabled", "DailyReviewHour",
        "DailyReviewMinute", "FastingRemindersEnabled",
        "SuhoorRemindersEnabled", "SuhoorLeadMinutes",
        "KhatmStartDate", "KhatmTargetDate",
    ]

    /// Deliberately excluded, with reasons:
    ///
    /// - `PrayerSavedPlace` — devices are in different places; see above.
    /// - `PrayerTimesDeclined` — dismissing setup on one device should not
    ///   silence the offer on a device that has never asked.
    /// - `DidMigrateSettingsToAppGroup` — a local bookkeeping flag.
    static let localOnlyKeys: Set<String> = [
        "PrayerSavedPlace", "PrayerTimesDeclined", "DidMigrateSettingsToAppGroup",
    ]

    // MARK: - Lifecycle

    func start(mirroring defaults: UserDefaults) {
        mirrored = defaults

        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud,
            queue: .main
        ) { [weak self] notification in
            // Only the keys that actually changed, so a remote update does not
            // stamp every local value.
            let changed = notification.userInfo?[
                NSUbiquitousKeyValueStoreChangedKeysKey
            ] as? [String] ?? []

            MainActor.assumeIsolated {
                guard let self, let store = self.mirrored else { return }
                self.pullFromCloud(keys: changed, into: store)
            }
        }

        cloud.synchronize()
        pullFromCloud(keys: Array(Self.syncedKeys), into: defaults)
    }

    // No `deinit`: this is a lifetime singleton, and a nonisolated deinit
    // cannot touch main-actor state anyway. The observer lives as long as the
    // process, which is exactly as long as it is wanted.

    // MARK: - Moving values

    /// Copies a locally changed value up. Call after writing a setting.
    func push(key: String, from defaults: UserDefaults) {
        guard Self.syncedKeys.contains(key) else { return }

        if let value = defaults.object(forKey: key) {
            cloud.set(value, forKey: key)
        } else {
            cloud.removeObject(forKey: key)
        }
    }

    /// Pushes everything currently set. Used on first run so a fresh device
    /// with settings already configured seeds iCloud rather than staying silent.
    func pushAll(from defaults: UserDefaults) {
        for key in Self.syncedKeys {
            push(key: key, from: defaults)
        }
    }

    private func pullFromCloud(keys: [String], into defaults: UserDefaults) {
        var applied = 0

        for key in keys where Self.syncedKeys.contains(key) {
            guard let value = cloud.object(forKey: key) else { continue }
            defaults.set(value, forKey: key)
            applied += 1
        }

        if applied > 0 {
            logger.info("Applied \(applied) settings from iCloud")
            onRemoteChange?()
        }
    }
}
