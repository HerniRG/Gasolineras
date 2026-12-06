import SwiftUI
import MapKit

@MainActor
final class RouteModel: ObservableObject {
    @Published var origin: Place?          // nil: ubicación actual
    @Published var destination: Place?
    @Published var originText = ""
    @Published var destinationText = ""
    @Published var route: MKRoute?
    /// La ruta más rápida y, si lleva peajes, la alternativa que los evita
    @Published var fastest: MKRoute?
    @Published var tollFree: MKRoute?
    @Published var stops: [RouteStop] = [] { didSet { updateOpenStops() } }
    @Published var path = RoutePath([])
    /// Desvío real por carretera (un sentido, en metros) de las candidatas, calculado con el navegador de Apple
    @Published var detours: [String: Double] = [:]
    /// Las que no se sabe que estén cerradas a la hora de llegada: son las que se recomiendan
    private(set) var openStops: [RouteStop] = []
    /// Parte del depósito disponible al salir; `nil` si no se indica
    @Published var fuelLevel: Double?
    @Published var selectedStretch: Int?
    @Published var isLoading = false
    @Published var message: String?
    /// Gasolineras que el usuario ha elegido como paradas
    @Published var chosen: Set<String> = []

    /// Hora estimada de paso por un punto de la ruta, saliendo ahora
    func arrival(at along: Double) -> Date? {
        route.map { RoutePlanner.arrival(along: along, length: path.length, travelTime: $0.expectedTravelTime) }
    }

    private func updateOpenStops() {
        openStops = route.map { RoutePlanner.open(stops, length: path.length, travelTime: $0.expectedTravelTime) } ?? stops
    }

    /// Las elegidas que quedan en la ruta actual, en orden de paso
    var myStops: [RouteStop] { stops.filter { chosen.contains($0.id) } }

    func toggleStop(_ id: String) {
        if chosen.remove(id) == nil { chosen.insert(id) }
    }

    /// Paradas por las que pasar al navegar, contando además la indicada
    func stations(including station: Gasolinera) -> [Gasolinera] {
        stops.filter { chosen.contains($0.id) || $0.id == station.id }.map(\.station)
    }

    /// Alcance hacia una gasolinera, contando las paradas elegidas; `nil` sin saber lo que hay en el depósito
    func reach(to along: Double, liters: Double, consumption: Double) -> FuelReach? {
        guard let fuelLevel else { return nil }
        let full = liters / consumption * 100_000
        return RoutePlanner.reach(before: along, stops: myStops, currentRange: fuelLevel * full, fullRange: full)
    }

    /// Búsqueda de gasolineras en curso; solo vale la última
    var stopsTask: Task<Void, Never>?
    var detourTask: Task<Void, Never>?
    /// Sigue el viaje en curso; vive con la ruta para no perderse al cambiar de pestaña
    let tracker = TripTracker()
}

enum RouteOrder: String, CaseIterable { case cost = "Más baratas", along = "En orden de ruta" }

