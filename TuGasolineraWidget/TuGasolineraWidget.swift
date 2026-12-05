import WidgetKit
import SwiftUI

struct StationsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct StationsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StationsEntry {
        StationsEntry(date: Date(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (StationsEntry) -> Void) {
        completion(StationsEntry(date: Date(), snapshot: WidgetSnapshot.load() ?? (context.isPreview ? .sample : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StationsEntry>) -> Void) {
        Task {
            var snapshot = WidgetSnapshot.load()
            if let current = snapshot, Date().timeIntervalSince(current.updated) > 60 * 60 {
                snapshot = await refreshed(current)
                snapshot?.save()
            }
            let next = Date(timeIntervalSinceNow: 3 * 60 * 60)
            completion(Timeline(entries: [StationsEntry(date: Date(), snapshot: snapshot)], policy: .after(next)))
        }
    }

    /// Actualiza los precios de las gasolineras mostradas sin abrir la app
    private func refreshed(_ snapshot: WidgetSnapshot) async -> WidgetSnapshot {
        guard let fuel = FuelType(rawValue: snapshot.fuel) else { return snapshot }
        let shown = snapshot.nearby + snapshot.favorites
        var prices: [String: Double] = [:]
        var complete = true
        for municipality in Set(shown.compactMap(\.municipalityID)) {
            guard let stations = try? await APIService.shared.fetchGasolineras(municipality: municipality) else {
                complete = false
                continue
            }
            for station in stations { prices[station.id] = station.price(for: fuel) }
        }
        func update(_ list: [WidgetSnapshot.Station]) -> [WidgetSnapshot.Station] {
            list.map { var station = $0; station.price = prices[station.id] ?? station.price; return station }
        }
        var result = snapshot
        result.nearby = update(snapshot.nearby).sorted { $0.price < $1.price }
        result.favorites = update(snapshot.favorites)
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
        (showsFavorites ? entry.snapshot?.favorites : entry.snapshot?.nearby) ?? []
    }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, let first = stations.first {
                switch family {
                case .accessoryRectangular:
                    VStack(alignment: .leading) {
                        Text(first.name).font(.headline).lineLimit(1)
                        Text(Format.price(first.price)).font(.title3.bold())
                        Text(snapshot.fuel).font(.caption2)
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
                                    Text(Format.price(station.price)).font(.subheadline.bold().monospacedDigit())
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
                        Text(Format.price(first.price)).font(.title.bold().monospacedDigit()).minimumScaleFactor(0.7)
                        Text(first.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(first.distance.map { "\(Format.distance($0)) · \(first.town)" } ?? first.town)
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 6) {
                    if showsFavorites {
                        Image(systemName: "heart")
                    } else {
                        MDIcon(name: "gas-station", size: 24)
                    }
                    Text(showsFavorites ? "Guarda una favorita en la app" : "Abre la app para ver precios")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .widgetURL(stations.first.map { DeepLink.station($0.id) })
        .containerBackground(.background, for: .widget)
    }

    private func header(_ snapshot: WidgetSnapshot) -> some View {
        HStack(spacing: 4) {
            if showsFavorites {
                Image(systemName: "heart.fill").foregroundStyle(.pink)
            } else if let fuel = FuelType(rawValue: snapshot.fuel) {
                MDIcon(name: fuel.iconName, size: 13).foregroundStyle(fuel.color)
            }
            Text(snapshot.fuel).lineLimit(1)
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
        StaticConfiguration(kind: "CheapestWidget", provider: StationsProvider()) {
            StationsWidgetView(entry: $0, showsFavorites: false)
        }
        .configurationDisplayName("Más barata cerca")
        .description("El mejor precio alrededor de tu última ubicación.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct FavoritesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "FavoritesWidget", provider: StationsProvider()) {
            StationsWidgetView(entry: $0, showsFavorites: true)
        }
        .configurationDisplayName("Mis favoritas")
        .description("Los precios de tus gasolineras guardadas.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

@main
struct TuGasolineraWidgets: WidgetBundle {
    var body: some Widget {
        CheapestWidget()
        FavoritesWidget()
    }
}
