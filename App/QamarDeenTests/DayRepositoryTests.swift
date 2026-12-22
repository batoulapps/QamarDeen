//
//  DayRepositoryTests.swift
//  QamarDeenTests
//

import CoreData
import Foundation
import Testing
@testable import QamarDeen

@Suite("Day keys")
struct DayKeyTests {

    private let utc = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test("A key is the date packed as yyyyMMdd")
    func encoding() {
        #expect(DayRepository.key(for: date(2026, 7, 22), calendar: utc) == 20_260_722)
        #expect(DayRepository.key(for: date(2010, 1, 1), calendar: utc) == 20_100_101)
    }

    @Test("Keys round-trip back to a date")
    func roundTrip() {
        let original = date(2026, 7, 22)
        let key = DayRepository.key(for: original, calendar: utc)
        let restored = DayRepository.date(fromKey: key, calendar: utc)

        #expect(restored != nil)
        #expect(utc.isDate(restored!, inSameDayAs: original))
    }

    @Test("Every hour of a day maps to the same key")
    func hoursCollapse() {
        let keys = Set((0..<24).map { DayRepository.key(for: date(2026, 3, 8, hour: $0), calendar: utc) })
        #expect(keys.count == 1)
    }

    @Test("Keys sort chronologically, so range predicates work")
    func ordering() {
        let earlier = DayRepository.key(for: date(2025, 12, 31), calendar: utc)
        let later = DayRepository.key(for: date(2026, 1, 1), calendar: utc)
        #expect(earlier < later)
    }

    /// The old app stored days as midnight `NSDate`s and shipped `BADSTFix` to
    /// repair rows that drifted across a daylight saving boundary. An integer
    /// key cannot drift.
    @Test("A daylight saving transition does not split a day in two")
    func daylightSaving() {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!

        // 8 March 2026 is a spring-forward date in the US.
        let beforeJump = newYork.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 1))!
        let afterJump = newYork.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 14))!

        #expect(
            DayRepository.key(for: beforeJump, calendar: newYork)
                == DayRepository.key(for: afterJump, calendar: newYork)
        )
    }
}

@Suite("Recording activity", .serialized)
@MainActor
struct RecordingTests {

    /// A throwaway in-memory stack, held for the test's lifetime.
    ///
    /// Stored rather than returned from a helper: Swift Testing builds a fresh
    /// instance per test, so this gives each one its own clean store. Returning
    /// `PersistenceController.inMemory().viewContext` from a function instead
    /// drops the controller — and the container owning the store — as soon as
    /// the expression ends, leaving a context whose fetches quietly find
    /// nothing.
    private let persistence = PersistenceController.inMemory()

    private var context: NSManagedObjectContext { persistence.viewContext }

    @Test("Reading a day that was never written does not create one")
    func readingDoesNotCreate() {
        #expect(DayRepository.day(for: .now, in: context) == nil)
        #expect(DayRepository.day(for: .now, in: context, createIfNeeded: true) != nil)
    }

    /// A day created but not yet saved has to be found by the next lookup.
    ///
    /// It wasn't: the fetch carried a `fetchLimit`, which stops Core Data
    /// merging the context's pending insertions into the result. Every edit
    /// made before a save therefore created its own `Day` row for the same
    /// date, which CloudKit would then dutifully sync as duplicates.
    @Test("An unsaved day is found again rather than duplicated")
    func unsavedDayIsReused() {
        let first = DayRepository.day(for: .now, in: context, createIfNeeded: true)
        let second = DayRepository.day(for: .now, in: context, createIfNeeded: true)

        #expect(first != nil)
        #expect(first === second)
        #expect(context.insertedObjects.filter { $0 is Day }.count == 1)
    }

