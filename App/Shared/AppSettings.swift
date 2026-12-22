//
//  AppSettings.swift
//  QamarDeen
//
//  User preferences. Keys are kept identical to the Objective-C app's
//  Settings.plist so an upgrading user keeps their configuration.
//

import Adhan
import Observation
import SwiftUI

@MainActor
@Observable
final class AppSettings {

    /// Which Quran app the reading row hands off to.
    enum QuranApp: Int, CaseIterable, Identifiable {
        case quranReader = 1
        case iQuran = 2
        case mushaf = 3
        case none = 0

        var id: Int { rawValue }

        var name: LocalizedStringResource {
            switch self {
            case .quranReader:  "Quran Reader"
            case .iQuran:       "iQuran"
            case .mushaf:       "Al Mus'haf"
            case .none:         "None"
            }
        }

        /// Deep link into the chosen app at a given position, as built by
        /// `BAQuranViewController.m`.
        func url(surah: Int, ayah: Int) -> URL? {
            switch self {
            case .quranReader:  URL(string: "quranreader://sura=\(surah)&ayah=\(ayah)")
            case .iQuran:       URL(string: "iquran://\(surah):\(ayah)")
            case .mushaf:       URL(string: "mushaf://?sura=\(surah)&ayah=\(ayah)")
            case .none:         nil
            }
        }
    }

    // MARK: - Stored preferences

    var isMale: Bool { didSet { write(isMale, forKey: Keys.isMale) } }
    var showsShuruq: Bool { didSet { write(showsShuruq, forKey: Keys.isSevenDays) } }
    var arabicMode: Bool { didSet { write(arabicMode, forKey: Keys.arabicMode) } }

    /// Whether surah and Hijri month names should be shown in Arabic.
    ///
    /// Running the app in Arabic implies it, so the stored toggle only has to
    /// carry the other case: someone using an English interface who still wants
    /// the names in Arabic. Reading the *resolved* bundle language rather than
    /// `Locale.current` matters — a device set to a language the app does not
    /// ship falls back to English, and the names should follow the interface
    /// the user is actually looking at.
    var usesArabicNames: Bool {
        arabicMode || Self.interfaceLanguageIsArabic
    }

    static var interfaceLanguageIsArabic: Bool {
        Bundle.main.preferredLocalizations.first?.hasPrefix("ar") ?? false
    }
    var quranApp: QuranApp { didSet { write(quranApp.rawValue, forKey: Keys.quranApp) } }
    var requiresAuthentication: Bool { didSet { write(requiresAuthentication, forKey: Keys.protectionEnabled) } }
    var hijriOffset: Int {
        didSet {
            write(hijriOffset, forKey: Keys.hijriOffset)
            HijriCalendar.offset = hijriOffset
        }
    }

    // MARK: Prayer time calculation

    /// Deliberately optional with no default. A wrong calculation method is
    /// wrong by many minutes, so the app asks rather than assumes; `nil` means
    /// the user has not chosen and prayer times stay switched off.
    var calculationMethodKey: String? {
        didSet { write(calculationMethodKey, forKey: Keys.calculationMethod) }
    }

    var calculationMethod: Adhan.CalculationMethod {
        calculationMethodKey.flatMap(Adhan.CalculationMethod.init(storageKey:)) ?? .muslimWorldLeague
    }

    /// Whether prayer times are configured enough to show.
    var hasPrayerTimes: Bool { calculationMethodKey != nil }

    /// Whether the user dismissed prayer-time setup.
    ///
    /// Separate from `hasPrayerTimes` so "not yet asked" and "asked, declined"
    /// stay distinguishable — the first should prompt, the second must not keep
    /// nagging on every launch.
    /// Minutes after the adhan before the "record this" nudge fires.
    ///
    /// Not zero: a notification arriving at the exact moment of the call to
    /// prayer would interrupt the thing it is asking you to record.
    var prayerReminderDelayMinutes: Int {
        didSet { write(prayerReminderDelayMinutes, forKey: Keys.prayerReminderDelay) }
    }

    /// Wake-up before fajr on days a fast is likely.
    var suhoorRemindersEnabled: Bool {
        didSet { write(suhoorRemindersEnabled, forKey: Keys.suhoorReminders) }
    }

