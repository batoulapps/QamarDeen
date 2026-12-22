//
//  QiblaTests.swift
//  QamarDeenTests
//
//  Qibla bearings against published values.
//

import Foundation
import Testing
@testable import QamarDeen

@Suite("Qibla direction")
@MainActor
struct QiblaTests {

    private func service(at place: PrayerTimesService.Place) -> PrayerTimesService {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "qibla.\(UUID().uuidString)")!)
        let service = PrayerTimesService()
        service.setPlace(place, settings: settings)
        return service
    }

    /// Bearings widely published for each city, within a degree or two.
    /// A qibla that is a few degrees out is tolerable; one that is ninety
    /// degrees out points at a different continent, so the tolerance here is
    /// tight enough to catch a sign or trigonometry error.
    @Test("Bearings match published values", arguments: [
        (city: "Amman",      lat: 31.9539, lon: 35.9106, expected: 161.0),
        (city: "Cairo",      lat: 30.0444, lon: 31.2357, expected: 136.0),
        (city: "Istanbul",   lat: 41.0082, lon: 28.9784, expected: 151.0),
        (city: "London",     lat: 51.5074, lon: -0.1278, expected: 119.0),
        (city: "Jakarta",    lat: -6.2088, lon: 106.8456, expected: 295.0),
        (city: "New York",   lat: 40.7128, lon: -74.0060, expected: 58.0),
    ])
    func publishedBearings(city: String, lat: Double, lon: Double, expected: Double) throws {
        let place = PrayerTimesService.Place(latitude: lat, longitude: lon, name: city)
        let bearing = try #require(service(at: place).qiblaDirection)

        #expect(
            abs(bearing - expected) < 2.0,
            "\(city): expected about \(expected)°, got \(bearing.rounded())°"
        )
    }

    @Test("Every bearing is a valid compass direction")
    func bearingsAreInRange() throws {
        for (lat, lon) in [(64.1, -21.9), (-33.9, 151.2), (1.35, 103.8), (55.75, 37.6)] {
            let place = PrayerTimesService.Place(latitude: lat, longitude: lon, name: nil)
            let bearing = try #require(service(at: place).qiblaDirection)
            #expect(bearing >= 0 && bearing < 360, "bearing \(bearing) out of range at \(lat), \(lon)")
        }
    }

    @Test("Somewhere due north of Makkah points south")
    func dueNorthPointsSouth() throws {
        // Same longitude as the Kaaba, well to the north of it.
        let place = PrayerTimesService.Place(latitude: 45.0, longitude: 39.8262, name: nil)
        let bearing = try #require(service(at: place).qiblaDirection)

        #expect(abs(bearing - 180.0) < 1.0, "expected due south, got \(bearing)")
    }

    @Test("Without a location there is no bearing, rather than a wrong one")
    func noLocationNoBearing() {
        #expect(PrayerTimesService().qiblaDirection == nil)
    }
}
