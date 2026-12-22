# QamarDeen — modern app

A Swift 6 / SwiftUI rewrite of the 2010 Objective-C app, targeting iOS 26 with
Liquid Glass, local reminders and iCloud sync.

The three trees in this repository:

| Path | What it is |
| --- | --- |
| `Legacy/` | The shipped Objective-C app (2010–2017). Reference only — nothing builds from it. |
| `QamarDeen/` | An abandoned 2017 Swift 3 rewrite: five empty view controllers and a Core Data skeleton. Superseded by this target. |
| `App/` | This project. |

## Requirements

Xcode 26 and an iOS 26 simulator runtime **matching the SDK**. If the installed
runtime is older than the SDK, `actool` fails the build with:

```
error: No simulator runtime version from ["23A343"] available to use with iphonesimulator SDK version 23F81a
```

Install the matching runtime with:

```bash
xcodebuild -downloadPlatform iOS
```

## Architecture

```
QamarDeen/
  QamarDeenApp.swift        App entry; bootstraps the store and reminders
  Model/
    QamarDeen.xcdatamodeld  CloudKit-compatible schema (codegen off)
    Entities.swift          Hand-written NSManagedObject subclasses
    DomainTypes.swift       PrayerKind/PrayerMethod/FastKind/CharityKind
    PersistenceController.swift  NSPersistentCloudKitContainer + sync state
    DayRepository.swift     All reads and writes; day keying; de-duplication
    LegacyStoreImporter.swift    One-way import of the 2010 SQLite store
  Services/
    Quran.swift             114 surahs, ayah arithmetic
    Points.swift            Scoring, ported from BAPointCalculator.m
    HijriCalendar.swift     Umm al-Qura conversion + user offset
    ReminderScheduler.swift UserNotifications
    AppSettings.swift       Preferences (legacy keys preserved)
    BiometricLock.swift     Face ID / passcode app lock
  Design/Theme.swift        Glass cards, headers, chips
  Features/                 One file per tab, plus the shared DayTimeline
```

### Data

Core Data behind `NSPersistentCloudKitContainer`. The schema keeps the legacy
entity and attribute names so the shape is recognisable, with three changes
CloudKit requires: every attribute has a default or is optional, every
relationship is optional and has an inverse, and there are no unique
constraints.

Because CloudKit cannot enforce uniqueness, two offline devices can each create
a row for the same day. `DayRepository` detects that on read and merges them,
keeping whichever row has more recorded activity.

Days are keyed by a `yyyyMMdd` integer rather than a midnight `Date`. The old
app shipped `BADSTFix` to repair rows that had drifted an hour across a daylight
saving boundary; an integer key cannot drift, so that class of bug is gone.

### Legacy import

On first launch `LegacyStoreImporter` looks for `Documents/QamarDeen.sqlite`,
opens it **read-only** through a model rebuilt in code, and copies the rows
across. It copies rather than migrating in place, so the old file survives
untouched as a backup and the new store never inherits the legacy version
hashes. Days the old app pre-created but the user never filled in are skipped.
Anything already in the new store wins.

### Scoring

`Points` is a direct port of `BAPointCalculator.m`. The values are user-visible
history, so `PointsParityTests` pins every one of them, and `RawValueTests`
pins the enum raw values that the on-disk rows encode.

One deliberate behaviour change: the legacy `ayahDifference` could return a
negative count when handed an ayah past the end of its surah, which would
subtract from a day's score. `Quran.ayahDistance` clamps at zero.

### Localization

English and Arabic, through a String Catalog (`Localizable.xcstrings`) plus
`InfoPlist.xcstrings` for the display name and Face ID prompt. Arabic carries all
six CLDR plural categories — zero, one, two, few, many, other — which is why
counted strings are single pluralised keys rather than ternaries in Swift; a
ternary can only express two forms.

Shipping `ar` is also what makes RTL work. Forcing `\.layoutDirection` at runtime
mirrors SwiftUI's own layout but not the UIKit views behind `Form` and `List`,
which hit-test against `semanticContentAttribute` — the screen renders correctly
and is completely untappable. Declaring the localization lets iOS resolve
direction at launch through the supported path, and hit-testing follows.

Two things that need care under an Arabic locale:

- `ar_SA` defaults to the `islamic-umalqura` calendar, so `Text(date, format:)`
  renders Hijri. `Date.civilLabel` pins the Gregorian calendar, otherwise the day
  header shows the same Hijri date twice.
- Catalog keys become Swift symbols. Keys that are pure format specifiers
  (`%lld`) have no derivable name, and keys differing only in case (`Points` vs
  `points`) collide. Both are build errors, not warnings.

### Widget

`QamarDeenWidget` shows the next prayer on the home and lock screens. Its
timeline reloads at each prayer rather than on a fixed interval — the times are
known in advance, so the entries name the exact moments the display would
otherwise go stale.

The app and the widget share settings through the app group
`group.com.batoulapps.QamarDeen`. `AppSettings` moved to that suite and copies
anything it finds in the standard domain on first run, so upgrading does not
silently reset the calculation method and saved location.

