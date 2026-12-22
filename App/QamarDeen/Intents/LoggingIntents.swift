//
//  LoggingIntents.swift
//  QamarDeen
//
//  Recording activity without opening the app.
//

import AppIntents
import Foundation

// MARK: - Prayer

struct LogPrayerIntent: AppIntent {

    static let title: LocalizedStringResource = "Log a prayer"
    static let description = IntentDescription(
        "Records how you prayed, without opening the app.",
        categoryName: "Prayers"
    )

    /// Logging is quick and self-contained: dragging the app to the foreground
    /// for it would defeat the point of asking Siri.
    static let openAppWhenRun = false

    @Parameter(title: "Prayer")
    var prayer: PrayerChoice

    @Parameter(title: "How")
    var method: MethodChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$prayer) as \(\.$method)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let persistence = PersistenceController.shared
        let context = persistence.viewContext

        DayRepository.setPrayer(method.method, kind: prayer.kind, on: .now, in: context)
        persistence.save()

        let name = String(localized: prayer.kind.name)
        let points = Points.value(for: method.method, kind: prayer.kind)

        // If the window has already passed, say so rather than silently
        // recording it as on time. The user chose the method; this only points
        // out what the clock says, which is the one thing they may not have
        // noticed when speaking to Siri hours later.
        let settings = AppSettings()
        let service = PrayerTimesService()
        service.restore(from: settings)

        if settings.hasPrayerTimes,
           method.method != .late,
           method.method != .excused,
           service.isPastWindow(for: prayer.kind) {
            return .result(dialog: "Logged \(name), \(points) points. Note that its window had already passed.")
        }

        return .result(dialog: "Logged \(name), \(points) points.")
    }
}

// MARK: - Fasting

struct LogFastIntent: AppIntent {

    static let title: LocalizedStringResource = "Log a fast"
    static let description = IntentDescription(
        "Records today's fast.",
        categoryName: "Fasting"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Kind")
    var fast: FastChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Log a \(\.$fast) fast")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let persistence = PersistenceController.shared
        DayRepository.setFast(fast.kind, on: .now, in: persistence.viewContext)
        persistence.save()

        let name = String(localized: fast.kind.name)
        return .result(dialog: "Logged a \(name) fast, \(Points.value(for: fast.kind)) points.")
    }
}

// MARK: - Charity

struct LogCharityIntent: AppIntent {

    static let title: LocalizedStringResource = "Log charity"
    static let description = IntentDescription(
        "Records an act of charity.",
        categoryName: "Charity"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Kind")
    var charity: CharityChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$charity) as charity")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let persistence = PersistenceController.shared
        DayRepository.addCharity(charity.kind, on: .now, in: persistence.viewContext)
        persistence.save()

        let name = String(localized: charity.kind.name)
        return .result(dialog: "Logged \(name), \(Points.value(for: charity.kind)) points.")
    }
}

// MARK: - Reading

struct LogReadingIntent: AppIntent {

    static let title: LocalizedStringResource = "Log Quran reading"
    static let description = IntentDescription(
        "Records a passage read today.",
        categoryName: "Quran"
    )
    static let openAppWhenRun = false

    @Parameter(title: "From surah", inclusiveRange: (1, 114))
    var startSurah: Int

    @Parameter(title: "From ayah", inclusiveRange: (1, 286))
    var startAyah: Int

    @Parameter(title: "To surah", inclusiveRange: (1, 114))
    var endSurah: Int

    @Parameter(title: "To ayah", inclusiveRange: (1, 286))
    var endAyah: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Log reading from \(\.$startSurah):\(\.$startAyah) to \(\.$endSurah):\(\.$endAyah)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let range = AyahRange(
            startSurah: startSurah, startAyah: startAyah,
            endSurah: endSurah, endAyah: endAyah
        )

        guard range.isValid else {
            throw $endSurah.needsValueError("That passage ends before it starts.")
        }

        let persistence = PersistenceController.shared
        DayRepository.setDailyReading(range, on: .now, in: persistence.viewContext)
        persistence.save()

        let count = range.ayahCount
        return .result(dialog: "Logged \(count) ayahs, \(Points.value(forAyahs: count)) points.")
    }
}
