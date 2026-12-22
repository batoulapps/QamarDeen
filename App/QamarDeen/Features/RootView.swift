//
//  RootView.swift
//  QamarDeen
//
//  The tab bar. On iOS 26 this is a floating Liquid Glass bar that minimises
//  as the day lists scroll, so the content reads edge to edge.
//

import CoreData
import SwiftUI

struct RootView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(PersistenceController.self) private var persistence

    @State private var reminders = ReminderScheduler.shared
    /// Scene storage rather than plain state: switching to Arabic changes the
    /// root view's identity to force a clean rebuild, which would otherwise
    /// reset the selection and bounce the user back to the first tab.
    @SceneStorage("selectedTab") private var selection: TabIdentifier = .prayers
    @State private var isUnlocked = false

    enum TabIdentifier: String, Hashable {
        case prayers, quran, fasting, charity, settings
    }

    var body: some View {
        Group {
            if settings.requiresAuthentication && !isUnlocked {
                LockScreen(isUnlocked: $isUnlocked)
            } else {
                tabs
            }
        }
        .environment(reminders)
        .task {
            await reminders.refreshAuthorization()

            #if DEBUG
            // `-InitialTab charity` reaches a screen behind a tab from
            // `simctl launch`. Applied after scene restoration, which would
            // otherwise put the last-used tab back.
            switch UserDefaults.standard.string(forKey: "InitialTab") {
            case "quran":       selection = .quran
            case "fasting":     selection = .fasting
            case "charity":     selection = .charity
            case "settings":    selection = .settings
            default:            break
            }
            #endif
        }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            Tab("Prayers", systemImage: ActivityKind.prayers.symbol, value: TabIdentifier.prayers) {
                PrayersView()
            }
            Tab("Quran", systemImage: ActivityKind.quran.symbol, value: TabIdentifier.quran) {
                QuranView()
            }
            Tab("Fasting", systemImage: ActivityKind.fasting.symbol, value: TabIdentifier.fasting) {
                FastingView()
            }
            Tab("Charity", systemImage: ActivityKind.charity.symbol, value: TabIdentifier.charity) {
                CharityView()
            }
            Tab("Settings", systemImage: "gearshape", value: TabIdentifier.settings) {
                SettingsView()
            }
        }
        // The bar shrinks out of the way while reading back through history,
        // then returns on the first upward scroll.
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            TodaySummary()
        }
    }
}

// MARK: - Bottom accessory

/// A one-line summary of today that rides above the tab bar, so the current
/// day's score stays visible no matter how far back the list is scrolled.
private struct TodaySummary: View {

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    @FetchRequest private var today: FetchedResults<Day>

    init() {
        let request = Day.fetchRequest()
        request.predicate = NSPredicate(format: "dayKey == %lld", DayRepository.key(for: .now))
        request.fetchLimit = 1
        // Required even for a single-row fetch: `@FetchRequest` is backed by an
        // NSFetchedResultsController, which traps without a sort order.
        request.sortDescriptors = [NSSortDescriptor(key: "dayKey", ascending: false)]
        _today = FetchRequest(fetchRequest: request, animation: .default)
    }

    private var points: Int { today.first?.totalPoints ?? 0 }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .foregroundStyle(.tint)

            if placement == .expanded {
                Text("Today")
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 0)
            }

            // One pluralised key rather than a number beside a bare "points":
            // Arabic inflects the noun by count, so the two cannot be separate
            // views. (They also collided with the "Points" label at symbol
            // generation, differing only in case.)
            Group {
                if placement == .expanded {
                    Text("\(points) points")
                } else {
                    Text(points, format: .number)
                }
            }
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .contentTransition(.numericText())
            .animation(.snappy, value: points)
        }
        .padding(.horizontal, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Today: \(points) points")
    }
}

// MARK: - Lock screen

/// Replaces the legacy four-digit passcode (`ProtectionEnabled` /
/// `ProtectionCode` in Settings.plist, which stored the code in plain text)
/// with Face ID, Touch ID or the device passcode.
private struct LockScreen: View {

    @Binding var isUnlocked: Bool
    @State private var failed = false

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.fill")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, value: failed)

            Text("QamarDeen is locked")
                .font(.headline)

            Button("Unlock") {
                Task { await authenticate() }
            }
            .buttonStyle(.glassProminent)

            if failed {
                Text("Authentication failed")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(
                colors: [Color.accentColor.opacity(0.25), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .task { await authenticate() }
    }

    private func authenticate() async {
        let succeeded = await BiometricLock.authenticate(
            reason: String(localized: "Unlock your activity history")
        )
        withAnimation(.snappy) {
            isUnlocked = succeeded
            failed = !succeeded
        }
    }
}
