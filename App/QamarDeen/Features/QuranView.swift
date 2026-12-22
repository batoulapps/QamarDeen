//
//  QuranView.swift
//  QamarDeen
//
//  Daily reading log.
//

import CoreData
import SwiftUI

struct QuranView: View {

    @Environment(\.managedObjectContext) private var context
    @Environment(PersistenceController.self) private var persistence
    @Environment(AppSettings.self) private var settings
    @Environment(\.openURL) private var openURL

    @State private var editing: Date?

    var body: some View {
        NavigationStack {
            DayTimeline { date, day in
                DayCard(isToday: Calendar.current.isDateInToday(date), isEmpty: day?.readingList.isEmpty ?? true) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            DayHeader(date: date, isToday: Calendar.current.isDateInToday(date))
                            ScorePill(points: day?.quranPoints ?? 0, tint: ActivityKind.quran.tint)
                        }

                        readingSummary(for: date, day: day)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { editing = date }
            }
            .navigationTitle("Quran")
            .background(backdrop)
            .safeAreaInset(edge: .top) {
                KhatmHeader()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
        .sheet(item: Binding(get: { editing.map(IdentifiableDate.init) }, set: { editing = $0?.date })) { wrapper in
            ReadingEditor(date: wrapper.date)
                .presentationDetents([.large])
        }
    }

    @ViewBuilder
    private func readingSummary(for date: Date, day: Day?) -> some View {
        if let reading = day?.dailyReading, !reading.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "book.closed.fill")
                    .foregroundStyle(ActivityKind.quran.tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text(range(of: reading).describe(arabic: settings.usesArabicNames))
                        .font(.subheadline.weight(.medium))

                    Text("\(reading.ayahCount) ayahs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if let url = settings.quranApp.url(surah: Int(reading.endSurah), ayah: Int(reading.endAyah)) {
                    Button {
                        openURL(url)
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Open in \(String(localized: settings.quranApp.name))")
                }
            }

            let extras = day?.exceptionalReadings ?? []
            if !extras.isEmpty {
                ForEach(extras, id: \.objectID) { extra in
                    Label(range(of: extra).describe(arabic: settings.usesArabicNames), systemImage: "bookmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Label("Tap to record a reading", systemImage: "plus.circle.dashed")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func range(of reading: Reading) -> AyahRange {
        AyahRange(
            startSurah: Int(reading.startSurah),
            startAyah: Int(reading.startAyah),
            endSurah: Int(reading.endSurah),
            endAyah: Int(reading.endAyah)
        )
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [ActivityKind.quran.tint.opacity(0.30), .clear],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }
}

/// `sheet(item:)` needs an `Identifiable`; `Date` isn't one.
private struct IdentifiableDate: Identifiable {
    let date: Date
    var id: TimeInterval { date.timeIntervalSince1970 }
}

// MARK: - Reading editor

private struct ReadingEditor: View {

    let date: Date

    @Environment(\.managedObjectContext) private var context
    @Environment(PersistenceController.self) private var persistence
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var range = AyahRange.empty
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("From") {
                    AyahPicker(surah: $range.startSurah, ayah: $range.startAyah)
                }

                Section("To") {
                    AyahPicker(surah: $range.endSurah, ayah: $range.endAyah)
                }

                Section {
                    LabeledContent("Ayahs") {
                        Text(range.ayahCount, format: .number).monospacedDigit()
                    }
                    LabeledContent("Points") {
                        Text(Points.value(forAyahs: range.ayahCount), format: .number).monospacedDigit()
                    }
                } footer: {
                    if !range.isValid {
                        Text("The end of the passage comes before its start.")
                            .foregroundStyle(.orange)
                    }
                }

                if hasExistingReading {
                    Section {
                        Button("Remove reading", role: .destructive) {
                            DayRepository.setDailyReading(nil, on: date, in: context)
                            persistence.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(Text(date, format: .dateTime.day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!range.isValid)
                }
            }
            .task { loadInitialRange() }
        }
    }

    private var hasExistingReading: Bool {
        DayRepository.day(for: date, in: context)?.dailyReading != nil
    }

    /// Pre-fills from an existing reading, or picks up where the last recorded
    /// reading left off — the affordance that made the old Quran tab quick.
    private func loadInitialRange() {
        guard !loaded else { return }
        loaded = true

        if let reading = DayRepository.day(for: date, in: context)?.dailyReading, !reading.isEmpty {
            range = AyahRange(
                startSurah: Int(reading.startSurah),
                startAyah: Int(reading.startAyah),
                endSurah: Int(reading.endSurah),
                endAyah: Int(reading.endAyah)
            )
        } else if let previous = DayRepository.lastReadingPosition(before: date, in: context) {
            let next = nextAyah(after: previous)
            range = AyahRange(
                startSurah: next.surah, startAyah: next.ayah,
                endSurah: next.surah, endAyah: next.ayah
            )
        }
    }

    /// Steps one ayah forward, rolling into the next surah at its end.
    private func nextAyah(after position: (surah: Int, ayah: Int)) -> (surah: Int, ayah: Int) {
        guard let surah = Quran.shared.surah(number: position.surah) else { return (1, 1) }

        if position.ayah < surah.ayahCount {
            return (position.surah, position.ayah + 1)
        }
        // Past the last surah, wrap back to the beginning.
        return position.surah < Quran.shared.surahs.count ? (position.surah + 1, 1) : (1, 1)
    }

    private func save() {
        DayRepository.setDailyReading(range, on: date, in: context)
        persistence.save()
        dismiss()
    }
}

// MARK: - Surah + ayah picker

private struct AyahPicker: View {

    @Binding var surah: Int
    @Binding var ayah: Int

    @Environment(AppSettings.self) private var settings

    private var ayahCount: Int {
        Quran.shared.surah(number: surah)?.ayahCount ?? 1
    }

    var body: some View {
        Picker("Surah", selection: $surah) {
            ForEach(Quran.shared.surahs) { entry in
                // Verbatim: the surah number and name are data, and the key
                // "%1$lld. %2$@" holds nothing a translator could act on.
                Text(verbatim: "\(entry.number). \(entry.name(arabic: settings.usesArabicNames))")
                    .tag(entry.number)
            }
        }
        .onChange(of: surah) { _, _ in
            // Surahs differ wildly in length; clamp so the ayah can't be
            // left pointing past the end of a shorter one.
            ayah = min(ayah, ayahCount)
        }

        Picker("Ayah", selection: $ayah) {
            ForEach(1...ayahCount, id: \.self) { number in
                Text(number, format: .number).tag(number)
            }
        }
    }
}