`AppSettings` and `PrayerTimesService` are `@MainActor` because they drive
SwiftUI, and a timeline provider is not on the main actor. `PrayerConfiguration`
is the same configuration as a `Sendable` value, readable off any actor, and both
paths run the same arithmetic — a test asserts they agree.

**The app group cannot work in an unsigned build.** Without the entitlement,
`UserDefaults(suiteName:)` still returns a store, but it is a plist inside the
app's own container rather than a shared one, so the widget reads nothing. This
is invisible until you look: the app behaves normally and the widget is simply
blank. Run from Xcode with a development team to exercise it.

### App Intents

Eight intents cover logging (prayer, fast, charity, reading) and asking (next
prayer, a specific prayer's time, today's progress, qibla), with Siri phrases in
`QamarDeenShortcuts`. They run in-process with `openAppWhenRun = false`, so
logging by voice does not drag the app to the foreground.

The persisted enums are `Int16`-backed and their raw values are frozen, while
`AppEnum` requires `Int` or `String`. The intent vocabulary is therefore a set of
thin string-backed parallel types rather than conformances on the originals. That
mapping is hand-written and fails silently when wrong, so it is pinned by tests.

Logging a prayer whose window has already passed says so in the reply rather than
quietly recording it as on time — this is what `PrayerTimesService.isPastWindow`
was built for.

### Qibla

`HeadingProvider` streams compass heading, kept separate from `LocationProvider`
because heading is continuous and has to stop the moment its screen disappears —
otherwise the magnetometer keeps running behind a view nobody is looking at.
`trueHeading` is used where available and magnetic heading is the fallback, which
is off by the local declination.

Where there is no magnetometer — every simulator, and some iPads — the dial does
not pretend. It sits static with north up and says so, because a compass that
looks confident and points the wrong way is worse than a bearing written as a
number. The same applies to poor accuracy: past about 20° the view says the
reading cannot be trusted rather than showing a steady arrow.

Bearings are checked against published values for six cities, plus a case due
north of the Kaaba that must point exactly south.

### Ramadan

Scoped to be useful year-round rather than dormant for eleven months. The fasting
header appears during Ramadan, on a day already logged as a fast, or on a day
people commonly fast anyway — Mondays, Thursdays and the white days — and
counts down to whichever comes next, the end of suhoor or iftar. Outside those it
stays away instead of parking a countdown nobody asked for at the top of the
screen.

During Ramadan it adds the day number and a progress ring, and marks the last ten
nights. The month's length is read from the calendar, never assumed: a Hijri
month is 29 or 30 days, and hard-coding 30 would show "day 30 of 30" on a day
that does not exist in a 29-day year.

Qiyam is shown as Taraweeh during Ramadan. It is the same record — the app has
always tracked one night prayer — but calling it Qiyam through Ramadan reads as
though the app does not know what month it is.

Suhoor reminders fire before fajr, and only on days a fast is likely. A 3am alarm
on a day nobody intended to fast is the quickest way to have notifications
switched off for good.

Ramadan cannot be reached by running the app on an arbitrary day, so its edges
are covered by tests: day one, the last day, the last ten nights, and the month
length across seven years.

### Apple Watch

A single watchOS app target (`WKApplication`, not the legacy app-plus-extension
pair), embedded in the iOS app's `Watch` folder. It shows the next prayer, the
day's timetable, and offers one-tap logging of the prayer whose window is
current — just "alone" or "in congregation", because scrolling six methods on a
wrist is worse than reaching for the phone.

**App groups do not span devices.** The group that lets the iOS widget read the
app's settings is shared storage within one phone; the watch is a separate
device and sees none of it. Everything it needs is sent over
`WatchConnectivity`, on two channels chosen for two jobs: settings by
`updateApplicationContext`, which keeps only the newest value, and logged
prayers by `transferUserInfo`, which queues and delivers in order even with the
phone unreachable — a prayer logged on the wrist in another room must not
evaporate.

The watch computes its own times rather than asking the phone for them. It needs
only a location and a method, both of which change rarely, and doing the
arithmetic locally means it keeps working out of range — exactly when someone is
looking at their wrist instead of their pocket.

Two things to know when working on `WCSession`:

- Its delegate callbacks arrive on a **background queue**, never the main
  thread. `MainActor.assumeIsolated` traps there; the hop has to be a real one.
- `activate()` is asynchronous. A send issued immediately after it is dropped
  while the session is still activating, so `sendConfiguration` holds the
  payload and flushes it once activation completes.

### Khatm and juz

A khatm — reading the Quran through — is tracked as "the furthest point reached
since a start date". Both of those are already known, so this needed no new
entity and no schema change. That was the point: the CloudKit schema is
additive-only once promoted, so a field added casually now can never be removed.

Progress is the furthest position reached, deliberately not the sum of everything
read. Someone re-reading a passage has not moved forward, and summing would let a
reader finish the Quran by reading Al-Fatiha six thousand times.

