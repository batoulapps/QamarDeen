//
//  ProgressView.swift
//  QamarDeen
//
//  Replaces the legacy hand-drawn CKSparkline with Swift Charts.
//

import Charts
import CoreData
import SwiftUI

struct ActivityProgressView: View {

    @Environment(\.managedObjectContext) private var context
    @Environment(AppSettings.self) private var settings

    @State private var window: Window = .month

    enum Window: Int, CaseIterable, Identifiable {
        case week = 7
        case month = 30
        case quarter = 90

        var id: Int { rawValue }

        var name: LocalizedStringResource {
            switch self {
            case .week:     "7 days"
            case .month:    "30 days"
            case .quarter:  "90 days"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                windowPicker
                summaryCards
                totalChart
                consistencyCard
                heatmapCard
                breakdownChart
                streakCard
            }
            .padding(16)
            .padding(.bottom, 40)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("Progress")
        .background(backdrop)
    }

    // MARK: - Data

    private var series: [DailyScore] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard let start = calendar.date(byAdding: .day, value: -(window.rawValue - 1), to: today) else { return [] }

        let stored = DayRepository.days(from: start, to: today, in: context)

        return (0..<window.rawValue).compactMap { offset -> DailyScore? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let day = stored[DayRepository.key(for: date)]

            return DailyScore(
                date: date,
                prayers: day?.prayerPoints ?? 0,
                quran: day?.quranPoints ?? 0,
                fasting: day?.fastingPoints ?? 0,
                charity: day?.charityPoints ?? 0
            )
        }
    }

    struct DailyScore: Identifiable {
        let date: Date
        let prayers: Int
        let quran: Int
        let fasting: Int
        let charity: Int

        var id: Date { date }
        var total: Int { prayers + quran + fasting + charity }

        func points(for activity: ActivityKind) -> Int {
            switch activity {
            case .prayers:  prayers
            case .quran:    quran
            case .fasting:  fasting
            case .charity:  charity
            }
        }
    }

    // MARK: - Pieces

    private var windowPicker: some View {
        Picker("Range", selection: $window) {
            ForEach(Window.allCases) { option in
                Text(option.name).tag(option)
            }
        }
        .pickerStyle(.segmented)
    }

    private var summaryCards: some View {
        let scores = series
        let total = scores.reduce(0) { $0 + $1.total }
        let active = scores.filter { $0.total > 0 }.count

        return GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                statCard(
                    value: total.formatted(),
                    label: "Total points",
                    symbol: "sum",
                    tint: .accentColor
                )
                statCard(
                    value: "\(active)/\(scores.count)",
                    label: "Days logged",
                    symbol: "checkmark.circle",
                    tint: .green
                )
                statCard(
                    value: scores.isEmpty ? "0" : (total / max(scores.count, 1)).formatted(),
                    label: "Daily average",
                    symbol: "chart.bar",
                    tint: .teal
                )
            }
        }
    }

    private func statCard(value: String, label: LocalizedStringResource, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.caption)
                .foregroundStyle(tint)

            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())

            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.controlRadius))
    }

    private var totalChart: some View {
        chartCard(title: "Daily total", symbol: "chart.line.uptrend.xyaxis") {
            Chart(series) { score in
                AreaMark(
                    x: .value("Day", score.date, unit: .day),
                    y: .value("Points", score.total)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(
                    .linearGradient(
                        colors: [.accentColor.opacity(0.45), .accentColor.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Day", score.date, unit: .day),
                    y: .value("Points", score.total)
                )
                .interpolationMethod(.monotone)
                .lineStyle(.init(lineWidth: 2))
                .foregroundStyle(Color.accentColor)
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .frame(height: 170)
        }
    }

    private var breakdownChart: some View {
        chartCard(title: "By activity", symbol: "square.stack.3d.up") {
            Chart {
                ForEach(ActivityKind.allCases) { activity in
                    let total = series.reduce(0) { $0 + $1.points(for: activity) }

                    BarMark(
                        x: .value("Points", total),
                        y: .value("Activity", String(localized: activity.name))
                    )
                    .foregroundStyle(activity.tint)
                    .cornerRadius(6)
                    .annotation(position: .trailing, alignment: .leading) {
                        Text(total, format: .number)
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 140)
        }
    }

    // MARK: - Insights

    private var consistency: [PrayerConsistency] {
        Insights.prayerConsistency(
            days: window.rawValue,
            visiblePrayers: settings.visiblePrayers,
            in: context
        )
    }

    private var consistencyCard: some View {
        let entries = consistency
        let weakest = Insights.leastConsistent(entries)

        return chartCard(title: "Prayer by prayer", symbol: "list.bullet") {
            VStack(alignment: .leading, spacing: 12) {
                if entries.first?.daysWithAnyRecord ?? 0 == 0 {
                    Text("Nothing recorded in this period yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    PrayerConsistencyList(consistency: entries)

                    // Only surfaced once there is enough to mean anything, and
                    // phrased as an observation rather than a verdict.
                    if let weakest {
                        Label(
                            "\(String(localized: weakest.kind.name)) is the one you record least often.",
                            systemImage: "info.circle"
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }

                    Text("Counted against the days you logged something, not every day in the period.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var heatmapCard: some View {
        chartCard(title: "Every day", symbol: "square.grid.3x3") {
            ActivityHeatmap(
                intensities: Insights.intensities(days: window.rawValue, in: context)
            )
        }
    }

    private var streakCard: some View {
        let streak = currentStreak

        return HStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.title2)
                .foregroundStyle(streak > 0 ? .orange : .secondary)
                .symbolEffect(.pulse, isActive: streak > 0)

            VStack(alignment: .leading, spacing: 2) {
                // One key, pluralised in the String Catalog. A ternary can only
                // express singular/plural; Arabic needs six forms.
                Text("\(streak) day streak")
                    .font(.headline)
                Text("Consecutive days with something recorded")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.cardRadius))
    }

    /// Counts back from today. Today not being logged yet doesn't break the
    /// streak — otherwise it would read zero every morning.
    private var currentStreak: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard let start = calendar.date(byAdding: .day, value: -365, to: today) else { return 0 }

        let stored = DayRepository.days(from: start, to: today, in: context)

        var streak = 0
        for offset in 0...365 {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { break }
            let logged = stored[DayRepository.key(for: date)]?.hasActivity ?? false

            if logged {
                streak += 1
            } else if offset > 0 {
                break
            }
        }
        return streak
    }

    private func chartCard<Content: View>(
        title: LocalizedStringResource,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label { Text(title) } icon: { Image(systemName: symbol) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            content()
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.cardRadius))
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [Color.accentColor.opacity(0.25), .clear],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }
}
