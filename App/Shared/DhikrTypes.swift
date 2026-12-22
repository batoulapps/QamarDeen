//
//  DhikrTypes.swift
//  QamarDeen
//
//  The morning and evening remembrances, as a checklist.
//

import SwiftUI

/// When a dhikr is said.
///
/// Morning adhkar are said after fajr, evening after asr — which is why this
/// app can place them: it already knows when those are.
enum DhikrSession: Int16, CaseIterable, Identifiable, Sendable {
    case morning = 0
    case evening = 1

    var id: Int16 { rawValue }

    var name: LocalizedStringResource {
        switch self {
        case .morning:  "Morning"
        case .evening:  "Evening"
        }
    }

    var symbol: String {
        switch self {
        case .morning:  "sunrise"
        case .evening:  "sunset"
        }
    }

    /// The prayer each session follows.
    var afterPrayer: PrayerKind {
        switch self {
        case .morning:  .fajr
        case .evening:  .asr
        }
    }
}

/// One remembrance in the daily set.
///
/// Identified by the words it is known by and how many times it is said. The
/// app deliberately does not carry the text.
///
/// That is a scope decision, not an oversight. These are words from the Quran
/// and the sunnah; reproducing them from an unverified source risks putting a
/// subtly wrong supplication in front of someone, which is worse than not
/// offering one at all. QamarDeen records what you did — it is not a mushaf and
/// not a book of adhkar, and the screen says so and points elsewhere for the
/// text.
///
/// Raw values are the on-disk representation and are frozen.
enum DhikrKind: Int16, CaseIterable, Identifiable, Sendable {

    case ayatAlKursi = 0
    case theThreeQuls = 1
    case sayyidAlIstighfar = 2
    case morningEveningOpening = 3
    case contentmentWithAllah = 4
    case sufficiencyOfAllah = 5
    case protectionByHisName = 6
    case perfectWords = 7
    case glorifyAndPraise = 8
    case declarationOfOneness = 9
    case seekingForgiveness = 10
    case blessingsOnTheProphet = 11

    var id: Int16 { rawValue }

    /// How it is usually referred to.
    var name: LocalizedStringResource {
        switch self {
        case .ayatAlKursi:          "Ayat al-Kursi"
        case .theThreeQuls:         "Al-Ikhlas, Al-Falaq, An-Nas"
        case .sayyidAlIstighfar:    "Sayyid al-Istighfar"
        case .morningEveningOpening: "Asbahna wa asbaha al-mulku lillah"
        case .contentmentWithAllah: "Radeetu billahi rabban"
        case .sufficiencyOfAllah:   "Hasbiyallahu la ilaha illa huwa"
        case .protectionByHisName:  "Bismillahi alladhi la yadurru"
        case .perfectWords:         "A'udhu bi kalimatillahi at-tammat"
        case .glorifyAndPraise:     "Subhanallahi wa bihamdih"
        case .declarationOfOneness: "La ilaha illallahu wahdahu la sharika lah"
        case .seekingForgiveness:   "Astaghfirullah"
        case .blessingsOnTheProphet: "Salawat on the Prophet"
        }
    }

    /// How many times it is said.
    var repetitions: Int {
        switch self {
        case .ayatAlKursi:          1
        case .theThreeQuls:         3
        case .sayyidAlIstighfar:    1
        case .morningEveningOpening: 1
        case .contentmentWithAllah: 3
        case .sufficiencyOfAllah:   7
        case .protectionByHisName:  3
        case .perfectWords:         3
        case .glorifyAndPraise:     100
        case .declarationOfOneness: 10
        case .seekingForgiveness:   100
        case .blessingsOnTheProphet: 10
        }
    }

    /// Which sessions it belongs to. Most are said morning and evening; the
    /// words of perfect refuge are traditionally an evening remembrance.
    var sessions: [DhikrSession] {
        switch self {
        case .perfectWords: [.evening]
        default:            DhikrSession.allCases
        }
    }

    func belongs(to session: DhikrSession) -> Bool {
        sessions.contains(session)
    }

    static func all(in session: DhikrSession) -> [DhikrKind] {
        allCases.filter { $0.belongs(to: session) }
    }

    /// Points for completing one. Flat, and modest relative to a prayer: the
    /// existing scale puts an obligatory prayer at 100 to 500, and adhkar
    /// should not outweigh it.
    var points: Int { 25 }
}
