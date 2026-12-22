//
//  WatchBridgeTests.swift
//  QamarDeenTests
//
//  The wire format between phone and watch. Both sides are built from the same
//  source, so the risk is not disagreement today but silent drift later: a
//  field renamed on one side and not the other fails by delivering nothing,
//  with no error anywhere.
//

import Foundation
import Testing
@testable import QamarDeen

@Suite("Watch payloads")
struct WatchBridgeTests {

    // MARK: - Configuration

    @Test("A configuration survives the trip out and back")
    func configurationRoundTrips() {
        let original = TransferredConfiguration(
            methodKey: "ummAlQura",
            madhabRaw: 2,
            hijriOffset: -1,
            showsShuruq: true,
            latitude: 21.4225,
            longitude: 39.8262,
            placeName: "Makkah"
        )

        let restored = TransferredConfiguration(dictionary: original.dictionary)
        #expect(restored == original)
    }

    /// `WCSession` only accepts property-list types. Anything else throws at
    /// send time, on the device, with the payload silently lost.
    @Test("Every value sent is property-list safe")
    func payloadIsPropertyListSafe() {
        let configuration = TransferredConfiguration(
            methodKey: "egyptian", madhabRaw: 1, hijriOffset: 0, showsShuruq: false,
            latitude: 41.0082, longitude: 28.9784, placeName: "Istanbul"
        )
        #expect(PropertyListSerialization.propertyList(configuration.dictionary, isValidFor: .binary))

        let log = WatchBridge.payload(dayKey: 20_260_727, kind: .asr, method: .group)
        #expect(PropertyListSerialization.propertyList(log, isValidFor: .binary))
    }

    @Test("A configuration with no location still round-trips")
    func unconfiguredRoundTrips() {
        let empty = TransferredConfiguration(
            methodKey: nil, madhabRaw: 1, hijriOffset: 0, showsShuruq: false,
            latitude: nil, longitude: nil, placeName: nil
        )

        let restored = TransferredConfiguration(dictionary: empty.dictionary)
        #expect(restored == empty)
        #expect(restored.methodKey == nil)
        #expect(restored.latitude == nil)
    }

    @Test("Missing keys fall back rather than crashing")
    func missingKeysAreTolerated() {
        // An older watch build receiving a newer payload, or vice versa.
        let sparse = TransferredConfiguration(dictionary: ["madhab": 2])
        #expect(sparse.madhabRaw == 2)
        #expect(sparse.methodKey == nil)
        #expect(sparse.hijriOffset == 0)
        #expect(!sparse.showsShuruq)
    }

    // MARK: - Logged prayers

    @Test("A logged prayer survives the trip out and back")
    func logRoundTrips() throws {
        for kind in PrayerKind.allCases {
            for method in [PrayerMethod.alone, .group, .late, .excused] {
                let payload = WatchBridge.payload(dayKey: 20_260_727, kind: kind, method: method)
                let parsed = try #require(WatchBridge.parseLoggedPrayer(from: payload))

                #expect(parsed.dayKey == 20_260_727)
                #expect(parsed.kind == kind)
                #expect(parsed.method == method)
            }
        }
    }

    @Test("Malformed payloads are rejected rather than half-applied")
    func malformedPayloadsRejected() {
        #expect(WatchBridge.parseLoggedPrayer(from: [:]) == nil)
        #expect(WatchBridge.parseLoggedPrayer(from: ["kind": "something-else"]) == nil)

        // Right shape, unknown enum values — must not coerce to a valid case
        // and log the wrong prayer.
        var bogus = WatchBridge.payload(dayKey: 1, kind: .fajr, method: .alone)
        bogus["prayerKind"] = 99
        #expect(WatchBridge.parseLoggedPrayer(from: bogus) == nil)

        var bogusMethod = WatchBridge.payload(dayKey: 1, kind: .fajr, method: .alone)
        bogusMethod["prayerMethod"] = 99
        #expect(WatchBridge.parseLoggedPrayer(from: bogusMethod) == nil)
    }

    /// The watch names the day it is logging with no access to Core Data, so
    /// both sides must derive the same key or a wrist log lands on the wrong
    /// row.
    @Test("Watch and phone agree on which day a log belongs to")
    func dayKeysAgree() {
        let moments = [Date.now, Date(timeIntervalSinceNow: -86_400), Date(timeIntervalSinceNow: 86_400)]

        for moment in moments {
            #expect(DayKey.make(for: moment) == DayRepository.key(for: moment))
        }
    }
}
