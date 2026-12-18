import AppKit

/// Eén hoofddoel voor vandaag, zichtbaar in de menubalk tot je het afvinkt.
struct SetGoalAction: CoachAction {
    let id = "goal"
    let menuTitle = L.t("Snel doel instellen")
    let detail = L.t("Eén hoofddoel dat in de menubalk blijft staan")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        let didSet = CoachActions.promptForGoal()
        let goal = engine.goal
        if !didSet || goal.isEmpty {
            return ActionOutcome(
                title: L.t("DOEL"),
                message: L.t("Geen doel ingesteld. Ook een keuze."),
                state: .idle,
                sound: .soft
            )
        }
        return ActionOutcome(
            title: L.t("DOEL GEZET"),
            message: goal,
            state: .good,
            sound: .soft
        )
    }
}