struct RouteView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @StateObject private var places = PlaceSearch()

    private enum Field { case origin, destination }

    /// Lo conserva la pantalla principal para no perder la ruta al cambiar de pestaña
    @ObservedObject var model: RouteModel
    @FocusState private var focus: Field?
    @State private var task: Task<Void, Never>?
    @State private var showsFullMap = false
    @State private var isEditing = false
    @AppStorage(SettingsKey.routeOffset) private var maxOffset = 2000.0
    @AppStorage(SettingsKey.routeOrder) private var order = RouteOrder.cost
    @AppStorage(SettingsKey.avoidTolls) private var avoidTolls = false

    var body: some View {
        List {
            if model.route != nil && !isEditing {
                summary
            } else {
                form
            }

            if model.isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Calculando la ruta…")
                }
            } else if let message = model.message {
                Text(message).foregroundStyle(.secondary)
            } else if let route = model.route {
                results(route)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        // La portada se presenta desde la lista: una sección fuera de pantalla no llegaría a mostrarla
        .fullScreenCover(isPresented: $showsFullMap) {
            fullMap(currentStretches, plan: fuelPlan)
        }
        // Al cambiar lo que queda en el depósito se vuelve a la recomendación
        .onChange(of: model.fuelLevel) { model.selectedStretch = nil }
        .onChange(of: model.chosen) { model.tracker.update(stops: trackedStops) }
        .onChange(of: maxOffset) { findStops() }
        .onChange(of: avoidTolls) { useRoute() }
        .onChange(of: viewModel.selectedFuelType) { findStops() }
        .onChange(of: viewModel.dataRevision) { findStops() }
    }

    @ViewBuilder
    private var form: some View {
        Section {
            field("Origen: mi ubicación", text: $model.originText, field: .origin)
            field("¿A dónde vas?", text: $model.destinationText, field: .destination)
            if focus != nil {
                ForEach(places.suggestions, id: \.self) { suggestion in
                    Button { choose(suggestion) } label: { SuggestionRow(suggestion: suggestion) }
                }
            }
            if model.route != nil {
                Button("Volver a la ruta") {
                    focus = nil
                    isEditing = false
                }
                Button("Borrar ruta", role: .destructive) { reset() }
            }
        }
        fuelLevelSection
        Section {
            options
        }
        Section {
            Button {
                focus = nil
                calculate()
            } label: {
                Text("Buscar gasolineras en la ruta")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.destination == nil || model.isLoading)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    /// Opcional: con este dato se señala dónde parar
    private var fuelLevelSection: some View {
        Section {
            fuelLevelPicker
        } header: {
            Text("¿Cuánto llevas en el depósito?")
        } footer: {
            if let range = currentRange {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Unos \(Int(range / 1000)) km con \(viewModel.fuelTankLiters.formatted()) L de depósito y \(viewModel.consumption.formatted()) L/100 km.")
                    Button("Quitar este dato") { model.fuelLevel = nil }
                        .buttonStyle(.borderless)
                }
            } else {
                Text("Opcional. Márcalo y te diremos hasta dónde llegas y dónde parar.")
            }
        }
    }

    private var fuelLevelPicker: some View {
        Picker("Cuánto llevas en el depósito", selection: $model.fuelLevel) {
            Text("Reserva").tag(Double?(0.12))
            Text("¼").tag(Double?(0.25))
            Text("½").tag(Double?(0.5))
            Text("¾").tag(Double?(0.75))
            Text("Lleno").tag(Double?(1))
        }
        .pickerStyle(.segmented)
    }

    /// Resumen del viaje, para dejar la pantalla al mapa y las paradas
    private var summary: some View {
        Section {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(model.origin?.name ?? "Mi ubicación") → \(model.destination?.name ?? "")")
                        .font(.headline)
                        .lineLimit(2)
                    if let route = model.route {
                        Text("\(Format.distance(route.distance)) · \(duration(route.expectedTravelTime))\(tollNote)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button { reverse() } label: { Image(systemName: "arrow.up.arrow.down.circle.fill").font(.title2) }
                    .disabled(model.origin == nil && viewModel.userLocation == nil)
                    .accessibilityLabel("Invertir para la vuelta")
                Button("Cambiar") { isEditing = true }
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderless)
            tolls
            TripTrackingRow(tracker: model.tracker, stops: trackedStops) {
                guard let destination = model.destination else { return }
                model.tracker.start(path: model.path, stops: trackedStops, destination: destination.name,
                                    fuel: viewModel.selectedFuelType.displayName)
            }
            DisclosureGroup(tripSettings) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("¿Cuánto llevas en el depósito?").font(.subheadline)
                    fuelLevelPicker
                    if model.fuelLevel != nil {
                        Button("Quitar este dato") { model.fuelLevel = nil }
                            .buttonStyle(.borderless)
                            .font(.caption)
                    }
                }
                options
            }
            .font(.subheadline)
        }
    }

    /// El selector solo aparece cuando hay entre qué elegir
    @ViewBuilder
    private var tolls: some View {
        if let fastest = model.fastest, let free = model.tollFree {
            Picker("Peajes", selection: $avoidTolls) {
                Text("Con peaje · \(duration(fastest.expectedTravelTime))").tag(false)
                Text("\(free.hasTolls ? "Menos peajes" : "Sin peaje") · \(duration(free.expectedTravelTime))").tag(true)
            }
            .pickerStyle(.segmented)
        }
    }

    private var tollNote: String {
        guard model.tollFree == nil, let fastest = model.fastest else { return "" }
        return fastest.hasTolls ? " · peajes inevitables" : " · sin peajes"
    }

    /// Aplica la ruta que corresponde a la preferencia de peajes
    private func useRoute() {
        guard let fastest = model.fastest else { return }
        model.route = avoidTolls ? model.tollFree ?? fastest : fastest
        model.selectedStretch = nil
        model.detours = [:]
        findStops()
    }

    private var tripSettings: String {
        var parts = [viewModel.selectedFuelType.displayName, "desvío \(Format.distance(maxOffset))"]
        if let range = currentRange { parts.append("llegas a \(Int(range / 1000)) km") }
        return parts.joined(separator: " · ")
    }

    /// Las paradas de las que avisar durante el viaje: las elegidas; si no, las recomendadas
    private var trackedStops: [RouteStop] {
        if !model.myStops.isEmpty { return model.myStops }
        if let plan = fuelPlan, !plan.stops.isEmpty { return plan.stops }
        return cheapest.first.map { [$0] } ?? []
    }

    private var currentStretches: [RouteStretch] {
        RoutePlanner.stretches(length: model.path.length, stops: model.openStops, cost: cost)
    }

    @ViewBuilder
    private var options: some View {
        Picker("Combustible", selection: $viewModel.selectedFuelType) {
            ForEach(viewModel.availableFuels) { Text($0.displayName).tag($0) }
        }
        Picker("Desvío máximo", selection: $maxOffset) {
            Text("500 m").tag(500.0)
            Text("2 km").tag(2000.0)
            Text("5 km").tag(5000.0)
        }
        Toggle("Evitar peajes", isOn: $avoidTolls)
    }

    /// Prepara el viaje de vuelta
    private func reverse() {
        focus = nil
        guard let destination = model.destination,
              let start = model.origin ?? viewModel.userLocation.map({ Place(name: "Mi ubicación", coordinate: $0) }) else { return }
        model.origin = destination
        model.originText = destination.name
        model.destination = start
        model.destinationText = start.name
        calculate()
    }

    private func reset() {
        focus = nil
        model.origin = nil
        model.destination = nil
        model.originText = ""
        model.destinationText = ""
        clear()
        isEditing = false
    }

    @ViewBuilder
    private func results(_ route: MKRoute) -> some View {
        let stretches = currentStretches
        let plan = fuelPlan
        let selected = stretches.first { $0.id == model.selectedStretch }

        Section {
            map(stretches, plan: plan, selected: $model.selectedStretch)
                .frame(height: 320)
                .overlay(alignment: .topTrailing) {
                    Button { showsFullMap = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .padding(9)
                            .background(.regularMaterial, in: Circle())
                    }
                    .buttonStyle(.borderless)
                    .padding(8)
                    .accessibilityLabel("Ampliar el mapa")
                }
                .listRowInsets(EdgeInsets())
            if stretches.count > 1 {
                StretchBar(stretches: stretches, selected: $model.selectedStretch)
                    .listRowInsets(EdgeInsets())
            }
        }

        if model.stops.isEmpty {
            Text("No hay gasolineras con ese combustible tan cerca de la ruta. Amplía el desvío.")
                .foregroundStyle(.secondary)
        } else if let selected {
            myStopsSection
            Section("La mejor entre el km \(Int(selected.start / 1000)) y el \(Int(selected.end / 1000))") {
                Button { model.selectedStretch = nil } label: {
                    Label("Volver a toda la ruta", systemImage: "chevron.backward")
                }
                if let best = selected.best {
                    highlight(best)
                } else {
                    Text("No hay gasolineras en este tramo.").foregroundStyle(.secondary)
                }
            }
            list(model.stops.filter { $0.along >= selected.start && $0.along <= selected.end }, title: "En este tramo")
        } else {
            // Con paradas propias la recomendación solo competiría con ellas
            if model.myStops.isEmpty { recommendation(plan) } else { myStopsSection }
            list(model.stops, title: "Todas las de la ruta (\(model.stops.count))")
        }
    }

    private func map(_ stretches: [RouteStretch], plan: FuelPlan?, selected: Binding<Int?>) -> some View {
        RouteMap(path: model.path, stretches: stretches, plan: model.myStops.isEmpty ? plan?.stops ?? [] : model.myStops,
                 reach: model.reach(to: model.path.length, liters: viewModel.fuelTankLiters,
                                    consumption: viewModel.consumption)?.limit,
                 extras: stretches.count > 1 ? [] : Array(cheapest.prefix(3)),
                 selected: selected) { stop in
            // Al tocar una marca se muestra su tramo
            selected.wrappedValue = stretches.count > 1
                ? stretches.first { stop.along >= $0.start && stop.along <= $0.end }?.id : nil
        }
    }

    private func fullMap(_ stretches: [RouteStretch], plan: FuelPlan?) -> some View {
        NavigationStack {
            map(stretches, plan: plan, selected: $model.selectedStretch)
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 0) {
                        if let stretch = stretches.first(where: { $0.id == model.selectedStretch }) ?? (stretches.count == 1 ? stretches.first : nil),
                           let best = stretch.best {
                            VStack(alignment: .leading, spacing: 10) {
                                NavigationLink(destination: detail(best)) { row(best) }
                                    .buttonStyle(.plain)
                                StopToggleButton(model: model, station: best.station)
                                navigationButton(best)
                            }
                            .padding()
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                            .padding(.horizontal)
                        }
                        if stretches.count > 1 {
                            StretchBar(stretches: stretches, selected: $model.selectedStretch)
                        }
                    }
                    .background(.bar)
                }
                .navigationTitle("Tu ruta")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Cerrar") { showsFullMap = false }
                    }
                }
        }
        .environmentObject(viewModel)
    }

    @ViewBuilder
    private func recommendation(_ plan: FuelPlan?) -> some View {
        if let plan, let range = currentRange {
            if plan.stops.isEmpty && plan.gapAt == nil {
                Section {
                    Label("Llegas sin repostar: te alcanza para unos \(Int(range / 1000)) km.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    if let best = cheapest.first { highlight(best) }
                } header: {
                    Text("Si quieres repostar de camino")
                }
            } else {
                Section {
                    ForEach(Array(plan.stops.enumerated()), id: \.element.id) { index, stop in
                        highlight(stop, number: plan.stops.count > 1 ? index + 1 : nil)
                    }
                    if let gap = plan.gapAt {
                        Label("Ojo: desde el km \(Int(gap / 1000)) no hay gasolineras de la ruta a tu alcance. Reposta antes o amplía el desvío.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text(plan.stops.count > 1 ? "Tus paradas recomendadas" : "Parada recomendada")
                } footer: {
                    Text("Se deja un 10 % de margen y se supone que llenas en cada parada.")
                }
            }
        } else if let best = cheapest.first {
            Section {
                highlight(best)
            } header: {
                Text("La que más compensa")
            } footer: {
                Text("Para saber dónde parar, indica cuánto llevas en las opciones del viaje.")
            }
        }
    }

    private func highlight(_ stop: RouteStop, number: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let number {
                Text("Parada \(number)").font(.caption.bold()).foregroundStyle(.secondary)
            }
            NavigationLink(destination: detail(stop)) { row(stop) }
            if let average = averagePrice {
                let saving = RoutePlanner.saving(stop, average: average, liters: viewModel.fuelTankLiters,
                                                 consumption: viewModel.consumption, roadMeters: model.detours[stop.id])
                if saving >= 1 {
                    Label("Ahorras unos \(Int(saving.rounded())) € frente a la media de la ruta", systemImage: "eurosign.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.accentColor)
                }
            }
            StopToggleButton(model: model, station: stop.station)
            navigationButton(stop)
        }
        .padding(.vertical, 4)
    }

    private func detail(_ stop: RouteStop) -> some View {
        GasolineraDetailView(gasolinera: stop.station, trip: model)
    }

    @ViewBuilder
    private func navigationButton(_ stop: RouteStop) -> some View {
        if let destination = model.destination {
            StopNavigationButton(stations: model.stations(including: stop.station), origin: model.origin?.coordinate,
                                 destination: destination.coordinate, avoidTolls: avoidTolls)
        }
    }

    @ViewBuilder
    private var myStopsSection: some View {
        let mine = model.myStops
        if !mine.isEmpty, let destination = model.destination {
            Section {
                ForEach(mine) { stop in
                    NavigationLink(destination: detail(stop)) { row(stop) }
                        .swipeActions {
                            Button("Quitar", role: .destructive) { model.toggleStop(stop.id) }
                        }
                }
                if let range = currentRange,
                   let gap = RoutePlanner.shortfall(length: model.path.length, stops: mine, currentRange: range, fullRange: fullRange) {
                    Label("Con estas paradas te quedarías sin margen hacia el km \(Int(gap / 1000)).",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                StopNavigationButton(stations: mine.map(\.station), origin: model.origin?.coordinate,
                                     destination: destination.coordinate, avoidTolls: avoidTolls)
                Button("Quitar todas y ver la recomendación", role: .destructive) {
                    model.chosen = []
                    model.selectedStretch = nil
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
            } header: {
                Text("Tus paradas")
            } footer: {
                Text("Desliza una parada para quitarla.")
            }
        }
    }

    private func list(_ stops: [RouteStop], title: String) -> some View {
        Section {
            Picker("Orden", selection: $order) {
                ForEach(RouteOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            ForEach(order == .cost ? Array(stops.sorted { cost($0) < cost($1) }.prefix(30)) : stops) { stop in
                NavigationLink(destination: detail(stop)) {
                    row(stop)
                }
                .swipeActions {
                    Button(model.chosen.contains(stop.id) ? "Quitar" : "Añadir parada") { model.toggleStop(stop.id) }
                        .tint(model.chosen.contains(stop.id) ? .red : .accentColor)
                }
            }
        } header: {
            Text(title)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Toca una gasolinera para ver su ficha y añadirla como parada. El coste incluye el depósito y el desvío de ida y vuelta.")
                if currentRange != nil {
                    Text("El alcance supone que llenas el depósito en cada parada que añades.")
                }
            }
        }
    }

    /// Metros que se pueden recorrer con lo que hay en el depósito
    private var currentRange: Double? {
        model.fuelLevel.map { $0 * fullRange }
    }

    private var fullRange: Double {
        viewModel.fuelTankLiters / viewModel.consumption * 100_000
    }

    private var fuelPlan: FuelPlan? {
        currentRange.map {
            RoutePlanner.plan(length: model.path.length, stops: model.openStops, currentRange: $0, fullRange: fullRange, cost: cost)
        }
    }

    private var averagePrice: Double? {
        model.stops.isEmpty ? nil : model.stops.map(\.price).reduce(0, +) / Double(model.stops.count)
    }

    private var cheapest: [RouteStop] {
        model.openStops.sorted { cost($0) < cost($1) }
    }

    private func cost(_ stop: RouteStop) -> Double {
        RefuelCost.total(price: stop.price, liters: viewModel.fuelTankLiters, distanceMeters: stop.offset,
                         consumption: viewModel.consumption, roadMeters: model.detours[stop.id])
    }

    private func row(_ stop: RouteStop) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(stop.station.rotulo).font(.headline).lineLimit(1)
                Text(stop.station.localidadLegible).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text("Km \(Int(stop.along / 1000)) · a \(Format.distance(model.detours[stop.id] ?? stop.offset)) de la ruta")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                reachWarning(stop)
                if model.chosen.contains(stop.id) {
                    Label("En tus paradas", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                closedWarning(stop)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.price(stop.price)).font(.title3.bold().monospacedDigit())
                Text("≈ \(Format.euros(cost(stop)))").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Se comprueba a la hora a la que se llegará, no a la de ahora
    @ViewBuilder
    private func closedWarning(_ stop: RouteStop) -> some View {
        if let arrival = model.arrival(at: stop.along) {
            if stop.station.isOpen(at: arrival) == false {
                Text("Cerrada cuando llegues (sobre las \(arrival.formatted(date: .omitted, time: .shortened)))")
                    .font(.caption).foregroundStyle(.red)
            }
        } else if stop.station.isOpen() == false {
            Text("Cerrada ahora").font(.caption).foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private func reachWarning(_ stop: RouteStop) -> some View {
        if let reach = model.reach(to: stop.along, liters: viewModel.fuelTankLiters, consumption: viewModel.consumption) {
            FuelReachLabel(status: reach.status(at: stop.along))
        }
    }

    private func field(_ prompt: String, text: Binding<String>, field: Field) -> some View {
        HStack {
            Image(systemName: field == .origin ? "circle.circle" : "flag.checkered")
                .foregroundStyle(.secondary)
            TextField(prompt, text: text)
                .focused($focus, equals: field)
                .autocorrectionDisabled()
                .onChange(of: text.wrappedValue) { _, value in
                    guard focus == field else { return }
                    places.update(value)
                    // Al editar se descarta el sitio elegido antes
                    if field == .origin { model.origin = nil } else { model.destination = nil }
                }
            if !text.wrappedValue.isEmpty {
                Button {
                    text.wrappedValue = ""
                    if field == .origin { model.origin = nil } else { model.destination = nil }
                    clear()
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Borrar")
            }
        }
    }

    private func choose(_ suggestion: MKLocalSearchCompletion) {
        let target = focus
        focus = nil
        places.update("")
        Task {
            guard let place = await places.resolve(suggestion) else {
                model.message = "No se pudo localizar ese lugar."
                return
            }
            if target == .origin {
                model.origin = place
                model.originText = place.name
            } else {
                model.destination = place
                model.destinationText = place.name
            }
            // La ruta anterior deja de valer; se busca al pulsar el botón
            clear()
        }
    }

    private func clear() {
        task?.cancel()
        model.stopsTask?.cancel()
        model.detourTask?.cancel()
        model.tracker.stop()
        model.detours = [:]
        model.route = nil
        model.fastest = nil
        model.tollFree = nil
        model.stops = []
        model.chosen = []
        model.path = RoutePath([])
        model.selectedStretch = nil
        model.message = nil
        model.isLoading = false
    }

    private func calculate() {
        clear()
        guard let destination = model.destination else { return }
        isEditing = false
        guard let start = model.origin?.coordinate ?? viewModel.userLocation else {
            model.message = "Activa la ubicación o escribe un origen."
            return
        }
        model.isLoading = true
        task = Task {
            func directions(_ tolls: MKDirections.RoutePreference) async -> MKRoute? {
                let request = MKDirections.Request()
                request.source = MKMapItem(placemark: MKPlacemark(coordinate: start))
                request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
                request.transportType = .automobile
                request.tollPreference = tolls
                return try? await MKDirections(request: request).calculate().routes.first
            }
            let fastest = await directions(.any)
            var free: MKRoute?
            if fastest?.hasTolls == true, let other = await directions(.avoid),
               !other.hasTolls || abs(other.distance - (fastest?.distance ?? 0)) > 1000 {
                free = other
            }
            if Task.isCancelled { return }
            model.isLoading = false
            if let fastest {
                model.fastest = fastest
                model.tollFree = free
                useRoute()
            } else {
                model.message = "No se pudo calcular la ruta. Comprueba la conexión."
            }
        }
    }

    private func findStops() {
        guard let polyline = model.route?.polyline else { return }
        var coordinates = [CLLocationCoordinate2D](repeating: .init(), count: polyline.pointCount)
        polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: polyline.pointCount))
        let stations = viewModel.gasolineras
        let fuel = viewModel.selectedFuelType
        let offset = maxOffset
        let path = coordinates
        model.path = RoutePath(coordinates)
        model.stopsTask?.cancel()
        model.stopsTask = Task {
            let stops = await Task.detached(priority: .userInitiated) {
                RouteMatcher.stops(along: path, stations: stations, fuel: fuel, maxOffset: offset)
            }.value
            if !Task.isCancelled {
                model.stops = stops
                refineDetours()
            }
        }
    }

    /// Las que pueden acabar siendo la recomendación: se les calcula el desvío real
    private func detourCandidates() -> [RouteStop] {
        var wanted = Array(cheapest.prefix(5))
        wanted += currentStretches.compactMap(\.best)
        wanted += fuelPlan?.stops ?? []
        var seen = Set<String>()
        return wanted.filter { seen.insert($0.id).inserted }
    }

    /// Pide al navegador de Apple la distancia real hasta las candidatas; dos pasadas por si cambia el orden
    private func refineDetours() {
        model.detourTask?.cancel()
        model.detourTask = Task {
            for _ in 0..<2 {
                let missing = detourCandidates().filter { model.detours[$0.id] == nil }
                if missing.isEmpty { return }
                for stop in missing {
                    guard !Task.isCancelled, let from = model.path.coordinate(at: stop.along) else { return }
                    if let meters = await roadDistance(from: from, to: stop.station.coordinate), !Task.isCancelled {
                        model.detours[stop.id] = meters
                    }
                }
            }
        }
    }

    private func roadDistance(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> Double? {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        request.transportType = .automobile
        return try? await MKDirections(request: request).calculate().routes.first?.distance
    }

    private func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }
}

/// Activa el seguimiento del viaje: la próxima parada y los km que faltan en la pantalla de bloqueo
struct TripTrackingRow: View {
    @ObservedObject var tracker: TripTracker
    let stops: [RouteStop]
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if tracker.isActive {
                Label(status, systemImage: "location.fill")
                    .font(.subheadline.weight(.semibold))
                Button("Dejar de seguir el viaje", role: .destructive) { tracker.stop() }
                    .font(.subheadline)
            } else {
                Button(action: start) {
                    Label("Seguir el viaje", systemImage: "location.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(stops.isEmpty)
                Text("Verás la próxima parada y los km que faltan en la pantalla de bloqueo mientras navegas con tu aplicación. Usa la ubicación en segundo plano.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let message = tracker.message {
                Text(message).font(.caption).foregroundStyle(.orange)
            }
        }
        .buttonStyle(.borderless)
    }

    private var status: String {
        guard let progress = tracker.progress else { return "Buscando tu posición…" }
        if progress.isOffRoute { return "Fuera de la ruta" }
        guard let next = progress.next, let meters = progress.metersToNext else { return "Sin más paradas en la ruta" }
        return "Próxima: \(Format.placeName(next.station.rotulo)), en \(Format.distance(meters))"
    }
}
