import Foundation

/// How an entry is drawn inside a day cell.
public enum EntryStyle: Sendable {
    /// Stripe in a lane plus title on a coloured background: all-day events, one day or several.
    case bar
    /// Thin coloured bar plus title in normal text: events with a time.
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
    /// Fixed lane for all-day events (one day or several); `nil` for timed events and reminders.
    public let lane: Int?

    public var id: String { item.id + "@" + day.description }
    public var isMultiDay: Bool { spanStart != spanEnd }
    public var isFirstDay: Bool { day == spanStart }
    public var isLastDay: Bool { day == spanEnd }
    /// Number of days the item covers, 1 for a single day.
    public var lengthInDays: Int { spanEnd.ordinal - spanStart.ordinal + 1 }

    public static func == (a: DayEntry, b: DayEntry) -> Bool {
        a.item == b.item && a.day == b.day && a.lane == b.lane
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(item.id)
        hasher.combine(day)
    }
}

/// A title drawn inside a day cell.
public struct CellLabel: Identifiable, Hashable, Sendable {
    public enum Kind: Sendable {
        /// First day of an all-day event (one day or several). Its bar is the stripe in its lane.
        case allDay
        /// A timed event or reminder; drawn by its `style`.
        case entry
    }

    public let kind: Kind
    public let entry: DayEntry

    public var id: String { entry.id }
    public var title: String { entry.item.title }
}

/// What a day cell shows: lane stripes for all-day events, a few titles, and a count of the rest.
public struct CellPresentation: Hashable, Sendable {
    /// Index = lane. `nil` is a free lane that stays empty so the stripes of other lanes keep their place.
    /// Every all-day event is always drawn here; none is folded into the "+n" counter.
    public let lanes: [DayEntry?]
    /// Titles that may be drawn, most important first: multi-day, single all-day, timed, reminders.
    public let labelCandidates: [CellLabel]

    /// How many timed events and reminders stay invisible when only `shown` titles are drawn.
    /// All-day events never count: their stripe is always there.
    public func hiddenCount(showing shown: Int) -> Int {
        labelCandidates.dropFirst(max(0, shown)).filter { $0.kind == .entry }.count
    }
}

/// Decides how many titles fit into a cell, so nothing is squeezed down to "…".
public enum LabelFitter {
    /// Rough text width; exact layout is left to the view, this only decides how many titles to try.
    public static func estimatedWidth(of text: String, fontSize: Double) -> Double {
        var width = 0.0
        for scalar in text.unicodeScalars {
            if scalar.value >= 0x2190 {
                width += fontSize * 1.15
            } else if scalar.properties.isUppercase {
                width += fontSize * 0.68
            } else if scalar == " " || scalar == "." || scalar == "," || scalar == "i" || scalar == "l" {
                width += fontSize * 0.3
            } else {
                width += fontSize * 0.56
            }
        }
        return width
    }

    /// - Parameters:
    ///   - titles: candidate titles, most important first.
    ///   - available: width left for titles and the "+n" counter.
    ///   - decoration: width of the marker or padding that comes with each title.
    ///   - otherHidden: entries that are hidden regardless of how many titles are shown.
    ///   - countsWhenHidden: per title, whether leaving it out adds to the "+n" counter.
    ///     `nil` means every title does.
    /// - Returns: how many titles to draw. The first one is always drawn when there is any.
    public static func count(
        titles: [String],
        available: Double,
        fontSize: Double,
        decoration: Double,
        spacing: Double,
        otherHidden: Int,
        maximum: Int = 3,
        countsWhenHidden: [Bool]? = nil
    ) -> Int {
        guard !titles.isEmpty else { return 0 }
        let counterWidth = fontSize * 1.9
        let minimumText = fontSize * 3.2
        var best = 1
        var n = min(maximum, titles.count)
        while n > 1 {
            var droppedCounts = n < titles.count
            if let flags = countsWhenHidden, flags.count == titles.count {
                droppedCounts = flags.dropFirst(n).contains(true)
            }
            let needsCounter = otherHidden > 0 || droppedCounts
            var room = available - (needsCounter ? counterWidth + spacing : 0)
            var fits = true
            for (index, title) in titles.prefix(n).enumerated() {
                let full = estimatedWidth(of: title, fontSize: fontSize)
                // The last title may be cut short; the ones before it should fit completely.
                let wanted = index == n - 1 ? min(full, minimumText) : full
                room -= wanted + decoration + (index > 0 ? spacing : 0)
                if room < 0 {
                    fits = false
                    break
                }
            }
            if fits {
                best = n
                break
            }
            n -= 1
        }
        return best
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
    /// Everything on this day, sorted: all-day events by lane, then timed events, then reminders.
    public let entries: [DayEntry]

    public var id: DayKey { key }

    public func presentation() -> CellPresentation {
        let bars = entries.filter { $0.lane != nil }
        let others = entries.filter { $0.lane == nil }

        var lanes: [DayEntry?] = []
        if let top = bars.compactMap({ $0.lane }).max() {
            lanes = Array(repeating: nil, count: top + 1)
            for entry in bars {
                if let lane = entry.lane {
                    lanes[lane] = entry
                }
            }
        }

        // Titles in order of importance: multi-day events, single all-day events, timed events,
        // reminders. An all-day event gets its title on its first day only; after that, and across
        // a month boundary, just its stripe continues.
        // Among multi-day events the longest comes first; equally long ones go by lane.
        var candidates: [CellLabel] = []
        let starting = bars.filter { $0.isFirstDay }
        let multiDay = starting.filter { $0.isMultiDay }.sorted { a, b in
            if a.lengthInDays != b.lengthInDays { return a.lengthInDays > b.lengthInDays }
            return (a.lane ?? 0) < (b.lane ?? 0)
        }
        let singleDay = starting.filter { !$0.isMultiDay }.sorted { ($0.lane ?? 0) < ($1.lane ?? 0) }
        for entry in multiDay + singleDay {
            candidates.append(CellLabel(kind: .allDay, entry: entry))
        }
        for entry in others {
            candidates.append(CellLabel(kind: .entry, entry: entry))
        }

        return CellPresentation(lanes: lanes, labelCandidates: candidates)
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
    /// Number of lanes needed for overlapping all-day events.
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

        // Fixed lanes: every all-day event, one day or many, keeps one lane for its whole length.
        let multiIndices = spanned.indices
            .filter { spanned[$0].span.style == .bar }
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
