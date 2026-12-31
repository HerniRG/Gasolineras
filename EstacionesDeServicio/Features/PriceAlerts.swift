import Foundation
import UserNotifications
import BackgroundTasks

/// Avisos locales cuando baja el precio de una favorita. La comprobación la hace `PriceWatch`
/// cada vez que iOS da ocasión: al abrir la app, en segundo plano y al refrescar un widget.
enum PriceAlerts {
    static let taskID = "herni.rg.EstacionesDeServicio.precios"
    /// Comprobación más larga, que iOS suele ejecutar con el teléfono cargando
    static let processingID = "herni.rg.EstacionesDeServicio.precios.largo"
    static let enabledKey = "priceAlertsEnabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Pide permiso y activa los avisos; `false` si el usuario no los permite
    static func enable() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        isEnabled = granted
        sync()
        if granted { schedule() }
        return granted
    }

    static func disable() {
        isEnabled = false
        sync()
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: processingID)
    }

    /// Copia los ajustes al grupo compartido; con favoritas, también lo que se vigila
    static func sync(favoriteIDs: Set<String>? = nil, stations: [Gasolinera] = [], fuel: FuelType? = nil) {
        var watch = PriceWatch.load()
        watch.enabled = isEnabled
        watch.threshold = UserDefaults.standard.object(forKey: PriceDrop.thresholdKey) as? Double ?? PriceDrop.defaultThreshold
        if let fuel {
            watch.fuel = fuel.rawValue
            // Referencias guardadas por versiones anteriores
            if watch.baseline[fuel.rawValue] == nil {
                watch.baseline[fuel.rawValue] = UserDefaults.standard
                    .dictionary(forKey: "alertBaseline-\(fuel.rawValue)") as? [String: Double]
            }
        }
        if let favoriteIDs { watch.watch(ids: favoriteIDs, loaded: stations) }
        watch.save()
        // Los tests no deben tocar iCloud
        guard NSClassFromString("XCTestCase") == nil else { return }
        let current = watch
        Task { await PushAlerts.update(current) }
    }

    /// Pide las comprobaciones que no estén ya pendientes: volver a pedirlas las aplazaría
    static func schedule() {
        guard isEnabled else { return }
        BGTaskScheduler.shared.getPendingTaskRequests { pending in
            let waiting = Set(pending.map(\.identifier))
            if !waiting.contains(taskID) {
                let request = BGAppRefreshTaskRequest(identifier: taskID)
                request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
                submit(request)
            }
            if !waiting.contains(processingID) {
                let request = BGProcessingTaskRequest(identifier: processingID)
                request.earliestBeginDate = Date(timeIntervalSinceNow: 2 * 60 * 60)
                request.requiresNetworkConnectivity = true
                submit(request)
            }
        }
    }

    private static func submit(_ request: BGTaskRequest) {
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            debugPrint("No se pudo programar la comprobación de precios: \(error.localizedDescription)")
        }
    }

    /// Debe llamarse antes de que la app termine de arrancar
    static func registerProcessing() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: processingID, using: .main) { task in
            let work = Task { @MainActor in
                await check()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    /// Permite comprobar que las notificaciones llegan
    static func sendTest() async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = "Aviso de prueba"
        content.body = "Así te avisaremos cuando baje el precio de una favorita."
        content.sound = .default
        do {
            try await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "prueba", content: content, trigger: nil))
            return true
        } catch {
            return false
        }
    }

    /// Comprobación en segundo plano
    static func check() async {
        schedule()
        await PriceWatch.check()
    }
}
