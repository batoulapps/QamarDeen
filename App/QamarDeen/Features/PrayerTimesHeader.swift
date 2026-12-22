//
//  PrayerTimesHeader.swift
//  QamarDeen
//
//  The next-prayer banner at the top of the Prayers tab.
//

import SwiftUI

/// Shows which prayer is next and how long is left, with today's full timetable
/// a tap away.
///
/// When no location is set this becomes the invitation to set one, so the
/// feature is discoverable without a modal demanding attention at launch.
struct PrayerTimesHeader: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes

    @State private var showingSetup = false
    @State private var showingTimetable = false

    var body: some View {
        Group {
            if settings.hasPrayerTimes, prayerTimes.today != nil {
                configured
            } else {
                invitation
            }
        }
        .sheet(isPresented: $showingSetup) { PrayerSetupView() }
        .sheet(isPresented: $showingTimetable) { TimetableSheet() }
    }

    // MARK: - Configured

    private var configured: some View {
        // A timeline rather than a stored countdown: this view redraws itself
        // every minute without anything else having to drive it.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let upcoming = prayerTimes.next(after: context.date, settings: settings)

            Button {
                showingTimetable = true
            } label: {
                HStack(spacing: 14) {
                    if let upcoming {
                        Image(systemName: upcoming.kind.symbol)
                            .font(.title2)
                            .foregroundStyle(.tint)
                            .frame(width: 32)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(upcoming.kind.name)
                                .font(.headline)

                            Text(upcoming.time, style: .time)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(upcoming.time, style: .relative)
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .lineLimit(1)

                            if let name = prayerTimes.place?.name {
                                Text(name)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        Image(systemName: "moon.stars")
                            .font(.title2)
                            .foregroundStyle(.tint)
                            .frame(width: 32)

                        Text("All prayers done for today")
                            .font(.subheadline)
                        Spacer()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Theme.cardRadius))
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows today's prayer timetable")
        }
    }

    // MARK: - Not yet configured

    private var invitation: some View {
        Button {
            showingSetup = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "location.circle")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Set up prayer times")
                        .font(.subheadline.weight(.medium))
                    Text("Calculated on your device")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "chevron.forward")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Theme.cardRadius))
    }
}

// MARK: - Timetable

/// Today's times in full, with the current prayer highlighted.
private struct TimetableSheet: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let times = prayerTimes.today {
                    Section {
                        ForEach(times.ordered, id: \.kind) { entry in
                            row(kind: entry.kind, time: entry.time)
                        }
                    } footer: {
                        if let place = prayerTimes.place?.name {
                            Text("Calculated for \(place) using \(String(localized: settings.calculationMethod.displayName)).")
                        }
                    }
                }
            }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(kind: PrayerKind, time: Date) -> some View {
        let isCurrent = prayerTimes.current() == kind

        return LabeledContent {
            Text(time, style: .time)
                .monospacedDigit()
                .fontWeight(isCurrent ? .semibold : .regular)
        } label: {
            Label { Text(kind.name) } icon: { Image(systemName: kind.symbol) }
                .fontWeight(isCurrent ? .semibold : .regular)
        }
        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
    }
}
