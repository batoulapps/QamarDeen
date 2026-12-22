//
//  Insights.swift
//  QamarDeen
//
//  Patterns in what has been recorded.
//

import CoreData
import Foundation

/// How consistently one prayer has been kept over a window.
///
/// Everything here counts only what was *recorded*. A day with no entry is not
/// evidence that a prayer was missed — it is evidence that nothing was logged,
/// which for a tracker used unevenly is a different thing entirely. So the
/// denominator is stated alongside every figure rather than hidden inside a
/// percentage, and `daysWithAnyRecord` is offered so the interface can say
/// "12 of the 18 days you logged" instead of implying eighteen failures.
struct PrayerConsistency: Identifiable, Equatable, Sendable {

    let kind: PrayerKind
    /// Days in the window where this prayer was recorded at all.
    var recorded: Int
    var inCongregation: Int
    var late: Int
    var excused: Int
    /// Days in the window where *anything* was logged.
    var daysWithAnyRecord: Int
    /// Days in the window.
    var totalDays: Int

    var id: PrayerKind.ID { kind.id }

    /// Share of logged days where this prayer was recorded. `nil` when nothing
    /// has been logged at all — a rate out of zero is not zero, it is unknown.
    var rate: Double? {
        guard daysWithAnyRecord > 0 else { return nil }
        return Double(recorded) / Double(daysWithAnyRecord)
    }

    /// Share of the recorded ones that were in congregation.
    var congregationRate: Double? {
        guard recorded > 0 else { return nil }
        return Double(inCongregation) / Double(recorded)
    }
}

/// A day's total, for the heatmap.
struct DayIntensity: Identifiable, Equatable, Sendable {
    let date: Date
    let points: Int
    var id: Date { date }
}

enum Insights {

    /// Per-prayer consistency across a window ending today.
    static func prayerConsistency(
        days: Int,
        visiblePrayers: [PrayerKind],
        in context: NSManagedObjectContext,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [PrayerConsistency] {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }

        let stored = DayRepository.days(from: start, to: today, in: context, calendar: calendar)
        let logged = stored.values.filter(\.hasActivity)

        return visiblePrayers.map { kind in
            var consistency = PrayerConsistency(
                kind: kind,
                recorded: 0, inCongregation: 0, late: 0, excused: 0,
                daysWithAnyRecord: logged.count,
                totalDays: days
            )

            for day in logged {
                let method = day.method(for: kind)
                guard method != .none else { continue }

                consistency.recorded += 1
                switch method {
                case .group, .groupWithVoluntary:    consistency.inCongregation += 1
                case .late:                          consistency.late += 1
                case .excused:                       consistency.excused += 1
                default:                             break
                }
            }
            return consistency
        }
    }

    /// Daily totals across a window, including days with nothing — the gaps are
    /// the point of a heatmap.
    static func intensities(
        days: Int,
        in context: NSManagedObjectContext,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [DayIntensity] {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }

        let stored = DayRepository.days(from: start, to: today, in: context, calendar: calendar)

        return (0..<days).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let points = stored[DayRepository.key(for: date, calendar: calendar)]?.totalPoints ?? 0
            return DayIntensity(date: date, points: points)
        }
    }

    /// The prayer recorded least often, when there is enough logged to say so.
    ///
    /// Returns `nil` below a handful of logged days. Telling someone their
    /// weakest prayer on the strength of two entries is noise dressed as
    /// insight, and this is not a subject to be glib about.
    static func leastConsistent(
        _ consistency: [PrayerConsistency],
        minimumLoggedDays: Int = 5
    ) -> PrayerConsistency? {
        guard let first = consistency.first,
              first.daysWithAnyRecord >= minimumLoggedDays
        else { return nil }

        // Shuruq and qiyam are voluntary; being "inconsistent" at them is not a
        // shortfall in the way the obligatory five are.
        let obligatory = consistency.filter { $0.kind != .shuruq && $0.kind != .qiyam }
        guard let weakest = obligatory.min(by: { $0.recorded < $1.recorded }),
              let strongest = obligatory.max(by: { $0.recorded < $1.recorded }),
              weakest.recorded < strongest.recorded
        else { return nil }   // all level: nothing worth singling out

        return weakest
    }
}
