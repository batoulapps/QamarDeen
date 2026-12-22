//
//  AdhkarTests.swift
//  QamarDeenTests
//

import CoreData
import Foundation
import Testing
@testable import QamarDeen

@Suite("Adhkar")
struct DhikrTypeTests {

    @Test("Raw values are frozen, as they are what the rows hold")
    func rawValuesAreStable() {
        #expect(DhikrKind.ayatAlKursi.rawValue == 0)
        #expect(DhikrKind.theThreeQuls.rawValue == 1)
        #expect(DhikrKind.blessingsOnTheProphet.rawValue == 11)
        #expect(DhikrSession.morning.rawValue == 0)
        #expect(DhikrSession.evening.rawValue == 1)

        // No two share a raw value; a collision would silently merge two adhkar.
        #expect(Set(DhikrKind.allCases.map(\.rawValue)).count == DhikrKind.allCases.count)
    }

    @Test("Every dhikr is said at least once, and belongs to a session")
    func allAreWellFormed() {
        for kind in DhikrKind.allCases {
            #expect(kind.repetitions >= 1, "\(kind) has no repetitions")
            #expect(!kind.sessions.isEmpty, "\(kind) belongs to no session")
        }
    }

    @Test("Session membership is respected in both directions")
    func sessionMembership() {
        let morning = DhikrKind.all(in: .morning)
        let evening = DhikrKind.all(in: .evening)

        #expect(!morning.isEmpty)
        #expect(!evening.isEmpty)

        // The words of perfect refuge are an evening remembrance here.
        #expect(!morning.contains(.perfectWords))
        #expect(evening.contains(.perfectWords))

        for kind in morning { #expect(kind.belongs(to: .morning)) }
        for kind in evening { #expect(kind.belongs(to: .evening)) }
    }

    /// Adhkar should not out-score the prayers. The existing scale puts an
    /// obligatory prayer between 100 and 500; a full set of adhkar sitting
    /// above that would distort what the totals mean.
    @Test("A full session does not outweigh a prayer in congregation")
    func scoringStaysProportionate() {
        let fullMorning = DhikrKind.all(in: .morning).reduce(0) { $0 + $1.points }
        let prayerInCongregation = Points.value(for: .group, kind: .dhuhr)

        #expect(fullMorning <= prayerInCongregation)
    }
}

@Suite("Recording adhkar", .serialized)
@MainActor
struct AdhkarRecordingTests {

    private func makeContext() -> NSManagedObjectContext {
        PersistenceController.inMemory().viewContext
    }

    @Test("Marking one done records it for that session only")
    func recordsPerSession() {
        let context = makeContext()

        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: true, on: .now, in: context)

        #expect(DayRepository.completedAdhkar(session: .morning, on: .now, in: context) == [.ayatAlKursi])
        #expect(DayRepository.completedAdhkar(session: .evening, on: .now, in: context).isEmpty)
    }

    @Test("The same dhikr can be done in both sessions of one day")
    func bothSessions() {
        let context = makeContext()

        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: true, on: .now, in: context)
        DayRepository.setDhikr(.ayatAlKursi, session: .evening, done: true, on: .now, in: context)

        let day = DayRepository.day(for: .now, in: context)
        #expect(day?.dhikrList.count == 2)
        #expect(DayRepository.completedAdhkar(session: .morning, on: .now, in: context) == [.ayatAlKursi])
        #expect(DayRepository.completedAdhkar(session: .evening, on: .now, in: context) == [.ayatAlKursi])
    }

    @Test("Marking done twice does not record it twice")
    func idempotent() {
        let context = makeContext()

        DayRepository.setDhikr(.seekingForgiveness, session: .morning, done: true, on: .now, in: context)
        DayRepository.setDhikr(.seekingForgiveness, session: .morning, done: true, on: .now, in: context)

        #expect(DayRepository.day(for: .now, in: context)?.dhikrList.count == 1)
    }

    @Test("Clearing removes it")
    func clearing() {
        let context = makeContext()

        DayRepository.setDhikr(.glorifyAndPraise, session: .evening, done: true, on: .now, in: context)
        DayRepository.setDhikr(.glorifyAndPraise, session: .evening, done: false, on: .now, in: context)

        #expect(DayRepository.completedAdhkar(session: .evening, on: .now, in: context).isEmpty)
    }

    @Test("Clearing something never recorded does not create a day")
    func clearingDoesNotCreate() {
        let context = makeContext()

        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: false, on: .now, in: context)

