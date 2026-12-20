import Foundation
import SwiftUI
import ACYVOCore

/// Pointer state for the grid: which day's preview is open and which entry is emphasised.
/// Kept apart from `AppModel` so moving the mouse does not redraw the whole grid.
///
/// The preview behaves like a menu: it opens for the day under the pointer, stays open while the
/// pointer is inside it, and closes when the pointer leaves both the day and the preview.
@MainActor
final class HoverState: ObservableObject {
    /// Day whose preview is currently shown.
    @Published private(set) var shown: DayKey?
    /// The entry that was clicked; its stripe stays highlighted until another click or Esc.
    @Published var selectedItemID: String?
    /// The entry under the pointer; its stripe is highlighted along its whole length.
    @Published var hoveredItemID: String?

    /// Day cell under the pointer, if any.
    private var hovered: DayKey?
    private var hoveredHasEntries = false
    private var shownHasPanel = false
    private var pointerInPanel = false
    private var pending: Task<Void, Never>?

    // The last two pointer positions, to tell sideways movement (towards the preview) from
    // movement up or down the column (on to the next day).
    private var lastPoint: CGPoint?
    private var lastTime: TimeInterval = 0
    private var previousPoint: CGPoint?
    private var previousTime: TimeInterval = 0

    /// How long the pointer may be outside both day and preview before the preview closes.
    private static let closeDelay: UInt64 = 300_000_000
    /// How long a preview holds on while the pointer crosses other days on its way into it.
    private static let aimDelay: UInt64 = 350_000_000

    /// The entry to emphasise: the one under the pointer, else the clicked one.
    var emphasisedItemID: String? {
        hoveredItemID ?? selectedItemID
    }

    func track(_ point: CGPoint) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastTime > 0.03 else { return }
        previousPoint = lastPoint
        previousTime = lastTime
        lastPoint = point
        lastTime = now
    }

    private var movingSideways: Bool {
        guard let from = previousPoint, let to = lastPoint, lastTime - previousTime < 0.3 else { return false }
        let dx = abs(to.x - from.x)
        let dy = abs(to.y - from.y)
        return dx > 1 && dx >= dy * 0.6
    }

    func cellHover(_ key: DayKey, inside: Bool, hasEntries: Bool) {
        if inside {
            hovered = key
            hoveredHasEntries = hasEntries
        } else if hovered == key {
            hovered = nil
        } else {
            return
        }
        update()
    }

    func panelHover(_ inside: Bool) {
        guard pointerInPanel != inside else { return }
        pointerInPanel = inside
        update()
    }

    /// Closes the preview at once (Esc).
    func dismiss() {
        pending?.cancel()
        show(nil)
    }

    private func show(_ key: DayKey?) {
        if shown != key {
            if pointerInPanel {
                // The old panel disappears under the pointer without reporting that the pointer left it.
                pointerInPanel = false
                hoveredItemID = nil
            }
            shown = key
        }
        shownHasPanel = key != nil && key == hovered && hoveredHasEntries
    }

    private func update() {
        pending?.cancel()
        if pointerInPanel { return }

        guard let target = hovered else {
            // Over neither a day nor the preview: give the pointer a moment to arrive in the preview.
            guard shown != nil else { return }
            pending = Task { [weak self] in
                try? await Task.sleep(nanoseconds: HoverState.closeDelay)
                guard !Task.isCancelled, let self else { return }
                if !self.pointerInPanel && self.hovered == nil {
                    self.show(nil)
                }
            }
            return
        }

        if shown == nil || shown == target || !shownHasPanel || !movingSideways {
            show(target)
            return
        }

        // A preview is open and the pointer moves sideways across another day: it is probably on its
        // way into the preview, so hold on briefly before switching.
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: HoverState.aimDelay)
            guard !Task.isCancelled, let self else { return }
            if !self.pointerInPanel, let current = self.hovered {
                self.show(current)
            }
        }
    }
}

/// Calendars of one account, as shown in the sidebar.
public struct CalendarGroup: Identifiable {
    public let id: String
    public let title: String
    public let calendars: [CalendarInfo]
}

