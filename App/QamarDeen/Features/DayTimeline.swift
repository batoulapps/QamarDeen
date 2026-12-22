//
//  DayTimeline.swift
//  QamarDeen
//
//  The scrolling list of days that every tracking tab is built on — the
//  SwiftUI equivalent of the legacy BADateTableViewController, which the four
//  Objective-C tab controllers all subclassed.
//

import CoreData
import SwiftUI

/// A reverse-chronological list of days, newest first, that loads more history
/// as the user scrolls.
///
/// Each tab supplies the row content for one day. The container owns the
/// fetching, the section headers and the "load more" behaviour so the tabs
/// stay focused on their own interaction.
struct DayTimeline<Row: View>: View {

    /// Row builder. `day` is `nil` for a date with nothing recorded yet —
    /// rows must render an empty state rather than assume a row exists.
    @ViewBuilder let row: (Date, Day?) -> Row

    @Environment(\.managedObjectContext) private var context
    @Environment(AppSettings.self) private var settings

    @FetchRequest private var fetchedDays: FetchedResults<Day>

    /// How far back the list currently reaches.
    @State private var daysLoaded = Self.pageSize

    private static var pageSize: Int { 45 }

    init(@ViewBuilder row: @escaping (Date, Day?) -> Row) {
        self.row = row

        // Start with a bounded window; the predicate widens as the user scrolls
        // so a fifteen-year history never has to be faulted in at once.
        let request = Day.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "dayKey", ascending: false)]
        request.predicate = Self.predicate(daysBack: Self.pageSize)
        request.relationshipKeyPathsForPrefetching = ["prayers", "readings", "charities", "fast"]
        _fetchedDays = FetchRequest(fetchRequest: request, animation: .default)
    }

    var body: some View {
        // Built once per body evaluation, not once per row — a fifteen-year
        // store makes the difference between O(n) and O(n²) lookups.
        let index = Dictionary(
            fetchedDays.map { ($0.dayKey, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        ScrollView {
            LazyVStack(spacing: Theme.cardSpacing, pinnedViews: .sectionHeaders) {
                ForEach(months, id: \.first) { month in
                    Section {
                        ForEach(month, id: \.self) { date in
                            row(date, index[DayRepository.key(for: date)])
                                .id(date)
                        }
                    } header: {
                        monthHeader(for: month.first ?? .now)
                    }
                }

                loadMoreFooter
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .contentMargins(.top, 8, for: .scrollContent)
    }

    // MARK: - Sections

    /// Dates from today backwards, grouped into Hijri months so the headers
    /// mean something in an Islamic tracker.
    private var months: [[Date]] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        let dates = (0..<daysLoaded).compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }

        var groups: [[Date]] = []
        var current: [Date] = []
        var currentMonth: Int?

        for date in dates {
            let month = HijriCalendar.components(for: date, offset: settings.hijriOffset).month
            if month != currentMonth, !current.isEmpty {
                groups.append(current)
                current = []
            }
            currentMonth = month
            current.append(date)
        }
        if !current.isEmpty { groups.append(current) }

        return groups
    }

    private func monthHeader(for date: Date) -> some View {
        HStack {
            Text(HijriCalendar.monthName(date, offset: settings.hijriOffset, arabic: settings.usesArabicNames))
                .font(.subheadline.weight(.semibold))
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var loadMoreFooter: some View {
        Button {
            withAnimation(.easeInOut) {
                daysLoaded += Self.pageSize * 2
                fetchedDays.nsPredicate = Self.predicate(daysBack: daysLoaded)
            }
        } label: {
            Label("Show earlier days", systemImage: "clock.arrow.circlepath")
                .font(.subheadline)
                .padding(.vertical, 4)
        }
        .buttonStyle(.glass)
        .padding(.top, 12)
    }

    // MARK: - Lookup

    private static func predicate(daysBack: Int) -> NSPredicate {
        let calendar = Calendar.current
        let earliest = calendar.date(byAdding: .day, value: -daysBack, to: .now) ?? .now
        return NSPredicate(format: "dayKey >= %lld", DayRepository.key(for: earliest))
    }
}
