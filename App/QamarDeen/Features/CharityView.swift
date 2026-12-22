//
//  CharityView.swift
//  QamarDeen
//
//  Charity is the one activity that can be logged many times a day, so each
//  row is a running tally rather than a single choice.
//

import CoreData
import SwiftUI

struct CharityView: View {

    @Environment(\.managedObjectContext) private var context
    @Environment(PersistenceController.self) private var persistence

    #if DEBUG
    @State private var showingAdhkarDebug = UserDefaults.standard.bool(forKey: "OpenAdhkar")
    #endif

    var body: some View {
        NavigationStack {
            DayTimeline { date, day in
                DayCard(isToday: Calendar.current.isDateInToday(date), isEmpty: day?.charityList.isEmpty ?? true) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            DayHeader(date: date, isToday: Calendar.current.isDateInToday(date))
                            ScorePill(points: day?.charityPoints ?? 0, tint: ActivityKind.charity.tint)
                        }

                        CharityTally(counts: counts(for: day)) { kind in
                            DayRepository.addCharity(kind, on: date, in: context)
                            persistence.save()
                        } onRemove: { kind in
                            remove(kind, from: day)
                        }
                    }
                }
            }
            .navigationTitle("Charity")
            .background(backdrop)
            // Adhkar sit here rather than in a tab of their own: five tabs is
            // the iPhone limit, and both are things counted through the day
            // rather than a place to browse.
            #if DEBUG
            .sheet(isPresented: $showingAdhkarDebug) { AdhkarView() }
            #endif
            .safeAreaInset(edge: .top) {
                AdhkarSummary()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
    }

    private func counts(for day: Day?) -> [CharityKind: Int] {
        guard let day else { return [:] }
        return day.charityList.reduce(into: [:]) { totals, charity in
            totals[charity.kind, default: 0] += 1
        }
    }

    private func remove(_ kind: CharityKind, from day: Day?) {
        guard let match = day?.charityList.first(where: { $0.kind == kind }) else { return }
        DayRepository.removeCharity(match, in: context)
        persistence.save()
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [ActivityKind.charity.tint.opacity(0.30), .clear],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }
}

// MARK: - Tally

private struct CharityTally: View {

    let counts: [CharityKind: Int]
    let onAdd: (CharityKind) -> Void
    let onRemove: (CharityKind) -> Void

    @Namespace private var glass

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            ChipRow {
                ForEach(CharityKind.allCases) { kind in
                    let count = counts[kind] ?? 0

                    HStack(spacing: 0) {
                        Button {
                            onAdd(kind)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: kind.symbol)
                                    .symbolVariant(count > 0 ? .fill : .none)
                                Text(kind.name)
                                if count > 0 {
                                    Text(count, format: .number)
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                }
                            }
                            .font(.caption.weight(.medium))
                            .padding(.leading, 12)
                            .padding(.trailing, count > 0 ? 8 : 12)
                            .padding(.vertical, 8)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(kind.name))
                        .accessibilityValue(count == 0 ? "None" : "\(count)")
                        .accessibilityHint("Adds one")

                        // Only there once something has been logged, so an
                        // untouched row stays a single clean capsule.
                        if count > 0 {
                            Divider()
                                .frame(height: 16)
                                .opacity(0.4)

                            Button {
                                onRemove(kind)
                            } label: {
                                Image(systemName: "minus")
                                    .font(.caption2.weight(.bold))
                                    .padding(.leading, 8)
                                    .padding(.trailing, 12)
                                    .padding(.vertical, 8)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Remove one"))
                        }
                    }
                    .foregroundStyle(count > 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .glassEffect(
                        .regular.tint(kind.tint.opacity(count > 0 ? 0.50 : 0.10)).interactive(),
                        in: .capsule
                    )
                    .glassEffectID(kind.rawValue, in: glass)
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: counts)
    }
}
