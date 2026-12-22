//
//  Points.swift
//  QamarDeen
//
//  Scoring. Values are a straight port of BAPointCalculator.m (2010) — they
//  are what existing users' history was scored with, so they must not drift.
//

import Foundation

enum Points {

    // MARK: - Per activity

    static func value(for fast: FastKind) -> Int {
        switch fast {
        case .none:         0
        case .forgiveness:  100
        case .vow:          250
        case .reconcile:    400
        case .voluntary:    500
        case .mandatory:    500
        }
    }

    static func value(for charity: CharityKind) -> Int {
        // The legacy calculator singled out `smile` and gave everything else 100.
        charity == .smile ? 25 : 100
    }

    static func value(for method: PrayerMethod, kind: PrayerKind) -> Int {
        switch method {
        case .none:
            0
        case .alone:
            switch kind {
            case .shuruq:   200
            case .qiyam:    300
            default:        100
            }
        case .aloneWithVoluntary:
            200
        case .group:
            kind == .qiyam ? 300 : 400
        case .groupWithVoluntary:
            500
        case .late:
            25
        case .excused:
            300
        }
    }

    static func value(forAyahs count: Int) -> Int {
        count * 2
    }

}

// MARK: - Model conveniences

extension Prayer {
    var points: Int { Points.value(for: method, kind: kind) }
}

extension Fast {
    var points: Int { Points.value(for: kind) }
}

extension Charity {
    var points: Int { Points.value(for: kind) }
}

extension Reading {
    var points: Int { Points.value(forAyahs: ayahCount) }
}

extension Dhikr {
    /// A custom dhikr scores the same as a built-in one; the row itself carries
    /// no title, so the flat value avoids a lookup on every score.
    var points: Int { kind.points }
}

extension Day {

    var prayerPoints: Int { prayerList.reduce(0) { $0 + $1.points } }
    var charityPoints: Int { charityList.reduce(0) { $0 + $1.points } }
    var quranPoints: Int { readingList.reduce(0) { $0 + $1.points } }
    var dhikrPoints: Int { dhikrList.reduce(0) { $0 + $1.points } }
    var fastingPoints: Int { fast?.points ?? 0 }

    var totalPoints: Int {
        prayerPoints + charityPoints + quranPoints + fastingPoints + dhikrPoints
    }

    var ayahsRead: Int { readingList.reduce(0) { $0 + $1.ayahCount } }

    func points(for activity: ActivityKind) -> Int {
        switch activity {
        case .prayers:  prayerPoints
        case .quran:    quranPoints
        case .fasting:  fastingPoints
        case .charity:  charityPoints
        }
    }

    /// Whether anything at all was logged — drives the "empty day" styling.
    var hasActivity: Bool {
        totalPoints > 0
            || !prayerList.isEmpty
            || !charityList.isEmpty
            || !readingList.isEmpty
            || !dhikrList.isEmpty
    }
}
