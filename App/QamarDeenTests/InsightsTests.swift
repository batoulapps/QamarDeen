//
//  InsightsTests.swift
//  QamarDeenTests
//

import CoreData
import Foundation
import Testing
@testable import QamarDeen

@Suite("Insights", .serialized)
@MainActor
struct InsightsTests {

    private func makeContext() -> NSManagedObjectContext {
        PersistenceController.inMemory().viewContext
    }

    private let fivePrayers: [PrayerKind] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    // MARK: - Consistency

    @Test("Consistency counts what was recorded, per prayer")
    func countsRecorded() throws {
        let context = makeContext()
        let calendar = Calendar.current

        // Three days: dhuhr every day, fajr only once.
        for offset in 0..<3 {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            DayRepository.setPrayer(.group, kind: .dhuhr, on: date, in: context)
            if offset == 0 {
                DayRepository.setPrayer(.alone, kind: .fajr, on: date, in: context)
            }
        }

        let consistency = Insights.prayerConsistency(
            days: 7, visiblePrayers: fivePrayers, in: context
        )

        let dhuhr = try #require(consistency.first { $0.kind == .dhuhr })
        let fajr = try #require(consistency.first { $0.kind == .fajr })

        #expect(dhuhr.recorded == 3)
        #expect(dhuhr.inCongregation == 3)
        #expect(fajr.recorded == 1)
        #expect(fajr.inCongregation == 0)
    }

    /// The denominator is days that were logged, not days in the window. A
    /// tracker used on four days out of thirty has not missed twenty-six
    /// prayers; it has no record of them, which is a different claim.
    @Test("Rates are measured against logged days, not the whole window")
    func denominatorIsLoggedDays() throws {
        let context = makeContext()
        let calendar = Calendar.current

        for offset in 0..<2 {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            DayRepository.setPrayer(.alone, kind: .fajr, on: date, in: context)
        }

        let consistency = Insights.prayerConsistency(
            days: 30, visiblePrayers: fivePrayers, in: context
        )
        let fajr = try #require(consistency.first { $0.kind == .fajr })

        #expect(fajr.totalDays == 30)
        #expect(fajr.daysWithAnyRecord == 2)
        #expect(fajr.rate == 1.0, "recorded on both logged days")
    }

    @Test("With nothing logged the rate is unknown, not zero")
    func emptyRateIsNil() throws {
        let consistency = Insights.prayerConsistency(
            days: 30, visiblePrayers: fivePrayers, in: makeContext()
        )
        let fajr = try #require(consistency.first { $0.kind == .fajr })

        #expect(fajr.daysWithAnyRecord == 0)
        #expect(fajr.rate == nil)
        #expect(fajr.congregationRate == nil)
    }

    @Test("Late and excused are counted separately from congregation")
    func methodsAreDistinguished() throws {
        let context = makeContext()
        let calendar = Calendar.current

        DayRepository.setPrayer(.late, kind: .asr, on: .now, in: context)
        DayRepository.setPrayer(
            .excused, kind: .asr,
            on: calendar.date(byAdding: .day, value: -1, to: .now)!, in: context
        )
        DayRepository.setPrayer(
            .groupWithVoluntary, kind: .asr,
            on: calendar.date(byAdding: .day, value: -2, to: .now)!, in: context
        )

        let consistency = Insights.prayerConsistency(
            days: 7, visiblePrayers: fivePrayers, in: context
        )
        let asr = try #require(consistency.first { $0.kind == .asr })

        #expect(asr.recorded == 3)
        #expect(asr.late == 1)
        #expect(asr.excused == 1)
        #expect(asr.inCongregation == 1, "congregation-with-sunnah counts as congregation")
    }

    // MARK: - Weakest prayer

    @Test("The weakest prayer is only named once there is enough to say so")
    func weakestNeedsEvidence() {
        let context = makeContext()
        let calendar = Calendar.current

        // Two days only — below the threshold.
        for offset in 0..<2 {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            DayRepository.setPrayer(.alone, kind: .dhuhr, on: date, in: context)
        }

        let consistency = Insights.prayerConsistency(
            days: 30, visiblePrayers: fivePrayers, in: context
        )
        #expect(Insights.leastConsistent(consistency) == nil)
    }

    @Test("The weakest prayer is identified once there is")
    func weakestIsFound() throws {
        let context = makeContext()
        let calendar = Calendar.current

        // Six days: everything but fajr each day, fajr only once.
        for offset in 0..<6 {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            for kind in [PrayerKind.dhuhr, .asr, .maghrib, .isha] {
                DayRepository.setPrayer(.group, kind: kind, on: date, in: context)
            }
            if offset == 0 {
                DayRepository.setPrayer(.alone, kind: .fajr, on: date, in: context)
            }
        }

        let consistency = Insights.prayerConsistency(
            days: 30, visiblePrayers: fivePrayers, in: context
        )
        let weakest = try #require(Insights.leastConsistent(consistency))
        #expect(weakest.kind == .fajr)
    }

    /// Nothing is singled out when everything is level — "your weakest prayer
    /// is Asr" is noise when every prayer has the same count.
    @Test("Nothing is singled out when all prayers are level")
    func noWeakestWhenLevel() {
        let context = makeContext()
        let calendar = Calendar.current

        for offset in 0..<6 {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            for kind in fivePrayers {
                DayRepository.setPrayer(.alone, kind: kind, on: date, in: context)
            }
        }

        let consistency = Insights.prayerConsistency(
            days: 30, visiblePrayers: fivePrayers, in: context
        )
        #expect(Insights.leastConsistent(consistency) == nil)
    }

    // MARK: - Heatmap

    @Test("Intensities cover every day in the window, including empty ones")
    func intensitiesCoverTheWindow() {
        let context = makeContext()
        DayRepository.setPrayer(.group, kind: .fajr, on: .now, in: context)

        let intensities = Insights.intensities(days: 30, in: context)

        #expect(intensities.count == 30)
        #expect(intensities.filter { $0.points == 0 }.count == 29)
        #expect(intensities.last?.points == 400, "today is the last entry")
    }

    @Test("Intensities run oldest to newest")
    func intensitiesAreOrdered() {
        let intensities = Insights.intensities(days: 10, in: makeContext())
        let dates = intensities.map(\.date)
        #expect(dates == dates.sorted())
    }
}
