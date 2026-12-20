import Foundation

/// How an entry is drawn inside a day cell.
public enum EntryStyle: Sendable {
    /// Filled bar: all-day events and events that run over several days.
    case bar
    /// Dot plus title: events with a time.
    case dot
    /// Open circle plus title: reminders.
    case circle
}

/// The days an item covers in the grid and how it is drawn.
public struct ItemSpan: Equatable, Sendable {
    public let first: DayKey
    public let last: DayKey
    public let style: EntryStyle
}

/// One item on one specific day.
public struct DayEntry: Identifiable, Hashable, Sendable {
    public let item: CalendarItem
    public let day: DayKey
    public let spanStart: DayKey
    public let spanEnd: DayKey
    public let style: EntryStyle
    /// Fixed lane for bars that run over several days; `nil` for everything else.
    public let lane: Int?

    public var id: String { item.id + "@" + day.description }
    public var isMultiDay: Bool { spanStart != spanEnd }
    public var isFirstDay: Bool { day == spanStart }
    public var isLastDay: Bool { day == spanEnd }

    public static func == (a: DayEntry, b: DayEntry) -> Bool {
        a.item == b.item && a.day == b.day && a.lane == b.lane
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(item.id)
        hasher.combine(day)
    }
}

/// One horizontal slot inside a day cell.
public struct CellSlot: Identifiable, Hashable, Sendable {
    public enum Kind: Sendable {
        /// Multi-day bar in its lane.
        case bar
        /// Empty lane kept free so bars in higher lanes stay in place.
        case spacer
        /// Single-day entry (all-day, timed or reminder).
        case item
    }

    public let kind: Kind
    public let entry: DayEntry?
    public let showsLabel: Bool
    public let isNarrow: Bool
    public let id: String
}

/// What a day cell shows after applying the "at most N visible" rule.
public struct CellPresentation: Hashable, Sendable {
    public let slots: [CellSlot]
    public let hiddenCount: Int

    /// True when at least one bar or free lane stretches to fill the cell.
    public var hasFlexibleSlot: Bool {
        slots.contains { !$0.isNarrow && ($0.kind != .item || $0.entry?.style == .bar) }
    }
}

public struct DayCell: Identifiable, Sendable {
    public let key: DayKey
    /// 1 = Sunday ... 7 = Saturday.
    public let weekday: Int
    public let isWeekend: Bool
    public let isToday: Bool
    public let isPast: Bool
    public let isWeekStart: Bool
    public let weekOfYear: Int
    /// Everything on this day, sorted: multi-day bars by lane, all-day, timed, reminders.
    public let entries: [DayEntry]

    public var id: DayKey { key }

    /// - Parameters:
    ///   - maxLabeled: how many entries may show a title.
    ///   - maxLanes: how many multi-day lanes are drawn; bars in higher lanes count as hidden.
    public func presentation(maxLabeled: Int = 2, maxLanes: Int = 2) -> CellPresentation {
        let multi = entries.filter { $0.lane != nil }
        let shownMulti = multi.filter { ($0.lane ?? 0) < maxLanes }
        let singles = entries.filter { $0.lane == nil }

        // A multi-day bar gets its title on its first day and at the top of every month column.
        var budget = max(0, maxLabeled)
        var labeledIDs = Set<String>()
        for entry in shownMulti where entry.isFirstDay || key.day == 1 {
            if budget > 0 {
                labeledIDs.insert(entry.id)
                budget -= 1
            }
        }
        let shownSingles = Array(singles.prefix(budget))
        // Bars sharing a day with other bars split the width evenly; they only shrink to a
        // stripe when single-day entries need the room for their titles.
        let hasSingles = !shownSingles.isEmpty

        var slots: [CellSlot] = []
        if let top = shownMulti.compactMap({ $0.lane }).max() {
            for lane in 0...top {
                if let entry = shownMulti.first(where: { $0.lane == lane }) {
                    let labeled = labeledIDs.contains(entry.id)
                    slots.append(CellSlot(
                        kind: .bar,
                        entry: entry,
                        showsLabel: labeled,
                        isNarrow: labeled ? false : hasSingles,
                        id: entry.id
                    ))
                } else {
                    slots.append(CellSlot(
                        kind: .spacer,
                        entry: nil,
                        showsLabel: false,
                        isNarrow: hasSingles,
                        id: "spacer-\(lane)@" + key.description
                    ))
                }
            }
        }
        for entry in shownSingles {
            slots.append(CellSlot(kind: .item, entry: entry, showsLabel: true, isNarrow: false, id: entry.id))
        }

        let hidden = (multi.count - shownMulti.count) + (singles.count - shownSingles.count)
        return CellPresentation(slots: slots, hiddenCount: hidden)
    }
}

public struct MonthColumn: Identifiable, Sendable {
    public let yearMonth: YearMonth
    public let cells: [DayCell]
    public var id: YearMonth { yearMonth }
}

/// The whole grid: twelve month columns with their day cells.
public struct YearLayout: Sendable {
    public let columns: [MonthColumn]
    public let firstDay: DayKey
    public let lastDay: DayKey
    /// Number of lanes needed for overlapping multi-day bars.
    public let laneCount: Int

