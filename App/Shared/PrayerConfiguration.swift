//
//  PrayerConfiguration.swift
//  QamarDeen
//
//  The inputs a prayer timetable needs, as a plain value.
//

import Adhan
import Foundation

/// Everything required to compute prayer times, readable from anywhere.
///
/// `AppSettings` and `PrayerTimesService` are `@MainActor` because they drive
/// SwiftUI. A widget timeline provider is not on the main actor, and hopping
/// there just to read six stored values would be silly. This is the same
/// configuration as an immutable, `Sendable` snapshot, so the widget can load
/// it and compute a timetable off the main actor, while the app keeps its
/// observable service on top of the same arithmetic.
struct PrayerConfiguration: Sendable, Equatable {

    var place: PrayerTimesService.Place?
    var method: Adhan.CalculationMethod
    var madhab: Madhab
    var highLatitudeRule: HighLatitudeRule?
    var adjustments: [Int16: Int]

    var isConfigured: Bool { place != nil }

    // MARK: - Computing

    /// The day's times, or `nil` without a place, or where Adhan cannot solve —
    /// which genuinely happens at extreme latitudes.
    func times(on date: Date, calendar: Calendar = .current) -> PrayerTimesService.DayTimes? {
        guard let place else { return nil }

        var parameters = method.params
        parameters.madhab = madhab
        parameters.highLatitudeRule = highLatitudeRule ?? .recommended(for: place.coordinates)
        parameters.adjustments = PrayerAdjustments(
            fajr: adjustments[PrayerKind.fajr.rawValue] ?? 0,
            sunrise: adjustments[PrayerKind.shuruq.rawValue] ?? 0,
            dhuhr: adjustments[PrayerKind.dhuhr.rawValue] ?? 0,
            asr: adjustments[PrayerKind.asr.rawValue] ?? 0,
            maghrib: adjustments[PrayerKind.maghrib.rawValue] ?? 0,
            isha: adjustments[PrayerKind.isha.rawValue] ?? 0
        )

        guard let computed = PrayerTimes(
            coordinates: place.coordinates,
            date: calendar.dateComponents([.year, .month, .day], from: date),
            calculationParameters: parameters
        ) else { return nil }

        let sunnah = SunnahTimes(from: computed)

        return PrayerTimesService.DayTimes(
            date: calendar.startOfDay(for: date),
            fajr: computed.fajr,
            sunrise: computed.sunrise,
            dhuhr: computed.dhuhr,
            asr: computed.asr,
            maghrib: computed.maghrib,
            isha: computed.isha,
            middleOfNight: sunnah?.middleOfTheNight,
            lastThirdOfNight: sunnah?.lastThirdOfTheNight
        )
    }

    /// The next prayer at or after `moment`, looking into tomorrow if today's
    /// are all past.
    func next(after moment: Date, calendar: Calendar = .current) -> (kind: PrayerKind, time: Date)? {
        for dayOffset in 0...1 {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: moment),
                  let times = times(on: date, calendar: calendar)
            else { continue }

            if let hit = times.ordered.first(where: { $0.time > moment }) {
                return hit
            }
        }
        return nil
    }
}
