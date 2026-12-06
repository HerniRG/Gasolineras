import AppIntents

extension FuelType: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Combustible" }

    static let caseDisplayRepresentations: [FuelType: DisplayRepresentation] = [
        .gasolina95: DisplayRepresentation(title: "Gasolina 95", synonyms: ["gasolina", "sin plomo", "gasolina noventa y cinco", "95"]),
        .gasolina95Premium: DisplayRepresentation(title: "Gasolina 95 Premium", synonyms: ["gasolina premium", "95 premium"]),
        .gasolina98: DisplayRepresentation(title: "Gasolina 98", synonyms: ["gasolina noventa y ocho", "98"]),
        .gasoleoA: DisplayRepresentation(title: "Gasóleo A", synonyms: ["diésel", "diesel", "gasoil", "gasóleo", "gasoleo"]),
        .gasoleoPremium: DisplayRepresentation(title: "Gasóleo Premium", synonyms: ["diésel premium", "diesel premium", "gasoil premium"]),
        .dieselRenovable: DisplayRepresentation(title: "Diésel Renovable", synonyms: ["diesel renovable", "hvo"]),
        .gasoleoB: DisplayRepresentation(title: "Gasóleo B", synonyms: ["gasoil agrícola", "gasóleo agrícola"]),
        .glp: DisplayRepresentation(title: "GLP", synonyms: ["autogas", "gas licuado"]),
        .gnc: DisplayRepresentation(title: "GNC", synonyms: ["gas natural comprimido"]),
        .gnl: DisplayRepresentation(title: "GNL", synonyms: ["gas natural licuado"]),
        .hidrogeno: DisplayRepresentation(title: "Hidrógeno", synonyms: ["hidrogeno"]),
        .bioetanol: DisplayRepresentation(title: "Bioetanol", synonyms: ["etanol", "e85"]),
        .biodiesel: DisplayRepresentation(title: "Biodiesel", synonyms: ["biodiésel"]),
        .esterMetilico: DisplayRepresentation(title: "Éster Metílico", synonyms: ["ester metilico"]),
        .adblue: DisplayRepresentation(title: "AdBlue", synonyms: ["ad blue"])
    ]
}

/// Combustible de un widget; sin elegir, se usa el de la app
struct FuelWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Combustible"
    static var description = IntentDescription("Elige el combustible que muestra este widget. Si no eliges, usa el de la app.")

    @Parameter(title: "Combustible")
    var fuel: FuelType?
}
