//
//  PersistenceController.swift
//  QamarDeen
//
//  Core Data stack backed by CloudKit, so a user's history follows them
//  between devices and survives a new phone.
//

import CloudKit
import CoreData
import Observation
import OSLog

@MainActor
@Observable
final class PersistenceController {

    static let shared = PersistenceController()

    /// Store with no disk backing and no CloudKit — for tests and previews.
    static func inMemory() -> PersistenceController {
        PersistenceController(inMemory: true)
    }

    enum SyncState: Equatable {
        case idle
        case syncing
        case succeeded(Date)
        case failed(String)
        /// The device is signed out of iCloud, or iCloud Drive is off.
        case unavailable
    }

    private(set) var syncState: SyncState = .idle
    private(set) var didImportLegacyStore = false

    let container: NSPersistentContainer
    private let logger = Logger(subsystem: "com.batoulapps.QamarDeen", category: "persistence")

    /// Observer tokens live in their own box so they can be torn down from a
    /// `deinit`, which cannot touch main-actor-isolated state.
    private final class ObserverBox: @unchecked Sendable {
        var tokens: [NSObjectProtocol] = []
        deinit { tokens.forEach(NotificationCenter.default.removeObserver) }
    }
    private let observers = ObserverBox()

    var viewContext: NSManagedObjectContext { container.viewContext }

    // MARK: - Setup

    private init(inMemory: Bool = false) {
        let model = Self.managedObjectModel
        var syncing = false

        if inMemory {
            container = Self.makeInMemoryContainer(model: model)
        } else if Self.hasCloudKitEntitlement,
                  let cloudKit = Self.makeCloudKitContainer(model: model, logger: logger) {
            container = cloudKit
            syncing = true
        } else {
            // Anyone building a fork under their own team, or running an
            // unsigned simulator build, should still get a working app.
            // Tracking locally beats refusing to launch.
            logger.notice("CloudKit unavailable; falling back to a local store")
            container = Self.makeLocalContainer(model: model, logger: logger)
        }

        viewContext.automaticallyMergesChangesFromParent = true
        viewContext.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        viewContext.name = "viewContext"
        viewContext.transactionAuthor = "app"

        // Query generation pinning is only meaningful for a real store backed by
        // persistent history. On an in-memory store it is worse than useless:
        // the token references a store that a second in-memory stack
        // invalidates, after which *every* fetch on this context throws
        // "invalid generation token" — which callers using `try?` see as an
        // empty result rather than an error.
        if !inMemory {
            try? viewContext.setQueryGenerationFrom(.current)
        }

        if syncing {
            observeSyncEvents()
        } else if !inMemory {
            syncState = .unavailable
        }
    }

    // MARK: - Container construction

    private static func makeInMemoryContainer(model: NSManagedObjectModel) -> NSPersistentContainer {
        let container = NSPersistentContainer(name: "QamarDeen", managedObjectModel: model)
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType
        description.shouldAddStoreAsynchronously = false
        container.persistentStoreDescriptions = [description]
        container.loadPersistentStores { _, error in
            if let error { fatalError("In-memory store failed to load: \(error)") }
        }
        return container
    }

    /// Returns `nil` if the store cannot be opened against CloudKit — most
    /// often a missing or unprovisioned iCloud container entitlement.
    private static func makeCloudKitContainer(
        model: NSManagedObjectModel,
        logger: Logger
    ) -> NSPersistentContainer? {
        let container = NSPersistentCloudKitContainer(name: "QamarDeen", managedObjectModel: model)

        if let description = container.persistentStoreDescriptions.first {
            // Both are prerequisites for NSPersistentCloudKitContainer.
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: cloudKitContainerIdentifier
            )
        }

        var failure: (any Error)?
        container.loadPersistentStores { _, error in
            failure = error
        }

