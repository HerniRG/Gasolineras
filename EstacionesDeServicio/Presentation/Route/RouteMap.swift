import SwiftUI
import MapKit

extension RouteStretch.Tier {
    var color: Color {
        switch self {
        case .cheap: return .green
        case .medium: return .orange
        case .expensive: return .red
        case .similar: return .blue
        case .empty: return .gray
        }
    }
}

/// Mapa de la ruta: la línea se colorea por tramos y solo se marca la mejor gasolinera de cada uno
struct RouteMap: View {
    let path: RoutePath
    let stretches: [RouteStretch]
    let plan: [RouteStop]
    /// Hasta dónde se llega con lo que hay en el depósito
    let reach: Double?
    /// Gasolineras que se marcan en los viajes sin tramos
    let extras: [RouteStop]
    @Binding var selected: Int?
    let onSelect: (RouteStop) -> Void

    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position) {
            ForEach(stretches) { stretch in
                MapPolyline(coordinates: path.slice(from: stretch.start, to: stretch.end))
                    .stroke(stretch.tier.color.opacity(selected == nil || selected == stretch.id ? 1 : 0.3),
                            style: StrokeStyle(lineWidth: selected == stretch.id ? 9 : 6, lineCap: .round, lineJoin: .round))
            }
            UserAnnotation()
            if let start = path.points.first {
                Annotation("Salida", coordinate: start) { endpoint("circle.fill") }
            }
            if let end = path.points.last {
                Annotation("Llegada", coordinate: end) { endpoint("flag.checkered") }
            }
            if let reach, reach < path.length, let point = path.coordinate(at: reach) {
                Annotation("Hasta aquí llegas", coordinate: point) {
                    Image(systemName: "fuelpump.exclamationmark.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.black.opacity(0.8), in: Circle())
                }
            }
            ForEach(markers, id: \.stop.id) { marker in
                Annotation("", coordinate: marker.stop.station.coordinate, anchor: marker.above ? .bottom : .top) {
                    Button { onSelect(marker.stop) } label: { pin(marker) }
                        .buttonStyle(.plain)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            // Siempre a mano para volver, tanto si se eligió un tramo como si se movió el mapa
            Button {
                selected = nil
                withAnimation { move() }
            } label: {
                Label("Toda la ruta", systemImage: "arrow.counterclockwise")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
        .onAppear { move() }
        .onChange(of: selected) { withAnimation { move() } }
        .onChange(of: path.length) { move() }
    }

    private struct Pin {
        let stop: RouteStop
        let color: Color
        let number: Int?
        let highlighted: Bool
        let dimmed: Bool
        let above: Bool
    }

    private var markers: [Pin] {
        var result: [Pin] = []
        let winner = (stretches.compactMap(\.best) + extras).min { $0.price < $1.price }
        func add(_ stop: RouteStop, color: Color, stretch: Int?) {
            guard !result.contains(where: { $0.stop.id == stop.id }) else { return }
            let number = plan.firstIndex { $0.id == stop.id }.map { $0 + 1 }
            let isSelected = selected != nil && selected == stretch
            result.append(Pin(stop: stop, color: color, number: number,
                              highlighted: isSelected || number != nil || (plan.isEmpty && stop.id == winner?.id),
                              dimmed: selected != nil && !isSelected,
                              above: result.count % 2 == 0))
        }
        if stretches.count > 1 {
            for stretch in stretches { if let best = stretch.best { add(best, color: stretch.tier.color, stretch: stretch.id) } }
        } else {
            for stop in extras { add(stop, color: stop.id == winner?.id ? .green : .blue, stretch: nil) }
        }
        for stop in plan {
            let stretch = stretches.first { stop.along >= $0.start && stop.along <= $0.end }
            add(stop, color: stretch?.tier.color ?? .blue, stretch: stretch?.id)
        }
        return result
    }

    private func pin(_ marker: Pin) -> some View {
        let brand = marker.stop.station.brand
        return HStack(spacing: 3) {
            if let brand { BrandBadge(brand: brand, size: 22, cornerRadius: 6) }
            if let number = marker.number {
                Image(systemName: "\(number).circle.fill")
            } else if marker.highlighted {
                Image(systemName: "star.fill")
            }
            Text(Format.price(marker.stop.price))
        }
        .font(marker.highlighted ? .subheadline.bold() : .caption.bold())
        .foregroundStyle(.white)
        .padding(.leading, brand == nil ? 7 : 3)
        .padding(.trailing, 7)
        .padding(.vertical, brand == nil ? 4 : 3)
        .background(marker.color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(.white, lineWidth: marker.highlighted ? 2.5 : 1))
        .shadow(radius: 2)
        .opacity(marker.dimmed ? 0.45 : 1)
        .padding(3)
        .accessibilityLabel("\(marker.stop.station.rotulo), \(Format.price(marker.stop.price))")
    }

    private func endpoint(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.caption2.bold())
            .foregroundStyle(.white)
            .padding(5)
            .background(Color.accentColor, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 1.5))
    }

    /// Encuadra el tramo elegido o la ruta entera
    private func move() {
        let stretch = selected.flatMap { id in stretches.first { $0.id == id } }
        var points = stretch.map { path.slice(from: $0.start, to: $0.end) } ?? path.points
        if let best = stretch?.best { points.append(best.station.coordinate) }
        guard !points.isEmpty else { return }
        let rect = points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 0, height: 0))) }
        let margin = max(rect.width, rect.height, 4000) * 0.2
        position = .rect(rect.insetBy(dx: -margin, dy: -margin))
    }
}

/// Selector de tramos bajo el mapa
struct StretchBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stretches: [RouteStretch]
    @Binding var selected: Int?

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(id: nil, title: "Toda", price: "la ruta", color: .accentColor)
                ForEach(stretches) { stretch in
                    chip(id: stretch.id, title: "Km \(Int(stretch.start / 1000))–\(Int(stretch.end / 1000))",
                         price: stretch.best.map { Format.price($0.price) } ?? "—", color: stretch.tier.color)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .onAppear { proxy.scrollTo(selected ?? -1) }
        .onChange(of: selected) { withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(selected ?? -1, anchor: .center) } }
        }
    }

    private func chip(id: Int?, title: String, price: String, color: Color) -> some View {
        let isSelected = selected == id
        // Tocar de nuevo el tramo elegido vuelve a toda la ruta
        return Button { selected = isSelected ? nil : id } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if id != nil {
                        Circle().fill(isSelected ? Color.white : color).frame(width: 8, height: 8)
                    }
                    Text(title).font(.caption)
                }
                Text(price).font(.subheadline.weight(.semibold).monospacedDigit())
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(isSelected ? color : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
        }
        // Dentro de una lista, así cada botón responde solo a su propio toque
        .buttonStyle(.borderless)
        .id(id ?? -1)
        .accessibilityLabel(id == nil ? "Toda la ruta" : title)
        .accessibilityValue(id == nil ? "" : (price == "—" ? "Sin precios" : "Desde \(price)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
