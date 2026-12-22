//
//  DomainTypes.swift
//  QamarDeen
//
//  The trackable activities. Raw values are the on-disk representation and are
//  frozen — they match the `typedef enum`s in the 2010 Objective-C app
//  (Legacy/Classes/Models/*.h) so migrated databases keep their meaning.
//

import SwiftUI

// MARK: - Prayer

/// The daily prayers, in the order they fall in the day.
///
/// `shuruq` is optional in the UI: the legacy app's "seven days" setting
/// (`IsSevenDays`) decides whether the sunrise prayer gets its own column.
enum PrayerKind: Int16, CaseIterable, Identifiable, Sendable {
    case fajr = 0
    /// The forenoon prayer. Stored as `shuruq` because that is the case name
    /// the 2010 app wrote and the raw value is frozen; it is shown as Duha,
    /// which is what the prayer is called. The time alongside it is sunrise,
    /// when the window opens.
    case shuruq = 1
    case dhuhr = 2
    case asr = 3
    case maghrib = 4
    case isha = 5
    case qiyam = 6

    var id: Int16 { rawValue }

    var name: LocalizedStringResource {
        switch self {
        case .fajr:     "Fajr"
        case .shuruq:   "Duha"
        case .dhuhr:    "Dhuhr"
        case .asr:      "Asr"
        case .maghrib:  "Maghrib"
        case .isha:     "Isha"
        case .qiyam:    "Qiyam"
        }
    }

    /// Short label for the compact grid header.
    var abbreviation: LocalizedStringResource {
        switch self {
        case .fajr:     "Fajr"
        case .shuruq:   "Duha"
        case .dhuhr:    "Dhr"
        case .asr:      "Asr"
        case .maghrib:  "Mgb"
        case .isha:     "Isha"
        case .qiyam:    "Qym"
        }
    }

    /// The name to show for a given day.
    ///
    /// Qiyam during Ramadan is Taraweeh. It is the same record — the app has
    /// always tracked one night prayer — but calling it Qiyam through Ramadan
    /// reads as though the app does not know what month it is.
    func name(on date: Date, offset: Int = 0) -> LocalizedStringResource {
        guard self == .qiyam else { return name }
        return RamadanCalendar.nightPrayerName(on: date, offset: offset)
    }

    func abbreviation(on date: Date, offset: Int = 0) -> LocalizedStringResource {
        guard self == .qiyam, HijriCalendar.isRamadan(date, offset: offset) else {
            return abbreviation
        }
        return "Trwh"
    }

    var symbol: String {
        switch self {
        case .fajr:     "sunrise"
        case .shuruq:   "sun.horizon"
        case .dhuhr:    "sun.max"
        case .asr:      "sun.min"
        case .maghrib:  "sunset"
        case .isha:     "moon.stars"
        case .qiyam:    "moon.zzz"
        }
    }

    /// Rough time of day, used to seed reminder times and to sort.
    var defaultReminderHour: Int {
        switch self {
        case .fajr:     5
        case .shuruq:   6
        case .dhuhr:    13
        case .asr:      16
        case .maghrib:  19
        case .isha:     21
        case .qiyam:    23
        }
    }

    /// Not every method makes sense for every prayer — ported from
    /// `BAPrayerViewController.m`, which disables buttons per prayer type.
    func allows(_ method: PrayerMethod) -> Bool {
        switch self {
        case .shuruq:
            // Sunrise is a solitary voluntary prayer: recorded only as done or not.
            return method == .none || method == .alone
        case .qiyam:
            // Night prayer can be in congregation (Taraweeh) but has no
            // "late" or "with voluntary" variants.
            return [.none, .alone, .group].contains(method)
        default:
            return true
        }
    }
}

/// How a prayer was performed. Drives the point value.
enum PrayerMethod: Int16, CaseIterable, Identifiable, Sendable {
    case none = 0
    case alone = 1
    case aloneWithVoluntary = 2
    case group = 3
    case groupWithVoluntary = 4
    case late = 5
    case excused = 6

    var id: Int16 { rawValue }

    var name: LocalizedStringResource {
        switch self {
        case .none:                 "Not recorded"
        case .alone:                "Alone"
        case .aloneWithVoluntary:   "Alone + Sunnah"
        case .group:                "In congregation"
        case .groupWithVoluntary:   "Congregation + Sunnah"
        case .late:                 "Late"
        case .excused:              "Excused"
        }
    }

