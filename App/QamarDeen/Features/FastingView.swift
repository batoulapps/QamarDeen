//
//  FastingView.swift
//  QamarDeen
//

import CoreData
import SwiftUI

struct FastingView: View {

    @Environment(\.managedObjectContext) private var context
    @Environment(PersistenceController.self) private var persistence
    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes

    var body: some View {
        NavigationStack {
            DayTimeline { date, day in
                let kind = day?.fastKind ?? .none

                DayCard(isToday: Calendar.current.isDateInToday(date), isEmpty: kind == .none) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            DayHeader(date: date, isToday: Calendar.current.isDateInToday(date))

                            if HijriCalendar.isRamadan(date, offset: settings.hijriOffset) {
                                Image(systemName: "moon.stars.fill")
                                    .font(.caption)
                                    .foregroundStyle(.indigo)
                                    .accessibilityLabel("Ramadan")
                            } else if HijriCalendar.isRecommendedFastingDay(date, offset: settings.hijriOffset) {
                                Image(systemName: "star")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                                    .accessibilityLabel("Recommended fasting day")
                            }

                            ScorePill(points: day?.fastingPoints ?? 0, tint: ActivityKind.fasting.tint)
                        }

                        FastPicker(selected: kind) { newKind in
                            DayRepository.setFast(newKind, on: date, in: context)
                            persistence.save()
                        }
                    }
                }
            }
            .navigationTitle("Fasting")
            .background(backdrop)
            // Suhoor and iftar are only useful while a fast is actually in
            // play, so the header decides for itself whether to appear.
            .safeAreaInset(edge: .top) {
                FastingHeader(today: DayRepository.day(for: .now, in: context))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [ActivityKind.fasting.tint.opacity(0.30), .clear],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }
}

// MARK: - Fast type picker

private struct FastPicker: View {

    let selected: FastKind
    let onPick: (FastKind) -> Void

    @Namespace private var glass

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            ChipRow {
                // `.none` isn't offered as a chip — clearing is done by tapping
                // the selected one again, which the trailing ✕ advertises.
                ForEach(FastKind.allCases.filter { $0 != .none }) { kind in
                    let isSelected = kind == selected

                    Button {
                        onPick(isSelected ? .none : kind)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: kind.symbol)
                            Text(kind.name)
                            if isSelected {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .opacity(0.7)
                            }
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .glassEffect(
                        .regular.tint(kind.tint.opacity(isSelected ? 0.55 : 0.10)).interactive(),
                        in: .capsule
                    )
                    .glassEffectID(kind.rawValue, in: glass)
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityHint(isSelected ? "Clears this fast" : "Records this fast")
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: selected)
    }
}
