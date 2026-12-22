//
//  WatchRootView.swift
//  QamarDeenWatch
//

import SwiftUI

struct WatchRootView: View {

    @Environment(WatchBridge.self) private var bridge
    @State private var times = WatchPrayerTimes()

    var body: some View {
        NavigationStack {
            Group {
                if times.configuration == nil {
                    unconfigured
                } else {
                    TabView {
                        NextPrayerPage(times: times)
                        TimetablePage(times: times)
                        LogPage(times: times)
                    }
                    .tabViewStyle(.verticalPage)
                }
            }
            .navigationTitle("QamarDeen")
        }
        .onAppear { times.update(from: bridge.receivedConfiguration) }
        .onChange(of: bridge.receivedConfiguration) { _, new in
            times.update(from: new)
        }
    }

    private var unconfigured: some View {
        ContentUnavailableView {
            Label("No prayer times", systemImage: "iphone.slash")
        } description: {
            Text("Set up prayer times in QamarDeen on your iPhone. They will appear here shortly.")
        }
    }
}

// MARK: - Next prayer

private struct NextPrayerPage: View {

    let times: WatchPrayerTimes

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(spacing: 4) {
                if let upcoming = times.next(after: context.date) {
                    Image(systemName: upcoming.kind.symbol)
                        .font(.title3)
                        .foregroundStyle(.tint)

                    Text(upcoming.kind.name(on: context.date))
                        .font(.headline)

                    Text(upcoming.time, style: .time)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()

                    Text(upcoming.time, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text("No times")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Today's timetable

private struct TimetablePage: View {

    let times: WatchPrayerTimes

    var body: some View {
        List {
            if let today = times.today {
                ForEach(today.ordered.filter { times.visiblePrayers.contains($0.kind) }, id: \.kind) { entry in
                    LabeledContent {
                        Text(entry.time, style: .time)
                            .monospacedDigit()
                    } label: {
                        Label { Text(entry.kind.name(on: .now)) } icon: {
                            Image(systemName: entry.kind.symbol)
                        }
                    }
                    .font(.caption)
                }
            }
        }
        .listStyle(.carousel)
    }
}

// MARK: - Logging

/// One tap to record the prayer that has most likely just happened.
///
/// The watch deliberately offers only the two common answers rather than all
/// six methods. Scrolling a long picker on a wrist is worse than opening the
/// phone, and "alone" or "in congregation" covers nearly every entry; anything
/// more particular can wait for the phone.
private struct LogPage: View {

    let times: WatchPrayerTimes

    @Environment(WatchBridge.self) private var bridge
    @State private var justLogged: PrayerKind?

    private var candidate: PrayerKind? {
        // The prayer whose window is current — the one someone reaching for
        // their watch is almost certainly recording.
        guard let today = times.today else { return nil }
        return today.ordered
            .filter { $0.kind != .qiyam && $0.time <= .now }
            .last?
            .kind
    }

    var body: some View {
        VStack(spacing: 8) {
            if let candidate {
                Text(candidate.name(on: .now))
                    .font(.headline)

                if justLogged == candidate {
                    Label("Logged", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .transition(.opacity)
                } else {
                    Button("Alone") { log(candidate, as: .alone) }
                        .buttonStyle(.bordered)
                    Button("In congregation") { log(candidate, as: .group) }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                Text("Nothing to log yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .animation(.snappy, value: justLogged)
    }

    private func log(_ kind: PrayerKind, as method: PrayerMethod) {
        bridge.sendLoggedPrayer(
            dayKey: DayKey.make(for: .now),
            kind: kind,
            method: method
        )
        justLogged = kind
    }
}
