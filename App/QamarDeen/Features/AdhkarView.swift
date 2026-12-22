//
//  AdhkarView.swift
//  QamarDeen
//
//  Morning and evening remembrances.
//

import CoreData
import SwiftUI

struct AdhkarView: View {

    @Environment(\.managedObjectContext) private var context
    @Environment(PersistenceController.self) private var persistence
    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes
    @Environment(\.dismiss) private var dismiss

    /// Which session opens first. Defaults to whichever the time of day
    /// suggests, so the common case takes no navigation at all.
    @State private var session: DhikrSession = .morning
    @State private var initialised = false

    /// The day the list is showing. Held in state rather than read from the
    /// clock each time so it can be refreshed deliberately when the app comes
    /// forward — otherwise a session left open overnight keeps writing to
    /// yesterday.
    @State private var day = Calendar.current.startOfDay(for: .now)

    @Environment(\.scenePhase) private var scenePhase

    /// Today's completions, fetched rather than computed.
    ///
    /// This was a plain computed property doing a fetch, which meant nothing
    /// told SwiftUI to re-render when a tap saved: the row was recorded but the
    /// checkmark never moved, so the whole screen looked unresponsive. A fetch
    /// request observes the context and redraws.
    @FetchRequest private var todaysAdhkar: FetchedResults<Dhikr>

    /// User-defined adhkar, shown after the standard set.
    @FetchRequest(
        sortDescriptors: [SortDescriptor(\CustomDhikr.createdAt, order: .forward)]
    ) private var customAdhkar: FetchedResults<CustomDhikr>

    @State private var addingCustom = false

    init() {
        _todaysAdhkar = FetchRequest(fetchRequest: Self.request(for: .now))
    }

