//
//  IntentTypes.swift
//  QamarDeen
//
//  App Intent vocabulary: the enums Siri and Shortcuts can speak.
//

import AppIntents
import Foundation

// The persisted enums are `Int16`-backed, because that is what the Core Data
// rows hold and those raw values are frozen. `AppEnum` requires `Int` or
// `String`, so these are thin parallel types rather than conformances on the
// originals — string-backed, which also keeps Shortcuts files readable and
// stable if the persisted ordering ever needed to change.

// MARK: - Prayer

enum PrayerChoice: String, AppEnum, CaseIterable {
    case fajr, shuruq, dhuhr, asr, maghrib, isha, qiyam

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Prayer")

    static let caseDisplayRepresentations: [PrayerChoice: DisplayRepresentation] = [
        .fajr:      DisplayRepresentation(title: "Fajr"),
        .shuruq:    DisplayRepresentation(title: "Shuruq"),
        .dhuhr:     DisplayRepresentation(title: "Dhuhr"),
        .asr:       DisplayRepresentation(title: "Asr"),
        .maghrib:   DisplayRepresentation(title: "Maghrib"),
        .isha:      DisplayRepresentation(title: "Isha"),
        .qiyam:     DisplayRepresentation(title: "Qiyam"),
    ]

    var kind: PrayerKind {
        switch self {
        case .fajr:     .fajr
        case .shuruq:   .shuruq
        case .dhuhr:    .dhuhr
        case .asr:      .asr
        case .maghrib:  .maghrib
        case .isha:     .isha
        case .qiyam:    .qiyam
        }
    }

    init(_ kind: PrayerKind) {
        self = switch kind {
        case .fajr:     .fajr
        case .shuruq:   .shuruq
        case .dhuhr:    .dhuhr
        case .asr:      .asr
        case .maghrib:  .maghrib
        case .isha:     .isha
        case .qiyam:    .qiyam
        }
    }
}

// MARK: - Method

enum MethodChoice: String, AppEnum, CaseIterable {
    case alone, aloneWithSunnah, congregation, congregationWithSunnah, late, excused

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "How you prayed")

    static let caseDisplayRepresentations: [MethodChoice: DisplayRepresentation] = [
        .alone:                  DisplayRepresentation(title: "Alone"),
        .aloneWithSunnah:        DisplayRepresentation(title: "Alone with Sunnah"),
        .congregation:           DisplayRepresentation(title: "In congregation"),
        .congregationWithSunnah: DisplayRepresentation(title: "In congregation with Sunnah"),
        .late:                   DisplayRepresentation(title: "Late"),
        .excused:                DisplayRepresentation(title: "Excused"),
    ]

    var method: PrayerMethod {
        switch self {
        case .alone:                    .alone
        case .aloneWithSunnah:          .aloneWithVoluntary
        case .congregation:             .group
        case .congregationWithSunnah:   .groupWithVoluntary
        case .late:                     .late
        case .excused:                  .excused
        }
    }
}

// MARK: - Fasting

enum FastChoice: String, AppEnum, CaseIterable {
    case obligatory, voluntary, makeUp, expiation, vow

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Fast")

    static let caseDisplayRepresentations: [FastChoice: DisplayRepresentation] = [
        .obligatory: DisplayRepresentation(title: "Obligatory"),
        .voluntary:  DisplayRepresentation(title: "Voluntary"),
        .makeUp:     DisplayRepresentation(title: "Make-up"),
        .expiation:  DisplayRepresentation(title: "Expiation"),
        .vow:        DisplayRepresentation(title: "Vow"),
    ]

    var kind: FastKind {
        switch self {
        case .obligatory:   .mandatory
        case .voluntary:    .voluntary
        case .makeUp:       .reconcile
        case .expiation:    .forgiveness
        case .vow:          .vow
        }
    }
}

// MARK: - Charity

enum CharityChoice: String, AppEnum, CaseIterable {
    case money, effort, feeding, clothing, smile, other

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Charity")

    static let caseDisplayRepresentations: [CharityChoice: DisplayRepresentation] = [
        .money:    DisplayRepresentation(title: "Money"),
        .effort:   DisplayRepresentation(title: "Effort"),
        .feeding:  DisplayRepresentation(title: "Feeding"),
        .clothing: DisplayRepresentation(title: "Clothing"),
        .smile:    DisplayRepresentation(title: "A smile"),
        .other:    DisplayRepresentation(title: "Other"),
    ]

    var kind: CharityKind {
        switch self {
        case .money:    .money
        case .effort:   .effort
        case .feeding:  .feeding
        case .clothing: .clothes
        case .smile:    .smile
        case .other:    .other
        }
    }
}
