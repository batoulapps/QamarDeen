//
//  JuzTests.swift
//  QamarDeenTests
//
//  Juz boundaries and khatm arithmetic.
//

import CoreData
import Foundation
import Testing
@testable import QamarDeen

@Suite("Juz boundaries")
struct JuzTests {

    @Test("There are thirty, numbered in order")
    func thirtyInOrder() {
        #expect(Juz.all.count == 30)
        #expect(Juz.all.map(\.number) == Array(1...30))
    }

    @Test("Boundaries advance and never go backwards")
    func monotonic() {
        let positions = Juz.all.map(\.startPosition)
        #expect(positions == positions.sorted())
        #expect(Set(positions).count == 30, "two juz start at the same ayah")
    }

    @Test("The first begins at the first ayah and the last reaches the end")
    func coversTheWholeQuran() throws {
        #expect(Juz.all.first?.startPosition == 1)

        let last = try #require(Juz.all.last)
        #expect(last.range.endSurah == 114)
        #expect(last.range.endAyah == 6)

        // Every ayah belongs to exactly one juz.
        let total = Juz.all.reduce(0) { $0 + $1.ayahCount }
        #expect(total == Quran.shared.totalAyahs)
    }

    /// The known landmarks — a juz that started at the wrong ayah would still
    /// be monotonic and still sum correctly, so the actual values matter.
    @Test("Known boundaries are where they should be", arguments: [
        (juz: 1,  surah: 1,  ayah: 1),
        (juz: 2,  surah: 2,  ayah: 142),
        (juz: 3,  surah: 2,  ayah: 253),
        (juz: 15, surah: 17, ayah: 1),
        (juz: 29, surah: 67, ayah: 1),
        (juz: 30, surah: 78, ayah: 1),
    ])
    func knownBoundaries(juz: Int, surah: Int, ayah: Int) throws {
        let entry = try #require(Juz.all.first { $0.number == juz })
        #expect(entry.startSurah == surah)
        #expect(entry.startAyah == ayah)
    }

    @Test("A position resolves to the juz containing it")
    func lookupByPosition() throws {
        // First ayah of the Quran.
        #expect(Juz.containing(surah: 1, ayah: 1)?.number == 1)
        // Just before the second juz begins.
        #expect(Juz.containing(surah: 2, ayah: 141)?.number == 1)
        // Exactly where it begins.
        #expect(Juz.containing(surah: 2, ayah: 142)?.number == 2)
        // The very last ayah.
        #expect(Juz.containing(surah: 114, ayah: 6)?.number == 30)
    }

    @Test("Out-of-range positions resolve to nothing")
    func lookupOutOfRange() {
        #expect(Juz.containing(position: 0) == nil)
        #expect(Juz.containing(position: Quran.shared.totalAyahs + 1) == nil)
        #expect(Juz.containing(surah: 0, ayah: 1) == nil)
    }
}

@Suite("Quran position arithmetic")
struct QuranPositionTests {

    @Test("Position and location are inverses of each other")
    func roundTrips() throws {
        for position in [1, 7, 8, 293, 3000, 6236] {
            let location = try #require(Quran.shared.location(at: position))
            let back = try #require(
                Quran.shared.absolutePosition(surah: location.surah, ayah: location.ayah)
            )
            #expect(back == position)
        }
    }

    @Test("Known positions land on the right ayah")
    func knownPositions() throws {
        // Al-Fatiha is seven ayahs, so position 8 opens Al-Baqara.
        let eighth = try #require(Quran.shared.location(at: 8))
        #expect(eighth.surah == 2)
        #expect(eighth.ayah == 1)

        let last = try #require(Quran.shared.location(at: 6236))
        #expect(last.surah == 114)
        #expect(last.ayah == 6)
    }

    @Test("Out-of-range positions resolve to nothing")
    func outOfRange() {
        #expect(Quran.shared.location(at: 0) == nil)
        #expect(Quran.shared.location(at: 6237) == nil)
    }
}

@Suite("Khatm progress", .serialized)
@MainActor
struct KhatmTests {

    private func makeContext() -> NSManagedObjectContext {
        PersistenceController.inMemory().viewContext
    }

