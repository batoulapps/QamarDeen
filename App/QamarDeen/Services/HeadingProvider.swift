//
//  HeadingProvider.swift
//  QamarDeen
//
//  Compass heading, for pointing at the qibla.
//

import CoreLocation
import Observation
import OSLog

/// Live compass heading from the magnetometer.
///
/// Separate from `LocationProvider`, which takes a single coarse fix and stops.
/// Heading is a continuous stream and has to be switched off the moment the
/// screen showing it goes away, or it keeps the magnetometer running and drains
/// the battery behind a screen nobody is looking at.
@MainActor
@Observable
final class HeadingProvider: NSObject {

    enum Availability: Equatable {
        case available
        /// No magnetometer — every simulator, and some iPads.
        case noCompass
        case denied
    }

    /// Degrees clockwise from north that the top of the device points at.
    private(set) var heading: Double?

    /// How wide the error could be, in degrees. Negative means invalid.
    private(set) var accuracy: Double?

    private(set) var availability: Availability = .available

    /// Whether the reading is trustworthy enough to point someone at.
    ///
    /// Apple's own Compass shows a calibration prompt beyond roughly 20°; a
    /// qibla arrow that is 40° out is worse than no arrow, because it looks
    /// just as confident.
    var isReliable: Bool {
        guard let accuracy else { return false }
        return accuracy >= 0 && accuracy <= 20
    }

    private let manager = CLLocationManager()
    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "heading")

    override init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 1          // degrees of change before an update
        manager.headingOrientation = .portrait

        if !CLLocationManager.headingAvailable() {
            availability = .noCompass
        }
    }

    func start() {
        guard CLLocationManager.headingAvailable() else {
            availability = .noCompass
            return
        }
        manager.startUpdatingHeading()
    }

    func stop() {
        manager.stopUpdatingHeading()
    }
}

// MARK: - CLLocationManagerDelegate

extension HeadingProvider: CLLocationManagerDelegate {

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // `trueHeading` is what a bearing from true north must be compared
        // against, but it is only populated when location services are running.
        // Magnetic heading is the fallback, and is wrong by the local magnetic
        // declination — up to a few degrees in most inhabited places.
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        let reported = newHeading.headingAccuracy

        MainActor.assumeIsolated {
            self.heading = value
            self.accuracy = reported
        }
    }

    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        // Let the system ask for the figure-of-eight when it wants to; a qibla
        // arrow is exactly the case where accuracy is worth the interruption.
        true
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        MainActor.assumeIsolated {
            if (error as? CLError)?.code == .denied {
                self.availability = .denied
            }
            self.logger.error("Heading failed: \(error.localizedDescription)")
        }
    }
}
