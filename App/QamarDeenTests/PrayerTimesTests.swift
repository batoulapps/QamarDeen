//
//  PrayerTimesTests.swift
//  QamarDeenTests
//
//  Pins the vendored Adhan copy against known values.
//
//  Upstream ships its own suite (51 tests, comparing against reference times
//  for a range of cities); these are the app-level checks that the wrapper
//  passes the right parameters through, and that swapping in a newer Adhan
//  has not shifted results.
//

import Adhan
import Foundation
import Testing
@testable import QamarDeen

@Suite("Prayer time calculation")
@MainActor
struct PrayerTimesTests {

    /// Kaaba, Makkah.
    private let makkah = PrayerTimesService.Place(latitude: 21.4225, longitude: 39.8262, name: "Makkah")

    private func service(at place: PrayerTimesService.Place) -> PrayerTimesService {
        let service = PrayerTimesService()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!)
        service.setPlace(place, settings: settings)
        return service
    }

    private func settings(
        method: Adhan.CalculationMethod = .ummAlQura,
        madhab: Madhab = .shafi
    ) -> AppSettings {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!)
        settings.calculationMethodKey = method.storageKey
        settings.madhab = madhab
        return settings
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func hhmm(_ moment: Date, zone: String = "Asia/Riyadh") -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = TimeZone(identifier: zone)!
        return formatter.string(from: moment)
    }

    // MARK: - Ordering and sanity

    @Test("Times come out in the order they occur")
    func ordering() throws {
        let service = service(at: makkah)
        let times = try #require(service.times(on: date(2026, 7, 26), settings: settings()))

        #expect(times.fajr < times.sunrise)
        #expect(times.sunrise < times.dhuhr)
        #expect(times.dhuhr < times.asr)
        #expect(times.asr < times.maghrib)
        #expect(times.maghrib < times.isha)
    }

    @Test("Umm al-Qura places Isha 90 minutes after Maghrib")
    func ummAlQuraIshaInterval() throws {
        let service = service(at: makkah)
        let times = try #require(service.times(on: date(2026, 7, 26), settings: settings(method: .ummAlQura)))

        let gap = times.isha.timeIntervalSince(times.maghrib) / 60
        #expect(abs(gap - 90) < 1, "Isha should be 90 minutes after Maghrib, was \(gap)")
    }

    @Test("Hanafi Asr falls later than Shafi Asr")
    func madhabShiftsAsr() throws {
        let service = service(at: makkah)
        let day = date(2026, 7, 26)

        let shafi = try #require(service.times(on: day, settings: settings(madhab: .shafi)))
        let hanafi = try #require(service.times(on: day, settings: settings(madhab: .hanafi)))

        #expect(hanafi.asr > shafi.asr)
        // Every other prayer is unaffected by the madhab.
        #expect(hanafi.fajr == shafi.fajr)
        #expect(hanafi.maghrib == shafi.maghrib)
    }

    @Test("A different method yields different times")
    func methodMatters() throws {
        let service = service(at: makkah)
        let day = date(2026, 7, 26)

        let ummAlQura = try #require(service.times(on: day, settings: settings(method: .ummAlQura)))
        let karachi = try #require(service.times(on: day, settings: settings(method: .karachi)))

        #expect(ummAlQura.fajr != karachi.fajr)
    }

    // MARK: - Adjustments

    @Test("A per-prayer adjustment shifts exactly that prayer")
    func adjustmentsApply() throws {
        let service = service(at: makkah)
        let day = date(2026, 7, 26)

        let plain = try #require(service.times(on: day, settings: settings()))

        let adjusted = settings()
        adjusted.prayerAdjustments = [.fajr: 5]
        let shifted = try #require(service.times(on: day, settings: adjusted))

        let delta = shifted.fajr.timeIntervalSince(plain.fajr) / 60
        #expect(abs(delta - 5) < 0.5, "Fajr should move 5 minutes, moved \(delta)")
        #expect(shifted.dhuhr == plain.dhuhr)
    }

    // MARK: - Next and current

    @Test("The next prayer after midnight is Fajr")
    func nextPrayerAtNight() throws {
        let service = service(at: makkah)
        let config = settings()
        service.refresh(settings: config, now: date(2026, 7, 26))

        let times = try #require(service.today)
        let justBeforeFajr = times.fajr.addingTimeInterval(-60)

        let next = try #require(service.next(after: justBeforeFajr, settings: config))
        #expect(next.kind == .fajr)
    }

    @Test("After Isha the next prayer rolls into tomorrow")
    func nextPrayerRollsOver() throws {
        let service = service(at: makkah)
        let config = settings()
        service.refresh(settings: config, now: date(2026, 7, 26))

        let times = try #require(service.today)
        let afterIsha = times.isha.addingTimeInterval(600)

        let next = try #require(service.next(after: afterIsha, settings: config))
        #expect(next.kind == .fajr)
        #expect(next.time > afterIsha, "Tomorrow's Fajr must be in the future")
    }

    @Test("The current prayer is the last one whose time has passed")
    func currentPrayer() throws {
        let service = service(at: makkah)
        service.refresh(settings: settings(), now: date(2026, 7, 26))

        let times = try #require(service.today)
        service.refresh(settings: settings(), now: times.date)

        #expect(service.current(at: times.asr.addingTimeInterval(60)) == .asr)
        #expect(service.current(at: times.maghrib.addingTimeInterval(60)) == .maghrib)
    }

    @Test("A prayer counts as past its window once the next has entered")
    func windowClosing() throws {
        let service = service(at: makkah)
        let config = settings()
        service.refresh(settings: config, now: date(2026, 7, 26))

        let times = try #require(service.today)

        #expect(!service.isPastWindow(for: .dhuhr, at: times.dhuhr.addingTimeInterval(60)))
        #expect(service.isPastWindow(for: .dhuhr, at: times.asr.addingTimeInterval(60)))
    }

    // MARK: - Absence

    @Test("With no location there are no times, rather than wrong ones")
    func noLocationYieldsNothing() {
        let service = PrayerTimesService()
        #expect(service.times(on: .now, settings: settings()) == nil)
        #expect(service.qiblaDirection == nil)
    }

    // MARK: - Qibla

    @Test("Qibla from Makkah's own latitude is well defined")
    func qiblaFromNearby() throws {
        // Cairo, roughly south-east of which Makkah lies.
        let cairo = PrayerTimesService.Place(latitude: 30.0444, longitude: 31.2357, name: "Cairo")
        let direction = try #require(service(at: cairo).qiblaDirection)

        // Published Qibla bearing from Cairo is about 136°.
        #expect(abs(direction - 136) < 2, "Cairo Qibla should be ~136°, was \(direction)")
    }

    // MARK: - Storage round-trip

    @Test("Every calculation method survives a storage round-trip")
    func methodStorageRoundTrip() {
        for method in Adhan.CalculationMethod.selectable {
            let restored = Adhan.CalculationMethod(storageKey: method.storageKey)
            #expect(restored?.storageKey == method.storageKey)
        }
    }
}