    @Test("Progress is the furthest point reached, not the sum of what was read")
    func furthestNotSum() {
        let context = makeContext()
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -3, to: .now)!

        // Read ahead, then re-read something earlier. Re-reading is not
        // progress — otherwise Al-Fatiha six thousand times would finish the
        // Quran.
        DayRepository.setDailyReading(
            AyahRange(startSurah: 1, startAyah: 1, endSurah: 2, endAyah: 100),
            on: calendar.date(byAdding: .day, value: -2, to: .now)!, in: context
        )
        DayRepository.setDailyReading(
            AyahRange(startSurah: 1, startAyah: 1, endSurah: 1, endAyah: 7),
            on: .now, in: context
        )

        let progress = Khatm.progress(startDate: start, targetDate: nil, in: context)
        let expected = Quran.shared.absolutePosition(surah: 2, ayah: 100)

        #expect(progress.position == expected)
    }

    @Test("Readings before the start date do not count")
    func startDateIsRespected() {
        let context = makeContext()
        let calendar = Calendar.current

        DayRepository.setDailyReading(
            AyahRange(startSurah: 1, startAyah: 1, endSurah: 5, endAyah: 1),
            on: calendar.date(byAdding: .day, value: -10, to: .now)!, in: context
        )

        let progress = Khatm.progress(
            startDate: calendar.date(byAdding: .day, value: -2, to: .now)!,
            targetDate: nil,
            in: context
        )
        #expect(progress.position == 0)
    }

    @Test("A fresh khatm reports no pace rather than dividing by zero")
    func freshKhatm() {
        let progress = KhatmProgress(startDate: .now, position: 0, targetDate: nil)

        #expect(progress.fraction == 0)
        #expect(progress.daysElapsed() == 1)
        #expect(progress.averagePace() == 0)
        #expect(progress.projectedCompletion() == nil)
        #expect(!progress.isComplete)
    }

    @Test("Pace and projection follow from what has been read")
    func paceAndProjection() throws {
        let calendar = Calendar.current
        // Ten days in, a tenth of the way through.
        let start = calendar.date(byAdding: .day, value: -9, to: .now)!
        let progress = KhatmProgress(
            startDate: start,
            position: Quran.shared.totalAyahs / 10,
            targetDate: nil
        )

        #expect(progress.daysElapsed() == 10)
        #expect(abs(progress.averagePace() - Double(Quran.shared.totalAyahs) / 100) < 1)

        // At a tenth per ten days, ninety more days remain.
        let finish = try #require(progress.projectedCompletion())
        let daysOut = calendar.dateComponents([.day], from: .now, to: finish).day ?? 0
        #expect(daysOut >= 88 && daysOut <= 92, "projected \(daysOut) days out")
    }

    @Test("A target date yields the pace needed to meet it")
    func requiredPace() throws {
        let calendar = Calendar.current
        let progress = KhatmProgress(
            startDate: .now,
            position: 0,
            targetDate: calendar.date(byAdding: .day, value: 30, to: .now)
        )

        let required = try #require(progress.requiredPace())
        // The whole Quran in thirty days is a juz a day.
        #expect(abs(required - Double(Quran.shared.totalAyahs) / 30) < 1)
        #expect(progress.isOnTrack() == false, "nothing read yet cannot be on track")
    }

    @Test("A target already past asks for everything remaining, not a negative")
    func targetInThePast() throws {
        let progress = KhatmProgress(
            startDate: Date(timeIntervalSinceNow: -86_400 * 10),
            position: 1000,
            targetDate: Date(timeIntervalSinceNow: -86_400)
        )

        let required = try #require(progress.requiredPace())
        #expect(required == Double(progress.remaining))
        #expect(required > 0)
    }

    @Test("Completion is reported once the last ayah is reached")
    func completion() {
        let progress = KhatmProgress(
            startDate: Date(timeIntervalSinceNow: -86_400 * 30),
            position: Quran.shared.totalAyahs,
            targetDate: nil
        )

        #expect(progress.isComplete)
        #expect(progress.fraction == 1)
        #expect(progress.remaining == 0)
        #expect(progress.projectedCompletion() == nil, "nothing left to project")
        #expect(progress.currentJuz?.number == 30)
    }
}
