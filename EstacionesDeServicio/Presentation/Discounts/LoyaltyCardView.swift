import SwiftUI
import CoreImage.CIFilterBuiltins

/// La tarjeta guardada con un descuento, para que la lean en caja
struct LoyaltyCardView: View {
    let discount: Discount
    @Environment(\.dismiss) private var dismiss
    @State private var showsQR = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Picker("Formato", selection: $showsQR) {
                    Text("Código de barras").tag(false)
                    Text("QR").tag(true)
                }
                .pickerStyle(.segmented)

                if let image = Self.code(discount.card ?? "", qr: showsQR) {
                    Image(decorative: image, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .aspectRatio(showsQR ? 1 : 2.4, contentMode: .fit)
                        .padding(20)
                        // Los lectores necesitan fondo blanco también en modo oscuro
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    Text("Este número no se puede convertir en código.").foregroundStyle(.secondary)
                }
                Text(discount.card ?? "")
                    .font(.title3.monospacedDigit())
                    .textSelection(.enabled)
                Spacer()
            }
            .padding()
            .navigationTitle(discount.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
    }

    static func code(_ text: String, qr: Bool) -> CGImage? {
        guard !text.isEmpty, let data = text.data(using: .ascii) else { return nil }
        let output: CIImage?
        if qr {
            let filter = CIFilter.qrCodeGenerator()
            filter.message = data
            output = filter.outputImage
        } else {
            let filter = CIFilter.code128BarcodeGenerator()
            filter.message = data
            filter.quietSpace = 0
            output = filter.outputImage
        }
        return output.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
}
