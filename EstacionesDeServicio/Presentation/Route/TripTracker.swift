import Foundation
import CoreLocation
import ActivityKit

/// Sigue la posición mientras se viaja y mantiene la Live Activity con la próxima parada.
/// Solo funciona si el usuario lo pide con la app abierta; después sigue en segundo plano.
@MainActor
final class TripTracker: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var isActive = false
    @Published private(set) var progress: TripProgress?
    @Published private(set) var message: String?

    private let manager = CLLocationManager()
    private var path = RoutePath([])
    private var stops: [RouteStop] = []
    private var destination = ""
    private var fuel = ""
    private var activity: Activity<TripActivityAttributes>?
    private var lastAlong: Double?
    private var startWhenAuthorized = false

    override init() {
        super.init()
        manager.delegate = self
    }

    func start(path: RoutePath, stops: [RouteStop], destination: String, fuel: String) {
        guard path.length > 0 else { return }
        self.path = path
        self.stops = stops
        self.destination = destination
        self.fuel = fuel
        lastAlong = nil
        message = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            startWhenAuthorized = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            message = "Activa la ubicación para Tu Gasolinera en Ajustes para seguir el viaje."
        default:
            begin()
        }
    }

    /// Cambian las paradas del viaje mientras se sigue
    func update(stops: [RouteStop]) {
        self.stops = stops
        if isActive, let location = manager.location { refresh(with: location.coordinate) }
    }

    func stop() {
        startWhenAuthorized = false
        guard isActive || activity != nil else { return }
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        isActive = false
        progress = nil
        let finished = activity
        activity = nil
        Task { await finished?.end(nil, dismissalPolicy: .immediate) }
    }

    private func begin() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            message = "Las actividades en directo están desactivadas en Ajustes."
            return
        }
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 150
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        isActive = true
        Task {
            // Si quedó alguna de un viaje anterior, se retira
            for old in Activity<TripActivityAttributes>.activities { await old.end(nil, dismissalPolicy: .immediate) }
            guard isActive else { return }
            let state = TripActivityAttributes.ContentState(stopName: nil, stopTown: nil, stopPrice: nil, metersToStop: nil,
                                                            metersLeft: path.length, stopsAfter: 0, offRoute: false)
            do {
                activity = try Activity.request(
                    attributes: TripActivityAttributes(destination: destination, fuel: fuel),
                    content: ActivityContent(state: state, staleDate: nil))
            } catch {
                message = "No se pudo iniciar la actividad en directo."
                stop()
                return
            }
            manager.startUpdatingLocation()
            if let location = manager.location { refresh(with: location.coordinate) }
        }
    }

    private func refresh(with coordinate: CLLocationCoordinate2D) {
        guard let progress = TripProgress.make(location: coordinate, path: path, stops: stops, previousAlong: lastAlong) else { return }
        if !progress.isOffRoute { lastAlong = progress.along }
        self.progress = progress
        if progress.hasArrived {
            stop()
            return
        }
        let state = TripActivityAttributes.ContentState(
            stopName: progress.next.map { Format.placeName($0.station.rotulo) },
            stopTown: progress.next?.station.localidadLegible,
            stopPrice: progress.next?.price,
            metersToStop: progress.metersToNext,
            metersLeft: progress.remaining,
            stopsAfter: progress.stopsAfter,
            offRoute: progress.isOffRoute)
        let current = activity
        // Sin actualizaciones en un buen rato, iOS marca la actividad como desfasada
        Task { await current?.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(20 * 60))) }
    }

    // MARK: - CLLocationManagerDelegate
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard startWhenAuthorized else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            startWhenAuthorized = false
            begin()
        case .denied, .restricted:
            startWhenAuthorized = false
            message = "Activa la ubicación para Tu Gasolinera en Ajustes para seguir el viaje."
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard isActive, let location = locations.last else { return }
        refresh(with: location.coordinate)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { }
}
