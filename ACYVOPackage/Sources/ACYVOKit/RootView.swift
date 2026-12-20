import AppKit
import SwiftUI
import ACYVOCore

/// The app's main window content: calendar sidebar plus the year grid.
public struct RootView: View {
    @ObservedObject private var model: AppModel
    @StateObject private var hover = HoverState()
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var gridFocused: Bool

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .navigationSplitViewColumnWidth(min: 190, ideal: 230, max: 320)
        } detail: {
            detail
                .navigationTitle(model.title)
                .navigationSubtitle(subtitle)
                .toolbar { toolbarContent }
        }
        .task {
            await model.bootstrap()
            gridFocused = true
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: Text(L.t("Search", "Suchen")))
        .onChange(of: model.searchFocusTick) {
            SearchFocus.focusSearchField()
        }
    }

    private var subtitle: String {
        guard model.matchIDs != nil else { return "" }
        let count = model.matchCount
        if count == 1 { return L.t("1 match", "1 Treffer") }
        return String(count) + " " + L.t("matches", "Treffer")
    }

    @ViewBuilder
    private var detail: some View {
        let theme = Theme(dark: colorScheme == .dark)
        switch model.access {
        case .unknown:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.background)
        case .denied:
            AccessDeniedView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.background)
        case .granted:
            grid(theme: theme)
        }
    }

    private func grid(theme: Theme) -> some View {
        GeometryReader { geometry in
            let minimum = GridMetrics.minSize(columns: model.layout.columns.count)
            let width = max(geometry.size.width, minimum.width)
            let height = max(geometry.size.height, minimum.height)
            ScrollView([.horizontal, .vertical]) {
                YearGridView(
                    layout: model.layout,
                    config: model.gridConfig(dark: colorScheme == .dark),
                    hover: hover,
                    staticPreview: nil,
                    onOpenDay: { day in model.open(day: day) },
                    onOpenItem: { item in model.open(item: item) }
                )
                .frame(width: width, height: height)
            }
        }
        .background(theme.background)
        .focusable()
        .focused($gridFocused)
        .focusEffectDisabled()
        // Key handlers run while SwiftUI is updating views, so changes to the model are
        // deferred by one step; changing it directly triggers "Publishing changes from within view updates".
        .onKeyPress(.leftArrow) {
            Task { @MainActor in model.goPrevious() }
            return .handled
        }
        .onKeyPress(.rightArrow) {
            Task { @MainActor in model.goNext() }
            return .handled
        }
        .onKeyPress(.escape) {
            Task { @MainActor in
                hover.selectedItemID = nil
                hover.dismiss()
                if !model.searchText.isEmpty { model.searchText = "" }
            }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "tT")) { _ in
            Task { @MainActor in model.goToday() }
            return .handled
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                model.goPrevious()
            } label: {
                Image(systemName: "chevron.left")
            }
            .help(L.t("Previous (←)", "Zurück (←)"))

            Button {
                model.goNext()
            } label: {
                Image(systemName: "chevron.right")
            }
            .help(L.t("Next (→)", "Weiter (→)"))

            Button(L.t("Today", "Heute")) {
                model.goToday()
            }
            .help(L.t("Jump to today (T)", "Zu heute springen (T)"))
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Picker(L.t("Range", "Zeitraum"), selection: $model.mode) {
                Text(L.t("Year", "Jahr")).tag(AppModel.Mode.calendarYear)
                Text(L.t("Rolling", "Laufend")).tag(AppModel.Mode.rolling)
            }
            .pickerStyle(.segmented)
            .help(L.t("Calendar year, or twelve months from the current month", "Kalenderjahr oder zwölf Monate ab dem aktuellen Monat"))

            Toggle(isOn: $model.allDayOnly) {
                Label(L.t("All-day only", "Nur ganztägig"), systemImage: "calendar.day.timeline.left")
            }
            .toggleStyle(.button)
            .help(L.t("Hide timed events and reminders", "Termine mit Uhrzeit und Erinnerungen ausblenden"))

            Menu {
                Toggle(L.t("Dim past days", "Vergangene Tage abblenden"), isOn: $model.dimPast)
                Toggle(L.t("Week numbers", "Kalenderwochen"), isOn: $model.showWeekNumbers)
                Divider()
                Button(L.t("Export PDF (A4)…", "PDF exportieren (A4) …")) {
                    PDFExporter.exportWithPanel(model: model, paper: .a4)
                }
                Button(L.t("Export PDF (A3)…", "PDF exportieren (A3) …")) {
                    PDFExporter.exportWithPanel(model: model, paper: .a3)
                }
            } label: {
                Label(L.t("Options", "Optionen"), systemImage: "ellipsis.circle")
            }
        }
    }
}

/// Puts the cursor into the toolbar's search field (⌘F).
/// SwiftUI cannot move focus into a toolbar on macOS 14, so this asks AppKit directly.
@MainActor
enum SearchFocus {
    static func focusSearchField() {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first else { return }
        // The toolbar's own search item knows how to expand itself in narrow windows.
        if let items = window.toolbar?.items {
            for item in items {
                if let search = item as? NSSearchToolbarItem {
                    search.beginSearchInteraction()
                    return
                }
            }
        }
        if let root = window.contentView?.superview ?? window.contentView,
           let field = firstSearchField(in: root) {
            window.makeFirstResponder(field)
        }
    }

    private static func firstSearchField(in view: NSView) -> NSTextField? {
        if let field = view as? NSSearchField {
            return field
        }
        for subview in view.subviews {
            if let found = firstSearchField(in: subview) {
                return found
            }
        }
        return nil
    }
}

