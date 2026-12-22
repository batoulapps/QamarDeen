//
//  LocationProvider.swift
//  QamarDeen
//

import CoreLocation
import Observation
import OSLog

/// Supplies the coordinates prayer times are computed from.
///
/// Deliberately coarse and infrequent. Prayer times shift by roughly a minute
/// over 20km, so `kCLLocationAccuracyReducedAccuracy` is plenty and there is no
/// reason to ask for anything sharper — the app should not hold a precise trace
/// of where someone prays. A single fix on demand, never continuous updates.
@MainActor
@Observable
final class LocationProvider: NSObject {

    enum Authorization: Equatable {
        case notDetermined
        case denied
        case authorized
        /// Location services are off device-wide, or restricted by policy.
        case unavailable
    }

    private(set) var authorization: Authorization = .notDetermined
    private(set) var isResolving = false

    private let manager = CLLocationManager()
    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "location")
    private var continuation: CheckedContinuation<PrayerTimesService.Place?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        // Three kilometres is far finer than prayer times need — they shift by
        // about a minute over 20km — and it keeps the app from holding a
        // precise record of where someone prays.
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        syncAuthorization()
    }

    // MARK: - Requesting

    /// Asks for permission if needed, then resolves a single fix.
    /// Returns `nil` if permission is refused or no fix arrives.
    func requestPlace() async -> PrayerTimesService.Place? {
        syncAuthorization()

        if authorization == .notDetermined {
            manager.requestWhenInUseAuthorization()
            // The delegate callback drives the next step; give it a moment to
            // land before asking for a fix.
            try? await Task.sleep(for: .seconds(1))
            syncAuthorization()
        }

        guard authorization == .authorized else { return nil }

        isResolving = true
        defer { isResolving = false }

        let place = await withCheckedContinuation { continuation in
            self.continuation = continuation
            manager.requestLocation()
        }

        guard let place else { return nil }
        return await named(place)
    }

    /// Adds a human-readable label. Failure is fine — a place with coordinates
    /// and no name still produces correct times.
    private func named(_ place: PrayerTimesService.Place) async -> PrayerTimesService.Place {
        let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
        guard let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first else {
            return place
        }

        var named = place
        named.name = mark.locality ?? mark.administrativeArea ?? mark.country
        return named
    }

    private func syncAuthorization() {
        authorization = switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:   .authorized
        case .denied:                                   .denied
        case .restricted:                               .unavailable
        default:                                        .notDetermined
        }
    }

    private func finish(with place: PrayerTimesService.Place?) {
        continuation?.resume(returning: place)
        continuation = nil
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationProvider: CLLocationManagerDelegate {

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let fix = locations.last else { return }
        let place = PrayerTimesService.Place(
            latitude: fix.coordinate.latitude,
            longitude: fix.coordinate.longitude,
            name: nil
        )
        Task { @MainActor in finish(with: place) }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: any Error
    ) {
        Task { @MainActor in
            logger.notice("Location request failed: \(error.localizedDescription)")
            finish(with: nil)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            syncAuthorization()
            // A refusal arriving mid-request has to release the waiter, or
            // `requestPlace()` never returns.
            if authorization != .authorized, continuation != nil {
                finish(with: nil)
            }
        }
    }
}
