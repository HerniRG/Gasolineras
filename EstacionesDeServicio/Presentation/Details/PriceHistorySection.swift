import SwiftUI
import Charts

struct PriceHistorySection: View {
    let gasolinera: Gasolinera
    let fuel: FuelType

    private enum State_ {
        case loading, failed, loaded([PricePoint])
    }

    @State private var state = State_.loading
    @State private var days = 30
    @State private var attempt = 0

    var body: some View {
        Section {
            switch state {
            case .loading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Consultando precios anteriores…").foregroundStyle(.secondary)
                }
            case .failed:
                Button("No se pudo cargar. Reintentar") { attempt += 1 }
            case .loaded(let all):
                content(all)
            }
        } header: {
            Text("Evolución de \(fuel.displayName)")
        }
        .task(id: "\(fuel.rawValue)-\(attempt)") { await load() }
    }

    @ViewBuilder
    private func content(_ all: [PricePoint]) -> some View {
        let points = visible(all)
        if points.count < 2 {
            Text("No hay suficientes datos anteriores de esta gasolinera.")
                .foregroundStyle(.secondary)
        } else {
            let prices = points.map(\.price)
            let average = prices.reduce(0, +) / Double(prices.count)
            let low = prices.min()!, high = prices.max()!
            let current = points.last!.price

            Picker("Periodo", selection: $days) {
                Text("7 días").tag(7)
                Text("30 días").tag(30)
            }
            .pickerStyle(.segmented)

            Label(verdict(current - average), systemImage: current <= average ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                .foregroundStyle(current <= average ? .green : .red)
                .font(.subheadline.weight(.semibold))

            Chart {
                ForEach(points) { point in
                    LineMark(x: .value("Día", point.date, unit: .day), y: .value("Precio", point.price))
                        .interpolationMethod(.stepCenter)
                }
                RuleMark(y: .value("Media", average))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .foregroundStyle(.secondary)
            }
            .chartYScale(domain: (low - 0.01)...(high + 0.01))
            .frame(height: 160)
            .padding(.vertical, 6)
            .accessibilityLabel("Precio entre \(Format.price(low)) y \(Format.price(high))")

            LabeledContent("Mínimo", value: Format.price(low))
            LabeledContent("Media", value: Format.price(average))
            LabeledContent("Máximo", value: Format.price(high))
        }
    }

    private func visible(_ all: [PricePoint]) -> [PricePoint] {
        let limit = Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: Date()))!
        return all.filter { $0.date >= limit }
    }

    private func verdict(_ difference: Double) -> String {
        if abs(difference) < 0.0005 { return "Hoy está en su media de \(days) días" }
        return "Hoy: \(Format.difference(difference)) de \(days) días"
    }

    private func load() async {
        guard let municipality = gasolinera.municipioID else {
            state = .failed
            return
        }
        state = .loading
        do {
            var points = try await PriceHistoryService.shared.history(stationID: gasolinera.id, municipality: municipality, fuel: fuel)
            if let today = gasolinera.price(for: fuel) {
                points.append(PricePoint(date: Calendar.current.startOfDay(for: Date()), price: today))
            }
            state = .loaded(points)
        } catch {
            if !Task.isCancelled { state = .failed }
        }
    }
}
