import AppKit

/// Sorteert losse bestanden in de gekozen mappen (Downloads, Bureaublad,
/// Documenten, …) in submappen.
struct TidyFoldersAction: CoachAction {
    let id = "tidy"
    let menuTitle = L.t("Mappen opruimen")
    let detail = L.t("Sorteert losse bestanden in Downloads, Bureaublad, Documenten en meer")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        let settings = engine.settings
        var folders: [URL] = []
        var labels: [String] = []
        func add(_ url: URL, _ label: String, on: Bool) {
            guard on else { return }
            folders.append(url)
            labels.append(label)
        }
        add(Paths.downloads, L.t("Downloads"), on: settings.tidyDownloads)
        add(Paths.desktop, L.t("Bureaublad"), on: settings.tidyDesktop)
        add(Paths.documents, L.t("Documenten"), on: settings.tidyDocuments)
        add(Paths.pictures, L.t("Afbeeldingen"), on: settings.tidyPictures)
        add(Paths.music, L.t("Muziek"), on: settings.tidyMusic)
        add(Paths.movies, L.t("Films"), on: settings.tidyMovies)

        guard !folders.isEmpty else {
            return ActionOutcome(
                title: L.t("OPRUIMEN UIT"),
                message: L.t("Zet Downloads, Bureaublad of Documenten aan in Instellingen."),
                state: .idle,
                sound: .soft
            )
        }

        let result = TidyService.tidy(folders: folders)

        var labelByPath: [String: String] = [:]
        for (folder, label) in zip(folders, labels) {
            labelByPath[folder.standardizedFileURL.path] = label
        }
        let denied = result.unreadable.map { path in
            labelByPath[path] ?? URL(fileURLWithPath: path).lastPathComponent
        }

        guard result.total > 0 else {
            if !denied.isEmpty {
                return ActionOutcome(
                    title: L.t("GEEN TOEGANG"),
                    message: L.f(
                        "De coach mag niet in %@. Zet het aan bij Privacy en beveiliging → Bestanden en mappen.",
                        joined(denied)
                    ),
                    state: .alarm,
                    sound: .soft
                )
            }
            let note = result.failed > 0 ? L.f(" (%d mislukt)", result.failed) : ""
            return ActionOutcome(
                title: L.t("ALLEEN MAAR ROTZOOI"),
                message: L.f("In %@ lag niets om op te ruimen%@.", joined(labels), note),
                state: .good,
                sound: .soft
            )
        }

        let parts = result.movedPerFolder
            .sorted { $0.value > $1.value }
            .map { "\($0.key) \($0.value)" }
            .joined(separator: " · ")

        var message = L.f(
            "%d bestand(en) verplaatst in %@: %@.",
            result.total,
            joined(labels),
            parts
        )
        if !denied.isEmpty {
            message += L.f(" Geen toegang tot %@.", joined(denied))
        }

        return ActionOutcome(
            title: L.t("OPGERUIMD"),
            message: message,
            state: .good,
            sound: .good
        )
    }

    /// "Downloads, Bureaublad en Documenten" — netjes met komma's en "en".
    private func joined(_ labels: [String]) -> String {
        guard let last = labels.last else { return "" }
        guard labels.count > 1 else { return last }
        return labels.dropLast().joined(separator: ", ") + L.t(" en ") + last
    }
}
