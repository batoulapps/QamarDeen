//
//  SettingsView.swift
//  QamarDeen
//

import SwiftUI

struct SettingsView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PersistenceController.self) private var persistence
    @Environment(ReminderScheduler.self) private var reminders
    @Environment(PrayerTimesService.self) private var prayerTimes

    @State private var showingPrayerSetup = false

    var body: some View {
        @Bindable var settings = settings

        NavigationStack {
            Form {
                trackingSection(settings: $settings)
                prayerTimesSection
                if settings.hasPrayerTimes {
                    adjustmentsSection
                }
                remindersSection(settings: $settings)
                calendarSection(settings: $settings)
                quranSection(settings: $settings)
                syncSection
                #if DEBUG
                sampleDataSection
                #endif
                aboutSection
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingPrayerSetup) { PrayerSetupView() }
            .task { await reminders.refreshAuthorization() }
            .onChange(of: settings.remindersEnabled) { _, _ in rescheduleReminders() }
            .onChange(of: settings.prayerRemindersEnabled) { _, _ in rescheduleReminders() }
            .onChange(of: settings.dailyReviewEnabled) { _, _ in rescheduleReminders() }
            .onChange(of: settings.fastingRemindersEnabled) { _, _ in rescheduleReminders() }
            .onChange(of: settings.suhoorRemindersEnabled) { _, _ in rescheduleReminders() }
            .onChange(of: settings.suhoorLeadMinutes) { _, _ in rescheduleReminders() }
            .onChange(of: settings.dailyReviewHour) { _, _ in rescheduleReminders() }
            .onChange(of: settings.dailyReviewMinute) { _, _ in rescheduleReminders() }
        }
    }

    // MARK: - Sections

    private func trackingSection(settings: Bindable<AppSettings>) -> some View {
        Section {
            Toggle("Track Duha", isOn: settings.showsShuruq)
            Toggle("Hide gender-specific options", isOn: settings.isMale)
            Toggle("Arabic names", isOn: settings.arabicMode)
        } header: {
            Text("Tracking")
        } footer: {
            Text("Duha adds the forenoon prayer as its own column. Arabic names shows surahs and Hijri months in Arabic. The interface follows your device language.")
        }
    }

    private var prayerTimesSection: some View {
        Section {
            if settings.hasPrayerTimes {
                LabeledContent("Location", value: prayerTimes.place?.name ?? String(localized: "Not set"))
                LabeledContent("Method", value: String(localized: settings.calculationMethod.displayName))
                LabeledContent("Asr", value: String(localized: settings.madhab.displayName))
            }

            Button(settings.hasPrayerTimes ? "Change prayer times" : "Set up prayer times") {
                showingPrayerSetup = true
            }
        } header: {
            Text("Prayer times")
        } footer: {
            Text(settings.hasPrayerTimes
                 ? "Times are calculated on your device. Compare them with your local mosque and adjust the method if they disagree."
                 : "Calculate prayer times for your location, so reminders arrive when prayers are actually due.")
        }
    }

    /// Per-prayer minute offsets. The calculation has always honoured these;
    /// until now there was no way to set them.
    private var adjustmentsSection: some View {
        Section {
            NavigationLink {
                PrayerAdjustmentsView()
            } label: {
                LabeledContent("Adjust prayer times") {
                    let changed = settings.prayerAdjustments.values.filter { $0 != 0 }.count
                    Text(changed == 0 ? String(localized: "None") : "\(changed)")
                }
            }
        } footer: {
            Text("Nudge individual times by a few minutes to match your local mosque, which often rounds or holds slightly differently from the calculation.")
        }
    }

    private func remindersSection(settings: Bindable<AppSettings>) -> some View {
        Section {
            Toggle("Reminders", isOn: settings.remindersEnabled)

            if settings.wrappedValue.remindersEnabled {
                if reminders.authorization == .denied {
                    Label("Notifications are turned off in iOS Settings", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                Toggle("Prayer times", isOn: settings.prayerRemindersEnabled)
                Toggle("Recommended fasting days", isOn: settings.fastingRemindersEnabled)
                Toggle("Suhoor", isOn: settings.suhoorRemindersEnabled)

                if settings.wrappedValue.suhoorRemindersEnabled {
                    Picker("Wake me before fajr", selection: settings.suhoorLeadMinutes) {
                        ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                            Text("\(minutes) minutes").tag(minutes)
                        }
                    }
                }
                Toggle("Evening review", isOn: settings.dailyReviewEnabled)

                if settings.wrappedValue.dailyReviewEnabled {
                    DatePicker(
                        "Review at",
                        selection: Binding(
                            get: {
                                Calendar.current.date(
                                    from: DateComponents(
                                        hour: settings.wrappedValue.dailyReviewHour,
                                        minute: settings.wrappedValue.dailyReviewMinute
                                    )
                                ) ?? .now
                            },
                            set: { newValue in
                                let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                                settings.wrappedValue.dailyReviewHour = parts.hour ?? 21
                                settings.wrappedValue.dailyReviewMinute = parts.minute ?? 0
                            }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                }

                if settings.wrappedValue.prayerRemindersEnabled {
                    NavigationLink {
                        PrayerReminderTimesView()
                    } label: {
                        LabeledContent("Prayer reminder times") {
                            // Formatted, not interpolated into a literal: a bare
                            // "\(count)" becomes the catalog key "%lld", which
                            // has no translatable content and no valid symbol.
                            Text(settings.wrappedValue.visiblePrayers.count, format: .number)
                        }
                    }
                }
            }
        } header: {
            Text("Reminders")
        } footer: {
            if reminders.scheduledCount > 0 {
                Text("\(reminders.scheduledCount) reminders scheduled.")
            }
        }
    }

    private func calendarSection(settings: Bindable<AppSettings>) -> some View {
        Section {
            Picker("Hijri adjustment", selection: settings.hijriOffset) {
                ForEach(-2...2, id: \.self) { offset in
                    // "Ahead"/"Behind" rather than a signed number: "+2 days"
                    // and "-2 days" differ only by a character that carries no
                    // meaning in Arabic word order, and the two keys collide
                    // during symbol generation anyway.
                    Group {
                        if offset == 0 {
                            Text("None")
                        } else if offset > 0 {
                            Text("Ahead by \(offset) days")
                        } else {
                            Text("Behind by \(-offset) days")
                        }
                    }
                    .tag(offset)
                }
            }

            LabeledContent("Today") {
                Text(HijriCalendar.formatted(
                    .now,
                    offset: settings.wrappedValue.hijriOffset,
                    arabic: settings.wrappedValue.usesArabicNames
                ))
            }
        } header: {
            Text("Calendar")
        } footer: {
            Text("Calculated Hijri dates can differ from local moon sighting by a day. Adjust to match your community.")
        }
    }

    private func quranSection(settings: Bindable<AppSettings>) -> some View {
        Section {
            Picker("Open readings in", selection: settings.quranApp) {
                ForEach(AppSettings.QuranApp.allCases) { app in
                    Text(app.name).tag(app)
                }
            }
        } header: {
            Text("Quran")
        } footer: {
            Text("Tapping a recorded reading opens that position in the chosen app, if it is installed.")
        }
    }

    private var syncSection: some View {
        Section {
            LabeledContent("iCloud") {
                switch persistence.syncState {
                case .idle:
                    Text("Ready").foregroundStyle(.secondary)
                case .syncing:
                    HStack(spacing: 6) {
                        SwiftUI.ProgressView().controlSize(.small)
                        Text("Syncing").foregroundStyle(.secondary)
                    }
                case .succeeded(let date):
                    Text(date, format: .relative(presentation: .named))
                        .foregroundStyle(.secondary)
                case .unavailable:
                    Text("Signed out").foregroundStyle(.orange)
                case .failed:
                    Text("Error").foregroundStyle(.red)
                }
            }

            if case .failed(let message) = persistence.syncState {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Sync")
        } footer: {
            Text("Your history syncs privately through your own iCloud account. Nothing is sent to Batoul Apps.")
        }
    }

    #if DEBUG
    /// Debug builds only — screens like the heatmap cannot be judged without
    /// history behind them.
    private var sampleDataSection: some View {
        Section {
            Button("Fill with sample data") {
                SampleData.clear(in: persistence.viewContext)
                SampleData.populate(in: persistence.viewContext)
                persistence.save()
            }
            Button("Clear all data", role: .destructive) {
                SampleData.clear(in: persistence.viewContext)
                persistence.save()
            }
        } header: {
            Text("Debug")
        } footer: {
            Text("Only in development builds.")
        }
    }
    #endif

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: Bundle.main.appVersion)
            Link("Source on GitHub", destination: URL(string: "https://github.com/batoulapps/QamarDeen")!)
        } header: {
            Text("About")
        } footer: {
            Text("Originally published by Batoul Apps in 2010, designed by Bandar Raffah. Open source under the terms in LICENSE.")
        }
    }

    private func rescheduleReminders() {
        Task {
            if settings.remindersEnabled, reminders.authorization == .notDetermined {
                await reminders.requestAuthorization()
            }
            await reminders.refresh(with: settings, prayerTimes: prayerTimes)
        }
    }
}

