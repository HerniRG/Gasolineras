import CloudKit
import UIKit

/// Avisos enviados por Apple: `tools/avisos.py` publica las bajadas en CloudKit
/// y cada iPhone se suscribe a las de sus favoritas. Llegan con la app cerrada.
enum PushAlerts {
    private static let containerID = "iCloud.herni.rg.EstacionesDeServicio"
    private static let subscriptionID = "favoritas"
    private static let signatureKey = "pushSignature"

    @MainActor private static var running: Task<Void, Never>?

    /// Ajusta la suscripción a lo que se vigila, una petición detrás de otra
    @MainActor
    static func update(_ watch: PriceWatch) async {
        let previous = running
        let task = Task {
            await previous?.value
            await apply(watch)
        }
        running = task
        await task.value
    }

    /// Sin cuenta de iCloud quedan los avisos locales
    @MainActor
    private static func apply(_ watch: PriceWatch) async {
        let ids = watch.stations.map(\.id)
        let wanted = watch.enabled && !ids.isEmpty
        let signature = wanted ? "\(watch.fuel)|\(watch.threshold)|\(ids.joined(separator: ","))" : ""
        let container = CKContainer(identifier: containerID)
        let database = container.publicCloudDatabase
        // Tras un fallo se espera antes de reintentar lo mismo
        if let failure, failure.signature == signature, Date().timeIntervalSince(failure.date) < 10 * 60 { return }

        do {
            guard try await container.accountStatus() == .available else { return setServer(until: nil) }
            if wanted { UIApplication.shared.registerForRemoteNotifications() }

            if signature != UserDefaults.standard.string(forKey: signatureKey) ?? "" {
                // Una suscripción no se puede modificar: se quita y se crea de nuevo
                _ = try await database.modifySubscriptions(saving: [], deleting: [subscriptionID])
                if wanted {
                    let results = try await database.modifySubscriptions(
                        saving: [subscription(ids: ids, fuel: watch.fuel, threshold: watch.threshold)], deleting: [])
                    for result in results.saveResults.values { _ = try result.get() }
                }
                UserDefaults.standard.set(signature, forKey: signatureKey)
            }

            // Si el servidor deja de publicar, vuelven a avisar las comprobaciones locales
            guard wanted else { return setServer(until: nil) }
            // La app se sincroniza a menudo: basta con mirarlo de vez en cuando
            if let asked = lastHeartbeatCheck, Date().timeIntervalSince(asked) < 30 * 60 { return }
            lastHeartbeatCheck = Date()
            let heartbeat = try await database.record(for: CKRecord.ID(recordName: "latido"))
            setServer(until: (heartbeat["fecha"] as? Date)?.addingTimeInterval(36 * 60 * 60))
        } catch {
            failure = (signature, Date())
            debugPrint("No se pudieron preparar los avisos del servidor: \(error.localizedDescription)")
        }
    }

    @MainActor private static var lastHeartbeatCheck: Date?
    @MainActor private static var failure: (signature: String, date: Date)?

    private static func setServer(until date: Date?) {
        var watch = PriceWatch.load()
        guard watch.serverActiveUntil != date else { return }
        watch.serverActiveUntil = date
        watch.save()
    }

    private static func subscription(ids: [String], fuel: String, threshold: Double) -> CKQuerySubscription {
        let predicate = NSPredicate(format: "stationID IN %@ AND fuel == %@ AND bajada >= %f",
                                    ids, fuel, threshold - 0.00001)
        let subscription = CKQuerySubscription(recordType: "Bajada", predicate: predicate,
                                               subscriptionID: subscriptionID, options: .firesOnRecordCreation)
        let info = CKSubscription.NotificationInfo()
        info.titleLocalizationKey = "BAJADA_TITULO"
        info.titleLocalizationArgs = ["nombre"]
        info.alertLocalizationKey = "BAJADA_TEXTO"
        info.alertLocalizationArgs = ["fuel", "precio", "antes", "localidad"]
        info.soundName = "default"
        info.desiredKeys = ["stationID"]
        subscription.notificationInfo = info
        return subscription
    }

    /// La gasolinera de un aviso del servidor
    static func stationID(from userInfo: [AnyHashable: Any]) -> String? {
        let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification
        return notification?.recordFields?["stationID"] as? String
    }
}
