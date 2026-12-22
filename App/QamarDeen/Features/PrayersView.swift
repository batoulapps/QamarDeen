//
//  PrayersView.swift
//  QamarDeen
//
//  The prayer grid: one row per day, one cell per prayer.
//

import CoreData
import SwiftUI

struct PrayersView: View {

    @Environment(\.managedObjectContext) private var context
    @Environment(PersistenceController.self) private var persistence
    @Environment(AppSettings.self) private var settings

    @State private var editing: PrayerSelection?
    @State private var showingQibla = false

    #if DEBUG
    /// Opens a screen straight from `simctl launch`, so views that sit behind
    /// navigation can be looked at without driving the interface.
    @State private var showingProgress = UserDefaults.standard.bool(forKey: "OpenProgress")
    #endif

    /// Which cell the method sheet is editing.
    private struct PrayerSelection: Identifiable {
        let date: Date
        let kind: PrayerKind
        var id: String { "\(date.timeIntervalSince1970)-\(kind.rawValue)" }
    }

    var body: some View {
        NavigationStack {
            DayTimeline { date, day in
                DayCard(isToday: Calendar.current.isDateInToday(date), isEmpty: day?.prayerList.isEmpty ?? true) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            DayHeader(date: date, isToday: Calendar.current.isDateInToday(date))
                            ScorePill(points: day?.prayerPoints ?? 0, tint: ActivityKind.prayers.tint)
                        }

                        PrayerRow(date: date, day: day) { kind in
                            editing = PrayerSelection(date: date, kind: kind)
                        }
                    }
                }
            }
            .navigationTitle("Prayers")
            .background(backdrop)
            // Pinned above the list rather than scrolling with it: "when is the
            // next prayer" should be answerable without scrolling back up.
            .safeAreaInset(edge: .top) {
                PrayerTimesHeader()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            #if DEBUG
            .navigationDestination(isPresented: $showingProgress) {
                ActivityProgressView()
            }
            #endif
            .toolbar {
                // Progress covers all four activities, so it hangs off the
                // first tab rather than taking a tab slot of its own. Five
                // tabs is the iPhone limit — a sixth would be folded into a
                // "More" list, which wraps its contents in a second
                // navigation controller and breaks hit-testing in any screen
                // that brings its own NavigationStack.
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ActivityProgressView()
                    } label: {
                        Label("Progress", systemImage: "chart.xyaxis.line")
                    }
                }

                // Qibla lives here rather than in a tab of its own: five tabs is
                // the iPhone limit, and it is something you reach for
                // occasionally rather than a place you browse.
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingQibla = true
                    } label: {
                        Label("Qibla", systemImage: "location.north.line")
                    }
                }
            }
        }
        .sheet(isPresented: $showingQibla) { QiblaView() }
        .sheet(item: $editing) { selection in
            PrayerMethodSheet(
                date: selection.date,
                kind: selection.kind,
                current: currentMethod(for: selection)
            ) { method in
                DayRepository.setPrayer(method, kind: selection.kind, on: selection.date, in: context)
                persistence.save()
                editing = nil
            }
            .presentationDetents([.medium])
            .presentationBackground(.regularMaterial)
        }
    }

    private func currentMethod(for selection: PrayerSelection) -> PrayerMethod {
        DayRepository.day(for: selection.date, in: context)?.method(for: selection.kind) ?? .none
    }

    /// A soft gradient behind the glass so the material has something to
    /// refract. Flat backgrounds make Liquid Glass look like a plain fill.
    private var backdrop: some View {
        LinearGradient(
            colors: [ActivityKind.prayers.tint.opacity(0.30), .clear],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }
}

// MARK: - Row of prayer cells

private struct PrayerRow: View {

    let date: Date
    let day: Day?
    let onSelect: (PrayerKind) -> Void

    @Environment(AppSettings.self) private var settings
    @Namespace private var glass

    var body: some View {
        // A container lets neighbouring cells blend into each other as they
        // animate, instead of each rendering its own isolated glass shape.
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(settings.visiblePrayers) { kind in
                    let method = day?.method(for: kind) ?? .none

                    Button {
                        onSelect(kind)
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: method == .none ? kind.symbol : method.symbol)
                                .font(.system(size: 15))
                                .symbolVariant(method == .none ? .none : .fill)

                            Text(kind.abbreviation(on: date, offset: settings.hijriOffset))
                                .font(.system(size: 9, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(method == .none ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .glassEffect(
                        .regular.tint(method.tint.opacity(method == .none ? 0.10 : 0.50)).interactive(),
                        in: .rect(cornerRadius: Theme.controlRadius)
                    )
                    .glassEffectID(kind.rawValue, in: glass)
                    .accessibilityLabel(Text(kind.name(on: date, offset: settings.hijriOffset)))
                    .accessibilityValue(Text(method.name))
                    .accessibilityHint("Double tap to change how you prayed")
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: day?.prayerPoints ?? 0)
    }
}

// MARK: - Method picker

private struct PrayerMethodSheet: View {

    let date: Date
    let kind: PrayerKind
    let current: PrayerMethod
    let onPick: (PrayerMethod) -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    GlassEffectContainer(spacing: 8) {
                        FlowLayout(spacing: 8) {
                            ForEach(settings.availableMethods(for: kind)) { method in
                                OptionChip(
                                    title: method.name,
                                    symbol: method.symbol,
                                    tint: method.tint,
                                    isSelected: method == current
                                ) {
                                    onPick(method)
                                }
                            }
                        }
                    }

                    LabeledContent {
                        Text(Points.value(for: current, kind: kind), format: .number)
                            .monospacedDigit()
                    } label: {
                        Text("Points")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .navigationTitle(Text(kind.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Wrapping layout

/// Wraps chips onto as many lines as they need. `Layout` is the cheapest way
/// to get flow behaviour without nesting stacks and guessing at widths.
struct FlowLayout: Layout {

    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let rows = arrange(subviews: subviews, in: width)

        let height = rows.reduce(into: CGFloat.zero) { total, row in
            total += row.height + (total > 0 ? spacing : 0)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY

        for row in arrange(subviews: subviews, in: bounds.width) {
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [(index: Int, size: CGSize)] = []
        var height: CGFloat = 0
    }

    private func arrange(subviews: Subviews, in width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        var x: CGFloat = 0

        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)

            if x + size.width > width, !row.items.isEmpty {
                rows.append(row)
                row = Row()
                x = 0
            }
            row.items.append((index, size))
            row.height = max(row.height, size.height)
            x += size.width + spacing
        }

        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