    var symbol: String {
        switch self {
        case .none:                 "circle.dotted"
        case .alone:                "person"
        case .aloneWithVoluntary:   "person.badge.plus"
        case .group:                "person.3"
        case .groupWithVoluntary:   "person.3.sequence"
        case .late:                 "clock.badge.exclamationmark"
        case .excused:              "heart.circle"
        }
    }

    /// `excused` covers menstruation, so the legacy app hid it when the
    /// `IsMale` setting was on.
    var isGenderSpecific: Bool { self == .excused }

    /// Tint for the grid cell. Ordered so a glance down a column reads as
    /// "how did this week go".
    var tint: Color {
        switch self {
        case .none:                 .secondary.opacity(0.25)
        case .late:                 .orange
        case .alone:                .teal
        case .aloneWithVoluntary:   .cyan
        case .group:                .green
        case .groupWithVoluntary:   .mint
        case .excused:              .purple
        }
    }
}

// MARK: - Fasting

enum FastKind: Int16, CaseIterable, Identifiable, Sendable {
    case none = 0
    case mandatory = 1
    case voluntary = 2
    case reconcile = 3
    case forgiveness = 4
    case vow = 5

    var id: Int16 { rawValue }

    var name: LocalizedStringResource {
        switch self {
        case .none:         "Not fasting"
        case .mandatory:    "Obligatory"
        case .voluntary:    "Voluntary"
        case .reconcile:    "Make-up"
        case .forgiveness:  "Expiation"
        case .vow:          "Vow"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .none:         "No fast recorded for this day"
        case .mandatory:    "Ramadan"
        case .voluntary:    "Nafl — Mondays, Thursdays, the white days"
        case .reconcile:    "Qada — replacing a missed obligatory fast"
        case .forgiveness:  "Kaffara — expiation for a broken oath or fast"
        case .vow:          "Nadhr — a fast you pledged to keep"
        }
    }

    var symbol: String {
        switch self {
        case .none:         "circle.dotted"
        case .mandatory:    "moon.stars.fill"
        case .voluntary:    "star.fill"
        case .reconcile:    "arrow.counterclockwise"
        case .forgiveness:  "hands.and.sparkles"
        case .vow:          "hand.raised.fill"
        }
    }

    var tint: Color {
        switch self {
        case .none:         .secondary.opacity(0.25)
        case .mandatory:    .indigo
        case .voluntary:    .green
        case .reconcile:    .orange
        case .forgiveness:  .pink
        case .vow:          .purple
        }
    }
}

// MARK: - Charity

enum CharityKind: Int16, CaseIterable, Identifiable, Sendable {
    case money = 0
    case effort = 1
    case feeding = 2
    case clothes = 3
    case smile = 4
    case other = 5

    var id: Int16 { rawValue }

    var name: LocalizedStringResource {
        switch self {
        case .money:    "Money"
        case .effort:   "Effort"
        case .feeding:  "Feeding"
        case .clothes:  "Clothing"
        case .smile:    "A smile"
        case .other:    "Other"
        }
    }

    var symbol: String {
        switch self {
        case .money:    "banknote"
        case .effort:   "figure.walk.motion"
        case .feeding:  "fork.knife"
        case .clothes:  "tshirt"
        case .smile:    "face.smiling"
        case .other:    "heart"
        }
    }

    var tint: Color {
        switch self {
        case .money:    .green
        case .effort:   .blue
        case .feeding:  .orange
        case .clothes:  .teal
        case .smile:    .yellow
        case .other:    .pink
        }
    }
}

// MARK: - Activity axis

/// The four things the app tracks. Used for the progress breakdown and for
/// per-category reminder configuration.
enum ActivityKind: String, CaseIterable, Identifiable, Sendable {
    case prayers, quran, fasting, charity

    var id: String { rawValue }

    var name: LocalizedStringResource {
        switch self {
        case .prayers:  "Prayers"
        case .quran:    "Quran"
        case .fasting:  "Fasting"
        case .charity:  "Charity"
        }
    }

    var symbol: String {
        switch self {
        case .prayers:  "hands.and.sparkles"
        case .quran:    "book.closed"
        case .fasting:  "moon"
        case .charity:  "heart"
        }
    }

    var tint: Color {
        switch self {
        case .prayers:  .teal
        case .quran:    .indigo
        case .fasting:  .orange
        case .charity:  .pink
        }
    }
}