// MARK: - Per-prayer reminder times

private struct PrayerReminderTimesView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(ReminderScheduler.self) private var reminders
    @Environment(PrayerTimesService.self) private var prayerTimes

    var body: some View {
        @Bindable var settings = settings

        Form {
            Section {
                ForEach(settings.visiblePrayers) { kind in
                    DatePicker(
                        selection: binding(for: kind, settings: settings),
                        displayedComponents: .hourAndMinute
                    ) {
                        Label { Text(kind.name) } icon: { Image(systemName: kind.symbol) }
                    }
                }
            } footer: {
                Text("These fixed times are used because prayer times are not set up. Set up prayer times and reminders will follow the calculated times instead.")
            }
        }
        .navigationTitle("Reminder times")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            Task { await reminders.refresh(with: settings, prayerTimes: prayerTimes) }
        }
    }

    private func binding(for kind: PrayerKind, settings: AppSettings) -> Binding<Date> {
        Binding(
            get: {
                let minutes = settings.prayerReminderMinutes[kind] ?? kind.defaultReminderHour * 60
                return Calendar.current.date(
                    from: DateComponents(hour: minutes / 60, minute: minutes % 60)
                ) ?? .now
            },
            set: { newValue in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                settings.prayerReminderMinutes[kind] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
}

// MARK: - Version

extension Bundle {

    var appVersion: String {
        let short = infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))".bidiIsolated
    }
}

