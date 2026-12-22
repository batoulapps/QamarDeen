//
//  QiblaView.swift
//  QamarDeen
//
//  Which way to face.
//

import SwiftUI

struct QiblaView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PrayerTimesService.self) private var prayerTimes
    @Environment(\.dismiss) private var dismiss

    @State private var compass = HeadingProvider()

    var body: some View {
        NavigationStack {
            Group {
                if let bearing = prayerTimes.qiblaDirection {
                    configured(bearing: bearing)
                } else {
                    ContentUnavailableView {
                        Label("No location", systemImage: "location.slash")
                    } description: {
                        Text("Set up prayer times to work out the qibla from where you are.")
                    }
                }
            }
            .navigationTitle("Qibla")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { compass.start() }
        // Stopping matters: the magnetometer keeps running otherwise, behind a
        // screen that is no longer visible.
        .onDisappear { compass.stop() }
    }

    // MARK: - With a location

    @ViewBuilder
    private func configured(bearing: Double) -> some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)

            compassRose(bearing: bearing)

            VStack(spacing: 6) {
                Text("\(Int(bearing.rounded()))° from north")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())

                if let place = prayerTimes.place?.name {
                    Text(place)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            statusNote

            Spacer(minLength: 0)
        }
        .padding(24)
        .background {
            LinearGradient(
                colors: [ActivityKind.prayers.tint.opacity(0.25), .clear],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        }
    }

    /// The dial. When a live heading exists the whole rose counter-rotates so
    /// the arrow points at the qibla in the real world; without one it sits
    /// static with north up, which is a diagram rather than an instrument.
    private func compassRose(bearing: Double) -> some View {
        let heading = compass.heading
        let rotation = heading.map { bearing - $0 } ?? bearing

        return ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .glassEffect(.regular, in: .circle)

            // Cardinal marks, turning with the device so N stays true north.
            ForEach(0..<4) { index in
                let label = ["N", "E", "S", "W"][index]
                let angle = Double(index) * 90

                Text(label)
                    .font(.caption.weight(index == 0 ? .bold : .regular))
                    .foregroundStyle(index == 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    // Undo the placement rotation on the glyph itself, or each
                    // letter ends up lying on its side at its own position —
                    // and S is rotationally symmetric, so the bug hides there.
                    .rotationEffect(.degrees(-angle))
                    .offset(y: -108)
                    .rotationEffect(.degrees(angle))
            }
            .rotationEffect(.degrees(-(heading ?? 0)))

            ForEach(0..<72) { tick in
                Capsule()
                    .fill(.secondary.opacity(tick % 9 == 0 ? 0.5 : 0.2))
                    .frame(width: 1.5, height: tick % 9 == 0 ? 10 : 5)
                    .offset(y: -88)
                    .rotationEffect(.degrees(Double(tick) * 5))
            }
            .rotationEffect(.degrees(-(heading ?? 0)))

            // The qibla pointer.
            VStack(spacing: 2) {
                Image(systemName: "location.north.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.tint)
                Rectangle()
                    .fill(.tint.opacity(0.35))
                    .frame(width: 2, height: 56)
            }
            .offset(y: -46)
            .rotationEffect(.degrees(rotation))
            .animation(.snappy(duration: 0.2), value: rotation)

            Circle()
                .fill(.tint)
                .frame(width: 10, height: 10)
        }
        .frame(width: 240, height: 240)
        .accessibilityElement()
        .accessibilityLabel("Qibla direction")
        .accessibilityValue("\(Int(bearing.rounded())) degrees from north")
    }

    /// Says plainly what the dial is doing, because a compass that cannot
    /// actually sense direction must not be mistaken for one that can.
    @ViewBuilder
    private var statusNote: some View {
        switch compass.availability {
        case .noCompass:
            Label(
                "This device has no compass. The dial shows the bearing from north — line it up with a compass to face the qibla.",
                systemImage: "info.circle"
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

        case .denied:
            Label(
                "Location is off for QamarDeen, so the compass cannot correct for magnetic declination.",
                systemImage: "exclamationmark.triangle"
            )
            .font(.footnote)
            .foregroundStyle(.orange)
            .multilineTextAlignment(.center)

        case .available:
            if compass.heading == nil {
                Label("Finding north…", systemImage: "location.north.line")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if !compass.isReliable {
                Label(
                    "Compass accuracy is low. Move away from metal and electronics, or wave the device in a figure of eight.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.footnote)
                .foregroundStyle(.orange)
                .multilineTextAlignment(.center)
            }
        }
    }
}
