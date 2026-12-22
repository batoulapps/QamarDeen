//
//  MethodSuggestion.swift
//  QamarDeen
//
//  Picking a sensible calculation method for a place.
//

import Adhan
import CoreLocation
import Foundation

/// Suggests the calculation method a place's mosques most commonly use.
///
/// Method is the single setting most likely to make the app's times disagree
/// with the local masjid, and it is also the one users are least equipped to
/// answer cold — "Muslim World League or Umm al-Qura?" is not a question most
/// people can field. Regional convention is a much better opening bid than a
/// global default, and the setting stays editable either way.
///
/// These are conventions, not authority. Where a country is genuinely split the
/// more widespread choice is used, and the setup screen says plainly that it is
/// a suggestion to check against the local mosque.
enum MethodSuggestion {

    static func method(forCountryCode code: String?) -> Adhan.CalculationMethod {
        guard let code = code?.uppercased() else { return .muslimWorldLeague }

        switch code {
        case "SA":
            return .ummAlQura
        case "AE":
            return .dubai
        case "KW":
            return .kuwait
        case "QA":
            return .qatar
        case "EG", "SY", "LB", "SD", "LY", "IQ", "JO", "PS", "YE":
            return .egyptian
        case "PK", "IN", "BD", "AF", "LK", "NP":
            return .karachi
        case "TR":
            return .turkey
        case "IR":
            return .tehran
        case "SG", "MY", "ID", "BN", "TH", "PH":
            return .singapore
        case "US", "CA", "MX":
            return .northAmerica
        default:
            // Muslim World League is the most widely used method outside the
            // regions above, and Adhan's own default.
            return .muslimWorldLeague
        }
    }

    /// Resolves a country from coordinates, for suggesting a method after a
    /// location fix. Returns `nil` rather than guessing if geocoding fails.
    static func countryCode(for place: PrayerTimesService.Place) async -> String? {
        let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
        let marks = try? await CLGeocoder().reverseGeocodeLocation(location)
        return marks?.first?.isoCountryCode
    }

    /// Best guess before any location is known, from the device region.
    static var fromDeviceRegion: Adhan.CalculationMethod {
        method(forCountryCode: Locale.current.region?.identifier)
    }
}

// MARK: - Display

extension Adhan.CalculationMethod {

    var displayName: LocalizedStringResource {
        switch self {
        case .muslimWorldLeague:        "Muslim World League"
        case .egyptian:                 "Egyptian General Authority"
        case .karachi:                  "University of Islamic Sciences, Karachi"
        case .ummAlQura:                "Umm al-Qura, Makkah"
        case .dubai:                    "Dubai"
        case .moonsightingCommittee:    "Moonsighting Committee"
        case .northAmerica:             "ISNA, North America"
        case .kuwait:                   "Kuwait"
        case .qatar:                    "Qatar"
        case .singapore:                "Singapore"
        case .tehran:                   "Institute of Geophysics, Tehran"
        case .turkey:                   "Diyanet, Turkey"
        case .other:                    "Custom"
        }
    }

    /// Where each method is usually followed, to help someone recognise theirs.
    var regionHint: LocalizedStringResource? {
        switch self {
        case .muslimWorldLeague:        "Widely used in Europe and worldwide"
        case .egyptian:                 "Egypt, Levant, Iraq, Yemen"
        case .karachi:                  "Pakistan, India, Bangladesh, Afghanistan"
        case .ummAlQura:                "Saudi Arabia"
        case .dubai:                    "United Arab Emirates"
        case .moonsightingCommittee:    "Follows local moonsighting"
        case .northAmerica:             "United States and Canada"
        case .kuwait:                   "Kuwait"
        case .qatar:                    "Qatar"
        case .singapore:                "Singapore, Malaysia, Indonesia"
        case .tehran:                   "Iran"
        case .turkey:                   "Türkiye"
        case .other:                    nil
        }
    }
}

extension Madhab {

    var displayName: LocalizedStringResource {
        switch self {
        case .shafi:    "Shafi, Maliki, Hanbali"
        case .hanafi:   "Hanafi"
        }
    }

    var asrDescription: LocalizedStringResource {
        switch self {
        case .shafi:    "Asr begins when a shadow equals an object's length"
        case .hanafi:   "Asr begins when a shadow is twice an object's length"
        }
    }
}