        #expect(DayRepository.day(for: .now, in: context) == nil)
    }

    @Test("Adhkar count towards the day's score and mark it active")
    func scoring() throws {
        let context = makeContext()

        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: true, on: .now, in: context)
        DayRepository.setDhikr(.theThreeQuls, session: .morning, done: true, on: .now, in: context)

        let day = try #require(DayRepository.day(for: .now, in: context))
        #expect(day.dhikrPoints == DhikrKind.ayatAlKursi.points + DhikrKind.theThreeQuls.points)
        #expect(day.totalPoints == day.dhikrPoints)
        #expect(day.hasActivity, "a day with only adhkar is still a day with something on it")
    }

    @Test("Adhkar on different days stay separate")
    func daysAreIndependent() {
        let context = makeContext()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!

        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: true, on: .now, in: context)
        DayRepository.setDhikr(.seekingForgiveness, session: .morning, done: true, on: yesterday, in: context)

        #expect(DayRepository.completedAdhkar(session: .morning, on: .now, in: context) == [.ayatAlKursi])
        #expect(DayRepository.completedAdhkar(session: .morning, on: yesterday, in: context) == [.seekingForgiveness])
    }
}

@Suite("Custom adhkar", .serialized)
@MainActor
struct CustomAdhkarTests {

    private func makeContext() -> NSManagedObjectContext {
        PersistenceController.inMemory().viewContext
    }

    @Test("A custom dhikr can be added and completed")
    func addAndComplete() throws {
        let context = makeContext()

        let custom = DayRepository.addCustomDhikr(
            title: "Ten tasbih", repetitions: 10, session: .morning, in: context
        )
        let id = try #require(custom.uuid)

        DayRepository.setCustomDhikr(id, session: .morning, done: true, on: .now, in: context)

        let day = try #require(DayRepository.day(for: .now, in: context))
        let recorded = try #require(day.dhikrList.first { $0.customID == id })

        #expect(recorded.isCustom)
        #expect(recorded.session == .morning)
        #expect(custom.repetitions == 10)
    }

    @Test("A blank or zero-count custom dhikr is still usable")
    func defaultsAreSane() {
        let context = makeContext()
        let custom = DayRepository.addCustomDhikr(
            title: "", repetitions: 0, session: .evening, in: context
        )

        // Never zero: a dhikr said no times is not a dhikr.
        #expect(custom.repetitions == 1)
        #expect(!custom.displayTitle.isEmpty, "a missing title still needs something to show")
    }

    /// Deleting a definition has to take its completions with it, or past days
    /// keep rows that nothing can resolve a title for.
    @Test("Deleting a custom dhikr removes its records too")
    func deletingRemovesRecords() throws {
        let context = makeContext()
        let calendar = Calendar.current

        let custom = DayRepository.addCustomDhikr(
            title: "Extra", repetitions: 3, session: .morning, in: context
        )
        let id = try #require(custom.uuid)

        for offset in 0..<3 {
            let date = calendar.date(byAdding: .day, value: -offset, to: .now)!
            DayRepository.setCustomDhikr(id, session: .morning, done: true, on: date, in: context)
        }

        DayRepository.removeCustomDhikr(custom, in: context)

        let request = Dhikr.fetchRequest()
        request.predicate = NSPredicate(format: "customID == %@", id as CVarArg)
        #expect((try? context.fetch(request))?.isEmpty == true)
    }

    @Test("Custom and built-in adhkar coexist without colliding")
    func coexist() throws {
        let context = makeContext()

        let custom = DayRepository.addCustomDhikr(
            title: "Mine", repetitions: 1, session: .morning, in: context
        )
        let id = try #require(custom.uuid)

        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: true, on: .now, in: context)
        DayRepository.setCustomDhikr(id, session: .morning, done: true, on: .now, in: context)

        let day = try #require(DayRepository.day(for: .now, in: context))
        #expect(day.dhikrList.count == 2)
        #expect(day.dhikrList.filter(\.isCustom).count == 1)

        // Clearing the built-in one must not disturb the custom one.
        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: false, on: .now, in: context)
        #expect(day.dhikrList.count == 1)
        #expect(day.dhikrList.first?.customID == id)
    }
}

@Suite("Adhkar reset with the day", .serialized)
@MainActor
struct AdhkarDayBoundaryTests {

    /// Completions belong to a day. Yesterday's ticks must not appear today —
    /// which is what a checklist that never resets would do.
    @Test("Yesterday's completions do not carry into today")
    func doNotCarryOver() {
        let context = PersistenceController.inMemory().viewContext
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!

        for kind in DhikrKind.all(in: .morning) {
            DayRepository.setDhikr(kind, session: .morning, done: true, on: yesterday, in: context)
        }

        #expect(
            DayRepository.completedAdhkar(session: .morning, on: yesterday, in: context).count
                == DhikrKind.all(in: .morning).count
        )
        #expect(DayRepository.completedAdhkar(session: .morning, on: .now, in: context).isEmpty)
    }

    /// The predicate the list uses traverses a relationship, which is easy to
    /// get subtly wrong and would show an empty list against a full store.
    @Test("The day predicate matches what was written")
    func predicateMatches() throws {
        let context = PersistenceController.inMemory().viewContext
        DayRepository.setDhikr(.ayatAlKursi, session: .morning, done: true, on: .now, in: context)

        let request = Dhikr.fetchRequest()
        request.predicate = NSPredicate(format: "day.dayKey == %lld", DayKey.make(for: .now))

        let matches = try context.fetch(request)
        #expect(matches.count == 1)
        #expect(matches.first?.kind == .ayatAlKursi)
    }
}
