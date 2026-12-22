//
//  Juz.swift
//  QamarDeen
//
//  The thirty parts the Quran is divided into.
//

import Foundation

/// A juz, and where it begins.
///
/// The boundaries are canonical and hard-coded rather than derived. The old
/// app's `Legacy/Juz.plist` looks like it should hold them but does not: it is a
/// list of how many surahs *begin* in each juz, summing to 114, used only to
/// group a surah picker into sections. Juz divisions cut across surahs — the
/// first ends part-way through Al-Baqara — so nothing about surah counts can
/// reconstruct them.
struct Juz: Identifiable, Hashable, Sendable {

    /// 1...30.
    let number: Int
    /// Where this juz starts, 1-based.
    let startSurah: Int
    let startAyah: Int

    var id: Int { number }

    /// Absolute position of this juz's first ayah, 1-based.
    var startPosition: Int {
        Quran.shared.absolutePosition(surah: startSurah, ayah: startAyah) ?? 1
    }
}

extension Juz {

    /// The thirty juz in order.
    static let all: [Juz] = [
        Juz(number: 1,  startSurah: 1,  startAyah: 1),
        Juz(number: 2,  startSurah: 2,  startAyah: 142),
        Juz(number: 3,  startSurah: 2,  startAyah: 253),
        Juz(number: 4,  startSurah: 3,  startAyah: 93),
        Juz(number: 5,  startSurah: 4,  startAyah: 24),
        Juz(number: 6,  startSurah: 4,  startAyah: 148),
        Juz(number: 7,  startSurah: 5,  startAyah: 82),
        Juz(number: 8,  startSurah: 6,  startAyah: 111),
        Juz(number: 9,  startSurah: 7,  startAyah: 88),
        Juz(number: 10, startSurah: 8,  startAyah: 41),
        Juz(number: 11, startSurah: 9,  startAyah: 93),
        Juz(number: 12, startSurah: 11, startAyah: 6),
        Juz(number: 13, startSurah: 12, startAyah: 53),
        Juz(number: 14, startSurah: 15, startAyah: 1),
        Juz(number: 15, startSurah: 17, startAyah: 1),
        Juz(number: 16, startSurah: 18, startAyah: 75),
        Juz(number: 17, startSurah: 21, startAyah: 1),
        Juz(number: 18, startSurah: 23, startAyah: 1),
        Juz(number: 19, startSurah: 25, startAyah: 21),
        Juz(number: 20, startSurah: 27, startAyah: 56),
        Juz(number: 21, startSurah: 29, startAyah: 46),
        Juz(number: 22, startSurah: 33, startAyah: 31),
        Juz(number: 23, startSurah: 36, startAyah: 28),
        Juz(number: 24, startSurah: 39, startAyah: 32),
        Juz(number: 25, startSurah: 41, startAyah: 47),
        Juz(number: 26, startSurah: 46, startAyah: 1),
        Juz(number: 27, startSurah: 51, startAyah: 31),
        Juz(number: 28, startSurah: 58, startAyah: 1),
        Juz(number: 29, startSurah: 67, startAyah: 1),
        Juz(number: 30, startSurah: 78, startAyah: 1),
    ]

    /// Which juz an absolute ayah position falls in.
    static func containing(position: Int) -> Juz? {
        guard position >= 1, position <= Quran.shared.totalAyahs else { return nil }
        return all.last { $0.startPosition <= position }
    }

    /// Which juz a surah and ayah fall in.
    static func containing(surah: Int, ayah: Int) -> Juz? {
        guard let position = Quran.shared.absolutePosition(surah: surah, ayah: ayah) else { return nil }
        return containing(position: position)
    }

    /// The range this juz covers, as a reading.
    var range: AyahRange {
        let next = Juz.all.first { $0.number == number + 1 }

        let endPosition = next.map { $0.startPosition - 1 } ?? Quran.shared.totalAyahs
        guard let end = Quran.shared.location(at: endPosition) else {
            return AyahRange(
                startSurah: startSurah, startAyah: startAyah,
                endSurah: startSurah, endAyah: startAyah
            )
        }

        return AyahRange(
            startSurah: startSurah, startAyah: startAyah,
            endSurah: end.surah, endAyah: end.ayah
        )
    }

    /// How many ayahs this juz holds.
    var ayahCount: Int {
        let next = Juz.all.first { $0.number == number + 1 }
        let endPosition = next.map { $0.startPosition - 1 } ?? Quran.shared.totalAyahs
        return endPosition - startPosition + 1
    }
}
