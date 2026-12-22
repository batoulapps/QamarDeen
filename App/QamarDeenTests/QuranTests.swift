//
//  QuranTests.swift
//  QamarDeenTests
//
//  Ayah arithmetic. These replace the 2017 XCTest cases in
//  QamarDeen/QamarDeenTests/Model/ReadingTests.swift, which asserted against
//  a 0-based surah index and so encoded an off-by-one.
//

import Testing
@testable import QamarDeen

@Suite("Quran structure")
struct QuranStructureTests {

    @Test("The bundled tables describe 114 surahs and 6236 ayahs")
    func totals() {
        #expect(Quran.shared.surahs.count == 114)
        #expect(Quran.shared.totalAyahs == 6236)
    }

    @Test("Surahs are looked up by their 1-based number")
    func lookupIsOneBased() {
        #expect(Quran.shared.surah(number: 1)?.name == "Al-Fatiha")
        #expect(Quran.shared.surah(number: 1)?.ayahCount == 7)
        #expect(Quran.shared.surah(number: 2)?.ayahCount == 286)
        #expect(Quran.shared.surah(number: 114)?.ayahCount == 6)
    }

    @Test("Out-of-range surah numbers return nil rather than trapping")
    func lookupOutOfRange() {
        #expect(Quran.shared.surah(number: 0) == nil)
        #expect(Quran.shared.surah(number: 115) == nil)
        #expect(Quran.shared.surah(number: -1) == nil)
    }

    @Test("Every surah has an Arabic name")
    func arabicNamesArePresent() {
        for surah in Quran.shared.surahs {
            #expect(!surah.arabicName.isEmpty, "Surah \(surah.number) has no Arabic name")
        }
    }
}

@Suite("Ayah distance")
struct AyahDistanceTests {

    private let quran = Quran.shared

    @Test("A range inside one surah is a plain subtraction")
    func withinOneSurah() {
        #expect(quran.ayahDistance(fromSurah: 10, ayah: 5, toSurah: 10, ayah: 25) == 20)
    }

    @Test("A range spanning surahs adds the surahs in between")
    func acrossSurahs() {
        // Al-Fatiha 3 → Al-Baqara 8: 4 remaining in Al-Fatiha (ayahs 4-7),
        // plus 8 into Al-Baqara.
        #expect(quran.ayahDistance(fromSurah: 1, ayah: 3, toSurah: 2, ayah: 8) == 12)
    }

    @Test("A range spanning several surahs sums the whole ones between")
    func acrossManySurahs() {
        // Al-Fatiha 1 → Aal Imran 1: all 7 of Al-Fatiha, all 286 of Al-Baqara,
        // then 1 ayah in.
        let expected = 7 + 286
        #expect(quran.ayahDistance(fromSurah: 1, ayah: 1, toSurah: 3, ayah: 1) == expected)
    }

    @Test("Reading the whole Quran counts every ayah but the first")
    func wholeQuran() {
        // Position 1 to position 6236 is 6235 steps.
        #expect(quran.ayahDistance(fromSurah: 1, ayah: 1, toSurah: 114, ayah: 6) == 6235)
    }

    @Test("A backwards range counts as zero, matching BAPointCalculator")
    func backwardsRange() {
        #expect(quran.ayahDistance(fromSurah: 2, ayah: 1, toSurah: 1, ayah: 1) == 0)
        #expect(quran.ayahDistance(fromSurah: 10, ayah: 20, toSurah: 10, ayah: 5) == 0)
    }

    @Test("An out-of-range surah yields zero rather than a negative count")
    func invalidSurahs() {
        #expect(quran.ayahDistance(fromSurah: 0, ayah: 1, toSurah: 1, ayah: 5) == 0)
        #expect(quran.ayahDistance(fromSurah: 1, ayah: 1, toSurah: 200, ayah: 5) == 0)
    }

    @Test("An ayah past the end of a short surah never goes negative")
    func ayahBeyondSurahLength() {
        // The legacy calculator returned -37 for this; a negative reading would
        // subtract from the day's score.
        #expect(quran.ayahDistance(fromSurah: 1, ayah: 52, toSurah: 2, ayah: 8) >= 0)
    }
}

@Suite("Ayah range")
struct AyahRangeTests {

    @Test("A forward range is valid, a backwards one is not")
    func validity() {
        #expect(AyahRange(startSurah: 2, startAyah: 1, endSurah: 2, endAyah: 10).isValid)
        #expect(AyahRange(startSurah: 2, startAyah: 1, endSurah: 3, endAyah: 1).isValid)
        #expect(!AyahRange(startSurah: 3, startAyah: 1, endSurah: 2, endAyah: 1).isValid)
    }

    @Test("A single-surah range is described compactly")
    func description() {
        let range = AyahRange(startSurah: 1, startAyah: 1, endSurah: 1, endAyah: 7)
        #expect(range.describe(arabic: false).withoutBidiControls == "Al-Fatiha 1–7")
    }

    @Test("A cross-surah range names both ends")
    func crossSurahDescription() {
        let range = AyahRange(startSurah: 1, startAyah: 5, endSurah: 2, endAyah: 3)
        #expect(range.describe(arabic: false).contains("Al-Fatiha"))
        #expect(range.describe(arabic: false).contains("Al-Baqara"))
    }

    /// The isolation is not cosmetic: without it, a Latin surah name sitting in
    /// an Arabic paragraph is reordered into "7–1 Al-Fatiha". Pinned so it
    /// cannot be dropped as invisible clutter.
    @Test("Descriptions are bidi-isolated so RTL cannot reorder them")
    func descriptionsAreIsolated() {
        let range = AyahRange(startSurah: 1, startAyah: 1, endSurah: 1, endAyah: 7)
        let described = range.describe(arabic: false)

        #expect(described.hasPrefix("\u{2068}"), "should open with a first-strong isolate")
        #expect(described.hasSuffix("\u{2069}"), "should close with a pop-directional-isolate")
    }
}

private extension String {

    /// Drops the invisible directional controls, so a test can assert on what
    /// a reader actually sees.
    var withoutBidiControls: String {
        filter { !("\u{2066}"..."\u{2069}").contains($0) }
    }
}
