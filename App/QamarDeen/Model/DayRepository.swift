//
//  DayRepository.swift
//  QamarDeen
//
//  Fetching and mutating `Day` rows. Every write goes through here so that
//  day-keying, de-duplication and saving stay in one place.
//

import CoreData
import Foundation
import OSLog

enum DayRepository {

    private static let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "days")

    // MARK: - Day keys

    /// A day identified as `yyyyMMdd` in the user's current calendar.
    ///
    /// The 2010 app keyed days by a midnight `NSDate`, which is why it shipped
    /// `BADSTFix` to clean up rows that had drifted an hour across a daylight
    /// saving boundary. An integer key can't drift, so that whole class of bug
    /// goes away.
    /// The `yyyyMMdd` key for a date. Delegates to `DayKey`, which the watch
    /// also uses so both sides agree on which row a log belongs to.
    static func key(for date: Date, calendar: Calendar = .current) -> Int64 {
        DayKey.make(for: date, calendar: calendar)
    }

    static func date(fromKey key: Int64, calendar: Calendar = .current) -> Date? {
        DayKey.date(from: key, calendar: calendar)
    }

    // MARK: - Fetching

    /// The `Day` for a date, creating it on first write.
    ///
    /// Pass `createIfNeeded: false` from read paths so that merely scrolling
    /// the calendar doesn't litter the store (and CloudKit) with empty rows.
    @discardableResult
    static func day(
        for date: Date,
        in context: NSManagedObjectContext,
        createIfNeeded: Bool = false,
        calendar: Calendar = .current
    ) -> Day? {
        let dayKey = key(for: date, calendar: calendar)

        let request = Day.fetchRequest()
        request.predicate = NSPredicate(format: "dayKey == %lld", dayKey)

        // No fetch limit: the duplicate merge below wants every match, and there
        // are only ever a handful of rows for one date.
        //
        // A failure here is not benign. Treating it as "no match" makes this
        // method create a new row for a date that already has one, so a
        // swallowed error surfaces much later as duplicate days.
        //
        // On failure we return nil rather than creating: whatever broke the
        // fetch breaks the duplicate merge below too, so creating would pile up
        // rows with nothing left able to reconcile them. That does drop the
        // edit — but a dropped edit is visible and recoverable, and a corrupted
        // store synced to every device is neither.
        let matches: [Day]
        do {
            matches = try context.fetch(request)
        } catch {
            logger.error("Day lookup failed for \(dayKey): \(error.localizedDescription)")
            return nil
        }

        if matches.count > 1 {
            return merge(matches, in: context)
        }
        if let existing = matches.first {
            return existing
        }
        guard createIfNeeded else { return nil }

        let created = Day(context: context)
        created.dayKey = dayKey
        created.gregorianDate = calendar.startOfDay(for: date)
        created.hijriDate = HijriCalendar.hijriDate(for: date)
        created.isModifiedHijriDate = false
        return created
    }

    /// Every day with data in a closed date range, keyed for quick lookup.
    static func days(
        from start: Date,
        to end: Date,
        in context: NSManagedObjectContext,
        calendar: Calendar = .current
    ) -> [Int64: Day] {
        let request = Day.fetchRequest()
        request.predicate = NSPredicate(
            format: "dayKey >= %lld AND dayKey <= %lld",
            key(for: start, calendar: calendar),
            key(for: end, calendar: calendar)
        )
        request.sortDescriptors = [NSSortDescriptor(key: "dayKey", ascending: true)]
        request.relationshipKeyPathsForPrefetching = ["prayers", "readings", "charities", "fast"]

        let fetched = (try? context.fetch(request)) ?? []
        return Dictionary(fetched.map { ($0.dayKey, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - De-duplication

    /// Folds duplicate rows for the same day into one.
    ///
    /// CloudKit has no unique constraints, so two devices that log the same day
    /// while offline each create their own `Day`. Whichever has more recorded
    /// activity wins and absorbs the others' children.
    @discardableResult
    private static func merge(_ duplicates: [Day], in context: NSManagedObjectContext) -> Day? {
        guard let winner = duplicates.max(by: { $0.totalPoints < $1.totalPoints }) else { return nil }

        for loser in duplicates where loser !== winner {
            for prayer in loser.prayerList where winner.method(for: prayer.kind) == .none {
                prayer.day = winner
            }
            for reading in loser.readingList {
                reading.day = winner
            }
            for charity in loser.charityList {
                charity.day = winner
            }
            for dhikr in loser.dhikrList where !winner.dhikrList.contains(
                where: { $0.kind == dhikr.kind && $0.session == dhikr.session }
            ) {
                dhikr.day = winner
            }
            if winner.fast == nil, let fast = loser.fast {
                fast.day = winner
            }
            context.delete(loser)
        }

        logger.info("Merged \(duplicates.count) duplicate rows for day \(winner.dayKey)")
        return winner
    }

    // MARK: - Mutations

    static func setPrayer(
        _ method: PrayerMethod,
        kind: PrayerKind,
        on date: Date,
        in context: NSManagedObjectContext
    ) {
        guard let day = day(for: date, in: context, createIfNeeded: true) else { return }

        if let existing = day.prayerList.first(where: { $0.kind == kind }) {
            if method == .none {
                context.delete(existing)
            } else {
                existing.method = method
            }
            return
        }

        guard method != .none else { return }
        let prayer = Prayer(context: context)
        prayer.kind = kind
        prayer.method = method
        prayer.day = day
    }

    static func setFast(_ fastKind: FastKind, on date: Date, in context: NSManagedObjectContext) {
        guard let day = day(for: date, in: context, createIfNeeded: fastKind != .none) else { return }

        if fastKind == .none {
            if let fast = day.fast { context.delete(fast) }
        } else {
            day.fastKind = fastKind
        }
    }

    static func addCharity(_ charityKind: CharityKind, on date: Date, in context: NSManagedObjectContext) {
        guard let day = day(for: date, in: context, createIfNeeded: true) else { return }
        let charity = Charity(context: context)
        charity.kind = charityKind
        charity.day = day
    }

    // MARK: Adhkar

    /// Marks a dhikr done, or clears it. Idempotent: tapping an already-done
    /// dhikr clears it rather than adding a second row.
    static func setDhikr(
        _ kind: DhikrKind,
        session: DhikrSession,
        done: Bool,
        on date: Date,
        in context: NSManagedObjectContext
    ) {
        guard let day = day(for: date, in: context, createIfNeeded: done) else { return }

        // `builtIn` rather than `kind`: a custom row's rawKind defaults to zero,
        // which is ayatAlKursi, so matching on kind would delete a custom dhikr
        // when clearing that built-in one.
        let existing = day.dhikrList.first { $0.builtIn == kind && $0.session == session }

        if done {
            guard existing == nil else { return }
            let dhikr = Dhikr(context: context)
            dhikr.kind = kind
            dhikr.session = session
            dhikr.day = day
        } else if let existing {
            context.delete(existing)
        }
    }

    /// Marks a user-defined dhikr done, or clears it.
    static func setCustomDhikr(
        _ id: UUID,
        session: DhikrSession,
        done: Bool,
        on date: Date,
        in context: NSManagedObjectContext
    ) {
        guard let day = day(for: date, in: context, createIfNeeded: done) else { return }

        let existing = day.dhikrList.first { $0.customID == id && $0.session == session }

        if done {
            guard existing == nil else { return }
            let dhikr = Dhikr(context: context)
            dhikr.customID = id
            dhikr.session = session
            dhikr.day = day
        } else if let existing {
            context.delete(existing)
        }
    }

    /// Adds a user-defined dhikr to the list.
    @discardableResult
    static func addCustomDhikr(
        title: String,
        repetitions: Int,
        session: DhikrSession,
        in context: NSManagedObjectContext
    ) -> CustomDhikr {
        let dhikr = CustomDhikr(context: context)
        dhikr.uuid = UUID()
        dhikr.title = title
        dhikr.repetitions = Int16(max(1, repetitions))
        dhikr.session = session
        dhikr.createdAt = .now
        return dhikr
    }

    /// Removes a user-defined dhikr and every record of it having been done.
    ///
    /// Leaving the completions behind would show blank rows in past days, since
    /// nothing would resolve their title.
    static func removeCustomDhikr(_ custom: CustomDhikr, in context: NSManagedObjectContext) {
        if let id = custom.uuid {
            let request = Dhikr.fetchRequest()
            request.predicate = NSPredicate(format: "customID == %@", id as CVarArg)
            for row in (try? context.fetch(request)) ?? [] {
                context.delete(row)
            }
        }
        context.delete(custom)
    }

    /// Which adhkar are done for a session on a day.
    static func completedAdhkar(
        session: DhikrSession,
        on date: Date,
        in context: NSManagedObjectContext
    ) -> Set<DhikrKind> {
        guard let day = day(for: date, in: context) else { return [] }
        return Set(day.dhikrList.filter { $0.session == session }.compactMap(\.builtIn))
    }

    static func removeCharity(_ charity: Charity, in context: NSManagedObjectContext) {
        context.delete(charity)
    }

    /// Records the day's main reading, replacing whatever was there.
    static func setDailyReading(
        _ range: AyahRange?,
        on date: Date,
        in context: NSManagedObjectContext
    ) {
        guard let day = day(for: date, in: context, createIfNeeded: range != nil) else { return }

        guard let range else {
            if let existing = day.dailyReading { context.delete(existing) }
            return
        }

        let reading = day.dailyReading ?? {
            let new = Reading(context: context)
            new.isExceptional = false
            new.day = day
            return new
        }()

        reading.startSurah = Int16(range.startSurah)
        reading.startAyah = Int16(range.startAyah)
        reading.endSurah = Int16(range.endSurah)
        reading.endAyah = Int16(range.endAyah)
    }

    /// Adds a one-off passage alongside the day's main reading.
    static func addExceptionalReading(
        _ range: AyahRange,
        on date: Date,
        in context: NSManagedObjectContext
    ) {
        guard let day = day(for: date, in: context, createIfNeeded: true) else { return }

        let reading = Reading(context: context)
        reading.isExceptional = true
        reading.startSurah = Int16(range.startSurah)
        reading.startAyah = Int16(range.startAyah)
        reading.endSurah = Int16(range.endSurah)
        reading.endAyah = Int16(range.endAyah)
        reading.day = day
    }

    /// Where the previous day's reading finished, so the next one can pick up
    /// from there — the single most-used affordance in the old Quran tab.
    static func lastReadingPosition(
        before date: Date,
        in context: NSManagedObjectContext,
        calendar: Calendar = .current
    ) -> (surah: Int, ayah: Int)? {
        let request = Day.fetchRequest()
        request.predicate = NSPredicate(
            format: "dayKey < %lld AND readings.@count > 0",
            key(for: date, calendar: calendar)
        )
        request.sortDescriptors = [NSSortDescriptor(key: "dayKey", ascending: false)]
        request.fetchLimit = 20

        let candidates = (try? context.fetch(request)) ?? []
        for day in candidates {
            if let reading = day.dailyReading, !reading.isEmpty {
                return (Int(reading.endSurah), Int(reading.endAyah))
            }
        }
        return nil
    }
}