/// Everything the grid needs to draw, detached from the model.
struct GridConfig {
    var dark: Bool
    var rolling: Bool
    var showWeekNumbers: Bool
    var dimPast: Bool
    var matchIDs: Set<String>?
    var colors: [String: RGB]
    var calendarTitles: [String: String]
    var formatting: Formatting
    /// Off for printing: a wall planner should not mark the day it was exported.
    var showToday = true

    var theme: Theme { Theme(dark: dark) }

    func color(for item: CalendarItem) -> RGB {
        colors[item.calendarID] ?? .gray
    }

    func isMatch(_ item: CalendarItem) -> Bool {
        guard let matchIDs else { return true }
        return matchIDs.contains(item.id)
    }
}

@MainActor
public final class AppModel: ObservableObject {
    public enum Mode: String, CaseIterable, Sendable {
        /// January to December of one year.
        case calendarYear
        /// Twelve months starting at any month.
        case rolling
    }

    public enum Access: Sendable {
        case unknown
        case granted
        case denied
    }

    private enum Keys {
        static let mode = "acyvo.mode"
        static let hidden = "acyvo.hiddenCalendars"
        static let allDayOnly = "acyvo.allDayOnly"
        static let dimPast = "acyvo.dimPast"
        static let weekNumbers = "acyvo.weekNumbers"
        static let sets = "acyvo.sets"
    }

    // MARK: Published state

    @Published public var mode: Mode {
        didSet {
            guard mode != oldValue else { return }
            defaults.set(mode.rawValue, forKey: Keys.mode)
            modeChanged()
        }
    }

    @Published public private(set) var start: YearMonth
    @Published public private(set) var calendars: [CalendarInfo] = []

    @Published public var hiddenCalendarIDs: Set<String> {
        didSet {
            guard hiddenCalendarIDs != oldValue else { return }
            defaults.set(hiddenCalendarIDs.sorted(), forKey: Keys.hidden)
            rebuild()
        }
    }

    @Published public var allDayOnly: Bool {
        didSet {
            guard allDayOnly != oldValue else { return }
            defaults.set(allDayOnly, forKey: Keys.allDayOnly)
            rebuild()
        }
    }

    @Published public var dimPast: Bool {
        didSet { defaults.set(dimPast, forKey: Keys.dimPast) }
    }

    @Published public var showWeekNumbers: Bool {
        didSet { defaults.set(showWeekNumbers, forKey: Keys.weekNumbers) }
    }

    @Published public var searchText: String = "" {
        didSet {
            guard searchText != oldValue else { return }
            updateMatches()
        }
    }

    @Published public private(set) var layout: YearLayout
    @Published public private(set) var matchIDs: Set<String>?
    @Published public private(set) var matchCount: Int = 0
    @Published public private(set) var access: Access = .unknown
    @Published public private(set) var eventsAllowed = false
    @Published public private(set) var remindersAllowed = false
    @Published public private(set) var searchFocusTick = 0

    @Published public var sets: [CalendarSet] {
        didSet {
            guard sets != oldValue else { return }
            if let data = try? JSONEncoder().encode(sets) {
                defaults.set(data, forKey: Keys.sets)
            }
        }
    }

    // MARK: Dependencies

    let calendar: Calendar
    let formatting: Formatting
    private let source: CalendarSource
    private let defaults: UserDefaults
    private let now: () -> Date

    private var items: [CalendarItem] = []
    private var generation = 0
    private var bootstrapped = false
    private var pendingRefresh: Task<Void, Never>?

    public init(
        source: CalendarSource,
        calendar: Calendar,
        locale: Locale = .current,
        defaults: UserDefaults = .standard,
        initialStart: YearMonth? = nil,
        now: @escaping () -> Date = { Date() }
    ) {
        self.source = source
        self.calendar = calendar
        self.defaults = defaults
        self.now = now
        self.formatting = Formatting(calendar: calendar, locale: locale)

        let storedMode = Mode(rawValue: defaults.string(forKey: Keys.mode) ?? "") ?? .calendarYear
        let today = calendar.dayKey(for: now())
        let firstMonth = initialStart
            ?? (storedMode == .calendarYear ? YearMonth(year: today.year, month: 1) : today.yearMonth)

        self.mode = storedMode
        self.start = firstMonth
        self.hiddenCalendarIDs = Set(defaults.stringArray(forKey: Keys.hidden) ?? [])
        self.allDayOnly = defaults.bool(forKey: Keys.allDayOnly)
        self.dimPast = (defaults.object(forKey: Keys.dimPast) as? Bool) ?? true
        self.showWeekNumbers = (defaults.object(forKey: Keys.weekNumbers) as? Bool) ?? true
        if let data = defaults.data(forKey: Keys.sets),
           let decoded = try? JSONDecoder().decode([CalendarSet].self, from: data) {
            self.sets = decoded
        } else {
            self.sets = []
        }
        self.layout = YearLayout.build(start: firstMonth, items: [], today: today, calendar: calendar)
    }

