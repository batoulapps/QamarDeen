//
//  SampleData.swift
//  QamarDeen
//
//  Realistic data for looking at the interface. Debug builds only.
//

#if DEBUG
import CoreData
import Foundation

/// Fills the store with plausible activity so screens that only make sense with
/// history — the heatmap, consistency, pace — can actually be looked at.
///
/// Deliberately uneven, because even data would hide every bug worth finding: a
/// heatmap with identical squares proves nothing about its scale, and perfect
/// attendance would never show what a gap looks like. Fajr is recorded least
/// often here, which is both realistic and a way to check that the weakest
/// prayer is identified rather than assumed.
enum SampleData {

    static func populate(
        days: Int = 60,
        in context: NSManagedObjectContext,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let today = calendar.startOfDay(for: now)

        for offset in 0..<days {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }

            // Roughly one day in six with nothing at all, so gaps exist.
            // Offsets are compared against non-zero remainders throughout:
            // `offset % n == 0` is true for offset 0 at every n, which made
            // today hit every skip at once and look untouched.
            if offset % 6 == 3 { continue }

            for kind in PrayerKind.allCases where kind != .shuruq && kind != .qiyam {
                // Fajr slips most often; the rest are usually kept.
                let skip = switch kind {
                case .fajr:     offset % 3 == 1
                case .isha:     offset % 7 == 4
                default:        offset % 11 == 6
                }
                guard !skip else { continue }

                let method: PrayerMethod = switch (kind, offset % 4) {
                case (.fajr, 2):        .late
                case (_, 0), (_, 2):    .group
                case (_, 1):            .alone
                default:                .aloneWithVoluntary
                }
                DayRepository.setPrayer(method, kind: kind, on: date, in: context)
            }

            if offset % 5 == 2 {
                DayRepository.addCharity(offset % 10 == 2 ? .money : .smile, on: date, in: context)
            }
            if offset % 7 == 2 {
                DayRepository.setFast(.voluntary, on: date, in: context)
            }

            // A few adhkar, so the checklist and its summary have state to show.
            for (index, kind) in DhikrKind.all(in: .morning).enumerated()
            where (offset + index) % 3 != 1 {
                DayRepository.setDhikr(kind, session: .morning, done: true, on: date, in: context)
            }
            for (index, kind) in DhikrKind.all(in: .evening).enumerated()
            where (offset + index) % 4 == 0 {
                DayRepository.setDhikr(kind, session: .evening, done: true, on: date, in: context)
            }

            // A reading that advances a little each day, so khatm progress and
            // pace have something to work with.
            let position = max(1, (days - offset) * 90)
            if let start = Quran.shared.location(at: position),
               let end = Quran.shared.location(at: position + 80) {
                DayRepository.setDailyReading(
                    AyahRange(
                        startSurah: start.surah, startAyah: start.ayah,
                        endSurah: end.surah, endAyah: end.ayah
                    ),
                    on: date, in: context
                )
            }
        }
    }

    /// Removes everything, so the sample can be re-seeded cleanly.
    static func clear(in context: NSManagedObjectContext) {
        let request = Day.fetchRequest()
        for day in (try? context.fetch(request)) ?? [] {
            context.delete(day)
        }
    }
}
#endif