// MARK: - Prayer time adjustments

/// Shifts individual prayer times by a few minutes.
///
/// Calculated times and a local mosque's timetable rarely agree to the minute:
/// congregations round, hold for a few minutes, or follow a slightly different
/// convention. Rather than force someone to choose between the app and the
/// board on the wall, each prayer can be nudged. The calculation has honoured
/// these offsets since prayer times were added; this is the screen that sets
/// them.
private struct PrayerAdjustmentsView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes
    @Environment(ReminderScheduler.self) private var reminders

    private let range = Array(-30...30)

    var body: some View {
        Form {
            Section {
                ForEach(settings.visiblePrayers) { kind in
                    Picker(selection: binding(for: kind)) {
                        ForEach(range, id: \.self) { minutes in
                            Text(label(for: minutes)).tag(minutes)
                        }
                    } label: {
                        LabeledContent {
                            if let time = prayerTimes.today?.time(for: kind) {
                                Text(time, style: .time)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        } label: {
                            Label { Text(kind.name) } icon: { Image(systemName: kind.symbol) }
                        }
                    }
                }
            } footer: {
                Text("Times shown include the adjustment.")
            }

            Section {
                Button("Reset all", role: .destructive) {
                    settings.prayerAdjustments = [:]
                    apply()
                }
                .disabled(settings.prayerAdjustments.values.allSatisfy { $0 == 0 })
            }
        }
        .navigationTitle("Adjust prayer times")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(for kind: PrayerKind) -> Binding<Int> {
        Binding(
            get: { settings.adjustment(for: kind) },
            set: { minutes in
                settings.prayerAdjustments[kind] = minutes
                apply()
            }
        )
    }

    private func label(for minutes: Int) -> String {
        switch minutes {
        case 0:     String(localized: "On time")
        case 1...:  String(localized: "\(minutes) min later")
        default:    String(localized: "\(-minutes) min earlier")
        }
    }

    /// Recomputes and re-arms everything downstream: the displayed times, the
    /// reminders built from them, and the watch.
    private func apply() {
        prayerTimes.refresh(settings: settings)
        WatchBridge.shared.sendConfiguration(settings)
        WidgetRefresher.reload()
        Task { await reminders.refresh(with: settings, prayerTimes: prayerTimes) }
    }
}