    private static func request(for date: Date) -> NSFetchRequest<Dhikr> {
        let request = Dhikr.fetchRequest()
        request.predicate = NSPredicate(format: "day.dayKey == %lld", DayKey.make(for: date))
        request.sortDescriptors = [NSSortDescriptor(key: "rawKind", ascending: true)]
        return request
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Session", selection: $session) {
                        ForEach(DhikrSession.allCases) { option in
                            Text(option.name).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(DhikrKind.all(in: session)) { kind in
                        row(kind)
                    }
                } header: {
                    Text(windowNote)
                } footer: {
                    Text("A checklist, not a source. QamarDeen records what you have said; keep your own copy of the adhkar for the words themselves.")
                }

                Section {
                    ForEach(customForSession) { custom in
                        customRow(custom)
                    }
                    .onDelete(perform: deleteCustom)

                    Button {
                        addingCustom = true
                    } label: {
                        Label("Add your own", systemImage: "plus")
                            .font(.subheadline)
                    }
                } header: {
                    Text("Your own")
                } footer: {
                    if customForSession.isEmpty {
                        Text("Add anything else you keep to in the \(String(localized: session.name).lowercased()).")
                    }
                }
            }
            .navigationTitle("Adhkar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $addingCustom) {
                AddCustomDhikrSheet(session: session)
            }
            .task {
                guard !initialised else { return }
                initialised = true
                session = suggestedSession
            }
            .onChange(of: scenePhase) { _, phase in
                // Coming back to a screen left open overnight should show the
                // new day, not keep ticking boxes on the old one.
                guard phase == .active else { return }
                let current = Calendar.current.startOfDay(for: .now)
                guard current != day else { return }
                day = current
                todaysAdhkar.nsPredicate = NSPredicate(
                    format: "day.dayKey == %lld", DayKey.make(for: current)
                )
                session = suggestedSession
            }
        }
    }

    // MARK: - Rows

    private func row(_ kind: DhikrKind) -> some View {
        let done = completed.contains(kind)

        return Button {
            DayRepository.setDhikr(kind, session: session, done: !done, on: day, in: context)
            persistence.save()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.name)
                        .font(.subheadline)
                        .foregroundStyle(.primary)

                    Text(kind.repetitions == 1
                         ? String(localized: "Once")
                         : String(localized: "\(kind.repetitions) times"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(done ? [.isButton, .isSelected] : .isButton)
    }

    private var customForSession: [CustomDhikr] {
        customAdhkar.filter { $0.session == session }
    }

    private func customRow(_ custom: CustomDhikr) -> some View {
        let done = todaysAdhkar.contains {
            $0.customID != nil && $0.customID == custom.uuid && $0.session == session
        }

        return Button {
            guard let id = custom.uuid else { return }
            DayRepository.setCustomDhikr(id, session: session, done: !done, on: day, in: context)
            persistence.save()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 2) {
                    Text(custom.displayTitle)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Text(custom.repetitions == 1
                         ? String(localized: "Once")
                         : String(localized: "\(Int(custom.repetitions)) times"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(done ? [.isButton, .isSelected] : .isButton)
    }

    private func deleteCustom(at offsets: IndexSet) {
        for index in offsets {
            DayRepository.removeCustomDhikr(customForSession[index], in: context)
        }
        persistence.save()
    }

    private var completed: Set<DhikrKind> {
        Set(todaysAdhkar.filter { $0.session == session }.compactMap(\.builtIn))
    }

    // MARK: - Timing

    /// Morning adhkar are said after fajr, evening after asr. With prayer times
    /// set up the app knows when those are, so the right list opens without
    /// being asked; otherwise it falls back to the clock.
    private var suggestedSession: DhikrSession {
        if settings.hasPrayerTimes, let today = prayerTimes.today {
            return .now >= today.asr ? .evening : .morning
        }
        return Calendar.current.component(.hour, from: .now) >= 15 ? .evening : .morning
    }

    private var windowNote: LocalizedStringResource {
        switch session {
        case .morning:  "Said after Fajr"
        case .evening:  "Said after Asr"
        }
    }
}

// MARK: - Summary row

/// A compact progress line for the day, shown on the Charity tab alongside the
/// other things that are counted rather than measured.
struct AdhkarSummary: View {

    @State private var showingAdhkar = false

    /// Fetched for the same reason the list is: a value passed in from a
    /// one-shot lookup never updates when a dhikr is ticked.
    @FetchRequest private var todaysAdhkar: FetchedResults<Dhikr>

    init() {
        let request = Dhikr.fetchRequest()
        request.predicate = NSPredicate(format: "day.dayKey == %lld", DayKey.make(for: .now))
        request.sortDescriptors = [NSSortDescriptor(key: "rawKind", ascending: true)]
        _todaysAdhkar = FetchRequest(fetchRequest: request, animation: .default)
    }

    private func done(_ session: DhikrSession) -> Int {
        todaysAdhkar.filter { $0.session == session }.count
    }

    var body: some View {
        Button {
            showingAdhkar = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "text.book.closed")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Adhkar")
                        .font(.subheadline.weight(.medium))

                    HStack(spacing: 10) {
                        ForEach(DhikrSession.allCases) { session in
                            Label(
                                "\(done(session))/\(DhikrKind.all(in: session).count)",
                                systemImage: session.symbol
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        }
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
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Theme.cardRadius))
        .sheet(isPresented: $showingAdhkar) { AdhkarView() }
    }
}

// MARK: - Adding

private struct AddCustomDhikrSheet: View {

    let session: DhikrSession

    @Environment(\.managedObjectContext) private var context
    @Environment(PersistenceController.self) private var persistence
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var repetitions = 1
    @State private var chosenSession: DhikrSession

    init(session: DhikrSession) {
        self.session = session
        _chosenSession = State(initialValue: session)
    }

    private var trimmed: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $title)
                        .autocorrectionDisabled()

                    Picker("Times", selection: $repetitions) {
                        ForEach([1, 3, 7, 10, 33, 34, 100], id: \.self) { count in
                            Text(count, format: .number).tag(count)
                        }
                    }

                    Picker("When", selection: $chosenSession) {
                        ForEach(DhikrSession.allCases) { option in
                            Text(option.name).tag(option)
                        }
                    }
                } footer: {
                    Text("Whatever you call it is what the checklist will show. QamarDeen stores the name and the count, not the words.")
                }
            }
            .navigationTitle("Add a dhikr")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        DayRepository.addCustomDhikr(
                            title: trimmed,
                            repetitions: repetitions,
                            session: chosenSession,
                            in: context
                        )
                        persistence.save()
                        dismiss()
                    }
                    .disabled(trimmed.isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