    /// The model the app uses: real calendars, or made-up data when launched with `-ACYVOSampleData YES`.
    public static func live() -> AppModel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.current
        calendar.timeZone = TimeZone.current
        calendar.firstWeekday = Calendar.current.firstWeekday
        calendar.minimumDaysInFirstWeek = Calendar.current.minimumDaysInFirstWeek

        // Launch options use the standard "-Key value" form, e.g. `-ACYVOSampleData YES -ACYVOYear 2027`.
        // (Bare values such as "2027" would be taken by AppKit as a file to open.)
        let launch = UserDefaults.standard
        var initialStart: YearMonth?
        let year = launch.integer(forKey: "ACYVOYear")
        if (1900...2200).contains(year) {
            initialStart = YearMonth(year: year, month: 1)
        }
        if launch.bool(forKey: "ACYVOSampleData") {
            let defaults = UserDefaults(suiteName: "acyvo.sample") ?? .standard
            return AppModel(source: SampleSource(calendar: calendar), calendar: calendar, defaults: defaults, initialStart: initialStart)
        }
        return AppModel(source: EventKitSource(), calendar: calendar, initialStart: initialStart)
    }

    // MARK: Derived values

    public var title: String {
        switch mode {
        case .calendarYear:
            return String(start.year)
        case .rolling:
            return formatting.shortMonthFullYear(start) + " – " + formatting.shortMonthFullYear(start.adding(months: 11))
        }
    }

    var today: DayKey { calendar.dayKey(for: now()) }

    var visibleItems: [CalendarItem] {
        items.filter { !hiddenCalendarIDs.contains($0.calendarID) }
    }

    public var calendarGroups: [CalendarGroup] {
        var groups: [CalendarGroup] = []
        let eventCalendars = calendars.filter { !$0.isReminderList }
        var sources: [String] = []
        for calendar in eventCalendars where !sources.contains(calendar.sourceTitle) {
            sources.append(calendar.sourceTitle)
        }
        for source in sources {
            groups.append(CalendarGroup(
                id: "events-" + source,
                title: source.isEmpty ? L.t("Calendars", "Kalender") : source,
                calendars: eventCalendars.filter { $0.sourceTitle == source }
            ))
        }
        let lists = calendars.filter { $0.isReminderList }
        if !lists.isEmpty {
            groups.append(CalendarGroup(id: "reminders", title: L.t("Reminders", "Erinnerungen"), calendars: lists))
        }
        return groups
    }

    public var activeSetID: String? {
        let visible = Set(calendars.map { $0.id }).subtracting(hiddenCalendarIDs)
        return sets.first { Set($0.visibleCalendarIDs).intersection(Set(calendars.map { $0.id })) == visible }?.id
    }

    func gridConfig(dark: Bool) -> GridConfig {
        var colors: [String: RGB] = [:]
        var titles: [String: String] = [:]
        for calendar in calendars {
            colors[calendar.id] = calendar.color
            titles[calendar.id] = calendar.title
        }
        return GridConfig(
            dark: dark,
            rolling: mode == .rolling,
            showWeekNumbers: showWeekNumbers,
            // A year that lies completely in the past is not dimmed: there is nothing to set it apart from.
            dimPast: dimPast && layout.lastDay >= today,
            matchIDs: matchIDs,
            colors: colors,
            calendarTitles: titles,
            formatting: formatting
        )
    }

    // MARK: Loading

    /// Asks for calendar access once and loads everything.
    public func bootstrap() async {
        guard !bootstrapped else { return }
        bootstrapped = true
        let result = await source.requestAccess()
        eventsAllowed = result.events
        remindersAllowed = result.reminders
        access = (result.events || result.reminders) ? .granted : .denied
        refreshCalendars()
        source.onChange = { [weak self] in
            self?.sourceChanged()
        }
        await reload()
    }

    public func reload() async {
        generation += 1
        let current = generation
        let from = calendar.startDate(of: layout.firstDay)
        let to = calendar.startDate(of: layout.lastDay.next)
        let fetched = await source.items(from: from, to: to)
        guard current == generation else { return }
        items = fetched
        rebuild()
    }

    private func refreshCalendars() {
        calendars = source.calendars().sorted { a, b in
            (a.sourceTitle.lowercased(), a.title.lowercased()) < (b.sourceTitle.lowercased(), b.title.lowercased())
        }
    }

    private func sourceChanged() {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled, let self else { return }
            self.refreshCalendars()
            await self.reload()
        }
    }

    private func rebuild() {
        layout = YearLayout.build(
            start: start,
            items: visibleItems,
            today: today,
            calendar: calendar,
            allDayOnly: allDayOnly
        )
        updateMatches()
    }

    private func updateMatches() {
        let ids = Search.matchingIDs(in: visibleItems, query: searchText)
        matchIDs = ids
        guard let ids else {
            matchCount = 0
            return
        }
        var seen = Set<String>()
        for column in layout.columns {
            for cell in column.cells {
                for entry in cell.entries where ids.contains(entry.item.id) {
                    seen.insert(entry.item.id)
                }
            }
        }
        matchCount = seen.count
    }

    // MARK: Navigation

    public func goPrevious() {
        setStart(start.adding(months: mode == .calendarYear ? -12 : -1))
    }

    public func goNext() {
        setStart(start.adding(months: mode == .calendarYear ? 12 : 1))
    }

    public func goToday() {
        let day = today
        setStart(mode == .calendarYear ? YearMonth(year: day.year, month: 1) : day.yearMonth)
    }

    private func setStart(_ newStart: YearMonth) {
        guard newStart != start else { return }
        start = newStart
        rebuild()
        Task { await reload() }
    }

    private func modeChanged() {
        let day = today
        switch mode {
        case .rolling:
            start = start.year == day.year ? day.yearMonth : YearMonth(year: start.year, month: 1)
        case .calendarYear:
            start = YearMonth(year: start.adding(months: 5).year, month: 1)
        }
        rebuild()
        Task { await reload() }
    }

    public func focusSearch() {
        searchFocusTick += 1
    }

    // MARK: Calendars and sets

    public func isVisible(_ calendar: CalendarInfo) -> Bool {
        !hiddenCalendarIDs.contains(calendar.id)
    }

    public func toggleCalendar(_ id: String) {
        if hiddenCalendarIDs.contains(id) {
            hiddenCalendarIDs.remove(id)
        } else {
            hiddenCalendarIDs.insert(id)
        }
    }

    public func showAllCalendars() {
        hiddenCalendarIDs = []
    }

    public func saveSet(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let visible = calendars.map { $0.id }.filter { !hiddenCalendarIDs.contains($0) }
        if let index = sets.firstIndex(where: { $0.name == trimmed }) {
            sets[index].visibleCalendarIDs = visible
        } else {
            sets.append(CalendarSet(id: UUID().uuidString, name: trimmed, visibleCalendarIDs: visible))
        }
    }

    public func applySet(_ set: CalendarSet) {
        let visible = Set(set.visibleCalendarIDs)
        hiddenCalendarIDs = Set(calendars.map { $0.id }).subtracting(visible)
    }

    public func deleteSet(_ set: CalendarSet) {
        sets.removeAll { $0.id == set.id }
    }

    // MARK: Opening in Apple's apps

    func open(item: CalendarItem) {
        ExternalOpener.open(item: item)
    }

    func open(day: DayKey) {
        let firstEvent = layout.cell(for: day)?.entries.first { $0.item.kind != .reminder }?.item
        ExternalOpener.open(day: day, calendar: calendar, firstEvent: firstEvent)
    }
}
