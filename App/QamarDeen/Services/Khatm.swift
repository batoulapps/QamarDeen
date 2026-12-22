//
//  Khatm.swift
//  QamarDeen
//
//  Reading the Quran through, and keeping pace.
//

import CoreData
import Foundation

/// Progress through a complete reading of the Quran.
///
/// Derived entirely from readings that are already recorded — no new entity, no
/// schema change. That is deliberate: the CloudKit schema is additive-only once
/// promoted to production, so a field added casually now can never be removed.
/// A khatm is just "the furthest point reached since a start date", and both of
/// those are already known.
struct KhatmProgress: Equatable, Sendable {

    /// When this reading-through began.
    var startDate: Date
    /// Absolute ayah position reached, 0 when nothing has been read yet.
    var position: Int
    /// Optional date to finish by.
    var targetDate: Date?

    var totalAyahs: Int { Quran.shared.totalAyahs }

    var fraction: Double {
        guard totalAyahs > 0 else { return 0 }
        return min(1, Double(position) / Double(totalAyahs))
    }

    var isComplete: Bool { position >= totalAyahs }

    var remaining: Int { max(0, totalAyahs - position) }

    /// Which juz the reader is currently in.
    var currentJuz: Juz? {
        guard position >= 1 else { return Juz.all.first }
        return Juz.containing(position: min(position, totalAyahs))
    }

    /// Where they left off, as something a reader recognises.
    var location: (surah: Int, ayah: Int)? {
        guard position >= 1 else { return nil }
        return Quran.shared.location(at: min(position, totalAyahs))
    }

    // MARK: - Pace

    /// Days elapsed, counting the first day as one so the average is never
    /// divided by zero on the day someone starts.
    func daysElapsed(asOf now: Date = .now, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: startDate),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
        return max(1, days + 1)
    }

    /// Ayahs a day so far.
    func averagePace(asOf now: Date = .now, calendar: Calendar = .current) -> Double {
        Double(position) / Double(daysElapsed(asOf: now, calendar: calendar))
    }

    /// When this finishes at the current pace, or `nil` before any reading —
    /// projecting from zero would divide by zero and promise never.
    func projectedCompletion(asOf now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard position > 0, !isComplete else { return nil }

        let pace = averagePace(asOf: now, calendar: calendar)
        guard pace > 0 else { return nil }

        let daysLeft = Int((Double(remaining) / pace).rounded(.up))
        return calendar.date(byAdding: .day, value: daysLeft, to: calendar.startOfDay(for: now))
    }

    /// Ayahs a day needed to hit the target, or `nil` without one.
    func requiredPace(asOf now: Date = .now, calendar: Calendar = .current) -> Double? {
        guard let targetDate, !isComplete else { return nil }

        let daysLeft = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: targetDate)
        ).day ?? 0

        // Past the target, or on the last day: what is left is what is needed.
        guard daysLeft > 0 else { return Double(remaining) }
        return Double(remaining) / Double(daysLeft)
    }

    /// Whether the reader is keeping up with their own target.
    func isOnTrack(asOf now: Date = .now, calendar: Calendar = .current) -> Bool? {
        guard let required = requiredPace(asOf: now, calendar: calendar) else { return nil }
        return averagePace(asOf: now, calendar: calendar) >= required
    }
}

// MARK: - Deriving from readings

enum Khatm {

    /// Builds progress from recorded readings.
    ///
    /// Progress is the furthest end position reached on or after the start
    /// date, not the sum of everything read. Someone who re-reads a passage has
    /// not moved forward, and summing would let a reader "finish" the Quran by
    /// reading Al-Fatiha six thousand times.
    static func progress(
        startDate: Date,
        targetDate: Date?,
        in context: NSManagedObjectContext,
        calendar: Calendar = .current
    ) -> KhatmProgress {
        let request = Day.fetchRequest()
        request.predicate = NSPredicate(
            format: "dayKey >= %lld AND readings.@count > 0",
            DayRepository.key(for: startDate, calendar: calendar)
        )
        request.relationshipKeyPathsForPrefetching = ["readings"]

        let days = (try? context.fetch(request)) ?? []

        let furthest = days
            .flatMap(\.readingList)
            .filter { !$0.isEmpty }
            .compactMap {
                Quran.shared.absolutePosition(surah: Int($0.endSurah), ayah: Int($0.endAyah))
            }
            .max() ?? 0

        return KhatmProgress(startDate: startDate, position: furthest, targetDate: targetDate)
    }

    /// A pace that finishes the Quran within a month — the common Ramadan goal
    /// of a juz a day.
    static var juzPerDay: Int { Quran.shared.totalAyahs / 30 }
}
