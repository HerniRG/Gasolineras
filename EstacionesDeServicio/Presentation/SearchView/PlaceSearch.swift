import SwiftUI
import MapKit

/// Sitio elegido por el usuario como referencia en lugar de su ubicación
struct Place: Equatable {
    let name: String
    let coordinate: CLLocationCoordinate2D

    static func == (a: Place, b: Place) -> Bool {
        a.name == b.name && a.coordinate.latitude == b.coordinate.latitude && a.coordinate.longitude == b.coordinate.longitude
    }
}

/// Sugerencias de lugares de Apple Maps centradas en España
@MainActor
final class PlaceSearch: NSObject, ObservableObject, @preconcurrency MKLocalSearchCompleterDelegate {
    @Published private(set) var suggestions: [MKLocalSearchCompletion] = []
    @Published private(set) var isSearching = false
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        completer.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 40, longitude: -3.7),
                                              span: MKCoordinateSpan(latitudeDelta: 12, longitudeDelta: 16))
    }

    func update(_ query: String) {
        suggestions = []
        isSearching = query.count >= 3
        if isSearching {
            if completer.queryFragment == query { completer.queryFragment = "" }
            completer.queryFragment = query
        } else {
            completer.cancel()
        }
    }

    func resolve(_ suggestion: MKLocalSearchCompletion) async -> Place? {
        let response = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: suggestion)).start()
        return response?.mapItems.first.map { Place(name: suggestion.title, coordinate: $0.placemark.coordinate) }
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        guard isSearching else { return }
        suggestions = Array(completer.results.prefix(5))
        isSearching = false
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        suggestions = []
        isSearching = false
    }
}

struct SuggestionRow: View {
    let suggestion: MKLocalSearchCompletion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(suggestion.title).foregroundStyle(.primary)
                if !suggestion.subtitle.isEmpty {
                    Text(suggestion.subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
