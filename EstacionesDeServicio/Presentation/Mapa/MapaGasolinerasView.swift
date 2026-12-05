import SwiftUI
import MapKit

struct MapaGasolinerasView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    @State private var position: MapCameraPosition = .automatic
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var clusters: [StationCluster] = []
    @State private var selected: Gasolinera?
    @State private var cheapestIndex = 0
    /// El mapa se abrió sin ubicación y debe centrarse cuando llegue
    @State private var pendingUserCenter = false
    @State private var clusterTask: Task<Void, Never>?

    private static let spain = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 40.0, longitude: -3.7),
        span: MKCoordinateSpan(latitudeDelta: 11, longitudeDelta: 13)
    )

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(clusters) { cluster in
                Annotation("", coordinate: cluster.coordinate, anchor: cluster.single == nil ? .center : .bottom) {
                    Button { tap(cluster) } label: {
                        if let station = cluster.single {
                            PricePin(price: cluster.minPrice, tier: cluster.tier,
                                     isCheapest: viewModel.cheapestIDs.contains(station.id),
                                     isSelected: selected?.id == station.id)
                        } else {
                            ClusterBubble(cluster: cluster)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        // Deja visibles el logotipo y el aviso legal de Mapas sobre el panel inferior
        .safeAreaPadding(.bottom, 84)
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleRegion = context.region
            viewModel.lastMapRegion = context.region
            recluster()
        }
        .overlay(alignment: .bottom) { bottomPanel }
        .onAppear {
            pendingUserCenter = viewModel.lastMapRegion == nil && referenceRegion == nil
            let region = viewModel.lastMapRegion ?? referenceRegion ?? Self.spain
            position = .region(region)
        }
        .onChange(of: viewModel.selectedFuelType) { selected = nil }
        .onChange(of: viewModel.dataRevision) { recluster() }
        .onChange(of: viewModel.userLocation == nil) {
            if pendingUserCenter, let userRegion {
                pendingUserCenter = false
                position = .region(userRegion)
            }
        }
        .onChange(of: viewModel.radius) { cheapestIndex = 0 }
        .onChange(of: viewModel.place) {
            selected = nil
            cheapestIndex = 0
            if let referenceRegion { withAnimation { position = .region(referenceRegion) } }
        }
    }

    private var userRegion: MKCoordinateRegion? { region(around: viewModel.userLocation) }
    private var referenceRegion: MKCoordinateRegion? { region(around: viewModel.referenceLocation) }

    private func region(around coordinate: CLLocationCoordinate2D?) -> MKCoordinateRegion? {
        coordinate.map {
            MKCoordinateRegion(center: $0, latitudinalMeters: 4000, longitudinalMeters: 4000)
        }
    }

    private var bottomPanel: some View {
        VStack(alignment: .trailing, spacing: 10) {
            Button {
                withAnimation(.easeInOut) {
                    viewModel.explore(nil)
                    if let userRegion {
                        position = .region(userRegion)
                    } else {
                        viewModel.locationDenied ? viewModel.openSettings() : viewModel.requestLocationPermission()
                    }
                }
            } label: {
                Image(systemName: "location.fill")
                    .font(.title3)
                    .padding(14)
                    .background(.regularMaterial, in: Circle())
                    .shadow(radius: 4, y: 2)
            }
            .accessibilityLabel("Centrar en mi ubicación")

            if let selected {
                selectedCard(selected)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if !viewModel.cheapestGasolineras.isEmpty {
                cheapestButton
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .trailing)
        .animation(.spring(duration: 0.3), value: selected?.id)
    }

    private var cheapestButton: some View {
        Button(action: showNextCheapest) {
            HStack {
                Image(systemName: "star.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                VStack(alignment: .leading) {
                    Text("Más barata en \(Int(viewModel.radius)) km")
                        .font(.subheadline.weight(.semibold))
                    if let price = viewModel.cheapestGasolineras.first?.price(for: viewModel.selectedFuelType) {
                        Text("\(Format.price(price)) · \(viewModel.filteredGasolineras.count) gasolineras")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
            }
            .padding()
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .shadow(radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }

    private func selectedCard(_ station: Gasolinera) -> some View {
        HStack(alignment: .top) {
            NavigationLink(destination: GasolineraDetailView(gasolinera: station)) {
                GasolineraRow(gasolinera: station)
            }
            .buttonStyle(.plain)
            Button { selected = nil } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel("Cerrar")
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 4, y: 2)
    }

    private func tap(_ cluster: StationCluster) {
        if let station = cluster.single {
            selected = station
        } else {
            selected = nil
            var region = cluster.boundingRegion
            // Garantiza que cada toque acerque de forma apreciable
            if let current = visibleRegion, region.span.latitudeDelta > current.span.latitudeDelta / 2 {
                region.span = MKCoordinateSpan(latitudeDelta: current.span.latitudeDelta / 2,
                                               longitudeDelta: current.span.longitudeDelta / 2)
                region.center = cluster.coordinate
            }
            withAnimation(.easeInOut(duration: 0.4)) { position = .region(region) }
        }
    }

    private func showNextCheapest() {
        let cheapest = viewModel.cheapestGasolineras
        guard !cheapest.isEmpty else { return }
        let station = cheapest[cheapestIndex % cheapest.count]
        cheapestIndex += 1
        selected = station
        withAnimation(.easeInOut(duration: 0.4)) {
            position = .region(MKCoordinateRegion(center: station.coordinate,
                                                  latitudinalMeters: 1500, longitudinalMeters: 1500))
        }
    }

    private func recluster() {
        guard let region = visibleRegion else { return }
        let stations = viewModel.mapStations
        let fuel = viewModel.selectedFuelType
        clusterTask?.cancel()
        clusterTask = Task {
            let result = await Task.detached(priority: .userInitiated) {
                ClusterEngine.clusters(for: stations, fuel: fuel, region: region)
            }.value
            if !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.2)) { clusters = result }
            }
        }
    }
}