    public func cell(for key: DayKey) -> DayCell? {
        for column in columns where column.yearMonth == key.yearMonth {
            let index = key.day - 1
            return column.cells.indices.contains(index) ? column.cells[index] : nil
        }
        return nil
    }

    /// Index of the month column that holds `key`, if it is in the grid.
    public func columnIndex(for key: DayKey) -> Int? {
        columns.firstIndex { $0.yearMonth == key.yearMonth }
    }

    /// Works out which days an item covers and how it is drawn.
    public static func span(of item: CalendarItem, calendar: Calendar) -> ItemSpan {
        let first = calendar.dayKey(for: item.start)
        if item.kind == .reminder {
            return ItemSpan(first: first, last: first, style: .circle)
        }
        // The end instant is exclusive: an event ending at midnight does not touch the next day.
        let effectiveEnd = item.end > item.start ? item.end.addingTimeInterval(-1) : item.start
        var last = calendar.dayKey(for: effectiveEnd)
        if last < first { last = first }
        if item.kind == .allDay {
            return ItemSpan(first: first, last: last, style: .bar)
        }
        // Timed events become bars only when they really span days (24 hours or more).
        let isLong = item.end.timeIntervalSince(item.start) >= 24 * 3600
        if last > first && isLong {
            return ItemSpan(first: first, last: last, style: .bar)
        }
        return ItemSpan(first: first, last: first, style: .dot)
    }

    public static func build(
        start: YearMonth,
        monthCount: Int = 12,
        items: [CalendarItem],
        today: DayKey,
        calendar: Calendar,
        allDayOnly: Bool = false
    ) -> YearLayout {
        let count = max(1, monthCount)
        let months = (0..<count).map { start.adding(months: $0) }
        let gridStart = months[0].firstDay
        let gridEnd = months[count - 1].lastDay

        struct Spanned {
            let item: CalendarItem
            let span: ItemSpan
            var lane: Int?
        }

        var spanned: [Spanned] = []
        for item in items {
            let span = YearLayout.span(of: item, calendar: calendar)
            if span.last < gridStart || span.first > gridEnd { continue }
            if allDayOnly && span.style != .bar { continue }
            spanned.append(Spanned(item: item, span: span, lane: nil))
        }

        // Fixed lanes: every bar that runs over several days keeps one lane for its whole length.
        let multiIndices = spanned.indices
            .filter { spanned[$0].span.style == .bar && spanned[$0].span.first < spanned[$0].span.last }
            .sorted { a, b in
                let x = spanned[a]
                let y = spanned[b]
                if x.span.first != y.span.first { return x.span.first < y.span.first }
                if x.span.last != y.span.last { return x.span.last > y.span.last }
                if x.item.title != y.item.title { return x.item.title < y.item.title }
                return x.item.id < y.item.id
            }
        var laneEnds: [DayKey] = []
        for index in multiIndices {
            let span = spanned[index].span
            var assigned: Int?
            for (lane, end) in laneEnds.enumerated() where end < span.first {
                assigned = lane
                break
            }
            if let lane = assigned {
                laneEnds[lane] = span.last
            } else {
                laneEnds.append(span.last)
                assigned = laneEnds.count - 1
            }
            spanned[index].lane = assigned
        }

        var byDay: [DayKey: [DayEntry]] = [:]
        for s in spanned {
            let from = max(s.span.first, gridStart)
            let to = min(s.span.last, gridEnd)
            guard from <= to else { continue }
            var day = from
            while day <= to {
                byDay[day, default: []].append(DayEntry(
                    item: s.item,
                    day: day,
                    spanStart: s.span.first,
                    spanEnd: s.span.last,
                    style: s.span.style,
                    lane: s.lane
                ))
                day = day.next
            }
        }

        func rank(_ e: DayEntry) -> Int {
            if e.lane != nil { return 0 }
            switch e.style {
            case .bar: return 1
            case .dot: return 2
            case .circle: return 3
            }
        }

        var columns: [MonthColumn] = []
        for ym in months {
            var cells: [DayCell] = []
            for d in 1...ym.dayCount {
                let key = DayKey(year: ym.year, month: ym.month, day: d)
                let noon = calendar.noon(of: key)
                let entries = (byDay[key] ?? []).sorted { a, b in
                    let ra = rank(a)
                    let rb = rank(b)
                    if ra != rb { return ra < rb }
                    if ra == 0 { return (a.lane ?? 0) < (b.lane ?? 0) }
                    if ra >= 2 && a.item.start != b.item.start { return a.item.start < b.item.start }
                    if a.item.title != b.item.title { return a.item.title < b.item.title }
                    return a.item.id < b.item.id
                }
                cells.append(DayCell(
                    key: key,
                    weekday: key.weekday,
                    isWeekend: calendar.isDateInWeekend(noon),
                    isToday: key == today,
                    isPast: key < today,
                    isWeekStart: key.weekday == calendar.firstWeekday,
                    weekOfYear: calendar.component(.weekOfYear, from: noon),
                    entries: entries
                ))
            }
            columns.append(MonthColumn(yearMonth: ym, cells: cells))
        }

        return YearLayout(columns: columns, firstDay: gridStart, lastDay: gridEnd, laneCount: laneEnds.count)
    }
}
