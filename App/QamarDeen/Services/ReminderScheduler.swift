//
//  ReminderScheduler.swift
//  QamarDeen
//
//  Local reminders, replacing the app's UILocalNotification code
//  (deprecated since iOS 10, removed since iOS 26).
//

import Observation
import OSLog
import UserNotifications

@MainActor
@Observable
final class ReminderScheduler {

    static let shared = ReminderScheduler()

    enum Authorization: Equatable {
        case notDetermined
        case denied
        case authorized
        case provisional
    }

    private(set) var authorization: Authorization = .notDetermined
    private(set) var scheduledCount = 0

    private let center = UNUserNotificationCenter.current()
    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "reminders")

    private init() {}

    // MARK: - Identifiers

    private enum Identifier {
        static let prayerPrefix = "prayer."
        static let dailyReview = "daily-review"
        static let fasting = "fasting-eve"

        static func prayer(_ kind: PrayerKind) -> String { "\(prayerPrefix)\(kind.rawValue)" }
    }

    /// Notification actions, so a prayer can be logged without opening the app.
    enum Action {
        static let logAlone = "LOG_ALONE"
        static let logGroup = "LOG_GROUP"
        static let category = "PRAYER_REMINDER"
    }

    // MARK: - Authorization

    func refreshAuthorization() async {
        let settings = await center.notificationSettings()
        authorization = switch settings.authorizationStatus {
        case .authorized, .ephemeral:   .authorized
        case .provisional:              .provisional
        case .denied:                   .denied
        default:                        .notDetermined
        }
    }

    /// Asks for permission. Returns whether reminders can now be posted.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorization()
            return granted
        } catch {
            logger.error("Authorization request failed: \(error.localizedDescription)")
            await refreshAuthorization()
            return false
        }
    }

    // MARK: - Scheduling

    /// Rebuilds every pending request from the current settings.
    ///
    /// Cheaper and far less error-prone than diffing: there are at most nine
    /// requests, and iOS caps repeating requests at 64 anyway.
    func refresh(with settings: AppSettings, prayerTimes: PrayerTimesService? = nil) async {
        await refreshAuthorization()

        registerCategories()
        center.removeAllPendingNotificationRequests()

        guard settings.remindersEnabled, authorization == .authorized || authorization == .provisional else {
            scheduledCount = 0
            return
        }

        var requests: [UNNotificationRequest] = []

        if settings.prayerRemindersEnabled {
            if let prayerTimes, prayerTimes.place != nil {
                requests.append(contentsOf: computedPrayerRequests(settings: settings, prayerTimes: prayerTimes))
            } else {
                // No location configured: fall back to the fixed times the user
                // set by hand. Better a rough nudge than none.
                for kind in settings.visiblePrayers {
                    let minutes = settings.prayerReminderMinutes[kind] ?? kind.defaultReminderHour * 60
                    requests.append(prayerRequest(for: kind, minutes: minutes))
                }
            }
        }

        if settings.dailyReviewEnabled {
            requests.append(dailyReviewRequest(
                hour: settings.dailyReviewHour,
                minute: settings.dailyReviewMinute
            ))
        }

        if settings.fastingRemindersEnabled {
            requests.append(contentsOf: fastingRequests())
        }

        // Suhoor needs waking up for, which a same-evening nudge cannot do.
        if settings.suhoorRemindersEnabled, let prayerTimes, prayerTimes.place != nil {
            requests.append(contentsOf: suhoorRequests(settings: settings, prayerTimes: prayerTimes))
        }

        for request in requests {
            do {
                try await center.add(request)
            } catch {
                logger.error("Could not schedule \(request.identifier): \(error.localizedDescription)")
            }
        }

        scheduledCount = await center.pendingNotificationRequests().count
        logger.info("Scheduled \(self.scheduledCount) reminders")
    }

    func cancelAll() {
        center.removeAllPendingNotificationRequests()
        scheduledCount = 0
    }

    // MARK: - Computed prayer times

    /// Reminders at the real prayer times, for the next several days.
    ///
    /// These cannot repeat: prayer times shift a little every day, so each one
    /// is a single-shot request at an exact moment. iOS caps pending requests
    /// at 64, and the app re-arms on every launch and settings change, so a
    /// week of lead time is ample and stays well inside the budget.
    ///
    /// The reminder fires a few minutes *after* the adhan by default. The app
    /// tracks worship, it does not call to it — the nudge is to record a prayer
    /// once there has been time to pray it.
    private func computedPrayerRequests(
        settings: AppSettings,
        prayerTimes: PrayerTimesService
    ) -> [UNNotificationRequest] {
        let calendar = Calendar.current
        let delay = TimeInterval(settings.prayerReminderDelayMinutes * 60)
        var requests: [UNNotificationRequest] = []

        for dayOffset in 0..<Self.computedLeadDays {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: .now),
                  let times = prayerTimes.times(on: date, settings: settings)
            else { continue }

            for kind in settings.visiblePrayers {
                guard let time = times.time(for: kind) else { continue }
                let fireAt = time.addingTimeInterval(delay)
                guard fireAt > .now else { continue }

                let content = UNMutableNotificationContent()
                content.title = String(localized: kind.name)
                content.body = String(localized: "Record how you prayed.")
                content.sound = .default
                content.categoryIdentifier = Action.category
                content.interruptionLevel = .timeSensitive
                content.userInfo = ["prayer": Int(kind.rawValue)]

                let components = calendar.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: fireAt
                )

                requests.append(UNNotificationRequest(
                    identifier: "\(Identifier.prayerPrefix)\(kind.rawValue).\(dayOffset)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                ))
            }
        }
        return requests
    }

    /// Wakes someone before the fast begins, on days they are likely fasting.
    ///
    /// Only Ramadan and the commonly-fasted days, not every morning: a 3am
    /// alarm on a day nobody intended to fast is the fastest way to have all
    /// notifications switched off for good.
    private func suhoorRequests(
        settings: AppSettings,
        prayerTimes: PrayerTimesService
    ) -> [UNNotificationRequest] {
        let calendar = Calendar.current
        let lead = TimeInterval(settings.suhoorLeadMinutes * 60)
        var requests: [UNNotificationRequest] = []

        for dayOffset in 0..<Self.computedLeadDays {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: .now) else { continue }

            let inRamadan = HijriCalendar.isRamadan(date, offset: settings.hijriOffset)
            let recommended = RamadanCalendar.isRecommendedFastingDay(date, offset: settings.hijriOffset)
            guard inRamadan || recommended else { continue }

            guard let fajr = prayerTimes.times(on: date, settings: settings)?.fajr else { continue }
            let fireAt = fajr.addingTimeInterval(-lead)
            guard fireAt > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = String(localized: "Suhoor")
            content.body = inRamadan
                ? String(localized: "The fast begins soon.")
                : String(localized: "Fajr is soon, if you are fasting today.")
            content.sound = .default
            content.interruptionLevel = .timeSensitive

            requests.append(UNNotificationRequest(
                identifier: "suhoor.\(dayOffset)",
                content: content,
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt),
                    repeats: false
                )
            ))
        }
        return requests
    }

    /// Days of computed reminders to keep armed. Seven prayers over seven days
    /// is 49 requests, inside the system's 64-request ceiling with room for the
    /// review and fasting reminders.
    private static let computedLeadDays = 7

    // MARK: - Requests

    private func prayerRequest(for kind: PrayerKind, minutes: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = String(localized: kind.name)
        content.body = String(localized: "Record how you prayed.")
        content.sound = .default
        content.categoryIdentifier = Action.category
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["prayer": Int(kind.rawValue)]

        var components = DateComponents()
        components.hour = minutes / 60
        components.minute = minutes % 60

        return UNNotificationRequest(
            identifier: Identifier.prayer(kind),
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        )
    }

    private func dailyReviewRequest(hour: Int, minute: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "How was today?")
        content.body = String(localized: "Take a moment to log your prayers, reading and charity.")
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute

        return UNNotificationRequest(
            identifier: Identifier.dailyReview,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        )
    }

    /// Evening nudges before Mondays and Thursdays, the recommended voluntary
    /// fasting days. Two weekly repeats rather than a daily one, so the
    /// reminder only fires when it's relevant.
    private func fastingRequests() -> [UNNotificationRequest] {
        // Sunday = 1 in `DateComponents.weekday`, so 1 → Monday, 4 → Thursday.
        let eves = [(weekday: 1, name: "Monday"), (weekday: 4, name: "Thursday")]

        return eves.map { eve in
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Fasting tomorrow?")
            content.body = String(localized: "Tomorrow is a recommended day to fast.")
            content.sound = .default

            var components = DateComponents()
            components.weekday = eve.weekday
            components.hour = 20
            components.minute = 0

            return UNNotificationRequest(
                identifier: "\(Identifier.fasting).\(eve.weekday)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            )
        }
    }

    private func registerCategories() {
        let category = UNNotificationCategory(
            identifier: Action.category,
            actions: [
                UNNotificationAction(
                    identifier: Action.logAlone,
                    title: String(localized: "Prayed alone"),
                    options: []
                ),
                UNNotificationAction(
                    identifier: Action.logGroup,
                    title: String(localized: "In congregation"),
                    options: []
                ),
            ],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }
}

// MARK: - Responding to notifications

/// Handles taps and action buttons. Registered as the notification centre's
/// delegate so a prayer can be logged straight from the lock screen.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {

    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "reminders")

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let raw = userInfo["prayer"] as? Int,
              let kind = PrayerKind(rawValue: Int16(raw))
        else { return }

        let method: PrayerMethod? = switch response.actionIdentifier {
        case ReminderScheduler.Action.logAlone:  .alone
        case ReminderScheduler.Action.logGroup:  .group
        default: nil
        }

        guard let method else { return }

        await MainActor.run {
            let context = PersistenceController.shared.viewContext
            DayRepository.setPrayer(method, kind: kind, on: .now, in: context)
            PersistenceController.shared.save()
        }
        logger.info("Logged \(String(describing: kind)) from a notification action")
    }
}