        if let failure {
            logger.error("CloudKit store failed to load: \(failure.localizedDescription)")
            return nil
        }
        return container
    }

    /// Same file, same schema, no CloudKit mirroring.
    private static func makeLocalContainer(
        model: NSManagedObjectModel,
        logger: Logger
    ) -> NSPersistentContainer {
        let container = NSPersistentContainer(name: "QamarDeen", managedObjectModel: model)

        // History tracking stays on so switching back to CloudKit later — once
        // the entitlement is in place — can pick up from the existing store.
        container.persistentStoreDescriptions.first?
            .setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)

        container.loadPersistentStores { [logger] description, error in
            if let error {
                logger.fault(
                    "Local store failed to load \(description.url?.lastPathComponent ?? "?"): \(error.localizedDescription)"
                )
            }
        }
        return container
    }

    /// Change this alongside `QamarDeen.entitlements` when building a fork.
    private static let cloudKitContainerIdentifier = "iCloud.com.batoulapps.QamarDeen"

    /// Whether to mirror to CloudKit at all.
    ///
    /// This must be decided *before* the container identifier reaches Core
    /// Data. `NSPersistentCloudKitContainer` performs its CloudKit setup
    /// asynchronously, after `loadPersistentStores` has already reported
    /// success, and when it reaches a container the process is not entitled to,
    /// `CKContainer` aborts rather than returning an error. There is no
    /// failure to catch — only a crash to avoid.
    ///
    /// iOS has no public API for reading your own entitlements, so this is a
    /// compile-time switch instead. Define `DISABLE_CLOUDKIT` for builds that
    /// are not signed with the iCloud capability — unsigned command-line and
    /// CI builds, and forks that have not set up their own container. Normal
    /// Xcode builds signed with a team that owns the container leave it off.
    private static var hasCloudKitEntitlement: Bool {
        #if DISABLE_CLOUDKIT
        false
        #else
        true
        #endif
    }

    /// The model is loaded once and cached. Loading the same `.momd` twice
    /// produces two distinct `NSEntityDescription` graphs, which makes Core
    /// Data throw "entity is not a subclass" at runtime.
    private static let managedObjectModel: NSManagedObjectModel = {
        guard let url = Bundle.main.url(forResource: "QamarDeen", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url)
        else {
            fatalError("QamarDeen.momd is missing from the bundle")
        }
        return model
    }()

    // MARK: - Sync status

    private func observeSyncEvents() {
        let token = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: container,
            queue: .main
        ) { [weak self] notification in
            guard let event = notification.userInfo?[
                NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            ] as? NSPersistentCloudKitContainer.Event else { return }

            // `Event` is a class and not Sendable, so pull out the handful of
            // value-typed fields we care about before crossing into the actor.
            let endDate = event.endDate
            let code = (event.error as? CKError)?.code
            let message = event.error?.localizedDescription
            let kind = String(describing: event.type)

            MainActor.assumeIsolated {
                self?.apply(endDate: endDate, errorCode: code, message: message, kind: kind)
            }
        }
        observers.tokens.append(token)
    }

    private func apply(endDate: Date?, errorCode: CKError.Code?, message: String?, kind: String) {
        guard let endDate else {
            syncState = .syncing
            return
        }

        guard let message else {
            syncState = .succeeded(endDate)
            return
        }

        switch errorCode {
        case .notAuthenticated, .managedAccountRestricted:
            syncState = .unavailable
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited:
            // Transient — CloudKit retries on its own, so don't alarm anyone.
            syncState = .idle
        default:
            logger.error("CloudKit \(kind) failed: \(message)")
            syncState = .failed(message)
        }
    }

    // MARK: - Saving

    /// Saves if there is anything to save. Swallowing the error here is
    /// deliberate: a failed save is logged and reported, never fatal.
    func save() {
        guard viewContext.hasChanges else { return }
        do {
            try viewContext.save()
            // Every user-visible change passes through here, so this is the one
            // place that has to remember the widget — which observes nothing and
            // would otherwise show a stale day until its timeline rolled over.
            WidgetRefresher.reload()
        } catch {
            logger.error("Save failed: \(error.localizedDescription)")
            viewContext.rollback()
        }
    }

    // MARK: - Schema deployment

    #if DEBUG
    /// Creates the CloudKit record types for the current model in the
    /// **Development** environment.
    ///
    /// `NSPersistentCloudKitContainer` normally creates record types lazily as
    /// objects are saved, which means a type only exists once something has
    /// exercised it. That is a poor basis for promoting a schema — anything you
    /// never happened to save is simply missing. This walks the whole model and
    /// creates every type up front.
    ///
    /// Run it once from a Debug build signed with the iCloud entitlement, check
    /// the printed schema, then promote it in the CloudKit Console. It is
    /// deliberately `#if DEBUG` and never called automatically: it performs
    /// schema writes, and must not run in a shipping build.
    ///
    ///     try PersistenceController.shared.initializeCloudKitSchema()
    func initializeCloudKitSchema() throws {
        guard let cloudKit = container as? NSPersistentCloudKitContainer else {
            logger.error("Store is not CloudKit-backed; nothing to initialize")
            return
        }
        try cloudKit.initializeCloudKitSchema(options: [.printSchema])
    }
    #endif

    // MARK: - Legacy import

    /// Copies the Objective-C app's database in, once.
    func importLegacyStoreIfNeeded() async {
        guard !didImportLegacyStore else { return }

        let importer = LegacyStoreImporter(container: container)
        do {
            if let summary = try await importer.runIfNeeded() {
                logger.info("Imported legacy store: \(summary.dayCount) days")
            }
            didImportLegacyStore = true
        } catch {
            logger.error("Legacy import failed: \(error.localizedDescription)")
        }
    }
}
