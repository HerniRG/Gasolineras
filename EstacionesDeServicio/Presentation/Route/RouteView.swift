import SwiftUI
import MapKit

enum RouteOrder: String, CaseIterable { case cost = "Por precio", along = "En orden de ruta" }

struct RouteView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @StateObject private var places = PlaceSearch()

    private enum Field { case origin, destination }

    /// Lo conserva la pantalla principal para no perder la ruta al cambiar de pestaña
    @ObservedObject var model: RouteModel
    /// Combustible del viaje: no depende del de la lista y el mapa, ni los cambia
    @AppStorage("routeFuelRaw") private var routeFuelRaw = ""
    private var routeFuel: FuelType { FuelType(rawValue: routeFuelRaw) ?? viewModel.selectedFuelType }
    @FocusState private var focus: Field?
    @State private var task: Task<Void, Never>?
    @State private var showsFullMap = false
    @State private var isEditing = false
    @AppStorage(SettingsKey.routeOrder) private var order = RouteOrder.cost
    @AppStorage(SettingsKey.avoidTolls) private var avoidTolls = false

    var body: some View {
        List {
            if model.route != nil && !isEditing {
                summary
            } else {
                form
            }

            // Con solo la zona cargada, una ruta larga puede salir sin gasolineras aunque las haya
            if viewModel.isPartial && model.route != nil {
                Label(viewModel.isRefreshing
                      ? "Cargando el resto de España. Al terminar, las paradas se actualizarán."
                      : "Solo se han cargado las gasolineras de tu zona: puede que falten paradas en el camino.",
                      systemImage: viewModel.isRefreshing ? "arrow.down.circle" : "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
        // Un viaje que quedó a medias se vuelve a calcular al entrar
        .onAppear {
            if model.restoring != nil && model.route == nil && !model.isLoading { calculate() }
        }
        // La portada se presenta desde la lista: una sección fuera de pantalla no llegaría a mostrarla
        .fullScreenCover(isPresented: $showsFullMap) {
            fullMap(currentStretches, plan: fuelPlan)
        }
        // Al cambiar lo que queda en el depósito se vuelve a la recomendación
        .onChange(of: model.fuelLevel) {
            model.selectedStretch = nil
            model.tracker.update(stops: trackedStops)
            model.saveTrip()
        }
        .onChange(of: model.chosen) {
            model.tracker.update(stops: trackedStops)
            model.saveTrip()
        }
        // Si una resulta estar fuera de la ruta cambia la recomendación, también la del viaje en curso
        .onChange(of: model.detours) { model.tracker.update(stops: trackedStops) }
        // Cualquier cambio en lo que se propone se comprueba
        .onChange(of: detourCandidates().map(\.id)) {
            if !model.isMeasuring { refineDetours() }
        }
        .onChange(of: avoidTolls) { useRoute() }
        .onChange(of: routeFuelRaw) { findStops() }
        .onChange(of: viewModel.selectedFuelType) { if routeFuelRaw.isEmpty { findStops() } }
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

        Section {
            DisclosureGroup {
                tripOptions
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Opciones del viaje")
                    Text(tripSettings)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var tripOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            options
            Text("¿Cuánto llevas en el depósito?").font(.subheadline)
            fuelLevelPicker
            if let range = currentRange {
                Text("Autonomía aproximada: \(Int(range / 1000)) km.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Quitar este dato") { model.fuelLevel = nil }
                    .buttonStyle(.borderless)
            } else {
                Text("Opcional. Sirve para calcular dónde parar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                                    fuel: routeFuel.displayName)
            }
            DisclosureGroup {
                tripOptions
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Opciones del viaje")
                    Text(tripSettings)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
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
        // Una medida a medias de la ruta anterior no debe colarse en la nueva
        model.cancelDetours()
        model.detours = [:]
        findStops()
    }

    private var tripSettings: String {
        var parts = [routeFuel.displayName]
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
        Picker("Combustible", selection: Binding(get: { routeFuel }, set: { routeFuelRaw = $0.rawValue })) {
            ForEach(viewModel.availableFuels) { Text($0.displayName).tag($0) }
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
        model.forgetTrip()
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


        if model.onRouteStops.isEmpty {
            Text("No hay gasolineras con ese combustible en tu camino.")
                .foregroundStyle(.secondary)
            routeMapSection(stretches, plan: plan)
        } else if let selected {
            myStopsSection
            Section("La mejor entre el km \(Int(selected.start / 1000)) y el \(Int(selected.end / 1000))") {
                Button { model.selectedStretch = nil } label: {
                    Label("Volver a toda la ruta", systemImage: "chevron.backward")
                }
                if let best = selected.best {
                    highlight(best)
                    checkingNote([best])
                } else {
                    Text("No hay gasolineras en este tramo.").foregroundStyle(.secondary)
                }
            }
            routeMapSection(stretches, plan: plan)
            list(model.onRouteStops.filter { $0.along >= selected.start && $0.along <= selected.end }, title: "En este tramo")
        } else {
            // Con paradas propias la recomendación solo competiría con ellas
            if model.myStops.isEmpty {
                recommendation(plan)
            } else {
                myStopsSection
                missingStopsSection(plan)
            }
            routeMapSection(stretches, plan: plan)
            list(model.onRouteStops, title: "En la ruta")
        }
    }

    private func routeMapSection(_ stretches: [RouteStretch], plan: FuelPlan?) -> some View {
        Section {
            map(stretches, plan: plan, selected: $model.selectedStretch)
                .frame(height: 320)
                .overlay(alignment: .topTrailing) {
                    Button { showsFullMap = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .frame(width: 44, height: 44)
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
    }

    private func map(_ stretches: [RouteStretch], plan: FuelPlan?, selected: Binding<Int?>) -> some View {
        RouteMap(path: model.path, stretches: stretches, plan: wholeTrip(plan),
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
                                checkingNote([best])
                                StopToggleButton(model: model, station: best.station)
                                    .disabled(model.isChecking([best]) && !model.chosen.contains(best.id))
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
                    if let best = cheapest.first {
                        highlight(best)
                        checkingNote([best])
                    }
                } header: {
                    Text("Si quieres repostar de camino")
                }
            } else {
                Section {
                    ForEach(Array(plan.stops.enumerated()), id: \.element.id) { index, stop in
                        // Con varias, navegar a una sola se saltaría las demás
                        highlight(stop, number: plan.stops.count > 1 ? index + 1 : nil, navigates: plan.stops.count == 1, planned: true)
                    }
                    checkingNote(plan.stops)
                    gapWarning(plan)
                    if plan.stops.count > 1, let destination = model.destination {
                        addAllButton("Usar estas \(min(plan.stops.count, model.freeStops)) paradas", stops: plan.stops)
                        StopNavigationButton(stations: plan.stops.prefix(StopNavigation.maxStops).map(\.station),
                                             origin: model.origin?.coordinate, destination: destination.coordinate,
                                             avoidTolls: avoidTolls)
                            .disabled(model.isChecking(plan.stops))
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
                checkingNote([best])
            } header: {
                Text("La que más compensa")
            } footer: {
                Text("Para saber dónde parar, indica cuánto llevas en las opciones del viaje.")
            }
        }
    }

    /// Con paradas ya elegidas, las que todavía hacen falta para llegar
    @ViewBuilder
    private func missingStopsSection(_ plan: FuelPlan?) -> some View {
        if let plan, !plan.stops.isEmpty || plan.gapAt != nil || plan.truncated {
            let trip = wholeTrip(plan)
            Section {
                ForEach(plan.stops) { stop in
                    highlight(stop, number: trip.firstIndex { $0.id == stop.id }.map { $0 + 1 }, navigates: false, planned: true)
                }
                checkingNote(plan.stops)
                gapWarning(plan)
                if min(plan.stops.count, model.freeStops) > 1 {
                    addAllButton("Añadir las \(min(plan.stops.count, model.freeStops))", stops: plan.stops)
                }
            } header: {
                Text("Para completar el viaje")
            } footer: {
                Text("Se deja un 10 % de margen y se supone que llenas en cada parada.")
            }
        }
    }

    /// Las elegidas y las que faltan, en orden de paso
    private func wholeTrip(_ plan: FuelPlan?) -> [RouteStop] {
        (model.myStops + (plan?.stops ?? [])).sorted { $0.along < $1.along }
    }

    @ViewBuilder
    private func gapWarning(_ plan: FuelPlan) -> some View {
        if let gap = plan.gapAt {
            Label("Ojo: desde el km \(Int(gap / 1000)) no hay gasolineras en tu camino a tu alcance. Reposta antes de ese punto.",
                  systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        if plan.truncated {
            Label("Harían falta más de \(RoutePlanner.maxPlanStops) paradas. Revisa el depósito y el consumo de tu vehículo.",
                  systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }

    /// Mientras se comprueban las propuestas, y si no se ha podido hacer
    @ViewBuilder
    private func checkingNote(_ stops: [RouteStop]) -> some View {
        if model.isChecking(stops) {
            HStack(spacing: 8) {
                ProgressView()
                Text("Comprobando que no tengas que salir de la ruta…").font(.subheadline).foregroundStyle(.secondary)
            }
        } else if stops.contains(where: { model.detours[$0.id] == nil }) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Aún sin comprobar si hay que salir de la ruta. Míralo antes de ir.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
                Button("Reintentar") { refineDetours() }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
            }
        }
    }

    private func addAllButton(_ title: String, stops: [RouteStop]) -> some View {
        Button {
            model.addStops(stops)
        } label: {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(model.isChecking(stops))
    }

    /// `planned`: forma parte del plan, que ya cuenta con repostar en las anteriores
    private func highlight(_ stop: RouteStop, number: Int? = nil, navigates: Bool = true, planned: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let number {
                Text("Parada \(number)").font(.caption.bold()).foregroundStyle(.secondary)
            }
            NavigationLink(destination: detail(stop)) { row(stop, warnsReach: !planned) }
            savingNote(stop)
            StopToggleButton(model: model, station: stop.station)
                .disabled(model.isChecking([stop]) && !model.chosen.contains(stop.id))
            if navigates { navigationButton(stop) }
        }
        .padding(.vertical, 4)
    }

    /// Lo que se ahorra frente a la media de la ruta y lo que cuesta en tiempo desviarse
    @ViewBuilder
    private func savingNote(_ stop: RouteStop) -> some View {
        let saving = averagePrice.map {
            RoutePlanner.saving(stop, average: $0, liters: viewModel.fuelTankLiters,
                                consumption: viewModel.consumption, roadMeters: roadMeters(stop))
        }
        if let saving, saving >= 1 {
            Label("Ahorras unos \(Int(saving.rounded())) € frente a la media de la ruta", systemImage: "eurosign.circle.fill")
                .font(.subheadline)
                .foregroundStyle(Color.accentColor)
        }
    }

    private func detail(_ stop: RouteStop) -> some View {
        GasolineraDetailView(gasolinera: stop.station, trip: model, fuelOverride: routeFuel)
    }

    private func navigationButton(_ stop: RouteStop) -> some View {
        StopNavigation.Toward(model: model, stop: stop)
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
                checkingNote(mine)
                let pending = model.ahead(mine, from: viewModel.userLocation)
                if !pending.isEmpty {
                    StopNavigationButton(stations: pending.map(\.station), origin: model.origin?.coordinate,
                                         destination: destination.coordinate, avoidTolls: avoidTolls)
                }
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
                Text("Toca una gasolinera para ver su ficha y añadirla como parada. Son las que están junto a tu ruta.")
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
            RoutePlanner.plan(length: model.path.length, stops: model.openStops, chosen: model.myStops,
                              currentRange: $0, fullRange: fullRange, cost: cost)
        }
    }

    private var averagePrice: Double? {
        let stops = model.onRouteStops
        return stops.isEmpty ? nil : stops.map(\.price).reduce(0, +) / Double(stops.count)
    }

    private var cheapest: [RouteStop] {
        model.openStops.sorted { cost($0) < cost($1) }
    }

    private func cost(_ stop: RouteStop) -> Double {
        RefuelCost.total(price: stop.price, liters: viewModel.fuelTankLiters, distanceMeters: stop.offset,
                         consumption: viewModel.consumption, roadMeters: roadMeters(stop))
    }

    /// Como un trayecto de ida; sin comprobar se supone que está en la ruta
    private func roadMeters(_ stop: RouteStop) -> Double {
        (model.detours[stop.id]?.extraMeters ?? 0) / 2
    }

    private func row(_ stop: RouteStop, warnsReach: Bool = true) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    BrandBadge(brand: stop.station.brand, size: 26)
                    Text(stop.station.rotulo).font(.headline).lineLimit(1)
                }
                Text(stop.station.localidadLegible).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(routeNote(stop))
                    .font(.caption)
                    .foregroundStyle(model.detours[stop.id]?.isOnRoute == false ? Color.orange : Color.secondary)
                if warnsReach { reachWarning(stop) }
                if model.chosen.contains(stop.id) {
                    Label("En tus paradas", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                closedWarning(stop)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.unitPrice(stop.price, fuel: routeFuel)).font(.title3.bold().monospacedDigit())
                ListPriceText(list: stop.station.listPrice(for: routeFuel), price: stop.price)
                Text("≈ \(Format.euros(cost(stop)))").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func routeNote(_ stop: RouteStop) -> String {
        let km = "Km \(Int(stop.along / 1000))"
        guard let detour = model.detours[stop.id], !detour.isOnRoute else { return km }
        return "\(km) · hay que salir de la ruta (+\(Format.distance(detour.extraMeters)))"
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
                .accessibilityLabel(field == .origin ? "Origen" : "Destino")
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
                    model.forgetTrip()
                    clear()
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(field == .origin ? "Borrar origen" : "Borrar destino")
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
        model.cancelDetours()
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
        // Al recuperar un viaje se sale del mismo sitio, no de donde se esté ahora
        let saved = model.restoring.flatMap { $0.destination.place == destination ? $0.start.coordinate : nil }
        guard let start = model.origin?.coordinate ?? saved ?? viewModel.userLocation else {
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
                // Si Apple pide esperar por tantas consultas seguidas, se espera en vez de dar error
                for _ in 0..<8 where !Task.isCancelled {
                    do {
                        return try await MKDirections(request: request).calculate().routes.first
                    } catch {
                        guard (error as? MKError)?.code == .loadingThrottled else { return nil }
                        try? await Task.sleep(for: .seconds(10))
                    }
                }
                return nil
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
                model.start = start
                useRoute()
                model.finishRestoring()
                model.saveTrip()
            } else {
                model.message = "No se pudo calcular la ruta. Comprueba la conexión."
            }
        }
    }

    private func findStops() {
        guard let polyline = model.route?.polyline else { return }
        var coordinates = [CLLocationCoordinate2D](repeating: .init(), count: polyline.pointCount)
        polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: polyline.pointCount))
        let stations = viewModel.routeStations
        let fuel = routeFuel
        let path = coordinates
        model.path = RoutePath(coordinates)
        model.stopsTask?.cancel()
        model.stopsTask = Task {
            let stops = await Task.detached(priority: .userInitiated) {
                RouteMatcher.stops(along: path, stations: stations, fuel: fuel, maxOffset: RouteMatcher.nearRoute)
            }.value
            if !Task.isCancelled {
                model.stops = stops
                // La actividad en curso guarda los precios que tenía
                model.tracker.update(stops: trackedStops)
                refineDetours()
            }
        }
    }

    /// Lo que se está proponiendo y por tanto hay que comprobar por carretera
    private func detourCandidates() -> [RouteStop] {
        let stretch = currentStretches.first { $0.id == model.selectedStretch }
        // Si para llegar a la que se está mirando hay que repostar antes, esas paradas también se proponen
        let refuels = stretch?.best.map {
            model.refuels(before: $0, liters: viewModel.fuelTankLiters, consumption: viewModel.consumption)
        } ?? []
        return RoutePlanner.toCheck(chosen: model.myStops + refuels, focused: stretch?.best, plan: fuelPlan?.stops ?? [],
                                    cheapest: cheapest)
    }

    private func refineDetours() {
        model.refineDetours(candidates: detourCandidates)
    }

    private func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }
}
