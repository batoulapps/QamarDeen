//
//  Theme.swift
//  QamarDeen
//
//  Shared visual language. Liquid Glass supplies the material; this file only
//  decides where it goes and how content sits on top of it.
//

import SwiftUI

enum Theme {

    /// Corner radius for the day cards. Concentric with the glass capsules
    /// that float above them.
    static let cardRadius: CGFloat = 22
    static let controlRadius: CGFloat = 16

    static let cardSpacing: CGFloat = 10

    /// Horizontal breathing room inside a day card. `ChipRow` cancels it out so
    /// scrolling content can reach the card's edge.
    static let cardInset: CGFloat = 16

    /// Today's card is tinted so it's findable while scrolling a long history.
    static let todayTint = Color.accentColor
}

// MARK: - Card

/// A day's row: a glass panel that content sits inside.
///
/// Uses `.glassEffect` rather than a solid fill so the scrolling list reads as
/// one continuous surface, with the wallpaper and neighbouring cards showing
/// through at the edges.
struct DayCard<Content: View>: View {

    var isToday: Bool = false
    var isEmpty: Bool = false
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, Theme.cardInset)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Clip before the glass is drawn so a horizontally scrolling row
            // disappears under the card's rounded corner instead of running
            // out past its edge.
            .clipShape(.rect(cornerRadius: Theme.cardRadius))
            .glassEffect(
                isToday ? .regular.tint(Theme.todayTint.opacity(0.28)) : .regular,
                in: .rect(cornerRadius: Theme.cardRadius)
            )
            .opacity(isEmpty && !isToday ? 0.72 : 1)
    }
}

// MARK: - Chip row

/// A horizontally scrolling row of chips inside a `DayCard`.
///
/// The row deliberately spans the card's full width rather than sitting inside
/// its padding: chips then scroll all the way to the rounded edge and are
/// clipped by it. `contentMargins` keeps them lined up with the rest of the
/// card's content when the row is at rest.
struct ChipRow<Content: View>: View {

    var spacing: CGFloat = 6
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: spacing) {
                content
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .padding(.horizontal, -Theme.cardInset)
        .contentMargins(.horizontal, Theme.cardInset, for: .scrollContent)
    }
}

// MARK: - Day header

/// Gregorian weekday and date on one side, Hijri on the other.
struct DayHeader: View {

    let date: Date
    var isToday: Bool = false

    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(date, format: .dateTime.weekday(.wide))
                    .font(.headline)
                    .foregroundStyle(isToday ? AnyShapeStyle(Theme.todayTint) : AnyShapeStyle(.primary))

                Text(date.civilLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(HijriCalendar.formatted(date, offset: settings.hijriOffset, arabic: settings.usesArabicNames))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        let civil = date.civilLabel
        let hijri = HijriCalendar.formatted(date, offset: settings.hijriOffset, arabic: settings.usesArabicNames)
        return isToday
            ? String(localized: "Today, \(civil), \(hijri)")
            : "\(civil), \(hijri)"
    }
}

extension Date {

    /// The civil (Gregorian) date, whatever calendar the locale prefers.
    ///
    /// `Text(date, format: .dateTime…)` formats in the *locale's* calendar, and
    /// Arabic locales such as `ar_SA` default to `islamic-umalqura`. That turned
    /// this line into a second Hijri date sitting next to the real one, and lost
    /// the Gregorian date entirely for Arabic users. Pinning the calendar keeps
    /// the two halves of the header showing two different things.
    var civilLabel: String {
        var style = Date.FormatStyle(date: .abbreviated)
        style.calendar = Calendar(identifier: .gregorian)
        style.timeZone = .current
        return formatted(style).bidiIsolated
    }
}

// MARK: - Score pill

/// The day's point total, shown as a small glass capsule.
struct ScorePill: View {

    let points: Int
    var tint: Color = .accentColor

    var body: some View {
        Text(points, format: .number)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .contentTransition(.numericText())
            .animation(.snappy, value: points)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassEffect(.regular.tint(tint.opacity(points > 0 ? 0.35 : 0.1)), in: .capsule)
            .accessibilityLabel("\(points) points")
    }
}

// MARK: - Empty state

struct EmptyHint: View {

    let symbol: String
    let title: LocalizedStringResource
    let message: LocalizedStringResource

    var body: some View {
        ContentUnavailableView {
            Label { Text(title) } icon: { Image(systemName: symbol) }
        } description: {
            Text(message)
        }
    }
}

// MARK: - Selection chip

/// A tappable option in the log sheets — a glass capsule that fills with its
/// tint once chosen.
struct OptionChip: View {

    let title: LocalizedStringResource
    let symbol: String
    let tint: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label { Text(title) } icon: { Image(systemName: symbol) }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .glassEffect(
            isSelected ? .regular.tint(tint.opacity(0.55)).interactive() : .regular.interactive(),
            in: .capsule
        )
        .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