    /// How long before fajr to wake someone for suhoor.
    var suhoorLeadMinutes: Int {
        didSet { write(suhoorLeadMinutes, forKey: Keys.suhoorLead) }
    }

    // MARK: Khatm

    /// When the current reading-through of the Quran began. `nil` means no goal
    /// is being tracked.
    var khatmStartDate: Date? {
        didSet { write(khatmStartDate, forKey: Keys.khatmStart) }
    }

    /// Optional date to finish by.
    var khatmTargetDate: Date? {
        didSet { write(khatmTargetDate, forKey: Keys.khatmTarget) }
    }

    var hasKhatmGoal: Bool { khatmStartDate != nil }

    var hasDeclinedPrayerTimes: Bool {
        didSet { write(hasDeclinedPrayerTimes, forKey: Keys.declinedPrayerTimes) }
    }

    /// Show setup unprompted only when it has never been answered either way.
    var shouldOfferPrayerTimeSetup: Bool {
        !hasPrayerTimes && !hasDeclinedPrayerTimes
    }

    var madhab: Madhab {
        didSet { write(madhab.rawValue, forKey: Keys.madhab) }
    }

    /// `nil` means "let Adhan recommend one for this latitude", which is the
    /// right answer for almost everyone.
    var highLatitudeRule: HighLatitudeRule? {
        didSet {
            write(highLatitudeRule.map(Self.key(for:)), forKey: Keys.highLatitudeRule)
        }
    }

    /// Per-prayer minute adjustments, for communities whose masjid runs a few
    /// minutes off the calculated time.
    var prayerAdjustments: [PrayerKind: Int] {
        didSet {
            let encoded = prayerAdjustments.reduce(into: [String: Int]()) { result, entry in
                result[String(entry.key.rawValue)] = entry.value
            }
            write(encoded, forKey: Keys.prayerAdjustments)
        }
    }

    func adjustment(for kind: PrayerKind) -> Int {
        prayerAdjustments[kind] ?? 0
    }

    /// Last known location, so times work before CoreLocation reports back —
    /// and keep working with location permission switched off.
    var savedPlace: PrayerTimesService.Place? {
        didSet {
            let data = savedPlace.flatMap { try? JSONEncoder().encode($0) }
            write(data, forKey: Keys.savedPlace)
        }
    }

    /// Whether reminders should fire at computed prayer times rather than at
    /// hours the user picked by hand.
    var usesPrayerTimeReminders: Bool {
        didSet { write(usesPrayerTimeReminders, forKey: Keys.usesPrayerTimeReminders) }
    }

    // Reminders
    var remindersEnabled: Bool { didSet { write(remindersEnabled, forKey: Keys.remindersEnabled) } }
    var prayerRemindersEnabled: Bool { didSet { write(prayerRemindersEnabled, forKey: Keys.prayerReminders) } }
    var dailyReviewEnabled: Bool { didSet { write(dailyReviewEnabled, forKey: Keys.dailyReview) } }
    var dailyReviewHour: Int { didSet { write(dailyReviewHour, forKey: Keys.dailyReviewHour) } }
    var dailyReviewMinute: Int { didSet { write(dailyReviewMinute, forKey: Keys.dailyReviewMinute) } }
    var fastingRemindersEnabled: Bool { didSet { write(fastingRemindersEnabled, forKey: Keys.fastingReminders) } }

    /// Prayer reminder times, minutes-from-midnight keyed by prayer.
    var prayerReminderMinutes: [PrayerKind: Int] {
        didSet {
            let encoded = prayerReminderMinutes.reduce(into: [String: Int]()) { result, entry in
                result[String(entry.key.rawValue)] = entry.value
            }
            write(encoded, forKey: Keys.prayerReminderTimes)
        }
    }

    /// Prayers visible in the grid, honouring the Shuruq preference.
    var visiblePrayers: [PrayerKind] {
        PrayerKind.allCases.filter { showsShuruq || $0 != .shuruq }
    }

    /// Methods offered in the picker, honouring the gender preference.
    func availableMethods(for kind: PrayerKind) -> [PrayerMethod] {
        PrayerMethod.allCases.filter { method in
            guard kind.allows(method) else { return false }
            guard !method.isGenderSpecific || !isMale else { return false }
            return true
        }
    }

    // MARK: - Storage

