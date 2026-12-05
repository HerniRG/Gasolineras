import SwiftUI

struct FuelSelectionGrid: View {
    @Binding var selectedFuelType: FuelType
    
    let spacing: CGFloat = 8
    
    @EnvironmentObject private var viewModel: GasolinerasViewModel
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    var body: some View {
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(viewModel.availableFuels) { fuel in
                Button(action: {
                    withAnimation {
                        selectedFuelType = fuel
                    }
                }) {
                    VStack(spacing: 6) { // Espaciado reducido
                        // Ícono representativo de cada combustible
                        MDIcon(name: fuel.iconName, size: iconSize)
                            .foregroundStyle(selectedFuelType == fuel ? Color.white : fuel.color)
                        
                        Text(fuel.displayName)
                            .font(.caption) // Fuente más pequeña
                            .bold()
                            .foregroundColor(selectedFuelType == fuel ? .white : .primary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(6) // Padding reducido
                    .frame(maxWidth: .infinity, minHeight: 100) // Altura mínima ajustada
                    .background(selectedFuelType == fuel ? fuel.selectionColor : Color.gray.opacity(0.2))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(selectedFuelType == fuel ? fuel.selectionColor : Color.gray.opacity(0.2), lineWidth: 1)
                    )
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel(fuel.displayName)
            }
        }
        .padding(.horizontal, spacing)
        .padding(.vertical, spacing / 2)
    }
    
    // Columnas adaptativas para ajustar automáticamente el número de columnas según el ancho disponible
    var columns: [GridItem] {
        let count: Int
        if horizontalSizeClass == .compact {
            count = 4 // 4 columnas en iPhones
        } else {
            count = 5 // 5 columnas en iPads
        }
        return Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }
    
    // Tamaño fijo para los íconos, ajustable según preferencia
    var iconSize: CGFloat {
        horizontalSizeClass == .compact ? 30 : 35
    }
}

#Preview {
    FuelSelectionGrid(selectedFuelType: .constant(.gasolina95))
        .environmentObject(GasolinerasViewModel())
}
