import SwiftUI
import Charts

struct PriceHistorySection: View {
    let gasolinera: Gasolinera
    let fuel: FuelType
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum State_ {
        case loading, failed
        /// `complete` es falso mientras solo han llegado los últimos 7 días
        case loaded([PricePoint], complete: Bool, failedRest: Bool)
    }

    @State private var state = State_.loading
    @State private var days = 7
    @State private var attempt = 0

    /// Alto del gráfico, reservado desde el principio para que la ficha no salte
    private let chartHeight: CGFloat = 160

    var body: some View {
        Section {
            if typeSize.isAccessibilitySize {
                periodPicker.pickerStyle(.menu)
            } else {
                periodPicker.pickerStyle(.segmented)
            }

            switch state {
            case .loading:
                waiting
            case .failed:
                retryButton
            case .loaded(let all, let complete, let failedRest):
                if days == 30 && !complete {
                    if failedRest { retryButton } else { waiting }
                } else {
                    content(all)
                }
            }
        } header: {
            Text("Evolución de \(fuel.displayName)")
        }
        .task(id: "\(fuel.rawValue)-\(attempt)") { await load() }
    }

    private var periodPicker: some View {
        Picker("Periodo", selection: $days) {
            Text("7 días").tag(7)
            Text("30 días").tag(30)
        }
    }

    private var waiting: some View {
        ProgressView("Consultando precios anteriores…")
            .frame(maxWidth: .infinity, minHeight: chartHeight + 40)
    }

    private var retryButton: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No se ha podido cargar el histórico.").foregroundStyle(.secondary)
            Button("Reintentar") { attempt += 1 }
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
        }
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

            Label(verdict(current - average), systemImage: abs(current - average) < 0.0005 ? "equal.circle.fill"
                  : (current < average ? "arrow.down.circle.fill" : "arrow.up.circle.fill"))
                .foregroundStyle(current <= average ? Color.accentColor : .red)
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
            .frame(height: typeSize.isAccessibilitySize ? chartHeight + 80 : chartHeight)
            .padding(.vertical, 6)
            .accessibilityLabel("Precio entre \(Format.unitPrice(low, fuel: fuel)) y \(Format.unitPrice(high, fuel: fuel))")

            LabeledContent("Mínimo", value: Format.unitPrice(low, fuel: fuel))
            LabeledContent("Media", value: Format.unitPrice(average, fuel: fuel))
            LabeledContent("Máximo", value: Format.unitPrice(high, fuel: fuel))
        }
    }

    private func visible(_ all: [PricePoint]) -> [PricePoint] {
        let limit = Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: Date()))!
        return all.filter { $0.date >= limit }
    }

    private func verdict(_ difference: Double) -> String {
        if abs(difference) < 0.0005 { return "Último precio en la media de \(days) días" }
        let relation = difference < 0 ? "por debajo" : "por encima"
        return "Último precio \(relation) de su media de \(days) días"
    }

    /// Primero la última semana, que llega antes; después el resto del mes
    private func load() async {
        guard let municipality = gasolinera.municipioID else {
            state = .failed
            return
        }
        state = .loading
        do {
            let week = try await history(municipality, days: 7)
            state = .loaded(week, complete: false, failedRest: false)
            do {
                state = .loaded(try await history(municipality, days: 30), complete: true, failedRest: false)
            } catch {
                if !Task.isCancelled { state = .loaded(week, complete: false, failedRest: true) }
            }
        } catch {
            if !Task.isCancelled { state = .failed }
        }
    }

    private func history(_ municipality: String, days: Int) async throws -> [PricePoint] {
        var points = try await PriceHistoryService.shared.history(stationID: gasolinera.id, municipality: municipality,
                                                                  fuel: fuel, days: days)
        // Una consulta cancelada devuelve datos a medias
        try Task.checkCancellation()
        if let today = gasolinera.listPrice(for: fuel) {
            points.append(PricePoint(date: Calendar.current.startOfDay(for: Date()), price: today))
        }
        return points
    }
}
