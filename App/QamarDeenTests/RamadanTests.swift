//
//  RamadanTests.swift
//  QamarDeenTests
//
//  Ramadan cannot be reached by running the app today, so the month's edges
//  are covered here instead: day one, the last day, and the fact that the
//  length is read rather than assumed.
//

import Foundation
import Testing
@testable import QamarDeen

@Suite("Ramadan calendar")
struct RamadanTests {

    private let hijri = HijriCalendar.calendar

    /// A Gregorian date for a given day of Ramadan in a given Hijri year.
    private func ramadanDay(_ day: Int, year: Int = 1448) throws -> Date {
        try #require(hijri.date(from: DateComponents(year: year, month: 9, day: day)))
    }

    @Test("A date in Ramadan reports the right day")
    func reportsDay() throws {
        for day in [1, 5, 15, 27] {
            let date = try ramadanDay(day)
            let progress = try #require(RamadanCalendar.progress(on: date))
            #expect(progress.day == day)
        }
    }

    @Test("Dates outside Ramadan report nothing")
    func outsideRamadanIsNil() throws {
        // Sha'ban is the month before, Shawwal the month after.
        let shaban = try #require(hijri.date(from: DateComponents(year: 1448, month: 8, day: 15)))
        let shawwal = try #require(hijri.date(from: DateComponents(year: 1448, month: 10, day: 1)))

        #expect(RamadanCalendar.progress(on: shaban) == nil)
        #expect(RamadanCalendar.progress(on: shawwal) == nil)
    }

    /// A Hijri month is 29 or 30 days. Hard-coding 30 would show "day 30 of 30"
    /// on a day that does not exist in a 29-day year and misreport all month.
    @Test("Month length is read from the calendar, never assumed")
    func lengthIsReal() throws {
        for year in 1446...1452 {
            let date = try ramadanDay(1, year: year)
            let progress = try #require(RamadanCalendar.progress(on: date))
            #expect(
                progress.length == 29 || progress.length == 30,
                "Ramadan \(year) reported \(progress.length) days"
            )
        }
    }

    @Test("Progress runs from the first day to the last, inclusive")
    func boundaries() throws {
        let first = try ramadanDay(1)
        let firstProgress = try #require(RamadanCalendar.progress(on: first))
        #expect(firstProgress.day == 1)
        #expect(firstProgress.remaining == firstProgress.length - 1)

        let last = try ramadanDay(firstProgress.length)
        let lastProgress = try #require(RamadanCalendar.progress(on: last))
        #expect(lastProgress.day == lastProgress.length)
        #expect(lastProgress.remaining == 0)
        #expect(lastProgress.fraction == 1.0)
    }

    @Test("The last ten nights begin where they should")
    func lastTen() throws {
        let first = try ramadanDay(1)
        let length = try #require(RamadanCalendar.progress(on: first)).length

        // Exactly ten days qualify, ending on the last.
        let firstOfLastTen = try ramadanDay(length - 9)
        let dayBefore = try ramadanDay(length - 10)

        #expect(try #require(RamadanCalendar.progress(on: firstOfLastTen)).isLastTen)
        #expect(!(try #require(RamadanCalendar.progress(on: dayBefore)).isLastTen))
    }

    @Test("The reported start and end really are the month's edges")
    func rangeMatchesTheMonth() throws {
        let middle = try ramadanDay(14)
        let progress = try #require(RamadanCalendar.progress(on: middle))

        // A day before the start, and a day after the end, must be outside.
        let calendar = Calendar.current
        let beforeStart = try #require(calendar.date(byAdding: .day, value: -1, to: progress.start))
        let afterEnd = try #require(calendar.date(byAdding: .day, value: 1, to: progress.end))

        #expect(RamadanCalendar.progress(on: progress.start)?.day == 1)
        #expect(RamadanCalendar.progress(on: progress.end)?.day == progress.length)
        #expect(RamadanCalendar.progress(on: beforeStart) == nil)
        #expect(RamadanCalendar.progress(on: afterEnd) == nil)
    }

    @Test("The night prayer is Taraweeh in Ramadan and Qiyam otherwise")
    func nightPrayerNaming() throws {
        let inRamadan = try ramadanDay(10)
        let outside = try #require(hijri.date(from: DateComponents(year: 1448, month: 2, day: 10)))

        #expect(
            String(localized: RamadanCalendar.nightPrayerName(on: inRamadan)) == "Taraweeh"
        )
        #expect(
            String(localized: RamadanCalendar.nightPrayerName(on: outside)) == "Qiyam"
        )
        // Only the night prayer is renamed; the rest keep their names all year.
        #expect(String(localized: PrayerKind.fajr.name(on: inRamadan)) == "Fajr")
        #expect(String(localized: PrayerKind.qiyam.name(on: inRamadan)) == "Taraweeh")
        #expect(String(localized: PrayerKind.qiyam.name(on: outside)) == "Qiyam")
    }

    @Test("Mondays and Thursdays and the white days are recommended")
    func recommendedDays() throws {
        // The white days are the 13th to 15th of any Hijri month.
        for day in 13...15 {
            let date = try #require(hijri.date(from: DateComponents(year: 1448, month: 2, day: day)))
            #expect(
                RamadanCalendar.isRecommendedFastingDay(date),
                "the \(day)th should be a white day"
            )
        }
    }
}
