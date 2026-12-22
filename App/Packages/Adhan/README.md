# Adhan (vendored)

A copy of [batoulapps/adhan-swift](https://github.com/batoulapps/adhan-swift),
the prayer-time library by the same authors as QamarDeen. MIT licensed; the
original copyright notice is preserved in `LICENSE`.

It is vendored rather than fetched so the project builds offline and so the
exact calculation code that produced a user's history stays pinned. Only
`Package.swift` differs from upstream — the platform floor is raised to match
the app, and the test target is dropped.

To update: replace `Sources/` from upstream and re-run the checks in
`QamarDeenTests/PrayerTimesTests.swift`, which pin known values.
