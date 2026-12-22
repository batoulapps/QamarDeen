//
//  PrayerTimesService.swift
//  QamarDeen
//
//  Computed prayer times, via batoulapps/adhan-swift.
//

import Adhan
import Foundation
import Observation
import OSLog

/// Today's prayer times for a location, and the arithmetic around them.
///
/// Prayer times are religiously load-bearing: people pray by them. Two rules
/// follow from that and are enforced throughout this file.
///
/// 1. **Nothing is guessed.** Calculation method, madhab and high-latitude rule
///    are all user-chosen. There is no "sensible default" — the correct method
///    varies by region and the wrong one is wrong by many minutes.
/// 2. **Absence is visible.** With no location the service publishes `nil`
///    rather than a plausible-looking fallback. A screen showing no times is
///    honest; a screen showing times for the wrong city is not.
@MainActor
@Observable
final class PrayerTimesService {

    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "prayer-times")

    /// Where times are being computed for, or `nil` if unknown.
    private(set) var place: Place?

    /// Today's times, recomputed when the place, settings or day change.
    private(set) var today: DayTimes?

    struct Place: Equatable, Sendable, Codable {
        var latitude: Double
        var longitude: Double
        /// Human-readable label, e.g. "Amman". Nil until geocoding resolves.
        var name: String?

        var coordinates: Coordinates {
            Coordinates(latitude: latitude, longitude: longitude)
        }
    }

    /// The six computed times plus the derived night marks.
    struct DayTimes: Equatable, Sendable {
        var date: Date
        var fajr: Date
        var sunrise: Date
        var dhuhr: Date
        var asr: Date
        var maghrib: Date
        var isha: Date
        /// Midpoint between maghrib and fajr — the start of qiyam's window.
        var middleOfNight: Date?
        /// Start of the last third of the night, the preferred qiyam window.
        var lastThirdOfNight: Date?

        /// The time for one of the app's tracked prayers.
        ///
        /// `qiyam` maps to the last third of the night rather than a computed
        /// prayer: it has no fixed time, and the last third is when it is
        /// traditionally prayed.
        func time(for kind: PrayerKind) -> Date? {
            switch kind {
            case .fajr:     fajr
            case .shuruq:   sunrise
            case .dhuhr:    dhuhr
            case .asr:      asr
            case .maghrib:  maghrib
            case .isha:     isha
            case .qiyam:    lastThirdOfNight
            }
        }

        /// Times in the order they occur, for display.
        var ordered: [(kind: PrayerKind, time: Date)] {
            PrayerKind.allCases.compactMap { kind in
                time(for: kind).map { (kind, $0) }
            }
        }
    }

    // MARK: - Computing

    /// Recomputes for a given day. Returns `nil` if there is no location, or if
    /// Adhan cannot solve for these coordinates — which genuinely happens at
    /// extreme latitudes where the sun does not cross the horizon.
    /// `method` overrides the stored setting, so the setup screen can preview a
    /// method's times before committing to it — seeing the numbers is how
    /// someone recognises their own mosque's timetable, not reading a name.
    func times(
        on date: Date,
        settings: AppSettings,
        method: Adhan.CalculationMethod? = nil,
        calendar: Calendar = .current
    ) -> DayTimes? {
        guard place != nil else { return nil }

        // One implementation of the arithmetic, shared with the widget.
        var configuration = settings.prayerConfiguration
        configuration.place = place
        if let method { configuration.method = method }
        return configuration.times(on: date, calendar: calendar)
    }

    /// Refreshes `today`. Call on launch, on settings change, and at midnight.
    func refresh(settings: AppSettings, now: Date = .now) {
        today = times(on: now, settings: settings)
    }

    func setPlace(_ newPlace: Place?, settings: AppSettings) {
        place = newPlace
        // Persisted, or the app forgets where it is on every launch and has to
        // ask for location again.
        settings.savedPlace = newPlace
        refresh(settings: settings)
    }

    /// Restores the stored place on launch.
    func restore(from settings: AppSettings) {
        place = settings.savedPlace
        refresh(settings: settings)
    }

    // MARK: - Next and current

    /// The next prayer and when it falls, rolling into tomorrow after isha.
    func next(after now: Date = .now, settings: AppSettings) -> (kind: PrayerKind, time: Date)? {
        guard let today else { return nil }

        // Only the five obligatory prayers plus sunrise are scheduled events;
        // qiyam is a window, not a moment to count down to.
        let scheduled = today.ordered.filter { $0.kind != .qiyam }

        if let upcoming = scheduled.first(where: { $0.time > now }) {
            return upcoming
        }

        // Past isha: the next prayer is tomorrow's fajr.
        guard let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now),
              let next = times(on: tomorrow, settings: settings)
        else { return nil }

        return (.fajr, next.fajr)
    }

    /// The prayer whose window the given moment falls in.
    func current(at now: Date = .now) -> PrayerKind? {
        guard let today else { return nil }

        return today.ordered
            .filter { $0.kind != .qiyam && $0.time <= now }
            .last?
            .kind
    }

    // MARK: - Inferring how a prayer was performed

    /// How late a prayer was logged, relative to its computed time.
    ///
    /// Used to *suggest* `.late` rather than to impose it. Whether a prayer
    /// counts as late is a judgement the app has no business making on the
    /// user's behalf — it can only point out that the window had passed.
    func lateness(for kind: PrayerKind, loggedAt moment: Date = .now) -> TimeInterval? {
        guard let scheduled = today?.time(for: kind) else { return nil }
        return moment.timeIntervalSince(scheduled)
    }

    /// Whether logging this prayer now falls after the next prayer has entered,
    /// which is the usual working definition of having prayed it late.
    func isPastWindow(for kind: PrayerKind, at moment: Date = .now) -> Bool {
        guard let today else { return false }

        let scheduled = today.ordered.filter { $0.kind != .qiyam }
        guard let index = scheduled.firstIndex(where: { $0.kind == kind }) else { return false }

        // Sunrise closes the fajr window; otherwise the next prayer does.
        let nextIndex = scheduled.index(after: index)
        guard nextIndex < scheduled.endIndex else { return false }

        return moment >= scheduled[nextIndex].time
    }
}

