//
//  DayKey.swift
//  QamarDeen
//
//  Identifying a day.
//

import Foundation

/// A day as a `yyyyMMdd` integer.
///
/// Shared because the watch has to name the day it is logging without any
/// access to Core Data, and both sides must agree exactly — a prayer logged on
/// the wrist has to land on the same row the phone would have written.
///
/// The 2010 app keyed days by a midnight `Date` and shipped `BADSTFix` to
/// repair rows that drifted an hour across a daylight saving boundary. An
/// integer cannot drift.
enum DayKey {

    static func make(for date: Date, calendar: Calendar = .current) -> Int64 {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        return Int64(year * 10_000 + month * 100 + day)
    }

    static func date(from key: Int64, calendar: Calendar = .current) -> Date? {
        var parts = DateComponents()
        parts.year = Int(key / 10_000)
        parts.month = Int((key / 100) % 100)
        parts.day = Int(key % 100)
        return calendar.date(from: parts)
    }
}
