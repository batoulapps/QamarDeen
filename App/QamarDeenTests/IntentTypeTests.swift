//
//  IntentTypeTests.swift
//  QamarDeenTests
//
//  The App Intent vocabulary maps onto the persisted enums by hand, which is
//  exactly the kind of table that goes wrong silently: a mis-mapped case would
//  log the wrong thing rather than fail, and "clothing" -> `.clothes` is one
//  typo away from "clothing" -> `.smile`.
//

import Testing
@testable import QamarDeen

@Suite("App Intent vocabulary")
struct IntentTypeTests {

    @Test("Every prayer maps to its own kind, and back")
    func prayerRoundTrips() {
        for choice in PrayerChoice.allCases {
            #expect(PrayerChoice(choice.kind) == choice)
        }
        // All seven prayers are reachable — nothing collapsed onto one case.
        #expect(Set(PrayerChoice.allCases.map(\.kind)).count == PrayerKind.allCases.count)
    }

    @Test("Prayer names line up with the domain, not just the count")
    func prayerNamesMatch() {
        #expect(PrayerChoice.fajr.kind == .fajr)
        #expect(PrayerChoice.shuruq.kind == .shuruq)
        #expect(PrayerChoice.dhuhr.kind == .dhuhr)
        #expect(PrayerChoice.asr.kind == .asr)
        #expect(PrayerChoice.maghrib.kind == .maghrib)
        #expect(PrayerChoice.isha.kind == .isha)
        #expect(PrayerChoice.qiyam.kind == .qiyam)
    }

    @Test("Methods map to the right scoring behaviour")
    func methodsMap() {
        #expect(MethodChoice.alone.method == .alone)
        #expect(MethodChoice.aloneWithSunnah.method == .aloneWithVoluntary)
        #expect(MethodChoice.congregation.method == .group)
        #expect(MethodChoice.congregationWithSunnah.method == .groupWithVoluntary)
        #expect(MethodChoice.late.method == .late)
        #expect(MethodChoice.excused.method == .excused)

        // Distinct cases must not collapse — a duplicate would silently score
        // one method as another.
        #expect(Set(MethodChoice.allCases.map(\.method)).count == MethodChoice.allCases.count)
    }

    @Test("Fasts map to the right kind")
    func fastsMap() {
        #expect(FastChoice.obligatory.kind == .mandatory)
        #expect(FastChoice.voluntary.kind == .voluntary)
        #expect(FastChoice.makeUp.kind == .reconcile)
        #expect(FastChoice.expiation.kind == .forgiveness)
        #expect(FastChoice.vow.kind == .vow)
        #expect(Set(FastChoice.allCases.map(\.kind)).count == FastChoice.allCases.count)
    }

    @Test("Charities map to the right kind")
    func charitiesMap() {
        #expect(CharityChoice.money.kind == .money)
        #expect(CharityChoice.effort.kind == .effort)
        #expect(CharityChoice.feeding.kind == .feeding)
        #expect(CharityChoice.clothing.kind == .clothes)
        #expect(CharityChoice.smile.kind == .smile)
        #expect(CharityChoice.other.kind == .other)
        #expect(Set(CharityChoice.allCases.map(\.kind)).count == CharityChoice.allCases.count)
    }

    @Test("Every case carries a display representation for Siri")
    func displayRepresentationsAreComplete() {
        // A missing entry compiles but leaves Siri with nothing to say.
        #expect(PrayerChoice.caseDisplayRepresentations.count == PrayerChoice.allCases.count)
        #expect(MethodChoice.caseDisplayRepresentations.count == MethodChoice.allCases.count)
        #expect(FastChoice.caseDisplayRepresentations.count == FastChoice.allCases.count)
        #expect(CharityChoice.caseDisplayRepresentations.count == CharityChoice.allCases.count)
    }

    /// `.none` is a domain state, not something to ask Siri for: "log a
    /// not-fasting fast" is nonsense, and clearing is a UI action.
    @Test("Clearing states are not exposed as intent options")
    func clearingStatesAreExcluded() {
        #expect(!FastChoice.allCases.map(\.kind).contains(.none))
        #expect(!MethodChoice.allCases.map(\.method).contains(PrayerMethod.none))
    }
}
