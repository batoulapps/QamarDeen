//
//  QamarDeenShortcuts.swift
//  QamarDeen
//
//  The phrases Siri recognises.
//

import AppIntents

/// Siri phrases, offered to the system at install time.
///
/// Every phrase has to contain `applicationName`, which is why they read a
/// little stiffly — "in QamarDeen" is a requirement of the framework, not a
/// stylistic choice. The `${applicationName}` token also matches the localized
/// display name, so the Arabic build responds to "قمر دين".
///
/// iOS surfaces only the first ten shortcuts in Spotlight, so the order here is
/// deliberate: the things worth asking for hands-free come first.
struct QamarDeenShortcuts: AppShortcutsProvider {

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextPrayerIntent(),
            phrases: [
                "What's the next prayer in \(.applicationName)",
                "When is the next prayer in \(.applicationName)",
                "Next prayer in \(.applicationName)",
            ],
            shortTitle: "Next prayer",
            systemImageName: "clock"
        )

        AppShortcut(
            intent: PrayerTimeIntent(),
            phrases: [
                "What time is \(\.$prayer) in \(.applicationName)",
                "When is \(\.$prayer) in \(.applicationName)",
            ],
            shortTitle: "Prayer time",
            systemImageName: "sun.max"
        )

        AppShortcut(
            intent: LogPrayerIntent(),
            phrases: [
                "Log \(\.$prayer) in \(.applicationName)",
                "Record \(\.$prayer) in \(.applicationName)",
                "I prayed \(\.$prayer) in \(.applicationName)",
            ],
            shortTitle: "Log a prayer",
            systemImageName: "hands.and.sparkles"
        )

        AppShortcut(
            intent: TodayScoreIntent(),
            phrases: [
                "How am I doing in \(.applicationName)",
                "Today's points in \(.applicationName)",
                "What have I logged in \(.applicationName)",
            ],
            shortTitle: "Today's progress",
            systemImageName: "chart.xyaxis.line"
        )

        AppShortcut(
            intent: QiblaIntent(),
            phrases: [
                "Which way is the qibla in \(.applicationName)",
                "Qibla direction in \(.applicationName)",
            ],
            shortTitle: "Qibla",
            systemImageName: "location.north.line"
        )

        AppShortcut(
            intent: LogCharityIntent(),
            phrases: [
                "Log charity in \(.applicationName)",
                "Record charity in \(.applicationName)",
            ],
            shortTitle: "Log charity",
            systemImageName: "heart"
        )

        AppShortcut(
            intent: LogFastIntent(),
            phrases: [
                "Log a fast in \(.applicationName)",
                "Record my fast in \(.applicationName)",
            ],
            shortTitle: "Log a fast",
            systemImageName: "moon"
        )

        AppShortcut(
            intent: LogReadingIntent(),
            phrases: [
                "Log Quran reading in \(.applicationName)",
                "Record my reading in \(.applicationName)",
            ],
            shortTitle: "Log reading",
            systemImageName: "book.closed"
        )
    }
}
