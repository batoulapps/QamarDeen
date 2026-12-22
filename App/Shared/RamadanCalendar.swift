//
//  RamadanCalendar.swift
//  QamarDeen
//
//  Where you are in Ramadan.
//

import Foundation

/// Position within the Hijri month of Ramadan.
///
/// The month runs 29 or 30 days depending on the year, so nothing here assumes
/// 30: the length is read from the calendar. A hard-coded 30 would show "day
/// 30 of 30" on a day that does not exist in a 29-day year, and quietly
/// misreport progress all month.
struct RamadanProgress: Equatable, Sendable {

    /// Which day of Ramadan, 1-based.
    var day: Int
    /// How many days this Ramadan actually has.
    var length: Int
    /// First and last Gregorian days of the month.
    var start: Date
    var end: Date

    var fraction: Double {
        guard length > 0 else { return 0 }
        return Double(day) / Double(length)
    }

    var remaining: Int { max(0, length - day) }

    /// The last ten nights, when Laylat al-Qadr is sought.
    var isLastTen: Bool { day > length - 10 }
}

enum RamadanCalendar {

    /// Progress through Ramadan, or `nil` if the date is not in it.
    static func progress(on date: Date, offset: Int = 0) -> RamadanProgress? {
        let hijri = HijriCalendar.calendar
        let adjusted = HijriCalendar.hijriDate(for: date, offset: offset)

        let parts = hijri.dateComponents([.year, .month, .day], from: adjusted)
        guard parts.month == 9, let day = parts.day else { return nil }

        guard let range = hijri.range(of: .day, in: .month, for: adjusted),
              let monthStart = hijri.date(from: DateComponents(
                  year: parts.year, month: 9, day: 1
              ))
        else { return nil }

        let length = range.count
        guard let monthEnd = hijri.date(byAdding: .day, value: length - 1, to: monthStart) else {
            return nil
        }

        // Back out the user's offset so the returned dates are real Gregorian
        // days that can be matched against logged rows.
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -offset, to: monthStart) ?? monthStart
        let end = calendar.date(byAdding: .day, value: -offset, to: monthEnd) ?? monthEnd

        return RamadanProgress(day: day, length: length, start: start, end: end)
    }

    /// Whether a day is one people commonly fast outside Ramadan: Mondays,
    /// Thursdays, and the white days of the 13th to 15th.
    static func isRecommendedFastingDay(_ date: Date, offset: Int = 0) -> Bool {
        HijriCalendar.isRecommendedFastingDay(date, offset: offset)
    }

    /// During Ramadan the night prayer is Taraweeh; the rest of the year the
    /// same slot is Qiyam. Same record, different name.
    static func nightPrayerName(on date: Date, offset: Int = 0) -> LocalizedStringResource {
        HijriCalendar.isRamadan(date, offset: offset) ? "Taraweeh" : "Qiyam"
    }
}