Juz boundaries are canonical and hard-coded. `Legacy/Juz.plist` looks like it
should hold them but does not: it is a list of how many surahs *begin* in each
juz, summing to 114, used by the old app only to group a surah picker into
sections. Juz divisions cut across surahs — the first ends part-way through
Al-Baqara — so no arrangement of surah counts can reconstruct them. The
boundaries are pinned by tests: monotonic, no duplicates, summing to exactly
6236 ayahs, and six known landmarks checked by hand.

### Insights

Per-prayer consistency, a calendar heatmap, and the prayer recorded least often.

The denominator throughout is **days you logged something**, not days in the
window. A tracker opened on four days out of thirty has not missed twenty-six
prayers — it has no record of them, which is a different claim, and one this app
has no business making about someone's worship. `rate` is `nil` rather than zero
when nothing has been logged, so the interface can say "unknown" instead of
implying failure.

The weakest prayer is only named once several days have been logged and one
prayer is genuinely behind the others; below that it is noise dressed as insight.
Shuruq and qiyam are excluded, being voluntary.

Debug builds can seed realistic history — `-SeedSampleData YES` — and open a
screen directly — `-OpenProgress YES`. The sample data is deliberately uneven,
because even data hides every bug worth finding: a heatmap of identical squares
proves nothing about its scale.

### Adhkar

A checklist of the morning and evening remembrances, each identified by the words
it is known by and how many times it is said. The right session opens by itself:
morning adhkar follow fajr and evening follow asr, and the app already knows when
those are.

**The app does not carry the text, and that is deliberate.** These are words from
the Quran and the sunnah. Reproducing them from an unverified source risks
putting a subtly wrong supplication in front of someone, which is worse than
offering none — so the screen says plainly that it is a checklist rather than a
source and leaves the words to a proper one. It is the same line drawn around
prayer times: this app records worship, it does not conduct it.

Your own adhkar can be added under either session. They are stored as
`CustomDhikr` definitions, with completions recorded in the same `Dhikr` rows via
a `customID`. One trap there: `rawKind` defaults to zero, which is also
`ayatAlKursi`, so a custom row looks exactly like that built-in one unless
matching goes through `builtIn` — clearing Ayat al-Kursi deleted a custom dhikr
until a test caught it.

Storage is a new `Dhikr` entity rather than a bitmask on `Day`. A bitmask would
have been simpler, but the merge policy is property-level last-writer-wins, so
two devices each completing different adhkar offline would have lost one set. A
to-many relationship merges the way the existing `Charity` rows already do.
Adding an entity is additive and therefore safe for a promoted CloudKit schema —
but it *is* a schema change, so it needs re-deploying to production.

### Settings sync

Preferences mirror through `NSUbiquitousKeyValueStore`, separately from the Core
Data sync that carries the history — a handful of small values where every device
wants the newest is what the key-value store is for.

The local store stays the source of truth for reading, so a device with no iCloud
account behaves normally. Some keys are deliberately excluded, and
`SettingsSync.localOnlyKeys` says why: the saved location most of all, since a
phone in Amman and an iPad in London must not fight over which city computes
prayer times.

### Reminders

`UILocalNotification` is gone from the SDK. `ReminderScheduler` rebuilds every
pending request from settings on each change — at most nine requests, so
diffing would cost more than it saves. Prayer reminders carry actions that log
"alone" or "in congregation" straight from the lock screen.

QamarDeen does not calculate prayer times. Reminders are user-set nudges to
record, not a call to prayer.

## Testing

Swift Testing. `xcodebuild test -scheme QamarDeen` once a matching simulator
runtime is installed.

- `QuranTests` — surah tables, ayah arithmetic, range validity
- `PointsTests` — parity with the 2010 calculator; frozen raw values
- `DayRepositoryTests` — day keying (including a DST transition), and every
  logging path against an in-memory store

## Known gaps

- The app icon is a generated placeholder, not the original Bandar Raffah
  artwork.
- `Legacy/Juz.plist` groups surahs by juz for a sectioned picker. The khatm
  feature uses canonical boundaries instead, since the plist does not contain
  them; the plist itself is still unused.
- CloudKit needs the schema pushed to production in the CloudKit Console before
  a release build will sync. The `Dhikr` entity added for adhkar makes this due
  again for anyone who had already promoted the earlier schema.
- **The widget has never been seen rendering.** It builds, embeds and installs,
  and its data path is covered by tests, but adding it to the home screen needs
  the widget gallery, and synthetic long-presses do not open SpringBoard's edit
  mode. Unsigned builds cannot share the app group either, so the first real
  check has to be a signed run from Xcode.
- Live Activities are not implemented yet; the widget is the static half of that
  feature.
- Watch complications are not built yet — the watch app itself is.
- Logging from the watch back to the phone is covered by payload tests but has
  not been exercised end to end; driving the watch UI needs simulator access
  that automation could not obtain.
- **App Shortcuts do not run in an unsigned build.** They appear correctly in the
  Shortcuts app, and the metadata and Siri phrase model are generated and
  installed, but invoking one returns "Unable to run App Shortcut" with no error
  logged and no crash. The app is launched in the background and suspended again.
  This has the same shape as the CloudKit and app-group limitations: the system
  declines to hand work to a binary with no signing identity. Needs a signed run
  to confirm.
