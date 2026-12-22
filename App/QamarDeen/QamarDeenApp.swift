//
//  QamarDeenApp.swift
//  QamarDeen
//
//  Islamic activity tracker. Originally published by Batoul Apps in 2010.
//

import CoreData
import SwiftUI
import UserNotifications

@main
struct QamarDeenApp: App {

    @State private var persistence = PersistenceController.shared
    @State private var settings = AppSettings()
    @State private var prayerTimes = PrayerTimesService()
    @State private var watch = WatchBridge.shared

    /// Held for the app's lifetime — `UNUserNotificationCenter.delegate` is a
    /// weak reference, so a locally-scoped responder would be deallocated
    /// before the first notification arrives.
    private let notificationResponder = NotificationResponder()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, persistence.viewContext)
                .environment(persistence)
                .environment(settings)
                .environment(prayerTimes)
                .environment(watch)
                .task { await bootstrap() }
        }
    }

    /// One-time work that has to happen after the store is up but before the
    /// user can meaningfully interact: import the pre-Swift database and
    /// re-arm reminders (pending requests are lost when the app is reinstalled).
    private func bootstrap() async {
        UNUserNotificationCenter.current().delegate = notificationResponder
        prayerTimes.restore(from: settings)

        // Preferences follow the user between devices; the store carries the
        // history. Started after the first read so loading stored values does
        // not push them straight back up as fresh edits.
        settings.startSyncing()

        // A prayer logged on the watch arrives here, possibly long after it was
        // recorded — transferUserInfo queues while the phone is unreachable.
        watch.onPrayerLogged = { dayKey, kind, method in
            guard let date = DayKey.date(from: dayKey) else { return }
            DayRepository.setPrayer(method, kind: kind, on: date, in: persistence.viewContext)
            persistence.save()
        }
        watch.activate()
        watch.sendConfiguration(settings)

        #if DEBUG
        // Lets a screen that needs history be set up without tapping through
        // the interface: `xcrun simctl launch <device> <id> -SeedSampleData`.
        if UserDefaults.standard.bool(forKey: "SeedSampleData") {
            SampleData.clear(in: persistence.viewContext)
            SampleData.populate(in: persistence.viewContext)
            settings.khatmStartDate = Calendar.current.date(byAdding: .day, value: -59, to: .now)
            persistence.save()
        }
        #endif

        await persistence.importLegacyStoreIfNeeded()
        await ReminderScheduler.shared.refresh(with: settings, prayerTimes: prayerTimes)
    }
}