    /// The app group both the app and its widget read from.
    nonisolated static let appGroupIdentifier = "group.com.batoulapps.QamarDeen"

    /// Shared defaults, falling back to `.standard` if the group is missing.
    ///
    /// The fallback matters: an unsigned or ad-hoc build has no app group
    /// entitlement, and `UserDefaults(suiteName:)` returns nil there. Refusing
    /// to launch over it would be absurd — the widget just cannot see anything,
    /// which is exactly the situation a build with no widget is already in.
    nonisolated static var shared: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    /// Copies settings out of `.standard` the first time the group is used.
    ///
    /// Anyone upgrading from a build before the widget has their preferences in
    /// the standard domain. Without this they would silently reset to defaults —
    /// including their calculation method and saved location.
    nonisolated private static func migrateFromStandardIfNeeded(into group: UserDefaults) {
        guard group !== UserDefaults.standard else { return }
        guard !group.bool(forKey: Keys.didMigrateToAppGroup) else { return }

        let standard = UserDefaults.standard
        for (key, value) in standard.dictionaryRepresentation() where Keys.all.contains(key) {
            // Never overwrite something already written to the group.
            if group.object(forKey: key) == nil {
                group.set(value, forKey: key)
            }
        }
        group.set(true, forKey: Keys.didMigrateToAppGroup)
    }

    /// Reads the prayer configuration straight from storage, off any actor.
    ///
    /// The widget needs these values and has no business constructing a
    /// main-actor observable object to get them. Kept next to the writing side
    /// so the key names cannot drift apart.
    nonisolated static func loadPrayerConfiguration(
        from defaults: UserDefaults = AppSettings.shared
    ) -> PrayerConfiguration {
        let place = defaults.data(forKey: Keys.savedPlace)
            .flatMap { try? JSONDecoder().decode(PrayerTimesService.Place.self, from: $0) }

        let method = defaults.string(forKey: Keys.calculationMethod)
            .flatMap(Adhan.CalculationMethod.init(storageKey:)) ?? .muslimWorldLeague

        let storedAdjustments = defaults.dictionary(forKey: Keys.prayerAdjustments) as? [String: Int] ?? [:]
        let adjustments = storedAdjustments.reduce(into: [Int16: Int]()) { result, entry in
            if let raw = Int16(entry.key) { result[raw] = entry.value }
        }

        return PrayerConfiguration(
            place: place,
            method: method,
            madhab: Madhab(rawValue: defaults.integer(forKey: Keys.madhab)) ?? .shafi,
            highLatitudeRule: defaults.string(forKey: Keys.highLatitudeRule).flatMap(Self.rule(forKey:)),
            adjustments: adjustments
        )
    }

    /// Whether prayer times have been set up, readable off the main actor.
    nonisolated static func hasPrayerTimes(in defaults: UserDefaults = AppSettings.shared) -> Bool {
        defaults.string(forKey: Keys.calculationMethod) != nil
    }

    /// This instance's settings as a plain value.
    var prayerConfiguration: PrayerConfiguration {
        PrayerConfiguration(
            place: savedPlace,
            method: calculationMethod,
            madhab: madhab,
            highLatitudeRule: highLatitudeRule,
            adjustments: prayerAdjustments.reduce(into: [Int16: Int]()) { result, entry in
                result[entry.key.rawValue] = entry.value
            }
        )
    }

    // MARK: - Init

    private let defaults: UserDefaults

    /// Writes locally and mirrors upward. Every setter goes through here so a
    /// new setting cannot be added that syncs on one device and not another.
    private func write(_ value: Any?, forKey key: String) {
        defaults.set(value, forKey: key)
        SettingsSync.shared.push(key: key, from: defaults)
    }

