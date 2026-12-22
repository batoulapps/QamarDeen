//
//  Quran.swift
//  QamarDeen
//
//  Surah metadata and ayah arithmetic.
//

import Foundation

/// The Quran's structure: 114 surahs, 6236 ayahs.
///
/// Names come from two bundled property lists, mirroring the legacy app's
/// `Surahs.plist` / `ArabicSurahs.plist` pair. Both are loaded so the in-app
/// Arabic toggle can switch without a relaunch.
final class Quran: Sendable {

    static let shared = Quran()

    struct Surah: Identifiable, Hashable, Sendable {
        /// 1-based, as stored on disk and shown to the reader.
        let number: Int
        let ayahCount: Int
        let name: String
        let arabicName: String

        var id: Int { number }

        func name(arabic: Bool) -> String { arabic ? arabicName : name }
    }

    let surahs: [Surah]

    /// Running total of ayahs *before* each surah, indexed by `number - 1`.
    /// Turns the legacy O(n) summing loop into a subtraction.
    private let ayahsBefore: [Int]

    init(bundle: Bundle = .main) {
        let english = Self.load("Surahs", from: bundle)
        let arabic = Self.load("ArabicSurahs", from: bundle)

        surahs = english.indices.map { index in
            Surah(
                number: index + 1,
                ayahCount: english[index].ayahs,
                name: english[index].name,
                arabicName: index < arabic.count ? arabic[index].name : english[index].name
            )
        }

        var running = 0
        var prefix: [Int] = []
        prefix.reserveCapacity(surahs.count)
        for surah in surahs {
            prefix.append(running)
            running += surah.ayahCount
        }
        ayahsBefore = prefix
    }

    var totalAyahs: Int { (ayahsBefore.last ?? 0) + (surahs.last?.ayahCount ?? 0) }

    /// Look up by 1-based surah number.
    func surah(number: Int) -> Surah? {
        guard number >= 1, number <= surahs.count else { return nil }
        return surahs[number - 1]
    }

    /// Absolute position of an ayah within the whole Quran, 1-based.
    /// Returns `nil` for a surah number outside 1...114.
    func absolutePosition(surah: Int, ayah: Int) -> Int? {
        guard surah >= 1, surah <= surahs.count else { return nil }
        return ayahsBefore[surah - 1] + ayah
    }

    /// The surah and ayah at an absolute position — the inverse of
    /// `absolutePosition`. Used to turn a juz boundary or a progress figure
    /// back into something a reader recognises.
    func location(at position: Int) -> (surah: Int, ayah: Int)? {
        guard position >= 1, position <= totalAyahs else { return nil }

        // `ayahsBefore` is ascending, so the surah is the last one whose
        // running total is below this position.
        var low = 0
        var high = surahs.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if ayahsBefore[mid] < position { low = mid } else { high = mid - 1 }
        }
        return (low + 1, position - ayahsBefore[low])
    }

    /// Number of ayahs between two positions.
    ///
    /// Matches `+ayahDifferenceBetweenAyah:ofSurah:andAyah:ofSurah:` from the
    /// Objective-C app: a backwards range counts as zero, and the result is
    /// `(endAyah - startAyah)` plus every ayah in the surahs in between.
    ///
    /// The legacy version could return a negative number when handed an ayah
    /// beyond its surah's length; this clamps at zero instead, because a
    /// negative reading would subtract from the day's score.
    func ayahDistance(fromSurah: Int, ayah startAyah: Int, toSurah: Int, ayah endAyah: Int) -> Int {
        guard toSurah >= fromSurah,
              let start = absolutePosition(surah: fromSurah, ayah: startAyah),
              let end = absolutePosition(surah: toSurah, ayah: endAyah)
        else { return 0 }

        return max(0, end - start)
    }

    // MARK: - Loading

    private struct Entry {
        let ayahs: Int
        let name: String
    }

    private static func load(_ resource: String, from bundle: Bundle) -> [Entry] {
        guard let url = bundle.url(forResource: resource, withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let raw = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]]
        else {
            assertionFailure("Missing or malformed \(resource).plist")
            return []
        }

        return raw.map {
            Entry(ayahs: $0["Ayahs"] as? Int ?? 0, name: $0["Name"] as? String ?? "")
        }
    }
}

// MARK: - Reading range

/// A start/end pair the Quran tab edits before it is committed to a `Reading`.
struct AyahRange: Equatable, Sendable {
    var startSurah: Int
    var startAyah: Int
    var endSurah: Int
    var endAyah: Int

    static let empty = AyahRange(startSurah: 1, startAyah: 1, endSurah: 1, endAyah: 1)

    var ayahCount: Int {
        Quran.shared.ayahDistance(
            fromSurah: startSurah, ayah: startAyah,
            toSurah: endSurah, ayah: endAyah
        )
    }

    var isValid: Bool {
        guard let start = Quran.shared.absolutePosition(surah: startSurah, ayah: startAyah),
              let end = Quran.shared.absolutePosition(surah: endSurah, ayah: endAyah)
        else { return false }
        return end >= start
    }

    func describe(arabic: Bool) -> String {
        let quran = Quran.shared
        let from = quran.surah(number: startSurah)?.name(arabic: arabic) ?? "—"
        let to = quran.surah(number: endSurah)?.name(arabic: arabic) ?? "—"

        // Isolated, because these mix a name with numbers and punctuation and
        // must not be reordered by the surrounding paragraph direction.
        if startSurah == endSurah {
            return "\(from) \(startAyah)–\(endAyah)".bidiIsolated
        }
        return "\(from) \(startAyah) → \(to) \(endAyah)".bidiIsolated
    }
}
