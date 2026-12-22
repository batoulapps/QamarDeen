//
//  NextPrayerWidget.swift
//  QamarDeenWidget
//
//  Home and lock screen widgets showing the next prayer.
//

import SwiftUI
import WidgetKit

// MARK: - Entry

struct NextPrayerEntry: TimelineEntry {
    let date: Date
    /// `nil` when prayer times have not been set up in the app.
    let upcoming: (kind: PrayerKind, time: Date)?
    let placeName: String?
    /// Today's remaining times, for the medium family.
    let remaining: [(kind: PrayerKind, time: Date)]

    var isConfigured: Bool { upcoming != nil }
}

// MARK: - Provider

struct NextPrayerProvider: TimelineProvider {

    func placeholder(in context: Context) -> NextPrayerEntry {
        NextPrayerEntry(
            date: .now,
            upcoming: (.fajr, Date(timeIntervalSinceNow: 3600)),
            placeName: "—",
            remaining: []
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (NextPrayerEntry) -> Void) {
        completion(entry(at: .now, configuration: AppSettings.loadPrayerConfiguration()))
    }

    /// Refreshes at each prayer, not on a fixed interval.
    ///
    /// A widget that reloads every fifteen minutes is both wasteful and wrong:
    /// it can show a stale "next prayer" for a quarter of an hour after the
    /// adhan. Prayer times are known in advance, so the timeline can name the
    /// exact moments the display becomes incorrect and reload precisely then.
    func getTimeline(in context: Context, completion: @escaping (Timeline<NextPrayerEntry>) -> Void) {
        let configuration = AppSettings.loadPrayerConfiguration()

        guard AppSettings.hasPrayerTimes(), configuration.isConfigured else {
            // Nothing to show, and nothing will change until the app is opened —
            // which reloads timelines itself.
            completion(Timeline(entries: [entry(at: .now, configuration: configuration)], policy: .never))
            return
        }

        let calendar = Calendar.current
        var moments: Set<Date> = [.now]

        for dayOffset in 0...2 {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: .now),
                  let times = configuration.times(on: date, calendar: calendar)
            else { continue }

            for item in times.ordered where item.time > .now {
                moments.insert(item.time)
            }
        }

        let ordered = moments.sorted().prefix(24)
        let entries = ordered.map { entry(at: $0, configuration: configuration) }

        // Reload once past the last moment we planned for, so the timeline keeps
        // extending rather than going stale.
        let refreshAt = ordered.last ?? Date(timeIntervalSinceNow: 3600)
        completion(Timeline(entries: entries, policy: .after(refreshAt)))
    }

    private func entry(at date: Date, configuration: PrayerConfiguration) -> NextPrayerEntry {
        guard configuration.isConfigured else {
            return NextPrayerEntry(date: date, upcoming: nil, placeName: nil, remaining: [])
        }

        let remaining = configuration.times(on: date)?
            .ordered
            .filter { $0.time > date && $0.kind != .qiyam } ?? []

        return NextPrayerEntry(
            date: date,
            upcoming: configuration.next(after: date),
            placeName: configuration.place?.name,
            remaining: Array(remaining.prefix(4))
        )
    }
}

// MARK: - Views

struct NextPrayerWidgetView: View {

    var entry: NextPrayerEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:   inline
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .systemMedium:      medium
        default:                 small
        }
    }

    // MARK: Home screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let upcoming = entry.upcoming {
                Image(systemName: upcoming.kind.symbol)
                    .font(.title3)
                    .foregroundStyle(.tint)

                Spacer(minLength: 0)

                Text(upcoming.kind.name)
                    .font(.headline)
                    .lineLimit(1)

                Text(upcoming.time, style: .time)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Text(upcoming.time, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                unconfigured
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            small
                .frame(maxWidth: .infinity, alignment: .leading)

            if !entry.remaining.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entry.remaining, id: \.kind) { item in
                        HStack {
                            Label { Text(item.kind.name) } icon: { Image(systemName: item.kind.symbol) }
                                .font(.caption)
                                .labelStyle(.titleAndIcon)
                            Spacer(minLength: 8)
                            Text(item.time, style: .time)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: Lock screen

    private var inline: some View {
        if let upcoming = entry.upcoming {
            Text("\(Text(upcoming.kind.name)) \(Text(upcoming.time, style: .time))")
        } else {
            Text("Prayer times off")
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let upcoming = entry.upcoming {
                VStack(spacing: 0) {
                    Image(systemName: upcoming.kind.symbol)
                        .font(.caption)
                    Text(upcoming.time, style: .time)
                        .font(.system(size: 11))
                        .monospacedDigit()
                }
            } else {
                Image(systemName: "moon.stars")
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let upcoming = entry.upcoming {
                Text(upcoming.kind.name)
                    .font(.headline)
                Text(upcoming.time, style: .time)
                    .monospacedDigit()
                if let place = entry.placeName {
                    Text(place)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                Text("Set up prayer times")
                    .font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var unconfigured: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "location.circle")
                .font(.title3)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text("Set up prayer times")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Widget

struct NextPrayerWidget: Widget {

    private let kind = "NextPrayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextPrayerProvider()) { entry in
            NextPrayerWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Next prayer")
        .description("The next prayer and how long is left.")
        .supportedFamilies([
            .systemSmall, .systemMedium,
            .accessoryInline, .accessoryCircular, .accessoryRectangular,
        ])
    }
}

@main
struct QamarDeenWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextPrayerWidget()
    }
}
