//
//  QamarDeenWatchApp.swift
//  QamarDeenWatch
//

import Adhan
import SwiftUI

@main
struct QamarDeenWatchApp: App {

    @State private var bridge = WatchBridge.shared

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(bridge)
                .task { bridge.activate() }
        }
    }
}

/// Prayer configuration on the watch, rebuilt from whatever the phone last sent.
///
/// The watch computes its own times rather than asking the phone for them. It
/// only needs a location and a method, both of which change rarely, and doing
/// the arithmetic locally means the watch keeps working with the phone out of
/// range — which is exactly when someone is most likely to be looking at their
/// wrist instead of their pocket.
@MainActor
@Observable
final class WatchPrayerTimes {

    private(set) var configuration: PrayerConfiguration?
    private(set) var placeName: String?
    private(set) var showsShuruq = false

    func update(from transferred: TransferredConfiguration?) {
        guard let transferred,
              let methodKey = transferred.methodKey,
              let latitude = transferred.latitude,
              let longitude = transferred.longitude
        else {
            configuration = nil
            return
        }

        configuration = PrayerConfiguration(
            place: .init(latitude: latitude, longitude: longitude, name: transferred.placeName),
            method: Adhan.CalculationMethod(storageKey: methodKey) ?? .muslimWorldLeague,
            madhab: Madhab(rawValue: transferred.madhabRaw) ?? .shafi,
            highLatitudeRule: nil,
            adjustments: [:]
        )
        placeName = transferred.placeName
        showsShuruq = transferred.showsShuruq
        HijriCalendar.offset = transferred.hijriOffset
    }

    var today: PrayerTimesService.DayTimes? {
        configuration?.times(on: .now)
    }

    func next(after moment: Date = .now) -> (kind: PrayerKind, time: Date)? {
        configuration?.next(after: moment)
    }

    var visiblePrayers: [PrayerKind] {
        PrayerKind.allCases.filter { showsShuruq || $0 != .shuruq }
    }
}