    @Test("Successive edits before a save land on one day")
    func editsBeforeSaveShareADay() {
        DayRepository.setPrayer(.group, kind: .fajr, on: .now, in: context)
        DayRepository.setFast(.voluntary, on: .now, in: context)
        DayRepository.addCharity(.money, on: .now, in: context)

        #expect(context.insertedObjects.filter { $0 is Day }.count == 1)

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.totalPoints == 400 + 500 + 100)
    }

    @Test("A logged prayer scores and is read back")
    func loggingAPrayer() {
        DayRepository.setPrayer(.group, kind: .fajr, on: .now, in: context)

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.method(for: .fajr) == .group)
        #expect(day.prayerPoints == 400)
        #expect(day.method(for: .isha) == .none)
    }

    @Test("Re-logging a prayer replaces it instead of adding a second")
    func relogging() {
        DayRepository.setPrayer(.alone, kind: .fajr, on: .now, in: context)
        DayRepository.setPrayer(.group, kind: .fajr, on: .now, in: context)

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.prayerList.count == 1)
        #expect(day.prayerPoints == 400)
    }

    @Test("Clearing a prayer removes the row")
    func clearingAPrayer() {
        DayRepository.setPrayer(.alone, kind: .fajr, on: .now, in: context)
        DayRepository.setPrayer(.none, kind: .fajr, on: .now, in: context)

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.prayerList.isEmpty)
        #expect(day.prayerPoints == 0)
    }

    @Test("Fasting is one value a day, and clearing removes it")
    func fasting() {
        DayRepository.setFast(.voluntary, on: .now, in: context)

        var day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.fastKind == .voluntary)
        #expect(day.fastingPoints == 500)

        DayRepository.setFast(.none, on: .now, in: context)
        day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.fastKind == .none)
        #expect(day.fastingPoints == 0)
    }

    @Test("Charity accumulates within a day")
    func charityAccumulates() {
        DayRepository.addCharity(.smile, on: .now, in: context)
        DayRepository.addCharity(.smile, on: .now, in: context)
        DayRepository.addCharity(.money, on: .now, in: context)

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.charityList.count == 3)
        #expect(day.charityPoints == 25 + 25 + 100)
    }

    @Test("The daily reading is replaced, not duplicated")
    func dailyReadingIsSingular() {
        DayRepository.setDailyReading(
            AyahRange(startSurah: 1, startAyah: 1, endSurah: 1, endAyah: 7),
            on: .now, in: context
        )
        DayRepository.setDailyReading(
            AyahRange(startSurah: 2, startAyah: 1, endSurah: 2, endAyah: 11),
            on: .now, in: context
        )

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.readingList.count == 1)
        #expect(day.dailyReading?.ayahCount == 10)
        #expect(day.quranPoints == 20)
    }

    @Test("Extra passages sit alongside the daily reading")
    func exceptionalReadings() {
        DayRepository.setDailyReading(
            AyahRange(startSurah: 2, startAyah: 1, endSurah: 2, endAyah: 11),
            on: .now, in: context
        )
        DayRepository.addExceptionalReading(
            AyahRange(startSurah: 36, startAyah: 1, endSurah: 36, endAyah: 6),
            on: .now, in: context
        )

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.readingList.count == 2)
        #expect(day.dailyReading?.ayahCount == 10)
        #expect(day.exceptionalReadings.count == 1)
        #expect(day.quranPoints == 20 + 10)
    }

    @Test("A day's total sums every category")
    func totals() {
        DayRepository.setPrayer(.group, kind: .fajr, on: .now, in: context)   // 400
        DayRepository.setFast(.voluntary, on: .now, in: context)              // 500
        DayRepository.addCharity(.money, on: .now, in: context)               // 100
        DayRepository.setDailyReading(
            AyahRange(startSurah: 1, startAyah: 1, endSurah: 1, endAyah: 6),  // 5 ayahs = 10
            on: .now, in: context
        )

        let day = try! #require(DayRepository.day(for: .now, in: context))
        #expect(day.totalPoints == 400 + 500 + 100 + 10)
        #expect(day.hasActivity)
    }

    @Test("The next reading picks up after the last one recorded")
    func previousReadingPosition() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!

        DayRepository.setDailyReading(
            AyahRange(startSurah: 2, startAyah: 1, endSurah: 2, endAyah: 20),
            on: yesterday, in: context
        )

        let position = DayRepository.lastReadingPosition(before: .now, in: context)
        #expect(position?.surah == 2)
        #expect(position?.ayah == 20)
    }

    @Test("Days are isolated from one another")
    func daysAreIndependent() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!

        DayRepository.setPrayer(.group, kind: .fajr, on: .now, in: context)
        DayRepository.setPrayer(.late, kind: .fajr, on: yesterday, in: context)

        #expect(DayRepository.day(for: .now, in: context)?.prayerPoints == 400)
        #expect(DayRepository.day(for: yesterday, in: context)?.prayerPoints == 25)
    }
}