/// Shown when neither calendars nor reminders may be read.
struct AccessDeniedView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(L.t("ACYVO can't read your calendars", "ACYVO darf deine Kalender nicht lesen"))
                .font(.title3.weight(.semibold))
            Text(L.t(
                "Allow access under System Settings › Privacy & Security › Calendars, then reopen the app.",
                "Erlaube den Zugriff unter Systemeinstellungen › Datenschutz & Sicherheit › Kalender und öffne die App erneut."
            ))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            Button(L.t("Open System Settings", "Systemeinstellungen öffnen")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        .padding(40)
    }
}

/// Calendars and reminder lists with checkboxes, plus saved calendar sets.
struct SidebarView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var askingForName = false
    @State private var newSetName = ""

    var body: some View {
        List {
            Section(L.t("Calendar sets", "Kalender-Sets")) {
                setsMenu
            }
            ForEach(model.calendarGroups) { group in
                Section(group.title) {
                    ForEach(group.calendars) { calendar in
                        calendarRow(calendar)
                    }
                }
            }
            if model.access == .granted && !model.eventsAllowed {
                Text(L.t("No access to calendars.", "Kein Zugriff auf Kalender."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if model.access == .granted && !model.remindersAllowed {
                Text(L.t("No access to reminders.", "Kein Zugriff auf Erinnerungen."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.sidebar)
        .alert(L.t("New calendar set", "Neues Kalender-Set"), isPresented: $askingForName) {
            TextField(L.t("Name", "Name"), text: $newSetName)
            Button(L.t("Save", "Sichern")) {
                model.saveSet(name: newSetName)
            }
            Button(L.t("Cancel", "Abbrechen"), role: .cancel) {}
        } message: {
            Text(L.t("Saves which calendars are currently shown.", "Speichert, welche Kalender gerade eingeblendet sind."))
        }
    }

    private var activeSetName: String {
        if let id = model.activeSetID, let set = model.sets.first(where: { $0.id == id }) {
            return set.name
        }
        return model.hiddenCalendarIDs.isEmpty ? L.t("All calendars", "Alle Kalender") : L.t("Custom selection", "Eigene Auswahl")
    }

    private var setsMenu: some View {
        Menu {
            Button(L.t("Show all calendars", "Alle Kalender einblenden")) {
                model.showAllCalendars()
            }
            if !model.sets.isEmpty {
                Divider()
                ForEach(model.sets) { set in
                    Button(set.name) {
                        model.applySet(set)
                    }
                }
            }
            Divider()
            Button(L.t("Save current selection as set…", "Aktuelle Auswahl als Set sichern …")) {
                newSetName = ""
                askingForName = true
            }
            if !model.sets.isEmpty {
                Menu(L.t("Delete set", "Set löschen")) {
                    ForEach(model.sets) { set in
                        Button(set.name, role: .destructive) {
                            model.deleteSet(set)
                        }
                    }
                }
            }
        } label: {
            Label(activeSetName, systemImage: "square.stack")
        }
        .menuStyle(.borderlessButton)
    }

    private func calendarRow(_ calendar: CalendarInfo) -> some View {
        let visible = model.isVisible(calendar)
        let color = Color(rgb: EventPalette.marker(for: calendar.color, dark: colorScheme == .dark))
        return Button {
            model.toggleCalendar(calendar.id)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: visible ? "checkmark.square.fill" : "square")
                    .foregroundStyle(color)
                    .font(.system(size: 14))
                Text(calendar.title)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(calendar.title)
        .accessibilityValue(visible ? L.t("shown", "eingeblendet") : L.t("hidden", "ausgeblendet"))
    }
}

/// Menu bar commands with keyboard shortcuts.
public struct ACYVOCommands: Commands {
    @ObservedObject private var model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some Commands {
        // Display switches live in the standard View menu.
        CommandGroup(after: .toolbar) {
            Toggle(L.t("Rolling 12 Months", "Laufende 12 Monate"), isOn: Binding(
                get: { model.mode == .rolling },
                set: { model.mode = $0 ? .rolling : .calendarYear }
            ))
            .keyboardShortcut("r", modifiers: .command)
            Toggle(L.t("All-Day Events Only", "Nur Ganztägiges"), isOn: $model.allDayOnly)
                .keyboardShortcut("d", modifiers: .command)
            Toggle(L.t("Dim Past Days", "Vergangene Tage abblenden"), isOn: $model.dimPast)
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Toggle(L.t("Week Numbers", "Kalenderwochen"), isOn: $model.showWeekNumbers)
            Divider()
        }
        CommandMenu(L.t("Year", "Jahr")) {
            Button(L.t("Previous", "Zurück")) { model.goPrevious() }
                .keyboardShortcut("[", modifiers: .command)
            Button(L.t("Next", "Weiter")) { model.goNext() }
                .keyboardShortcut("]", modifiers: .command)
            Button(L.t("Today", "Heute")) { model.goToday() }
                .keyboardShortcut("t", modifiers: .command)
            Divider()
            Button(L.t("Find", "Suchen")) { model.focusSearch() }
                .keyboardShortcut("f", modifiers: .command)
            Divider()
            Button(L.t("Export PDF (A4)…", "PDF exportieren (A4) …")) {
                PDFExporter.exportWithPanel(model: model, paper: .a4)
            }
            .keyboardShortcut("e", modifiers: .command)
            Button(L.t("Export PDF (A3)…", "PDF exportieren (A3) …")) {
                PDFExporter.exportWithPanel(model: model, paper: .a3)
            }
        }
    }
}
