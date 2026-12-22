//
//  LegacyStoreImporter.swift
//  QamarDeen
//
//  One-way import of the 2010 Objective-C app's database.
//

import CoreData
import Foundation
import OSLog

/// Reads `Documents/QamarDeen.sqlite` — written by every version of the app
/// since 2010 — and copies it into the current CloudKit-backed store.
///
/// This deliberately *copies* rather than migrating in place. The old file is
/// left untouched as a backup, and the new store never inherits the legacy
/// store's model version hashes, which keeps CloudKit's schema expectations
/// clean. The trade-off is that the import has to walk every row; on a
/// fifteen-year database that is a few thousand objects, which is fine once.
struct LegacyStoreImporter {

    struct Summary: Sendable {
        var dayCount = 0
        var prayerCount = 0
        var readingCount = 0
        var charityCount = 0
        var fastCount = 0
    }

    enum ImportError: Error {
        case unreadableStore(underlying: any Error)
    }

    let container: NSPersistentContainer

    private static let completionFlag = "LegacyStoreImportCompleted"
    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "legacy-import")

    /// Where the Objective-C app kept its store.
    static var legacyStoreURL: URL? {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("QamarDeen.sqlite")
    }

    /// Runs the import if there is a legacy store and it hasn't been imported
    /// yet. Returns `nil` when there was nothing to do.
    func runIfNeeded() async throws -> Summary? {
        guard !UserDefaults.standard.bool(forKey: Self.completionFlag) else { return nil }
        guard let url = Self.legacyStoreURL,
              FileManager.default.fileExists(atPath: url.path)
        else {
            // Nothing to import — a fresh install. Mark it done so we never
            // pay for this check again.
            UserDefaults.standard.set(true, forKey: Self.completionFlag)
            return nil
        }

        logger.info("Found legacy store, importing")

        let snapshot: [LegacyDay]
        do {
            snapshot = try Self.readLegacyStore(at: url)
        } catch {
            throw ImportError.unreadableStore(underlying: error)
        }

        let summary = try await write(snapshot)
        UserDefaults.standard.set(true, forKey: Self.completionFlag)
        logger.info("Imported \(summary.dayCount) days from legacy store")
        return summary
    }

    // MARK: - Reading

    /// Plain-value mirror of a legacy `Day` and its children, so nothing
    /// managed crosses between the two stacks.
    struct LegacyDay: Sendable {
        var gregorianDate: Date
        var hijriDate: Date?
        var isModifiedHijriDate: Bool
        var fastType: Int16?
        var prayers: [(type: Int16, method: Int16)] = []
        var charities: [Int16] = []
        var readings: [(startSurah: Int16, startAyah: Int16, endSurah: Int16, endAyah: Int16, isExceptional: Bool)] = []
    }

    private static func readLegacyStore(at url: URL) throws -> [LegacyDay] {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: legacyModel)

        // Read-only, and never migrated: we must not touch the user's backup.
        _ = try coordinator.addPersistentStore(
            type: .sqlite,
            at: url,
            options: [
                NSReadOnlyPersistentStoreOption: true,
                NSMigratePersistentStoresAutomaticallyOption: false,
                NSInferMappingModelAutomaticallyOption: false,
            ]
        )

        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator

        // The value-returning `performAndWait` keeps the results inside the
        // closure, so nothing is captured across the queue hop.
        return try context.performAndWait {
            let request = NSFetchRequest<NSManagedObject>(entityName: "Day")
            request.sortDescriptors = [NSSortDescriptor(key: "gregorianDate", ascending: true)]
            request.returnsObjectsAsFaults = false

            var result: [LegacyDay] = []

            for object in try context.fetch(request) {
                guard let date = object.value(forKey: "gregorianDate") as? Date else { continue }

                var day = LegacyDay(
                    gregorianDate: date,
                    hijriDate: object.value(forKey: "hijriDate") as? Date,
                    isModifiedHijriDate: (object.value(forKey: "isModifiedHijriDate") as? NSNumber)?.boolValue ?? false
                )

                if let fast = object.value(forKey: "fast") as? NSManagedObject {
                    day.fastType = (fast.value(forKey: "type") as? NSNumber)?.int16Value
                }
                for prayer in (object.value(forKey: "prayers") as? Set<NSManagedObject>) ?? [] {
                    day.prayers.append((
                        type: (prayer.value(forKey: "type") as? NSNumber)?.int16Value ?? 0,
                        method: (prayer.value(forKey: "method") as? NSNumber)?.int16Value ?? 0
                    ))
                }
                for charity in (object.value(forKey: "charities") as? Set<NSManagedObject>) ?? [] {
                    day.charities.append((charity.value(forKey: "type") as? NSNumber)?.int16Value ?? 0)
                }
                for reading in (object.value(forKey: "readings") as? Set<NSManagedObject>) ?? [] {
                    day.readings.append((
                        startSurah: (reading.value(forKey: "startSurah") as? NSNumber)?.int16Value ?? 0,
                        startAyah: (reading.value(forKey: "startAyah") as? NSNumber)?.int16Value ?? 0,
                        endSurah: (reading.value(forKey: "endSurah") as? NSNumber)?.int16Value ?? 0,
                        endAyah: (reading.value(forKey: "endAyah") as? NSNumber)?.int16Value ?? 0,
                        isExceptional: (reading.value(forKey: "isExceptional") as? NSNumber)?.boolValue ?? false
                    ))
                }

                // Skip days the old app pre-created but the user never filled in.
                if day.fastType == nil || day.fastType == 0,
                   day.prayers.allSatisfy({ $0.method == 0 }),
                   day.charities.isEmpty,
                   day.readings.isEmpty {
                    continue
                }

                result.append(day)
            }

            return result
        }
    }

    // MARK: - Writing

    private func write(_ days: [LegacyDay]) async throws -> Summary {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        context.transactionAuthor = "legacy-import"

        return try await context.perform {
            var summary = Summary()

            // Anything already in the new store wins — an import must never
            // overwrite data the user has entered since upgrading.
            let existingKeys = Set(
                ((try? context.fetch(Day.fetchRequest())) ?? []).map(\.dayKey)
            )

            for legacy in days {
                let dayKey = DayRepository.key(for: legacy.gregorianDate)
                guard !existingKeys.contains(dayKey) else { continue }

                let day = Day(context: context)
                day.dayKey = dayKey
                day.gregorianDate = Calendar.current.startOfDay(for: legacy.gregorianDate)
                day.hijriDate = legacy.hijriDate
                day.isModifiedHijriDate = legacy.isModifiedHijriDate
                summary.dayCount += 1

                if let fastType = legacy.fastType, fastType != 0 {
                    let fast = Fast(context: context)
                    fast.rawType = fastType
                    fast.day = day
                    summary.fastCount += 1
                }

                for entry in legacy.prayers where entry.method != 0 {
                    let prayer = Prayer(context: context)
                    prayer.rawType = entry.type
                    prayer.rawMethod = entry.method
                    prayer.day = day
                    summary.prayerCount += 1
                }

                for type in legacy.charities {
                    let charity = Charity(context: context)
                    charity.rawType = type
                    charity.day = day
                    summary.charityCount += 1
                }

                for entry in legacy.readings {
                    let reading = Reading(context: context)
                    reading.startSurah = entry.startSurah
                    reading.startAyah = entry.startAyah
                    reading.endSurah = entry.endSurah
                    reading.endAyah = entry.endAyah
                    reading.isExceptional = entry.isExceptional
                    reading.day = day
                    summary.readingCount += 1
                }

                // Batch the saves — a decade of daily logging is a lot of
                // objects to hold in one unsaved context.
                if summary.dayCount % 250 == 0 {
                    try context.save()
                    context.reset()
                }
            }

            if context.hasChanges { try context.save() }
            return summary
        }
    }

    // MARK: - Legacy schema

    /// The 2010 model, rebuilt in code.
    ///
    /// The repository's `Legacy/QamarDeen.xcdatamodeld` predates Xcode's
    /// current format and has no readable `contents` file, so the schema is
    /// reconstructed from the entity headers in `Legacy/Classes/Models/`.
    /// Only what the import reads is declared — Core Data matches an existing
    /// store by entity and attribute name, so this needs to be structurally
    /// faithful, not byte-identical.
    /// `nonisolated(unsafe)` is sound here: the model is built once during
    /// static initialisation and only ever read afterwards. Core Data itself
    /// treats a loaded `NSManagedObjectModel` as immutable.
    private nonisolated(unsafe) static let legacyModel: NSManagedObjectModel = {
        let model = NSManagedObjectModel()

        func entity(_ name: String) -> NSEntityDescription {
            let description = NSEntityDescription()
            description.name = name
            description.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
            return description
        }

        func attribute(_ name: String, _ type: NSAttributeType) -> NSAttributeDescription {
            let description = NSAttributeDescription()
            description.name = name
            description.attributeType = type
            description.isOptional = true
            return description
        }

        func relationship(
            _ name: String,
            to destination: NSEntityDescription,
            toMany: Bool
        ) -> NSRelationshipDescription {
            let description = NSRelationshipDescription()
            description.name = name
            description.destinationEntity = destination
            description.minCount = 0
            description.maxCount = toMany ? 0 : 1
            description.deleteRule = .nullifyDeleteRule
            description.isOptional = true
            return description
        }

        let day = entity("Day")
        let fast = entity("Fast")
        let prayer = entity("Prayer")
        let charity = entity("Charity")
        let reading = entity("Reading")

        let dayToFast = relationship("fast", to: fast, toMany: false)
        let fastToDay = relationship("day", to: day, toMany: false)
        dayToFast.inverseRelationship = fastToDay
        fastToDay.inverseRelationship = dayToFast

        let dayToPrayers = relationship("prayers", to: prayer, toMany: true)
        let prayerToDay = relationship("day", to: day, toMany: false)
        dayToPrayers.inverseRelationship = prayerToDay
        prayerToDay.inverseRelationship = dayToPrayers

        let dayToCharities = relationship("charities", to: charity, toMany: true)
        let charityToDay = relationship("day", to: day, toMany: false)
        dayToCharities.inverseRelationship = charityToDay
        charityToDay.inverseRelationship = dayToCharities

        let dayToReadings = relationship("readings", to: reading, toMany: true)
        let readingToDay = relationship("day", to: day, toMany: false)
        dayToReadings.inverseRelationship = readingToDay
        readingToDay.inverseRelationship = dayToReadings

        day.properties = [
            attribute("gregorianDate", .dateAttributeType),
            attribute("hijriDate", .dateAttributeType),
            attribute("isModifiedHijriDate", .booleanAttributeType),
            dayToFast, dayToPrayers, dayToCharities, dayToReadings,
        ]
        fast.properties = [attribute("type", .integer16AttributeType), fastToDay]
        prayer.properties = [
            attribute("type", .integer16AttributeType),
            attribute("method", .integer16AttributeType),
            prayerToDay,
        ]
        charity.properties = [attribute("type", .integer16AttributeType), charityToDay]
        reading.properties = [
            attribute("startSurah", .integer16AttributeType),
            attribute("startAyah", .integer16AttributeType),
            attribute("endSurah", .integer16AttributeType),
            attribute("endAyah", .integer16AttributeType),
            attribute("isExceptional", .booleanAttributeType),
            readingToDay,
        ]

        model.entities = [day, fast, prayer, charity, reading]
        return model
    }()
}
