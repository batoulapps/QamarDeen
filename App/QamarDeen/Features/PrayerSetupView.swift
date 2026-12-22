//
//  PrayerSetupView.swift
//  QamarDeen
//
//  First-launch setup for prayer times.
//

import Adhan
import CoreLocation
import SwiftUI

/// Asks for the two things prayer times need: a place and a calculation method.
///
/// Deliberately skippable. QamarDeen began as a private tracker that touched no
/// location data, and it still works that way — someone who declines here loses
/// computed times and keeps everything else. That is why this is a sheet with a
/// visible "Not now" rather than a wall.
struct PrayerSetupView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes
    @Environment(\.dismiss) private var dismiss

    @State private var step: Step = .place
    @State private var location = LocationProvider()
    @State private var isLocating = false
    @State private var cityQuery = ""
    @State private var searchFailed = false
    @State private var chosenMethod: Adhan.CalculationMethod = MethodSuggestion.fromDeviceRegion
    @State private var suggestedFromCountry = false

    private enum Step {
        case place
        case method
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .place:    placeStep
                case .method:   methodStep
                }
            }
            .navigationTitle("Prayer times")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") {
                        // Remember the dismissal so the sheet does not reappear
                        // on every launch; Settings still offers it.
                        settings.hasDeclinedPrayerTimes = true
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled(isLocating)
    }

    // MARK: - Step one: where

    private var placeStep: some View {
        ScrollView {
            VStack(spacing: 24) {
                header(
                    symbol: "location.circle",
                    title: "Where are you praying?",
                    detail: "Prayer times depend on your position and the date. QamarDeen calculates them on your device — your location is never uploaded."
                )

                VStack(spacing: 12) {
                    Button {
                        Task { await useCurrentLocation() }
                    } label: {
                        HStack {
                            if isLocating {
                                SwiftUI.ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "location.fill")
                            }
                            Text("Use my location")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(isLocating)

                    if location.authorization == .denied {
                        Label(
                            "Location is turned off for QamarDeen in iOS Settings. Enter a city instead.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.leading)
                    }

                    LabeledContent {
                        EmptyView()
                    } label: {
                        Text("or")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }

                    HStack {
                        TextField("City", text: $cityQuery)
                            .textFieldStyle(.plain)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit { Task { await searchCity() } }

                        Button {
                            Task { await searchCity() }
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .buttonStyle(.plain)
                        .disabled(cityQuery.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .glassEffect(.regular, in: .rect(cornerRadius: Theme.controlRadius))

                    if searchFailed {
                        Text("No place found by that name.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding(24)
        }
    }

    // MARK: - Step two: which method

    private var methodStep: some View {
        Form {
            Section {
                if let name = prayerTimes.place?.name {
                    LabeledContent("Location", value: name)
                }
                Picker("Method", selection: $chosenMethod) {
                    ForEach(Adhan.CalculationMethod.selectable, id: \.self) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                .pickerStyle(.navigationLink)

                if let hint = chosenMethod.regionHint {
                    Text(hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Calculation method")
            } footer: {
                Text(suggestedFromCountry
                     ? "Suggested for your region. Mosques nearby may follow a different one — compare with your local timetable and change it here if it disagrees."
                     : "Compare with your local mosque's timetable and change this if it disagrees.")
            }

            Section {
                Picker("School", selection: madhabBinding) {
                    ForEach([Madhab.shafi, .hanafi], id: \.self) { madhab in
                        Text(madhab.displayName).tag(madhab)
                    }
                }
                Text(settings.madhab.asrDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Asr")
            }

            if let times = previewTimes {
                Section("Today") {
                    ForEach(times.ordered, id: \.kind) { entry in
                        LabeledContent {
                            Text(entry.time, style: .time).monospacedDigit()
                        } label: {
                            Label { Text(entry.kind.name) } icon: { Image(systemName: entry.kind.symbol) }
                        }
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { finish() }
            }
        }
    }

    /// Times for the chosen method, so the numbers are visible *before*
    /// committing — the fastest way for someone to recognise their own mosque's
    /// timetable is to see the times, not the method's name.
    private var previewTimes: PrayerTimesService.DayTimes? {
        prayerTimes.times(on: .now, settings: settings, method: chosenMethod)
    }

    private var madhabBinding: Binding<Madhab> {
        Binding(
            get: { settings.madhab },
            set: { settings.madhab = $0 }
        )
    }

    // MARK: - Actions

    private func useCurrentLocation() async {
        isLocating = true
        defer { isLocating = false }

        guard let place = await location.requestPlace() else { return }
        prayerTimes.setPlace(place, settings: settings)
        await suggestMethod(for: place)
        step = .method
    }

    private func searchCity() async {
        let query = cityQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }

        searchFailed = false
        isLocating = true
        defer { isLocating = false }

        guard let mark = try? await CLGeocoder().geocodeAddressString(query).first,
              let coordinate = mark.location?.coordinate
        else {
            searchFailed = true
            return
        }

        let place = PrayerTimesService.Place(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            name: mark.locality ?? mark.name ?? query
        )
        prayerTimes.setPlace(place, settings: settings)

        chosenMethod = MethodSuggestion.method(forCountryCode: mark.isoCountryCode)
        suggestedFromCountry = mark.isoCountryCode != nil
        step = .method
    }

    private func suggestMethod(for place: PrayerTimesService.Place) async {
        let code = await MethodSuggestion.countryCode(for: place)
        chosenMethod = MethodSuggestion.method(forCountryCode: code)
        suggestedFromCountry = code != nil
    }

    private func finish() {
        settings.calculationMethodKey = chosenMethod.storageKey
        settings.hasDeclinedPrayerTimes = false
        prayerTimes.refresh(settings: settings)
        WatchBridge.shared.sendConfiguration(settings)
        Task { await ReminderScheduler.shared.refresh(with: settings, prayerTimes: prayerTimes) }
        dismiss()
    }

    // MARK: - Pieces

    private func header(symbol: String, title: LocalizedStringResource, detail: LocalizedStringResource) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 42))
                .foregroundStyle(.tint)

            Text(title)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}
