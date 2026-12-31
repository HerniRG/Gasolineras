import SwiftUI
import UserNotifications


class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        PriceAlerts.registerProcessing()
        return true
    }

    /// Los avisos también se muestran con la app abierta
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// Al tocar un aviso se abre la ficha de la gasolinera
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        guard let id = userInfo["stationID"] as? String ?? PushAlerts.stationID(from: userInfo) else { return }
        await UIApplication.shared.open(DeepLink.station(id))
    }
}

@main
struct EstacionesDeServicioApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject var viewModel = GasolinerasViewModel() // Crear una única instancia del ViewModel
    @Environment(\.scenePhase) private var scenePhase
    
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(viewModel) // Pasar el ViewModel al entorno
                .onOpenURL { url in
                    if let id = DeepLink.stationID(from: url) { viewModel.openStation(id) }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { PriceAlerts.schedule() }
        }
        .backgroundTask(.appRefresh(PriceAlerts.taskID)) {
            await PriceAlerts.check()
        }
    }
}
