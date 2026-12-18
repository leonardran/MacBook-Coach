import Foundation

/// De look van het dashboard. `pixel` is het oorspronkelijke harde
/// pixel-art-paneel; `glass` is de Liquid Glass-variant in SwiftUI met de
/// ontwerptaal van Apple (materiaal, ronde vormen, SF-letter).
enum AppTheme: String, Codable, CaseIterable {
    case pixel
    case glass

    var title: String {
        switch self {
        case .pixel: return "Pixel"
        case .glass: return "Liquid Glass"
        }
    }

    var subtitle: String {
        switch self {
        case .pixel: return L.t("Harde randen, monospace, papier en rood.")
        case .glass: return L.t("Materiaal, ronde vormen en SF — zoals macOS zelf.")
        }
    }

    /// Voor het menu: één regel uitleg naast de keuze.
    var menuTitle: String { "\(title) — \(subtitle)" }
}
