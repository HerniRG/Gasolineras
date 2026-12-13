import WidgetKit
import SwiftUI
import ActivityKit

struct TripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            LockScreenTripView(attributes: context.attributes, state: context.state)
                .padding()
                .activityBackgroundTint(Color(.systemBackground))
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    MDIcon(name: "gas-station", size: 22)
                }
                DynamicIslandExpandedRegion(.center) {
                    if let name = state.stopName {
                        Text(name).font(.headline).lineLimit(1)
                    } else {
                        Text("Sin más paradas").font(.headline)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let price = state.stopPrice {
                        Text(Format.price(price)).font(.headline.monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(summary(state, destination: context.attributes.destination))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                MDIcon(name: "gas-station", size: 14)
            } compactTrailing: {
                let distance = state.metersToStop.map(Format.distance) ?? Format.distance(state.metersLeft)
                Text(distance)
                    .font(.caption.monospacedDigit())
                    .accessibilityLabel(state.metersToStop == nil ? "\(distance) al destino" : "\(distance) a la próxima parada")
            } minimal: {
                MDIcon(name: "gas-station", size: 14)
            }
        }
    }
}

private func summary(_ state: TripActivityAttributes.ContentState, destination: String) -> String {
    if state.offRoute { return "Fuera de la ruta · \(Format.distance(state.metersLeft)) a \(destination)" }
    var parts: [String] = []
    if let meters = state.metersToStop { parts.append("En \(Format.distance(meters))") }
    parts.append("\(Format.distance(state.metersLeft)) a \(destination)")
    return parts.joined(separator: " · ")
}

private struct LockScreenTripView: View {
    let attributes: TripActivityAttributes
    let state: TripActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                MDIcon(name: "gas-station", size: 18).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.stopName ?? "Sin más paradas").font(.headline).lineLimit(2)
                    if let town = state.stopTown {
                        Text(town).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                if let price = state.stopPrice {
                    let fuel = FuelType(rawValue: attributes.fuel) ?? FuelType.allCases.first { $0.displayName == attributes.fuel }
                    Text(fuel.map { Format.unitPrice(price, fuel: $0) } ?? Format.price(price))
                        .font(.title3.bold().monospacedDigit())
                }
            }
            Text(summary(state, destination: attributes.destination))
                .font(.subheadline)
                .foregroundStyle(state.offRoute ? Color.orange : Color.secondary)
            if state.stopsAfter > 0 {
                Text("Después, \(state.stopsAfter) \(state.stopsAfter == 1 ? "parada más" : "paradas más")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
