//
//  BidiText.swift
//  QamarDeen
//

import Foundation

extension String {

    /// Wraps the string in Unicode isolate marks so its direction is resolved
    /// on its own, independent of the paragraph around it.
    ///
    /// Without this, a Latin label like `Al-Fatiha 1–7` placed in a
    /// right-to-left context is reordered by the bidi algorithm into something
    /// like `7–1 Al-Fatiha`: each run is still individually correct, but the
    /// runs are laid out right-to-left, which reads as scrambled. `FSI` (first
    /// strong isolate) makes the direction follow the string's own first
    /// strong character, so Latin text stays left-to-right and Arabic text
    /// stays right-to-left — with no need to know which we have.
    var bidiIsolated: String {
        "\u{2068}\(self)\u{2069}"
    }
}
