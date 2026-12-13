import WidgetKit
import SwiftUI
import AppIntents

struct StationsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    /// Combustible que muestra este widget: el elegido o, sin elegir, el de la app
    let fuel: String?
}

struct StationsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StationsEntry {
        StationsEntry(date: Date(), snapshot: .sample, fuel: WidgetSnapshot.sample.fuel)
    }

    func snapshot(for configuration: FuelWidgetIntent, in context: Context) async -> StationsEntry {
        entry(WidgetSnapshot.load() ?? (context.isPreview ? .sample : nil), configuration)
    }

    func timeline(for configuration: FuelWidgetIntent, in context: Context) async -> Timeline<StationsEntry> {
        var snapshot = WidgetSnapshot.load()
        if let current = snapshot, Date().timeIntervalSince(current.updated) > 60 * 60 {
            snapshot = await refreshed(current)
            snapshot?.save()
        }
        let next = Date(timeIntervalSinceNow: 3 * 60 * 60)
        return Timeline(entries: [entry(snapshot, configuration)], policy: .after(next))
    }

    private func entry(_ snapshot: WidgetSnapshot?, _ configuration: FuelWidgetIntent) -> StationsEntry {
        StationsEntry(date: Date(), snapshot: snapshot, fuel: configuration.fuel?.rawValue ?? snapshot?.fuel)
    }

    /// Actualiza los precios de las gasolineras mostradas sin abrir la app
    private func refreshed(_ snapshot: WidgetSnapshot) async -> WidgetSnapshot {
        var lists: [String: [WidgetSnapshot.Station]] = [snapshot.fuel: snapshot.nearby + snapshot.favorites]
        for (fuel, stations) in (snapshot.nearbyByFuel ?? [:]) { lists[fuel, default: []] += stations }
        for (fuel, stations) in (snapshot.favoritesByFuel ?? [:]) { lists[fuel, default: []] += stations }
        var fetched: [String: Gasolinera] = [:]
        var complete = true
        for municipality in Set(lists.values.flatMap { $0 }.compactMap(\.municipalityID)) {
            guard let stations = try? await APIService.shared.fetchGasolineras(municipality: municipality) else {
                complete = false
                continue
            }
            for station in stations { fetched[station.id] = station }
        }
        func update(_ list: [WidgetSnapshot.Station], fuel: String) -> [WidgetSnapshot.Station] {
            guard let type = FuelType(rawValue: fuel) else { return list }
            return list.map {
                var station = $0
                station.price = fetched[$0.id]?.price(for: type) ?? $0.price
                return station
            }
        }
        var result = snapshot
        result.nearby = update(snapshot.nearby, fuel: snapshot.fuel).sorted { $0.price < $1.price }
        result.favorites = update(snapshot.favorites, fuel: snapshot.fuel)
        result.nearbyByFuel = snapshot.nearbyByFuel?.reduce(into: [:]) { $0[$1.key] = update($1.value, fuel: $1.key).sorted { $0.price < $1.price } }
        result.favoritesByFuel = snapshot.favoritesByFuel?.reduce(into: [:]) { $0[$1.key] = update($1.value, fuel: $1.key) }
        // Si algo falla, se conserva la fecha antigua para no aparentar que está al día
        if complete { result.updated = Date() }
        return result
    }
}

