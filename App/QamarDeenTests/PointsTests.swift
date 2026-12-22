//
//  PointsTests.swift
//  QamarDeenTests
//
//  Parity with BAPointCalculator.m. Scores are user-visible history, so a
//  drift here would silently rewrite fifteen years of totals.
//

import Testing
@testable import QamarDeen

@Suite("Point values match the 2010 calculator")
struct PointsParityTests {

    @Test("Fasting", arguments: [
        (FastKind.none, 0),
        (.forgiveness, 100),
        (.vow, 250),
        (.reconcile, 400),
        (.voluntary, 500),
        (.mandatory, 500),
    ])
    func fasting(kind: FastKind, expected: Int) {
        #expect(Points.value(for: kind) == expected)
    }

    @Test("Charity: a smile is 25, everything else 100", arguments: [
        (CharityKind.smile, 25),
        (.money, 100),
        (.effort, 100),
        (.feeding, 100),
        (.clothes, 100),
        (.other, 100),
    ])
    func charity(kind: CharityKind, expected: Int) {
        #expect(Points.value(for: kind) == expected)
    }

    @Test("Prayer alone: Shuruq and Qiyam score differently from the rest")
    func prayerAlone() {
        #expect(Points.value(for: .alone, kind: .shuruq) == 200)
        #expect(Points.value(for: .alone, kind: .qiyam) == 300)
        #expect(Points.value(for: .alone, kind: .fajr) == 100)
        #expect(Points.value(for: .alone, kind: .dhuhr) == 100)
        #expect(Points.value(for: .alone, kind: .isha) == 100)
    }

    @Test("Prayer in congregation: Qiyam is worth less than the obligatory five")
    func prayerGroup() {
        #expect(Points.value(for: .group, kind: .qiyam) == 300)
        #expect(Points.value(for: .group, kind: .fajr) == 400)
        #expect(Points.value(for: .group, kind: .maghrib) == 400)
    }

    @Test("Prayer methods that ignore which prayer it was")
    func prayerFlatMethods() {
        for kind in PrayerKind.allCases {
            #expect(Points.value(for: .none, kind: kind) == 0)
            #expect(Points.value(for: .aloneWithVoluntary, kind: kind) == 200)
            #expect(Points.value(for: .groupWithVoluntary, kind: kind) == 500)
            #expect(Points.value(for: .late, kind: kind) == 25)
            #expect(Points.value(for: .excused, kind: kind) == 300)
        }
    }

    @Test("Reading is two points an ayah")
    func reading() {
        #expect(Points.value(forAyahs: 0) == 0)
        #expect(Points.value(forAyahs: 1) == 2)
        #expect(Points.value(forAyahs: 286) == 572)
    }
}

@Suite("Raw values are frozen")
struct RawValueTests {

    /// The raw values are the on-disk representation. Reordering a case would
    /// silently reinterpret every imported row.
    @Test("Prayer kinds keep their 2010 ordering")
    func prayerKinds() {
        #expect(PrayerKind.fajr.rawValue == 0)
        #expect(PrayerKind.shuruq.rawValue == 1)
        #expect(PrayerKind.dhuhr.rawValue == 2)
        #expect(PrayerKind.asr.rawValue == 3)
        #expect(PrayerKind.maghrib.rawValue == 4)
        #expect(PrayerKind.isha.rawValue == 5)
        #expect(PrayerKind.qiyam.rawValue == 6)
    }

    @Test("Prayer methods keep their 2010 ordering")
    func prayerMethods() {
        #expect(PrayerMethod.none.rawValue == 0)
        #expect(PrayerMethod.alone.rawValue == 1)
        #expect(PrayerMethod.aloneWithVoluntary.rawValue == 2)
        #expect(PrayerMethod.group.rawValue == 3)
        #expect(PrayerMethod.groupWithVoluntary.rawValue == 4)
        #expect(PrayerMethod.late.rawValue == 5)
        #expect(PrayerMethod.excused.rawValue == 6)
    }

    @Test("Fast kinds keep their 2010 ordering")
    func fastKinds() {
        #expect(FastKind.none.rawValue == 0)
        #expect(FastKind.mandatory.rawValue == 1)
        #expect(FastKind.voluntary.rawValue == 2)
        #expect(FastKind.reconcile.rawValue == 3)
        #expect(FastKind.forgiveness.rawValue == 4)
        #expect(FastKind.vow.rawValue == 5)
    }

    @Test("Charity kinds keep their 2010 ordering")
    func charityKinds() {
        #expect(CharityKind.money.rawValue == 0)
        #expect(CharityKind.effort.rawValue == 1)
        #expect(CharityKind.feeding.rawValue == 2)
        #expect(CharityKind.clothes.rawValue == 3)
        #expect(CharityKind.smile.rawValue == 4)
        #expect(CharityKind.other.rawValue == 5)
    }
}

@Suite("Method availability")
struct MethodAvailabilityTests {

    @Test("Shuruq is only ever prayed alone")
    func shuruq() {
        #expect(PrayerKind.shuruq.allows(.alone))
        #expect(PrayerKind.shuruq.allows(.none))
        #expect(!PrayerKind.shuruq.allows(.group))
        #expect(!PrayerKind.shuruq.allows(.late))
        #expect(!PrayerKind.shuruq.allows(.excused))
    }

    @Test("Qiyam can be in congregation but is never late")
    func qiyam() {
        #expect(PrayerKind.qiyam.allows(.group))
        #expect(!PrayerKind.qiyam.allows(.late))
        #expect(!PrayerKind.qiyam.allows(.groupWithVoluntary))
    }

    @Test("The obligatory five allow every method")
    func obligatory() {
        for kind in [PrayerKind.fajr, .dhuhr, .asr, .maghrib, .isha] {
            for method in PrayerMethod.allCases {
                #expect(kind.allows(method), "\(kind) should allow \(method)")
            }
        }
    }
}
