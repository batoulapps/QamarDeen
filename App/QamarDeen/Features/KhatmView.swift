//
//  KhatmView.swift
//  QamarDeen
//
//  Reading the Quran through.
//

import CoreData
import SwiftUI

/// The banner above the Quran list: progress through a reading-through, or an
/// invitation to start one.
struct KhatmHeader: View {

    @Environment(AppSettings.self) private var settings
    @Environment(\.managedObjectContext) private var context

    @State private var showingGoal = false

    private var progress: KhatmProgress? {
        guard let start = settings.khatmStartDate else { return nil }
        return Khatm.progress(
            startDate: start,
            targetDate: settings.khatmTargetDate,
            in: context
        )
    }

    var body: some View {
        Button {
            showingGoal = true
        } label: {
            if let progress {
                tracking(progress)
            } else {
                invitation
            }
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Theme.cardRadius))
        .sheet(isPresented: $showingGoal) { KhatmGoalSheet() }
    }

    // MARK: - Tracking

    private func tracking(_ progress: KhatmProgress) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(.secondary.opacity(0.25), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: progress.fraction)
                    .stroke(
                        ActivityKind.quran.tint,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                if progress.isComplete {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(ActivityKind.quran.tint)
                } else if let juz = progress.currentJuz {
                    Text(juz.number, format: .number)
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                }
            }
            .frame(width: 42, height: 42)
            .animation(.snappy, value: progress.fraction)

            VStack(alignment: .leading, spacing: 2) {
                if progress.isComplete {
                    Text("Khatm complete")
                        .font(.subheadline.weight(.semibold))
                    Text("The whole Quran, start to finish")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Juz \(progress.currentJuz?.number ?? 1) of 30")
                        .font(.subheadline.weight(.medium))
                    Text(paceNote(progress))
                        .font(.caption)
                        .foregroundStyle(paceColour(progress))
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.forward")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func paceNote(_ progress: KhatmProgress) -> String {
        if progress.position == 0 {
            return String(localized: "Not started yet")
        }
        if let required = progress.requiredPace(), progress.targetDate != nil {
            return String(localized: "\(Int(required.rounded())) ayahs a day to finish on time")
        }
        if let finish = progress.projectedCompletion() {
            return String(localized: "At this pace, done \(finish.formatted(.dateTime.day().month()))")
        }
        return String(localized: "\(progress.remaining) ayahs remaining")
    }

    private func paceColour(_ progress: KhatmProgress) -> Color {
        guard let onTrack = progress.isOnTrack() else { return .secondary }
        return onTrack ? .secondary : .orange
    }

    // MARK: - Invitation

    private var invitation: some View {
        HStack(spacing: 12) {
            Image(systemName: "book.closed")
                .font(.title3)
                .foregroundStyle(ActivityKind.quran.tint)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text("Read the Quran through")
                    .font(.subheadline.weight(.medium))
                Text("Track a khatm and keep pace")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.forward")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Goal sheet

struct KhatmGoalSheet: View {

    @Environment(AppSettings.self) private var settings
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var useTarget = false
    @State private var target = Date(timeIntervalSinceNow: 30 * 86_400)

    private var progress: KhatmProgress? {
        guard let start = settings.khatmStartDate else { return nil }
        return Khatm.progress(startDate: start, targetDate: settings.khatmTargetDate, in: context)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let progress {
                    trackingSections(progress)
                } else {
                    Section {
                        Button("Start a khatm") { start() }
                    } footer: {
                        Text("Progress is worked out from the readings you record. Nothing extra to keep up to date.")
                    }
                }
            }
            .navigationTitle("Khatm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                useTarget = settings.khatmTargetDate != nil
                target = settings.khatmTargetDate ?? Date(timeIntervalSinceNow: 30 * 86_400)
            }
        }
    }

    @ViewBuilder
    private func trackingSections(_ progress: KhatmProgress) -> some View {
        Section("Progress") {
            LabeledContent("Juz", value: "\(progress.currentJuz?.number ?? 1) of 30")

            if let location = progress.location,
               let surah = Quran.shared.surah(number: location.surah) {
                LabeledContent(
                    "Reached",
                    value: "\(surah.name(arabic: settings.usesArabicNames)) \(location.ayah)"
                )
            }

            LabeledContent("Read", value: "\(progress.position) of \(progress.totalAyahs) ayahs")
            LabeledContent("Started", value: progress.startDate.formatted(.dateTime.day().month().year()))
        }

        Section {
            LabeledContent("So far", value: "\(Int(progress.averagePace().rounded())) ayahs a day")

            if let finish = progress.projectedCompletion() {
                LabeledContent("At this pace", value: finish.formatted(.dateTime.day().month().year()))
            }

            Toggle("Finish by a date", isOn: $useTarget)

            if useTarget {
                DatePicker("Finish by", selection: $target, displayedComponents: .date)

                if let required = progress.requiredPace() {
                    LabeledContent("Needed", value: "\(Int(required.rounded())) ayahs a day")
                        .foregroundStyle(progress.isOnTrack() == false ? .orange : .primary)
                }
            }
        } header: {
            Text("Pace")
        } footer: {
            Text("A juz a day finishes in a month — about \(Khatm.juzPerDay) ayahs.")
        }
        .onChange(of: useTarget) { _, on in
            settings.khatmTargetDate = on ? target : nil
        }
        .onChange(of: target) { _, new in
            if useTarget { settings.khatmTargetDate = new }
        }

        Section {
            Button("Start over", role: .destructive) { start() }
            Button("Stop tracking", role: .destructive) {
                settings.khatmStartDate = nil
                settings.khatmTargetDate = nil
                dismiss()
            }
        } footer: {
            Text("Starting over keeps your recorded readings; it only moves the point progress is counted from.")
        }
    }

    private func start() {
        settings.khatmStartDate = Calendar.current.startOfDay(for: .now)
        settings.khatmTargetDate = useTarget ? target : nil
    }
}
