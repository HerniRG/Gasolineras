import Foundation
import UserNotifications
import BackgroundTasks

/// Avisos locales cuando baja el precio de una favorita. iOS decide cuándo permite comprobarlo.
enum PriceAlerts {
    static let taskID = "herni.rg.EstacionesDeServicio.precios"
    static let enabledKey = "priceAlertsEnabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Pide permiso y activa los avisos; `false` si el usuario no los permite
    static func enable() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        isEnabled = granted
        if granted { schedule() }
        return granted
    }

    static func disable() {
        isEnabled = false
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
    }

    static func schedule() {
        guard isEnabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 60 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            debugPrint("No se pudo programar la comprobación de precios: \(error.localizedDescription)")
        }
    }

    private static func baselineKey(_ fuel: FuelType) -> String { "alertBaseline-\(fuel.rawValue)" }

    /// Guarda los precios que el usuario ya conoce
    static func remember(_ favorites: [Gasolinera], fuel: FuelType) {
        let prices = favorites.reduce(into: [String: Double]()) { $0[$1.id] = $1.price(for: fuel) }
        UserDefaults.standard.set(prices, forKey: baselineKey(fuel))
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

    /// Consulta los precios actuales de las favoritas y notifica las bajadas
    static func check() async {
        schedule()
        guard isEnabled else { return }
        let defaults = UserDefaults.standard
        let favoriteIDs = Set(defaults.stringArray(forKey: "favoriteIDs") ?? [])
        let fuel = defaults.string(forKey: "selectedFuelTypeRaw").flatMap(FuelType.init(rawValue:)) ?? .gasolina95
        guard !favoriteIDs.isEmpty, let snapshot = await StationStore.shared.load() else { return }

        let municipalities = Set(snapshot.stations.filter { favoriteIDs.contains($0.id) }.compactMap(\.municipioID))
        var current: [Gasolinera] = []
        for municipality in municipalities {
            if Task.isCancelled { return }
            let stations = (try? await APIService.shared.fetchGasolineras(municipality: municipality)) ?? []
            current += stations.filter { favoriteIDs.contains($0.id) }
        }

        let previous = defaults.dictionary(forKey: baselineKey(fuel)) as? [String: Double] ?? [:]
        let prices = current.reduce(into: [String: Double]()) { $0[$1.id] = $1.price(for: fuel) }
        let threshold = defaults.object(forKey: PriceDrop.thresholdKey) as? Double ?? PriceDrop.defaultThreshold
        let drops = PriceDrop.detect(previous: previous, current: prices, threshold: threshold)
        for drop in drops.prefix(3) {
            guard let station = current.first(where: { $0.id == drop.stationID }) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Baja el precio en \(station.rotulo)"
            content.body = "\(fuel.displayName): \(Format.price(drop.new)), antes \(Format.price(drop.old)). \(station.localidadLegible)"
            content.sound = .default
            content.userInfo = ["stationID": station.id]
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "bajada-\(station.id)", content: content, trigger: nil))
        }
        defaults.set(PriceDrop.baseline(previous: previous, current: prices, drops: drops), forKey: baselineKey(fuel))
    }
}