// MARK: - Qibla

extension PrayerTimesService {

    /// Compass bearing to the Kaaba, in degrees from true north.
    var qiblaDirection: Double? {
        place.map { Qibla(coordinates: $0.coordinates).direction }
    }
}

// MARK: - Method metadata

extension Adhan.CalculationMethod {

    /// Every method Adhan ships, in a stable order for the picker.
    static var selectable: [Adhan.CalculationMethod] {
        [
            .muslimWorldLeague, .egyptian, .karachi, .ummAlQura, .dubai,
            .moonsightingCommittee, .northAmerica, .kuwait, .qatar,
            .singapore, .tehran, .turkey, .other,
        ]
    }

    /// Stable string for `UserDefaults`. Adhan's enum has no raw value, and
    /// storing the case position would silently remap if upstream inserts one.
    var storageKey: String {
        switch self {
        case .muslimWorldLeague:        "muslimWorldLeague"
        case .egyptian:                 "egyptian"
        case .karachi:                  "karachi"
        case .ummAlQura:                "ummAlQura"
        case .dubai:                    "dubai"
        case .moonsightingCommittee:    "moonsightingCommittee"
        case .northAmerica:             "northAmerica"
        case .kuwait:                   "kuwait"
        case .qatar:                    "qatar"
        case .singapore:                "singapore"
        case .tehran:                   "tehran"
        case .turkey:                   "turkey"
        case .other:                    "other"
        @unknown default:               "muslimWorldLeague"
        }
    }

    init?(storageKey: String) {
        guard let match = Self.selectable.first(where: { $0.storageKey == storageKey }) else {
            return nil
        }
        self = match
    }

    /// Short label. Deliberately names the issuing authority rather than a
    /// region, because that is how people recognise their own method.
    var name: LocalizedStringResource {
        switch self {
        case .muslimWorldLeague:        "Muslim World League"
        case .egyptian:                 "Egyptian General Authority"
        case .karachi:                  "University of Karachi"
        case .ummAlQura:                "Umm al-Qura, Makkah"
        case .dubai:                    "Dubai"
        case .moonsightingCommittee:    "Moonsighting Committee"
        case .northAmerica:             "ISNA, North America"
        case .kuwait:                   "Kuwait"
        case .qatar:                    "Qatar"
        case .singapore:                "Singapore"
        case .tehran:                   "Tehran"
        case .turkey:                   "Diyanet, Turkey"
        case .other:                    "Other"
        @unknown default:               "Other"
        }
    }

    /// Where each method is normally used, to help someone pick.
    var detail: LocalizedStringResource {
        switch self {
        case .muslimWorldLeague:        "Fajr 18°, Isha 17°. Widely used in Europe and the Far East."
        case .egyptian:                 "Fajr 19.5°, Isha 17.5°. Egypt, Syria, Iraq, Lebanon, Malaysia."
        case .karachi:                  "Fajr and Isha 18°. Pakistan, Bangladesh, India, Afghanistan."
        case .ummAlQura:                "Fajr 18.5°, Isha 90 minutes after Maghrib. Saudi Arabia."
        case .dubai:                    "Fajr and Isha 18.2°, with small offsets. The UAE."
        case .moonsightingCommittee:    "18° with seasonal adjustment. Recommended for North America and the UK."
        case .northAmerica:             "Fajr 15°, Isha 15°. The older ISNA method."
        case .kuwait:                   "Fajr 18°, Isha 17.5°."
        case .qatar:                    "Fajr 18°, Isha 90 minutes after Maghrib."
        case .singapore:                "Fajr 20°, Isha 18°."
        case .tehran:                   "Institute of Geophysics, University of Tehran."
        case .turkey:                   "Diyanet İşleri Başkanlığı."
        case .other:                    "Custom angles."
        @unknown default:               "Custom angles."
        }
    }
}

extension Madhab {

    var name: LocalizedStringResource {
        switch self {
        case .shafi:    "Shafi, Maliki, Hanbali"
        case .hanafi:   "Hanafi"
        }
    }

    /// The madhab only changes Asr, so say so rather than implying it moves
    /// every prayer.
    var detail: LocalizedStringResource {
        switch self {
        case .shafi:    "Asr when an object's shadow equals its length"
        case .hanafi:   "Asr when an object's shadow is twice its length"
        }
    }
}
