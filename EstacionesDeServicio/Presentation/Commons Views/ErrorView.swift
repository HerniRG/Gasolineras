import SwiftUI

struct ErrorView: View {
    let error: String
    let retryAction: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No se han podido cargar los precios", systemImage: "wifi.exclamationmark")
        } description: {
            Text(error)
        } actions: {
            Button("Reintentar", action: retryAction)
                .buttonStyle(.borderedProminent)
        }
    }
}