struct StationsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StationsEntry
    let showsFavorites: Bool

    private var stations: [WidgetSnapshot.Station] {
        guard let snapshot = entry.snapshot else { return [] }
        return showsFavorites ? snapshot.favorites(for: entry.fuel) : snapshot.nearby(for: entry.fuel)
    }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, let first = stations.first {
                switch family {
                case .accessoryCircular:
                    VStack(spacing: 0) {
                        if let fuel = entry.fuel.flatMap(FuelType.init(rawValue:)) { MDIcon(name: fuel.iconName, size: 12) }
                        Text(first.price.formatted(.number.precision(.fractionLength(3)).locale(Locale(identifier: "es_ES"))))
                            .font(.caption.bold().monospacedDigit())
                            .minimumScaleFactor(0.6)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(first.name), \(entry.fuel ?? snapshot.fuel), \(displayPrice(first.price, snapshot: snapshot))")
                case .accessoryInline:
                    Text("\(first.name) \(displayPrice(first.price, snapshot: snapshot))")
                case .accessoryRectangular:
                    VStack(alignment: .leading) {
                        Text(first.name).font(.headline).lineLimit(1)
                        Text(displayPrice(first.price, snapshot: snapshot)).font(.title3.bold())
                        Text(entry.fuel ?? snapshot.fuel).font(.caption2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                case .systemMedium:
                    VStack(alignment: .leading, spacing: 8) {
                        header(snapshot)
                        ForEach(stations.prefix(3)) { station in
                            Link(destination: DeepLink.station(station.id)) {
                                HStack {
                                    Text(station.name).font(.subheadline).lineLimit(1)
                                    Spacer()
                                    Text(displayPrice(station.price, snapshot: snapshot)).font(.subheadline.bold().monospacedDigit())
                                }
                                .foregroundStyle(Color.primary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                default:
                    VStack(alignment: .leading, spacing: 4) {
                        header(snapshot)
                        Spacer(minLength: 0)
                        Text(displayPrice(first.price, snapshot: snapshot)).font(.title.bold().monospacedDigit()).minimumScaleFactor(0.7)
                        Text(first.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(first.distance.map { "\(Format.distance($0)) · \(first.town)" } ?? first.town)
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 6) {
                    if showsFavorites {
                        Image(systemName: "heart").accessibilityHidden(true)
                    } else {
                        MDIcon(name: "gas-station", size: 24).accessibilityHidden(true)
                    }
                    Text(emptyText)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .widgetURL(stations.first.map { DeepLink.station($0.id) })
        .containerBackground(.background, for: .widget)
    }

    private var emptyText: String {
        // Con otro combustible puede que no haya datos hasta que se abra la app
        if entry.snapshot != nil, let fuel = entry.fuel {
            return showsFavorites ? "Sin favoritas con \(fuel)" : "Sin precios de \(fuel) cerca. Abre la app."
        }
        return showsFavorites ? "Guarda una favorita en la app" : "Abre la app para ver precios"
    }

    private func displayPrice(_ price: Double, snapshot: WidgetSnapshot) -> String {
        guard let fuel = FuelType(rawValue: entry.fuel ?? snapshot.fuel) else { return Format.price(price) }
        return Format.unitPrice(price, fuel: fuel)
    }

    private func header(_ snapshot: WidgetSnapshot) -> some View {
        HStack(spacing: 4) {
            if showsFavorites {
                Image(systemName: "heart.fill").foregroundStyle(.pink)
            } else if let fuel = FuelType(rawValue: entry.fuel ?? snapshot.fuel) {
                MDIcon(name: fuel.iconName, size: 13).foregroundStyle(fuel.color)
            }
            Text(entry.fuel ?? snapshot.fuel).lineLimit(1)
            Spacer(minLength: 0)
            Text(snapshot.updated, format: Calendar.current.isDateInToday(snapshot.updated)
                 ? .dateTime.hour().minute() : .dateTime.day().month())
                .foregroundStyle(.secondary)
        }
        .font(.caption2.weight(.semibold))
    }
}

struct CheapestWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "CheapestWidget", intent: FuelWidgetIntent.self, provider: StationsProvider()) {
            StationsWidgetView(entry: $0, showsFavorites: false)
        }
        .configurationDisplayName("Más barata cerca")
        .description("El mejor precio alrededor de tu última ubicación.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct FavoritesWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "FavoritesWidget", intent: FuelWidgetIntent.self, provider: StationsProvider()) {
            StationsWidgetView(entry: $0, showsFavorites: true)
        }
        .configurationDisplayName("Mis favoritas")
        .description("Los precios de tus gasolineras guardadas.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

@main
struct TuGasolineraWidgets: WidgetBundle {
    var body: some Widget {
        CheapestWidget()
        FavoritesWidget()
        TripLiveActivity()
    }
}
