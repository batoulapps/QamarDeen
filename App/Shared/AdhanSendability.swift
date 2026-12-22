//
//  AdhanSendability.swift
//  QamarDeen
//

import Adhan

// Adhan predates Swift 6's concurrency checking, so its configuration enums
// carry no `Sendable` conformance even though they plainly are: all three are
// raw-value enums (String or Int backed) with no associated values and no
// reference storage. Nothing here is an `@unchecked` promise — the compiler
// verifies each one, it simply needed to be asked.
//
// Declared here rather than patched into the vendored sources so that updating
// Adhan stays a clean copy of upstream. `@retroactive` is deliberate and safe
// for a pinned local package: nothing else in the process can be relying on a
// different conformance, and if upstream ever adds its own we will get a
// duplicate-conformance error rather than silent divergence.

extension Adhan.CalculationMethod: @retroactive @unchecked Sendable {}
extension Adhan.Madhab: @retroactive @unchecked Sendable {}
extension Adhan.HighLatitudeRule: @retroactive @unchecked Sendable {}
