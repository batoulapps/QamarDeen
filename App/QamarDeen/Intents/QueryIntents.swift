//
//  QueryIntents.swift
//  QamarDeen
//
//  Intents that answer a question rather than record something.
//

import AppIntents
import Foundation

// MARK: - Next prayer

struct NextPrayerIntent: AppIntent {

    static let title: LocalizedStringResource = "Next prayer"
    static let description = IntentDescription(
        "Says which prayer is next and when.",
        categoryName: "Prayers"
    )
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = AppSettings()

        guard settings.hasPrayerTimes else {
            return .result(dialog: "Prayer times are not set up yet. Open QamarDeen to add your location.")
        }

        let service = PrayerTimesService()
        service.restore(from: settings)

        guard let upcoming = service.next(settings: settings) else {
            return .result(dialog: "I could not work out the next prayer time.")
        }

        let name = String(localized: upcoming.kind.name)
        let time = upcoming.time.formatted(date: .omitted, time: .shortened)

        // Speak the gap in whole minutes or hours — "in 1 hour and 47 minutes"
        // is what a person would say, not a timestamp.
        let remaining = Duration.seconds(upcoming.time.timeIntervalSinceNow)
            .formatted(.units(allowed: [.hours, .minutes], width: .wide))

        return .result(dialog: "\(name) is at \(time), in \(remaining).")
    }
}

// MARK: - A specific prayer's time

struct PrayerTimeIntent: AppIntent {

    static let title: LocalizedStringResource = "Time of a prayer"
    static let description = IntentDescription(
        "Says when a given prayer falls today.",
        categoryName: "Prayers"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Prayer")
    var prayer: PrayerChoice

    static var parameterSummary: some ParameterSummary {
        Summary("What time is \(\.$prayer)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = AppSettings()

        guard settings.hasPrayerTimes else {
            return .result(dialog: "Prayer times are not set up yet. Open QamarDeen to add your location.")
        }

        let service = PrayerTimesService()
        service.restore(from: settings)

        let name = String(localized: prayer.kind.name)
        guard let time = service.today?.time(for: prayer.kind) else {
            return .result(dialog: "I do not have a time for \(name) today.")
        }

        return .result(dialog: "\(name) is at \(time.formatted(date: .omitted, time: .shortened)).")
    }
}

// MARK: - Today's progress

struct TodayScoreIntent: AppIntent {

    static let title: LocalizedStringResource = "Today's points"
    static let description = IntentDescription(
        "Says what you have recorded today.",
        categoryName: "Progress"
    )
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Int> {
        let context = PersistenceController.shared.viewContext
        let day = DayRepository.day(for: .now, in: context)

        guard let day, day.hasActivity else {
            return .result(value: 0, dialog: "Nothing recorded yet today.")
        }

        let prayers = day.prayerList.count
        let total = day.totalPoints

        // Lead with what was actually done; the score is the summary, not the
        // point. "Four prayers" is more use than "700 points".
        var parts: [String] = []
        if prayers > 0 {
            parts.append(prayers == 1 ? "1 prayer" : "\(prayers) prayers")
        }
        if day.ayahsRead > 0 {
            parts.append("\(day.ayahsRead) ayahs")
        }
        if !day.charityList.isEmpty {
            parts.append(day.charityList.count == 1 ? "1 act of charity" : "\(day.charityList.count) acts of charity")
        }
        if day.fastKind != .none {
            parts.append("a fast")
        }

        let summary = parts.isEmpty ? "" : " — " + parts.formatted(.list(type: .and))
        return .result(value: total, dialog: "\(total) points today\(summary).")
    }
}

// MARK: - Qibla

struct QiblaIntent: AppIntent {

    static let title: LocalizedStringResource = "Qibla direction"
    static let description = IntentDescription(
        "Says the compass bearing to the Kaaba from your saved location.",
        categoryName: "Prayers"
    )
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Double> {
        let settings = AppSettings()
        let service = PrayerTimesService()
        service.restore(from: settings)

        guard let bearing = service.qiblaDirection else {
            return .result(value: 0, dialog: "I do not have a location saved. Open QamarDeen to set one.")
        }

        let rounded = Int(bearing.rounded())
        return .result(value: bearing, dialog: "The qibla is \(rounded) degrees from north.")
    }
}
