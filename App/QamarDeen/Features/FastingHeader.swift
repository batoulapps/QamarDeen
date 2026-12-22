//
//  FastingHeader.swift
//  QamarDeen
//
//  Suhoor and iftar, and where you are in Ramadan.
//

import CoreData
import SwiftUI

/// The banner above the fasting list.
///
/// Shown when it has something to say: during Ramadan, on a day already logged
/// as a fast, or on a day people commonly fast anyway. Outside those it stays
/// out of the way rather than occupying the top of the screen with a countdown
/// nobody asked for.
struct FastingHeader: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes
    @Environment(\.managedObjectContext) private var context

    /// Today's row, so a logged fast can bring the card out on any day.
    let today: Day?

    private var ramadan: RamadanProgress? {
        RamadanCalendar.progress(on: .now, offset: settings.hijriOffset)
    }

    private var isFastingToday: Bool {
        (today?.fastKind ?? .none) != .none
    }

    private var isRelevant: Bool {
        ramadan != nil
            || isFastingToday
            || RamadanCalendar.isRecommendedFastingDay(.now, offset: settings.hijriOffset)
    }

    var body: some View {
        if isRelevant, settings.hasPrayerTimes, prayerTimes.today != nil {
            card
        } else if let ramadan, !settings.hasPrayerTimes {
            // In Ramadan without prayer times: the day count still works, and
            // is worth showing even though the countdown cannot be.
            progressOnly(ramadan)
        }
    }

    // MARK: - The full card

    private var card: some View {
        VStack(spacing: 12) {
            if let ramadan {
                ramadanRow(ramadan)
                Divider().opacity(0.4)
            }
            countdownRow
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.cardRadius))
    }

    private func ramadanRow(_ ramadan: RamadanProgress) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(.secondary.opacity(0.25), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: ramadan.fraction)
                    .stroke(
                        ActivityKind.fasting.tint,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Text(ramadan.day, format: .number)
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
            }
            .frame(width: 40, height: 40)
            .animation(.snappy, value: ramadan.fraction)

            VStack(alignment: .leading, spacing: 2) {
                Text("Ramadan day \(ramadan.day) of \(ramadan.length)")
                    .font(.subheadline.weight(.medium))

                if ramadan.isLastTen {
                    Label("The last ten nights", systemImage: "sparkles")
                        .font(.caption)
                        .foregroundStyle(ActivityKind.fasting.tint)
                } else {
                    Text(ramadan.remaining == 1 ? "1 day remaining" : "\(ramadan.remaining) days remaining")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// Counts down to whichever comes next — the end of suhoor, or iftar.
    private var countdownRow: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let next = nextMilestone(at: context.date)

            HStack(spacing: 12) {
                Image(systemName: next.symbol)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(next.title)
                        .font(.subheadline.weight(.medium))
                    Text(next.time, style: .time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 0)

                Text(next.time, style: .relative)
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private struct Milestone {
        let title: LocalizedStringResource
        let symbol: String
        let time: Date
    }

    /// Suhoor ends at fajr and iftar is at maghrib. Between them the fast is
    /// running, so the useful answer is "how long until you can eat"; after
    /// maghrib it becomes tomorrow's suhoor.
    private func nextMilestone(at moment: Date) -> Milestone {
        let times = prayerTimes.today

        if let fajr = times?.fajr, moment < fajr {
            return Milestone(title: "Suhoor ends", symbol: "sunrise", time: fajr)
        }
        if let maghrib = times?.maghrib, moment < maghrib {
            return Milestone(title: "Iftar", symbol: "sunset.fill", time: maghrib)
        }

        // Past maghrib: point at tomorrow's fajr.
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: moment) ?? moment
        let fajrTomorrow = prayerTimes.times(on: tomorrow, settings: settings)?.fajr
        return Milestone(
            title: "Suhoor ends",
            symbol: "sunrise",
            time: fajrTomorrow ?? moment
        )
    }

    // MARK: - Ramadan without prayer times

    private func progressOnly(_ ramadan: RamadanProgress) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "moon.stars.fill")
                .font(.title3)
                .foregroundStyle(.indigo)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text("Ramadan day \(ramadan.day) of \(ramadan.length)")
                    .font(.subheadline.weight(.medium))
                Text("Set up prayer times for suhoor and iftar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.cardRadius))
    }
}