    /// Reloads every stored value. Called when iCloud brings in a change from
    /// another device, so the interface reflects it without a relaunch.
    func reloadFromStorage() {
        let reloaded = AppSettings(defaults: defaults, syncing: false)
        isMale = reloaded.isMale
        showsShuruq = reloaded.showsShuruq
        arabicMode = reloaded.arabicMode
        quranApp = reloaded.quranApp
        requiresAuthentication = reloaded.requiresAuthentication
        hijriOffset = reloaded.hijriOffset
        calculationMethodKey = reloaded.calculationMethodKey
        madhab = reloaded.madhab
        highLatitudeRule = reloaded.highLatitudeRule
        prayerAdjustments = reloaded.prayerAdjustments
        prayerReminderDelayMinutes = reloaded.prayerReminderDelayMinutes
        remindersEnabled = reloaded.remindersEnabled
        prayerRemindersEnabled = reloaded.prayerRemindersEnabled
        prayerReminderMinutes = reloaded.prayerReminderMinutes
        dailyReviewEnabled = reloaded.dailyReviewEnabled
        dailyReviewHour = reloaded.dailyReviewHour
        dailyReviewMinute = reloaded.dailyReviewMinute
        fastingRemindersEnabled = reloaded.fastingRemindersEnabled
        suhoorRemindersEnabled = reloaded.suhoorRemindersEnabled
        suhoorLeadMinutes = reloaded.suhoorLeadMinutes
        khatmStartDate = reloaded.khatmStartDate
        khatmTargetDate = reloaded.khatmTargetDate
    }

    /// Mirrors settings to iCloud so they follow the user between devices.
    ///
    /// Started after the first read so that loading stored values does not
    /// immediately push them back up as though they were fresh edits.
    func startSyncing() {
        let sync = SettingsSync.shared
        sync.onRemoteChange = { [weak self] in self?.reloadFromStorage() }
        sync.start(mirroring: defaults)
        sync.pushAll(from: defaults)
    }

    init(defaults: UserDefaults = AppSettings.shared, syncing: Bool = true) {
        Self.migrateFromStandardIfNeeded(into: defaults)
        self.defaults = defaults

        Self.registerDefaults(in: defaults)

        isMale = defaults.bool(forKey: Keys.isMale)
        showsShuruq = defaults.bool(forKey: Keys.isSevenDays)
        arabicMode = defaults.bool(forKey: Keys.arabicMode)
        quranApp = QuranApp(rawValue: defaults.integer(forKey: Keys.quranApp)) ?? .quranReader
        requiresAuthentication = defaults.bool(forKey: Keys.protectionEnabled)
        hijriOffset = defaults.integer(forKey: Keys.hijriOffset)

        calculationMethodKey = defaults.string(forKey: Keys.calculationMethod)
        madhab = Madhab(rawValue: defaults.integer(forKey: Keys.madhab)) ?? .shafi
        highLatitudeRule = defaults.string(forKey: Keys.highLatitudeRule).flatMap(Self.rule(forKey:))
        usesPrayerTimeReminders = defaults.bool(forKey: Keys.usesPrayerTimeReminders)
        prayerReminderDelayMinutes = defaults.integer(forKey: Keys.prayerReminderDelay)
        suhoorRemindersEnabled = defaults.bool(forKey: Keys.suhoorReminders)
        suhoorLeadMinutes = defaults.integer(forKey: Keys.suhoorLead)
        khatmStartDate = defaults.object(forKey: Keys.khatmStart) as? Date
        khatmTargetDate = defaults.object(forKey: Keys.khatmTarget) as? Date
        hasDeclinedPrayerTimes = defaults.bool(forKey: Keys.declinedPrayerTimes)
        savedPlace = defaults.data(forKey: Keys.savedPlace)
            .flatMap { try? JSONDecoder().decode(PrayerTimesService.Place.self, from: $0) }

        let storedAdjustments = defaults.dictionary(forKey: Keys.prayerAdjustments) as? [String: Int] ?? [:]
        prayerAdjustments = storedAdjustments.reduce(into: [PrayerKind: Int]()) { result, entry in
            if let raw = Int16(entry.key), let kind = PrayerKind(rawValue: raw) {
                result[kind] = entry.value
            }
        }

        remindersEnabled = defaults.bool(forKey: Keys.remindersEnabled)
        prayerRemindersEnabled = defaults.bool(forKey: Keys.prayerReminders)
        dailyReviewEnabled = defaults.bool(forKey: Keys.dailyReview)
        dailyReviewHour = defaults.integer(forKey: Keys.dailyReviewHour)
        dailyReviewMinute = defaults.integer(forKey: Keys.dailyReviewMinute)
        fastingRemindersEnabled = defaults.bool(forKey: Keys.fastingReminders)

        let stored = defaults.dictionary(forKey: Keys.prayerReminderTimes) as? [String: Int] ?? [:]
        prayerReminderMinutes = PrayerKind.allCases.reduce(into: [:]) { result, kind in
            result[kind] = stored[String(kind.rawValue)] ?? kind.defaultReminderHour * 60
        }

        HijriCalendar.offset = hijriOffset
    }

