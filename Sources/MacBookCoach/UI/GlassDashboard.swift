import AppKit
import SwiftUI

/// Plakt tekst als taken op de lijst, met een invoerveld (dezelfde weg als
/// het klembord, maar dan met iets dat je zelf typt).
enum GlassImport {
    static func askText(into engine: CoachEngine) {
        let alert = NSAlert()
        alert.messageText = L.t("Taken plakken")
        alert.informativeText = L.t("Één taak per regel. Een tijd ervoor mag, zoals 09:30.")
        let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 360, height: 110))
        field.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 360, height: 110))
        scroll.documentView = field
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        alert.accessoryView = scroll
        alert.addButton(withTitle: L.t("Op de lijst"))
        alert.addButton(withTitle: L.t("Annuleren"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        CoachActions.importText(field.string, into: engine, source: L.t("de geplakte tekst"))
    }
}

/// Eén presentatie van dezelfde timer en daglijst als het Pixel-dashboard.
final class GlassDashboardModel: ObservableObject {
    let engine: CoachEngine
    var openSettings: (() -> Void)?

    init(engine: CoachEngine) { self.engine = engine }

    func refresh() { objectWillChange.send() }

    func primaryAction() {
        switch engine.phase {
        case .idle, .breaking: engine.startFocus()
        case .working: engine.stopTimer()
        }
    }

    func updateApp() {
        if case .failure = SelfUpdater.start(engine: engine) {
            CoachAlert.show(title: L.t("Bijwerken mislukt"), message: L.t("Probeer het installatiebestand opnieuw."), state: .alarm, sound: .alarm)
        }
    }
}

