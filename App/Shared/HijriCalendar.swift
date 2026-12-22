//
//  HijriCalendar.swift
//  QamarDeen
//
//  Hijri dates for the day headers.
//

import Foundation

/// Umm al-Qura conversions plus a user-adjustable offset.
///
/// The Hijri date depends on local moon sighting, so calculated calendars are
/// routinely a day out. The legacy app let a day carry its own corrected date
/// (`Day.isModifiedHijriDate`); here the correction is a single global offset,
/// which is what people actually want — being one day off is a property of
/// where you live, not of one particular Tuesday.
enum HijriCalendar {

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.locale = .autoupdatingCurrent
        return calendar
    }()

    /// Days to shift, -2...2. Persisted by `AppSettings`.
    @MainActor static var offset: Int = 0

    /// Locale to format Hijri text in.
    ///
    /// When the interface is already Arabic, use the user's own locale so the
    /// Hijri line matches the rest of the screen — `ar_SA` renders Western
    /// digits, plain `ar` renders Arabic-Indic, and mixing the two in one row
    /// looks like a bug. Only fall back to a generic `ar` when Arabic names are
    /// switched on inside an otherwise English interface.
    static func formattingLocale(arabic: Bool) -> Locale {
        guard arabic else { return Locale(identifier: "en") }
        let current = Locale.current
        return current.language.languageCode?.identifier == "ar" ? current : Locale(identifier: "ar")
    }

    static func hijriDate(for date: Date, offset: Int = 0) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: date) ?? date
    }

    static func components(for date: Date, offset: Int = 0) -> DateComponents {
        calendar.dateComponents([.year, .month, .day], from: hijriDate(for: date, offset: offset))
    }

    /// e.g. "12 Ramadan 1447"
    static func formatted(_ date: Date, offset: Int = 0, arabic: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = formattingLocale(arabic: arabic)
        formatter.dateFormat = "d MMMM yyyy"
        return formatter.string(from: hijriDate(for: date, offset: offset)).bidiIsolated
    }

    /// Just the month name, for section headers.
    static func monthName(_ date: Date, offset: Int = 0, arabic: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = formattingLocale(arabic: arabic)
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: hijriDate(for: date, offset: offset)).bidiIsolated
    }

    static func isRamadan(_ date: Date, offset: Int = 0) -> Bool {
        components(for: date, offset: offset).month == 9
    }

    /// Mondays, Thursdays and the white days (13th–15th) — the days the app
    /// nudges you about voluntary fasting.
    static func isRecommendedFastingDay(_ date: Date, offset: Int = 0) -> Bool {
        let weekday = Calendar.current.component(.weekday, from: date)
        if weekday == 2 || weekday == 5 { return true }   // Monday, Thursday

        let hijriDay = components(for: date, offset: offset).day ?? 0
        return (13...15).contains(hijriDay)
    }
}
