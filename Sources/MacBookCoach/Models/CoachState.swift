import Foundation

/// De vijf standen van de coach. Elke stand heeft een eigen sprite-bestand
/// (`idle.png`, `focus.png`, `alarm.png`, `pause.png`, `good.png`).
enum CoachState: String, CaseIterable, Codable {
    case idle
    case focus
    case alarm
    case pause
    case good

    /// Zoals in de sprite-sheet, in hoodletters.
    var title: String {
        switch self {
        case .idle: return L.t("IDLE")
        case .focus: return L.t("FOCUS!")
        case .alarm: return L.t("ALARM!")
        case .pause: return L.t("PAUZE!")
        case .good: return L.t("GOED BEZIG!")
        }
    }

    /// Bestandsnaam zonder extensie in de sprites-map.
    var spriteName: String { rawValue }

    /// Welk deel van het staande plaatje de benen zijn (vanaf de grond), voor
    /// het loopje. `0` = de benen zitten aan elkaar of hij zit (dan alleen
    /// meewiebelen). Afgelezen van de sprite-sheet: het kruis zit bij idle op
    /// 56 px van de 240, bij focus en alarm op 50 px.
    var legSplit: CGFloat {
        switch self {
        case .idle: return 0.233
        case .focus: return 0.21
        case .alarm: return 0.21
        case .pause: return 0
        case .good: return 0
        }
    }

    /// Waar de kier tussen de benen zit, als deel van de breedte van het
    /// plaatje. Daar knipt het loopje de twee benen los; anders hangt er een
    /// stuk van het ene been aan het andere en lijkt hij los te raken.
    var legGap: CGFloat {
        switch self {
        case .idle: return 0.445
        case .focus: return 0.583
        case .alarm: return 0.413
        case .pause: return 0.5
        case .good: return 0.5
        }
    }

    /// Korte uitleg onder de titel in het dashboard.
    var subtitle: String {
        switch self {
        case .idle: return L.t("Coach staat klaar. Jij nog niet.")
        case .focus: return L.t("Sessie loopt. Niet afhaken.")
        case .alarm: return L.t("De coach fluit. Iets vraagt aandacht.")
        case .pause: return L.t("Verplicht niksen.")
        case .good: return L.t("Punt voor jou.")
        }
    }
}