    private static func registerDefaults(in defaults: UserDefaults) {
        defaults.register(defaults: [
            Keys.isMale: true,
            Keys.isSevenDays: false,
            Keys.arabicMode: false,
            Keys.quranApp: QuranApp.quranReader.rawValue,
            Keys.protectionEnabled: false,
            Keys.hijriOffset: 0,
            Keys.madhab: Madhab.shafi.rawValue,
            Keys.prayerReminderDelay: 20,
            Keys.suhoorLead: 45,
            Keys.usesPrayerTimeReminders: true,
            Keys.remindersEnabled: false,
            Keys.prayerReminders: true,
            Keys.dailyReview: true,
            Keys.dailyReviewHour: 21,
            Keys.dailyReviewMinute: 0,
            Keys.fastingReminders: false,
        ])
    }

    // `HighLatitudeRule` has no raw value, so map it by name rather than by
    // case position, which would silently remap if upstream reorders.
    nonisolated static func key(for rule: HighLatitudeRule) -> String {
        switch rule {
        case .middleOfTheNight:     "middleOfTheNight"
        case .seventhOfTheNight:    "seventhOfTheNight"
        case .twilightAngle:        "twilightAngle"
        @unknown default:           "middleOfTheNight"
        }
    }

    nonisolated static func rule(forKey key: String) -> HighLatitudeRule? {
        switch key {
        case "middleOfTheNight":    .middleOfTheNight
        case "seventhOfTheNight":   .seventhOfTheNight
        case "twilightAngle":       .twilightAngle
        default:                    nil
        }
    }

    private enum Keys {
        // Carried over verbatim from the legacy Settings.plist.
        static let isMale = "IsMale"
        static let isSevenDays = "IsSevenDays"
        static let arabicMode = "ArabicMode"
        static let quranApp = "QuranApp"
        static let protectionEnabled = "ProtectionEnabled"

        // New in this version.
        static let calculationMethod = "PrayerCalculationMethod"
        static let madhab = "PrayerMadhab"
        static let highLatitudeRule = "PrayerHighLatitudeRule"
        static let prayerAdjustments = "PrayerAdjustments"
        static let savedPlace = "PrayerSavedPlace"
        static let declinedPrayerTimes = "PrayerTimesDeclined"
        static let prayerReminderDelay = "PrayerReminderDelayMinutes"
        static let suhoorReminders = "SuhoorRemindersEnabled"
        static let suhoorLead = "SuhoorLeadMinutes"
        static let khatmStart = "KhatmStartDate"
        static let khatmTarget = "KhatmTargetDate"
        static let usesPrayerTimeReminders = "UsesPrayerTimeReminders"
        static let hijriOffset = "HijriOffset"
        static let remindersEnabled = "RemindersEnabled"
        static let prayerReminders = "PrayerRemindersEnabled"
        static let prayerReminderTimes = "PrayerReminderTimes"
        static let dailyReview = "DailyReviewEnabled"
        static let dailyReviewHour = "DailyReviewHour"
        static let dailyReviewMinute = "DailyReviewMinute"
        static let fastingReminders = "FastingRemindersEnabled"

        /// Set once the standard domain has been copied into the app group.
        static let didMigrateToAppGroup = "DidMigrateSettingsToAppGroup"

        /// Every key the migration should carry across. Listed explicitly
        /// rather than copying the whole standard domain, which is full of
        /// system keys that have no business in the group.
        static let all: Set<String> = [
            isMale, isSevenDays, arabicMode, quranApp, protectionEnabled,
            calculationMethod, madhab, highLatitudeRule, prayerAdjustments,
            savedPlace, declinedPrayerTimes, prayerReminderDelay,
            usesPrayerTimeReminders, hijriOffset, remindersEnabled,
            suhoorReminders, suhoorLead, khatmStart, khatmTarget,
            prayerReminders, prayerReminderTimes, dailyReview, dailyReviewHour,
            dailyReviewMinute, fastingReminders,
        ]
    }
}
