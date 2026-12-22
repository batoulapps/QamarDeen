//
//  InsightsSections.swift
//  QamarDeen
//
//  The consistency and heatmap sections of the Progress screen.
//

import SwiftUI

// MARK: - Heatmap

/// A calendar grid of daily totals, a column per week.
///
/// Gaps are as informative as the filled squares here, so days with nothing
/// recorded are drawn rather than skipped.
struct ActivityHeatmap: View {

    let intensities: [DayIntensity]

    private var maximum: Int {
        max(intensities.map(\.points).max() ?? 0, 1)
    }

    /// Columns of seven, each starting on the same weekday.
    private var weeks: [[DayIntensity?]] {
        guard let first = intensities.first else { return [] }

        let calendar = Calendar.current
        // Pad the first column so rows line up with weekdays.
        let leading = calendar.component(.weekday, from: first.date) - calendar.firstWeekday
        var cells: [DayIntensity?] = Array(repeating: nil, count: (leading + 7) % 7)
        cells.append(contentsOf: intensities.map { $0 })

        return stride(from: 0, to: cells.count, by: 7).map { start in
            Array(cells[start..<min(start + 7, cells.count)])
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Sized to the card rather than scrolled. A scrolling grid looked
            // stranded against one edge whenever it was narrower than its
            // container — very visible on iPad — and hid days behind a gesture
            // for no gain. Cells shrink instead, which keeps the whole window
            // visible at once on every width.
            GeometryReader { geometry in
                let columns = max(weeks.count, 1)
                let spacing: CGFloat = 3
                let available = geometry.size.width - spacing * CGFloat(columns - 1)
                let side = min(16, max(4, available / CGFloat(columns)))

                HStack(alignment: .top, spacing: spacing) {
                    ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                        VStack(spacing: spacing) {
                            ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                                cell(day, side: side)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: heatmapHeight)

            legend
        }
    }

    /// Seven rows plus the gaps between them, at the largest cell size.
    private var heatmapHeight: CGFloat { 16 * 7 + 3 * 6 }

    @ViewBuilder
    private func cell(_ day: DayIntensity?, side: CGFloat) -> some View {
        if let day {
            RoundedRectangle(cornerRadius: 3)
                .fill(colour(for: day.points))
                .frame(width: side, height: side)
                .accessibilityLabel(day.date.formatted(.dateTime.day().month()))
                .accessibilityValue("\(day.points) points")
        } else {
            // Padding before the window begins — kept as a spacer so the
            // weekday rows stay aligned.
            Color.clear.frame(width: side, height: side)
        }
    }

    private func colour(for points: Int) -> Color {
        guard points > 0 else { return .secondary.opacity(0.12) }

        // Four bands. A continuous scale looks precise about a number that is
        // only a rough proxy for a day's worth.
        let share = Double(points) / Double(maximum)
        let opacity = switch share {
        case ..<0.25:   0.3
        case ..<0.5:    0.5
        case ..<0.75:   0.75
        default:        1.0
        }
        return Color.accentColor.opacity(opacity)
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("Less")
                .font(.caption2)
                .foregroundStyle(.secondary)

            ForEach([0.12, 0.3, 0.5, 0.75, 1.0], id: \.self) { opacity in
                RoundedRectangle(cornerRadius: 2)
                    .fill(opacity == 0.12 ? Color.secondary.opacity(0.12) : Color.accentColor.opacity(opacity))
                    .frame(width: 9, height: 9)
            }

            Text("More")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Prayer consistency

struct PrayerConsistencyList: View {

    let consistency: [PrayerConsistency]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(consistency) { entry in
                row(entry)
            }
        }
    }

    private func row(_ entry: PrayerConsistency) -> some View {
        HStack(spacing: 10) {
            Image(systemName: entry.kind.symbol)
                .font(.caption)
                .foregroundStyle(.tint)
                .frame(width: 18)

            Text(entry.kind.name)
                .font(.caption)
                .frame(width: 58, alignment: .leading)

            // A stacked bar: congregation, then the rest of what was recorded.
            GeometryReader { geometry in
                let width = geometry.size.width
                let denominator = max(entry.daysWithAnyRecord, 1)
                let recordedWidth = width * Double(entry.recorded) / Double(denominator)
                let congregationWidth = width * Double(entry.inCongregation) / Double(denominator)

                ZStack(alignment: .leading) {
                    Capsule().fill(.secondary.opacity(0.15))
                    Capsule()
                        .fill(entry.kind == .fajr ? Color.teal : Color.accentColor)
                        .frame(width: recordedWidth)
                    Capsule()
                        .fill(Color.green)
                        .frame(width: congregationWidth)
                }
            }
            .frame(height: 8)

            Text(countLabel(entry))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 46, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(entry.kind.name))
        .accessibilityValue(accessibilityValue(entry))
    }

    private func countLabel(_ entry: PrayerConsistency) -> String {
        guard entry.daysWithAnyRecord > 0 else { return "—" }
        return "\(entry.recorded)/\(entry.daysWithAnyRecord)"
    }

    private func accessibilityValue(_ entry: PrayerConsistency) -> String {
        guard entry.daysWithAnyRecord > 0 else {
            return String(localized: "Nothing recorded yet")
        }
        return String(
            localized: "Recorded on \(entry.recorded) of \(entry.daysWithAnyRecord) logged days, \(entry.inCongregation) in congregation"
        )
    }
}
