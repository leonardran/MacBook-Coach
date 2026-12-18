import AppKit

/// Maakt de tekst op het klembord schoon, klaar om te plakken.
struct CleanClipboardAction: CoachAction {
    let id = "clipboard"
    let menuTitle = L.t("Tekst opschonen")
    let detail = L.t("Haalt opmaak, dubbele spaties en rare tekens van het klembord")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        let result = ClipboardService.cleanPasteboard()

        guard result.succeeded else {
            return ActionOutcome(
                title: L.t("KLEMBORD LEEG"),
                message: L.t("Kopieer eerst wat tekst, dan maak ik het schoon."),
                state: .idle,
                sound: .soft
            )
        }

        if result.before == result.after {
            return ActionOutcome(
                title: L.t("AL SCHOON"),
                message: L.f("Er viel niets op te schonen (%d tekens).", result.before),
                state: .good,
                sound: .soft
            )
        }

        return ActionOutcome(
            title: L.t("TEKST OPGESCHOOND"),
            message: L.f("%d → %d tekens. Plakken maar.", result.before, result.after),
            state: .good,
            sound: .good
        )
    }
}
