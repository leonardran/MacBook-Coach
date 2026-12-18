import Foundation

/// Alle teksten van de coach, in het Nederlands, Engels en Duits.
/// Nieuwe opmerkingen toevoegen = één regel toevoegen aan de juiste lijst
/// hieronder (in alle drie de talen).
enum CoachLines {

    enum Moment {
        case state(CoachState)
        case focusStarted
        case focusFinished
        case breakStarted
        case taskDone
        case distraction
        case lowBattery
        case longStreak
        case tidied
        case clipboard
        case checkup
        case goalSet
        case goalDone
    }

    private struct Content {
        let idle: [String]
        let focus: [String]
        let alarm: [String]
        let pause: [String]
        let good: [String]
        let events: [String: [String]]

        func pool(for state: CoachState) -> [String] {
            switch state {
            case .idle: return idle
            case .focus: return focus
            case .alarm: return alarm
            case .pause: return pause
            case .good: return good
            }
        }
    }

    // MARK: - Nederlands

    /// Sarcastisch, maar met een knipoog — zoals een echte sportcoach.
    private static let dutch = Content(
        idle: [
            "Niks doen is ook een keuze. Meestal de verkeerde.",
            "Je muis beweegt. Dat telt niet als werken.",
            "Klaar om te vlammen? Of nog één filmpje?",
            "De dag is al begonnen. Jij ook?",
            "Fluitje ligt klaar. Coach staat klaar. Jij?",
            "Rust is voor na de finish."
        ],
        focus: [
            "Focus. Geen tabbladen, geen smoesjes.",
            "Ogen op de bal. Of op die code.",
            "Ik zie je. En ik zie YouTube ook.",
            "Doorwerken. Ik houd de tijd bij.",
            "Elke minuut telt. Letterlijk, ik tel."
        ],
        alarm: [
            "Hé! Aan de slag. Nu.",
            "Dat is niet je werk. Dat weet je.",
            "Ik fluit je terug. Kom op.",
            "Afleiding gespot. Ik sta al naast je."
        ],
        pause: [
            "Vijf minuten. Ga staan, kijk uit het raam.",
            "Pauze is geen verspilling, het is onderhoud.",
            "Mooi werk. Even niets.",
            "Stretch, water, terug. In die volgorde."
        ],
        good: [
            "Netjes. Zo doe je dat.",
            "Punt voor jou. Ga zo door.",
            "Kijk, je kunt het wél.",
            "Schouderklopje. Nu weer door."
        ],
        events: [
            "focusStarted": [
                "Timer loopt. Afleidingen zijn dicht. Ik tel mee.",
                "Focus-modus aan. Laat me trots zijn.",
                "Vijfentwintig minuten. Dat overleef je wel."
            ],
            "focusFinished": [
                "Sessie klaar. Ga staan voordat ik ga fluiten.",
                "Tijd om. Water, rekken, terug."
            ],
            "breakStarted": [
                "Pauze gestart. Echt weg van dat scherm.",
                "Vijf minuten niets. Ik kijk niet mee."
            ],
            "taskDone": [
                "Taak afgevinkt. Zeldzaam, maar het kan dus.",
                "Klaar. Genoteerd in het gouden boek."
            ],
            "distraction": [
                "Je zit al te lang te niksen op iets anders.",
                "Terug naar je werk. Ik tel tot drie."
            ],
            "lowBattery": [
                "Batterij bijna leeg. Zoek een stekker, kampioen.",
                "Onder de 20 procent. Dit is je coach die fluit."
            ],
            "longStreak": [
                "45 minuten zonder pauze. Dat is niet knap, dat is dom.",
                "Je rug belt: hij wil even bewegen."
            ],
            "tidied": ["Opgeruimd. Nu je hoofd nog."],
            "clipboard": ["Klembord opgeschoond. Plakken maar."],
            "checkup": ["Check-up klaar. Ik zeg het eerlijk, zoals altijd."],
            "goalSet": ["Eén doel. Dat is genoeg. Ga ervoor."],
            "goalDone": ["Doel afgevinkt. De dag is van jou."]
        ]
    )

    // MARK: - English

    private static let english = Content(
        idle: [
            "Doing nothing is also a choice. Usually the wrong one.",
            "Your mouse is moving. That doesn't count as work.",
            "Ready to go? Or one more video?",
            "The day has already started. You too?",
            "Whistle's ready. Coach is ready. You?",
            "Rest is for after the finish."
        ],
        focus: [
            "Focus. No tabs, no excuses.",
            "Eyes on the ball. Or on that code.",
            "I see you. And I see YouTube too.",
            "Keep going. I'm keeping time.",
            "Every minute counts. Literally, I'm counting."
        ],
        alarm: [
            "Hey! Get to work. Now.",
            "That's not your work. You know it.",
            "I'm whistling you back. Come on.",
            "Distraction spotted. I'm already next to you."
        ],
        pause: [
            "Five minutes. Stand up, look out the window.",
            "A break isn't waste, it's maintenance.",
            "Good work. Do nothing for a moment.",
            "Stretch, water, back. In that order."
        ],
        good: [
            "Nice. That's how you do it.",
            "Point for you. Keep it up.",
            "See, you can do it.",
            "Pat on the back. Now back to work."
        ],
        events: [
            "focusStarted": [
                "Timer's running. Distractions are closed. I'm counting.",
                "Focus mode on. Make me proud.",
                "Twenty-five minutes. You'll survive it."
            ],
            "focusFinished": [
                "Session done. Stand up before I start whistling.",
                "Time's up. Water, stretch, back."
            ],
            "breakStarted": [
                "Break started. Really get away from that screen.",
                "Five minutes of nothing. I'm not watching."
            ],
            "taskDone": [
                "Task ticked off. Rare, but apparently possible.",
                "Done. Noted in the golden book."
            ],
            "distraction": [
                "You've been slacking on something else for too long.",
                "Back to work. I'm counting to three."
            ],
            "lowBattery": [
                "Battery almost empty. Find a charger, champ.",
                "Under 20 percent. This is your coach whistling."
            ],
            "longStreak": [
                "45 minutes without a break. That's not tough, that's dumb.",
                "Your back is calling: it wants to move."
            ],
            "tidied": ["Tidied up. Now your head."],
            "clipboard": ["Clipboard cleaned. Paste away."],
            "checkup": ["Check-up done. I'll tell you honestly, as always."],
            "goalSet": ["One goal. That's enough. Go for it."],
            "goalDone": ["Goal ticked off. The day is yours."]
        ]
    )

