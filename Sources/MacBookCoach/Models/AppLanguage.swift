import Foundation

/// De taal van de app: Nederlands (standaard), Engels of Duits.
/// De keuze staat in de instellingen en wisselt meteen, zonder herstart.
enum AppLanguage: String, Codable, CaseIterable {
    case dutch = "nl"
    case english = "en"
    case german = "de"

    /// De naam in de taal zelf, zodat je hem altijd herkent in de keuzelijst.
    var title: String {
        switch self {
        case .dutch: return "Nederlands"
        case .english: return "English"
        case .german: return "Deutsch"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }
}