struct GlassDashboard: View {
    @ObservedObject var model: GlassDashboardModel
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private var engine: CoachEngine { model.engine }
    /// De bijwerk-knop staat er zodra de bronmap bekend is: met een nieuwere
    /// bron heet hij "Update beschikbaar", anders "Bijwerken".
    private var updateStatus: UpdateService.Status { UpdateService.quickStatus() }
    private var accent: Color { colorScheme == .dark ? Color(red: 0.49, green: 0.76, blue: 1) : Color(red: 0.12, green: 0.34, blue: 0.72) }
    private var status: (title: String, icon: String, color: Color) {
        switch engine.state {
        case .idle: return (L.t("Klaar voor focus"), "sparkle", accent)
        case .focus: return (L.t("In focus"), "bolt.fill", accent)
        case .alarm: return (L.t("Let op"), "exclamationmark.circle.fill", .orange)
        case .pause: return (L.t("Even pauze"), "cup.and.saucer.fill", accent)
        case .good: return (L.t("Goed bezig"), "checkmark.circle.fill", .green)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 20).padding(.top, 36).padding(.bottom, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if updateStatus.canUpdate {
                        Button(action: model.updateApp) {
                            Label(
                                updateStatus.buttonTitle,
                                systemImage: "arrow.down.circle"
                            )
                        }
                        .modifier(GlassButton(prominent: updateStatus.available, nativeGlass: !reduceTransparency))
                        .help(updateStatus.buttonLine)
                    }
                    timerCard
                    progressCard
                    goalCard
                    actionsCard
                    taskCard
                }
                .padding(20)
            }
        }
        .font(.system(.body))
        .tint(accent)
        .foregroundStyle(.primary)
        .background {
            ZStack {
                if reduceTransparency {
                    Color(nsColor: .windowBackgroundColor)
                } else {
                    Rectangle().fill(.regularMaterial)
                    LinearGradient(colors: [accent.opacity(0.16), .clear], startPoint: .topTrailing, endPoint: .center)
                }
            }
            .ignoresSafeArea()
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 15).fill(accent.opacity(0.12))
                if let sprite = SpriteLibrary.art(for: engine.state, height: 48) {
                    Image(nsImage: sprite).resizable().scaledToFit().padding(5)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "figure.run").foregroundStyle(accent)
                }
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text("MacBook Coach").font(.title2.weight(.semibold))
                Text(engine.coachLine).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Menu {
                Button(L.t("Instellingen"), systemImage: "gearshape") { model.openSettings?() }
                Divider()
                ForEach(CoachActions.all.filter { $0.id != "goal" }, id: \.id) { action in
                    Button(action.menuTitle) { CoachActions.run(id: action.id, engine: engine) }
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title2)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel(L.t("Instellingen en snelle acties"))
            .help(L.t("Instellingen en snelle acties"))
        }
    }

    private var timerCard: some View {
        glassCard {
            HStack(spacing: 6) {
                Image(systemName: status.icon)
                Text(status.title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(status.color)
            Text(TodayStats.clock(engine.phase == .idle ? engine.settings.focusMinutes * 60 : engine.remaining))
                .font(.system(size: 52, weight: .medium, design: .rounded).monospacedDigit())
                .accessibilityLabel(L.t("Resterende tijd"))
                .accessibilityValue(TodayStats.clock(engine.phase == .idle ? engine.settings.focusMinutes * 60 : engine.remaining))
            if engine.phase == .working && engine.settings.blockDistractingApps {
                HStack(spacing: 5) {
                    Image(systemName: "shield.lefthalf.filled")
                    Text(L.t("Afleidingsblokkering actief"))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            timerButtons
        }
    }

    /// De effecten in één container: zo mengt macOS het glas van de knoppen
    /// netjes met elkaar, zoals het hoort.
    @ViewBuilder private var timerButtons: some View {
        if #available(macOS 26, *), !reduceTransparency {
            GlassEffectContainer(spacing: 12) { buttonRows }
        } else {
            buttonRows
        }
    }

    private var buttonRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: model.primaryAction) {
                HStack(spacing: 6) {
                    Image(systemName: engine.phase == .working ? "stop.fill" : "play.fill")
                    Text(engine.phase == .working ? L.t("Stop focus") : L.t("Start focus"))
                }
                // Expliciet op de volle breedte, net als de twee knoppen eronder:
                // met alleen maxWidth krimpt deze knop om zijn label heen.
                .frame(maxWidth: .infinity)
            }
            .modifier(GlassButton(prominent: true, nativeGlass: !reduceTransparency))
            .frame(maxWidth: .infinity)
            HStack(spacing: 10) {
                Button { engine.startBreak() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "cup.and.saucer")
                        Text(L.f("Pauze (%d min)", engine.settings.breakMinutes))
                    }
                    .frame(maxWidth: .infinity)
                }
                Button { engine.completeTask() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                        Text(L.t("Taak klaar"))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .modifier(GlassButton(prominent: false, nativeGlass: !reduceTransparency))
        }
        .controlSize(.large)
    }

    private var progressCard: some View {
        glassCard {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "chart.bar.fill")
                    Text(L.t("Focus vandaag"))
                }
                .font(.headline)
                Spacer()
                Text("\(engine.productivityPercent)%").font(.headline.monospacedDigit()).foregroundStyle(accent)
            }
            ProgressView(value: engine.productivityFraction.clamped())
                .accessibilityLabel(L.t("Dagdoel voor focus"))
            Text(L.f(
                "%@ van %@ · %d klaar · %d pauzes",
                TodayStats.duration(engine.today.focusSeconds),
                TodayStats.duration(engine.settings.dailyGoalMinutes * 60),
                engine.today.completedTasks,
                engine.today.breaks
            ))
                .font(.subheadline).foregroundStyle(.secondary)
            if engine.today.blocked > 0 {
                HStack(spacing: 5) {
                    Image(systemName: "shield")
                    Text(L.f("%d afleidingen tegengehouden", engine.today.blocked))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var goalCard: some View {
        glassCard {
            HStack(spacing: 6) {
                Image(systemName: "target")
                Text(L.t("Hoofddoel"))
            }
            .font(.headline)
            HStack(alignment: .firstTextBaseline) {
                Text(engine.goal.isEmpty ? L.t("Nog geen doel ingesteld") : engine.goal)
                    .foregroundStyle(engine.goal.isEmpty ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(engine.goal.isEmpty ? L.t("Instellen") : L.t("Afvinken")) {
                    if engine.goal.isEmpty { CoachActions.promptForGoal() }
                    else { engine.completeGoal() }
                }
                .modifier(GlassButton(prominent: false, nativeGlass: !reduceTransparency))
                .fixedSize()
            }
            if !engine.goal.isEmpty {
                Button(L.t("Doel wijzigen")) { CoachActions.promptForGoal() }.buttonStyle(.link)
            }
        }
    }

    /// De 1-klik acties als knoppen in het paneel, twee per rij — net als in
    /// het pixel-paneel. Het `⋯`-menu blijft als snelkoppeling.
    private var actionsCard: some View {
        let actions = CoachActions.all.filter { $0.id != "goal" }
        return glassCard {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                Text(L.t("Acties"))
            }
            .font(.headline)
            // Twee per rij, in paren (geen luie grid: die tekent zichzelf
            // pas in een echt venster).
            VStack(spacing: 8) {
                ForEach(Array(stride(from: 0, to: actions.count, by: 2)), id: \.self) { index in
                    HStack(spacing: 8) {
                        actionButton(actions[index])
                        if index + 1 < actions.count {
                            actionButton(actions[index + 1])
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }

    private func actionButton(_ action: any CoachAction) -> some View {
        Button {
            CoachActions.run(id: action.id, engine: engine)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol(for: action.id))
                    .accessibilityHidden(true)
                Text(action.menuTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
        .modifier(GlassButton(prominent: false, nativeGlass: !reduceTransparency))
        .help(action.detail)
        .accessibilityLabel(action.menuTitle)
    }

    private func symbol(for id: String) -> String {
        switch id {
        case "focus": return "moon.fill"
        case "tidy": return "folder"
        case "clipboard": return "doc.on.clipboard"
        case "checkup": return "stethoscope"
        case "whatsapp": return "message.fill"
        case "open": return "arrow.up.forward.app"
        case "close-apps": return "xmark.app"
        default: return "bolt.fill"
        }
    }

    private var taskCard: some View {
        let sections = engine.todos.sections()
        return glassCard {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "checklist")
                    Text(L.t("Checklist"))
                }
                .font(.headline)
                Spacer()
                Text(engine.todos.summary).font(.caption).foregroundStyle(.secondary)
            }
            if sections.isEmpty {
                Text(L.t("Je checklist is leeg.")).foregroundStyle(.secondary)
            }
            ForEach(sections, id: \.title) { section in
                if sections.count > 1 {
                    Text(section.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(section.items, id: \.id) { task in
                HStack(spacing: 8) {
                    Button { engine.toggleTodo(id: task.id) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: task.done ? "checkmark.circle.fill" : "circle").foregroundStyle(accent)
                            Text(task.title).strikethrough(task.done)
                                .foregroundStyle(task.done ? .secondary : .primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(task.title)
                    .accessibilityValue(task.done ? L.t("Afgevinkt") : L.t("Open"))
                    if let time = task.minutes {
                        Text(TodayTodos.clock(time)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Menu {
                        Button(L.t("Wijzig taak…")) { edit(task) }
                        Button(L.t("Verwijder taak"), role: .destructive) { engine.removeTodo(id: task.id) }
                    } label: { Image(systemName: "ellipsis") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .accessibilityLabel(L.f("Opties voor %@", task.title))
                }
                }
            }
            HStack {
                Button { CoachActions.promptForTodo() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                        Text(L.t("Taak toevoegen"))
                    }
                }
                Spacer()
                Menu {
                    Button(L.t("Importeer klembord")) { CoachActions.importClipboard(into: engine) }
                    Button(L.t("Importeer tekst…")) { GlassImport.askText(into: engine) }
                    if engine.todos.doneCount > 0 {
                        Button(L.t("Wis afgevinkte taken")) { engine.clearDoneTodos() }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "ellipsis")
                        Text(L.t("Meer"))
                    }
                }
                .fixedSize()
            }
        }
    }

    private func edit(_ task: TodoItem) {
        let alert = NSAlert()
        alert.messageText = L.t("Wijzig taak")
        alert.informativeText = L.t("Pas de naam of het tijdstip aan. Laat het tijdstip leeg voor een taak zonder tijd.")
        let title = NSTextField(string: task.title)
        let time = NSTextField(string: task.minutes.map(TodayTodos.clock) ?? "")
        time.placeholderString = L.t("Tijdstip, bv. 09:30")
        let form = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 54))
        title.frame = NSRect(x: 0, y: 29, width: 280, height: 23)
        time.frame = NSRect(x: 0, y: 0, width: 280, height: 23)
        form.addSubview(title)
        form.addSubview(time)
        alert.accessoryView = form
        alert.addButton(withTitle: L.t("Bewaar"))
        alert.addButton(withTitle: L.t("Annuleer"))
        alert.window.initialFirstResponder = title
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        engine.renameTodo(id: task.id, title: title.stringValue)
        engine.retimeTodo(id: task.id, timeText: time.stringValue)
    }

    private func glassCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .background {
                let shape = RoundedRectangle(cornerRadius: 17)
                shape.fill(Color(nsColor: .controlBackgroundColor).opacity(reduceTransparency ? 1 : 0.73))
                    .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
            }
    }
}

private struct GlassButton: ViewModifier {
    var prominent: Bool
    var nativeGlass: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26, *), nativeGlass {
            if prominent { content.buttonStyle(.glassProminent) }
            else { content.buttonStyle(.glass) }
        } else {
            if prominent { content.buttonStyle(.borderedProminent) }
            else { content.buttonStyle(.bordered) }
        }
    }
}
