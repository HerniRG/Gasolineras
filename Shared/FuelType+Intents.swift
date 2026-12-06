import AppIntents

extension FuelType: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Combustible" }

    static var caseDisplayRepresentations: [FuelType: DisplayRepresentation] {
        [.gasolina95: "Gasolina 95", .gasolina95Premium: "Gasolina 95 Premium", .gasolina98: "Gasolina 98",
         .gasoleoA: "Gasóleo A", .gasoleoPremium: "Gasóleo Premium", .dieselRenovable: "Diésel Renovable",
         .gasoleoB: "Gasóleo B", .glp: "GLP", .gnc: "GNC", .gnl: "GNL", .hidrogeno: "Hidrógeno",
         .bioetanol: "Bioetanol", .biodiesel: "Biodiesel", .esterMetilico: "Éster Metílico", .adblue: "AdBlue"]
    }
}

/// Combustible de un widget; sin elegir, se usa el de la app
struct FuelWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Combustible"
    static var description = IntentDescription("Elige el combustible que muestra este widget. Si no eliges, usa el de la app.")

    @Parameter(title: "Combustible")
    var fuel: FuelType?
}
