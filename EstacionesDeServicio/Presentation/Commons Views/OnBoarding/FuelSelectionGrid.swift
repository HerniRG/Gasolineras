import SwiftUI

struct FuelSelectionGrid: View {
    @Binding var selectedFuelType: FuelType
    
    let spacing: CGFloat = 8
    
    @EnvironmentObject private var viewModel: GasolinerasViewModel
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    @State private var showsAll = false

    private static let common: [FuelType] = [.gasolina95, .gasolina98, .gasoleoA, .gasoleoPremium]

    /// Los habituales y el elegido; el resto, a un toque
    private var fuels: [FuelType] {
        if showsAll { return viewModel.availableFuels }
        return viewModel.availableFuels.filter { Self.common.contains($0) || $0 == selectedFuelType }
    }

    var body: some View {
        VStack(spacing: spacing) {
            grid
            if viewModel.availableFuels.contains(where: { !Self.common.contains($0) }) {
                Button {
                    withAnimation(reduceMotion ? nil : .default) { showsAll.toggle() }
                } label: {
                    Label(showsAll ? "Menos combustibles" : "Más combustibles", systemImage: showsAll ? "chevron.up" : "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(fuels) { fuel in
                Button(action: {
                    withAnimation(reduceMotion ? nil : .default) {
                        selectedFuelType = fuel
                    }
                }) {
                    VStack(spacing: 6) { // Espaciado reducido
                        // Ícono representativo de cada combustible
                        MDIcon(name: fuel.iconName, size: iconSize)
                            .foregroundStyle(selectedFuelType == fuel ? Color.white : fuel.color)
                        
                        Text(fuel.displayName)
                            .font(.subheadline)
                            .bold()
                            .foregroundColor(selectedFuelType == fuel ? .white : .primary)
                            .multilineTextAlignment(.center)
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
                .accessibilityAddTraits(selectedFuelType == fuel ? .isSelected : [])
            }
        }
        .padding(.horizontal, spacing)
        .padding(.vertical, spacing / 2)
    }
    
    // Columnas adaptativas para ajustar automáticamente el número de columnas según el ancho disponible
    var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : (horizontalSizeClass == .compact ? 2 : 3)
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