    // MARK: - Deutsch

    private static let german = Content(
        idle: [
            "Nichts tun ist auch eine Wahl. Meistens die falsche.",
            "Deine Maus bewegt sich. Das zählt nicht als Arbeit.",
            "Bereit loszulegen? Oder noch ein Video?",
            "Der Tag hat schon begonnen. Du auch?",
            "Die Pfeife liegt bereit. Der Coach ist bereit. Du?",
            "Ruhe ist für nach dem Ziel."
        ],
        focus: [
            "Fokus. Keine Tabs, keine Ausreden.",
            "Augen auf den Ball. Oder auf den Code.",
            "Ich sehe dich. Und ich sehe YouTube auch.",
            "Weiterarbeiten. Ich stoppe die Zeit.",
            "Jede Minute zählt. Wörtlich, ich zähle."
        ],
        alarm: [
            "Hey! Loslegen. Jetzt.",
            "Das ist nicht deine Arbeit. Das weißt du.",
            "Ich pfeife dich zurück. Komm schon.",
            "Ablenkung entdeckt. Ich stehe schon neben dir."
        ],
        pause: [
            "Fünf Minuten. Steh auf, schau aus dem Fenster.",
            "Eine Pause ist keine Verschwendung, sondern Wartung.",
            "Gute Arbeit. Kurz nichts tun.",
            "Dehnen, Wasser, zurück. In dieser Reihenfolge."
        ],
        good: [
            "Sauber. So macht man das.",
            "Punkt für dich. Weiter so.",
            "Siehst du, du kannst es.",
            "Schulterklopfen. Jetzt weiter."
        ],
        events: [
            "focusStarted": [
                "Timer läuft. Ablenkungen sind zu. Ich zähle mit.",
                "Fokusmodus an. Mach mich stolz.",
                "Fünfundzwanzig Minuten. Das überstehst du."
            ],
            "focusFinished": [
                "Sitzung vorbei. Steh auf, bevor ich pfeife.",
                "Zeit um. Wasser, dehnen, zurück."
            ],
            "breakStarted": [
                "Pause gestartet. Wirklich weg von diesem Bildschirm.",
                "Fünf Minuten nichts. Ich schaue nicht zu."
            ],
            "taskDone": [
                "Aufgabe abgehakt. Selten, aber offenbar möglich.",
                "Fertig. Im goldenen Buch notiert."
            ],
            "distraction": [
                "Du trödelst schon zu lange an etwas anderem.",
                "Zurück an die Arbeit. Ich zähle bis drei."
            ],
            "lowBattery": [
                "Akku fast leer. Such ein Ladekabel, Champion.",
                "Unter 20 Prozent. Das ist dein Coach, der pfeift."
            ],
            "longStreak": [
                "45 Minuten ohne Pause. Das ist nicht stark, das ist dumm.",
                "Dein Rücken ruft: Er will sich bewegen."
            ],
            "tidied": ["Aufgeräumt. Jetzt noch dein Kopf."],
            "clipboard": ["Zwischenablage gesäubert. Nur noch einfügen."],
            "checkup": ["Check-up fertig. Ich sage es ehrlich, wie immer."],
            "goalSet": ["Ein Ziel. Das reicht. Los."],
            "goalDone": ["Ziel abgehakt. Der Tag gehört dir."]
        ]
    )

    private static var content: Content {
        switch L.current {
        case .dutch: return dutch
        case .english: return english
        case .german: return german
        }
    }

    static func line(for state: CoachState) -> String {
        content.pool(for: state).randomElement() ?? ""
    }

    static func line(for moment: Moment) -> String {
        let key: String
        switch moment {
        case .state(let s): return line(for: s)
        case .focusStarted: key = "focusStarted"
        case .focusFinished: key = "focusFinished"
        case .breakStarted: key = "breakStarted"
        case .taskDone: key = "taskDone"
        case .distraction: key = "distraction"
        case .lowBattery: key = "lowBattery"
        case .longStreak: key = "longStreak"
        case .tidied: key = "tidied"
        case .clipboard: key = "clipboard"
        case .checkup: key = "checkup"
        case .goalSet: key = "goalSet"
        case .goalDone: key = "goalDone"
        }
        return content.events[key]?.randomElement() ?? ""
    }

    /// Voor de zelftest: elke stand en elke gebeurtenis heeft een regel.
    static func isComplete(in language: AppLanguage) -> Bool {
        let content: Content
        switch language {
        case .dutch: content = dutch
        case .english: content = english
        case .german: content = german
        }
        let pools = [content.idle, content.focus, content.alarm, content.pause, content.good]
        let keys = [
            "focusStarted", "focusFinished", "breakStarted", "taskDone", "distraction",
            "lowBattery", "longStreak", "tidied", "clipboard", "checkup", "goalSet", "goalDone"
        ]
        return pools.allSatisfy { !$0.isEmpty }
            && keys.allSatisfy { !(content.events[$0] ?? []).isEmpty }
    }
}
