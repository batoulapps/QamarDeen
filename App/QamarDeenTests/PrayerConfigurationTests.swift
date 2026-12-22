//
//  PrayerConfigurationTests.swift
//  QamarDeenTests
//
//  The path the widget depends on: settings written by the app, read back
//  without the main actor.
//

import Adhan
import Foundation
import Testing
@testable import QamarDeen

@Suite("Shared prayer configuration")
struct PrayerConfigurationTests {

    /// An isolated defaults domain per test, so nothing touches real settings.
    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "test.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test("Settings written by the app are readable without the main actor")
    @MainActor
    func roundTripsThroughStorage() {
        let defaults = makeDefaults("roundtrip")
        let settings = AppSettings(defaults: defaults)

        settings.calculationMethodKey = Adhan.CalculationMethod.ummAlQura.storageKey
        settings.madhab = .hanafi
        settings.savedPlace = .init(latitude: 21.4225, longitude: 39.8262, name: "Makkah")
        settings.prayerAdjustments = [.fajr: 2, .isha: -3]

        // The nonisolated read is the one the widget performs.
        let configuration = AppSettings.loadPrayerConfiguration(from: defaults)

        #expect(configuration.method == .ummAlQura)
        #expect(configuration.madhab == .hanafi)
        #expect(configuration.place?.name == "Makkah")
        #expect(configuration.adjustments[PrayerKind.fajr.rawValue] == 2)
        #expect(configuration.adjustments[PrayerKind.isha.rawValue] == -3)
        #expect(configuration.isConfigured)
        #expect(AppSettings.hasPrayerTimes(in: defaults))
    }

    @Test("An unconfigured store yields no times rather than wrong ones")
    func unconfiguredIsEmpty() {
        let defaults = makeDefaults("empty")
        let configuration = AppSettings.loadPrayerConfiguration(from: defaults)

        #expect(!configuration.isConfigured)
        #expect(configuration.times(on: .now) == nil)
        #expect(configuration.next(after: .now) == nil)
        #expect(!AppSettings.hasPrayerTimes(in: defaults))
    }

    @Test("The shared configuration computes the same times as the app's service")
    @MainActor
    func matchesTheService() throws {
        let defaults = makeDefaults("parity")
        let settings = AppSettings(defaults: defaults)
        settings.calculationMethodKey = Adhan.CalculationMethod.egyptian.storageKey

        let place = PrayerTimesService.Place(latitude: 31.9539, longitude: 35.9106, name: "Amman")
        let service = PrayerTimesService()
        service.setPlace(place, settings: settings)

        let viaService = try #require(service.times(on: .now, settings: settings))
        let viaConfiguration = try #require(
            AppSettings.loadPrayerConfiguration(from: defaults).times(on: .now)
        )

        // Same arithmetic, two entry points — they must not drift.
        #expect(viaService == viaConfiguration)
    }

    @Test("Next prayer rolls into tomorrow once today's are past")
    func nextRollsOver() throws {
        var configuration = PrayerConfiguration(
            place: .init(latitude: 31.9539, longitude: 35.9106, name: "Amman"),
            method: .egyptian,
            madhab: .shafi,
            highLatitudeRule: nil,
            adjustments: [:]
        )

        let times = try #require(configuration.times(on: .now))
        // A moment after isha, so nothing remains today.
        let afterIsha = times.isha.addingTimeInterval(60)
        let next = try #require(configuration.next(after: afterIsha))

        #expect(next.time > afterIsha)
        // Qiyam is a window, not a scheduled moment, so it may legitimately be
        // next — but it must never hand back something already past.
        configuration.adjustments = [:]
    }
}

@Suite("Settings migration to the app group")
@MainActor
struct SettingsMigrationTests {

    /// Someone upgrading from a build that predates the widget has their
    /// preferences in the standard domain. Losing them would silently reset the
    /// calculation method and saved location.
    @Test("Existing settings are carried into the group")
    func migratesFromStandard() {
        let suite = "test.migration.\(UUID().uuidString)"
        let group = UserDefaults(suiteName: suite)!
        group.removePersistentDomain(forName: suite)
        defer { group.removePersistentDomain(forName: suite) }

        let standard = UserDefaults.standard
        let marker = "PrayerCalculationMethod"
        let original = standard.string(forKey: marker)
        standard.set("ummAlQura", forKey: marker)
        defer {
            if let original { standard.set(original, forKey: marker) }
            else { standard.removeObject(forKey: marker) }
        }

        _ = AppSettings(defaults: group)

        #expect(group.string(forKey: marker) == "ummAlQura")
    }

    @Test("Migration never overwrites what the group already holds")
    func doesNotClobber() {
        let suite = "test.noclobber.\(UUID().uuidString)"
        let group = UserDefaults(suiteName: suite)!
        group.removePersistentDomain(forName: suite)
        defer { group.removePersistentDomain(forName: suite) }

        let marker = "PrayerCalculationMethod"
        group.set("egyptian", forKey: marker)

        let standard = UserDefaults.standard
        let original = standard.string(forKey: marker)
        standard.set("ummAlQura", forKey: marker)
        defer {
            if let original { standard.set(original, forKey: marker) }
            else { standard.removeObject(forKey: marker) }
        }

        _ = AppSettings(defaults: group)

        #expect(group.string(forKey: marker) == "egyptian")
    }
}
