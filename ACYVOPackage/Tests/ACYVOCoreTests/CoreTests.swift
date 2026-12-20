import XCTest
@testable import ACYVOCore

private func berlin() -> Calendar {
    var c = Calendar(identifier: .iso8601)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
}

private func date(_ cal: Calendar, _ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    var c = DateComponents()
    c.year = y
    c.month = m
    c.day = d
    c.hour = h
    c.minute = min
    return cal.date(from: c)!
}

/// All-day item the way EventKit reports it: ends 23:59:59 on the last day.
private func allDay(_ cal: Calendar, _ id: String, _ title: String, from: (Int, Int, Int), to: (Int, Int, Int), calendarID: String = "c") -> CalendarItem {
    let start = date(cal, from.0, from.1, from.2)
    let nextDay = DayKey(year: to.0, month: to.1, day: to.2).next
    let end = date(cal, nextDay.year, nextDay.month, nextDay.day).addingTimeInterval(-1)
    return CalendarItem(id: id, title: title, kind: .allDay, start: start, end: end, calendarID: calendarID)
}

private func timed(_ cal: Calendar, _ id: String, _ title: String, start: Date, minutes: Double, location: String? = nil) -> CalendarItem {
    CalendarItem(id: id, title: title, kind: .timed, start: start, end: start.addingTimeInterval(minutes * 60), calendarID: "c", location: location)
}

private let day0 = DayKey(year: 2027, month: 6, day: 15)

final class DayKeyTests: XCTestCase {
    func testDaysInMonthAndLeapYears() {
        XCTAssertEqual(DayKey.daysInMonth(year: 2027, month: 2), 28)
        XCTAssertEqual(DayKey.daysInMonth(year: 2028, month: 2), 29)
        XCTAssertEqual(DayKey.daysInMonth(year: 2100, month: 2), 28)
        XCTAssertEqual(DayKey.daysInMonth(year: 2000, month: 2), 29)
        XCTAssertEqual(DayKey.daysInMonth(year: 2027, month: 4), 30)
        XCTAssertEqual(DayKey.daysInMonth(year: 2027, month: 12), 31)
    }

    func testNextCrossesMonthAndYear() {
        XCTAssertEqual(DayKey(year: 2027, month: 1, day: 31).next, DayKey(year: 2027, month: 2, day: 1))
        XCTAssertEqual(DayKey(year: 2027, month: 2, day: 28).next, DayKey(year: 2027, month: 3, day: 1))
        XCTAssertEqual(DayKey(year: 2028, month: 2, day: 28).next, DayKey(year: 2028, month: 2, day: 29))
        XCTAssertEqual(DayKey(year: 2027, month: 12, day: 31).next, DayKey(year: 2028, month: 1, day: 1))
    }

    func testOrdinalAndWeekday() {
        XCTAssertEqual(DayKey(year: 1970, month: 1, day: 1).ordinal, 0)
        XCTAssertEqual(DayKey(year: 2000, month: 3, day: 1).ordinal, 11017)
        XCTAssertEqual(DayKey(year: 2026, month: 12, day: 20).weekday, 1) // Sunday
        XCTAssertEqual(DayKey(year: 2027, month: 1, day: 1).weekday, 6)   // Friday
    }

    func testWeekdayMatchesCalendarForThreeYears() {
        let cal = berlin()
        var key = DayKey(year: 2026, month: 1, day: 1)
        let end = DayKey(year: 2028, month: 12, day: 31)
        var previousOrdinal = key.ordinal - 1
        while key <= end {
            let expected = cal.component(.weekday, from: cal.noon(of: key))
            XCTAssertEqual(key.weekday, expected, "weekday mismatch on \(key)")
            XCTAssertEqual(key.ordinal, previousOrdinal + 1, "ordinal gap on \(key)")
            XCTAssertEqual(cal.dayKey(for: cal.startDate(of: key)), key)
            previousOrdinal = key.ordinal
            key = key.next
        }
    }

    func testComparableAndDescription() {
        XCTAssertTrue(DayKey(year: 2026, month: 12, day: 31) < DayKey(year: 2027, month: 1, day: 1))
        XCTAssertTrue(DayKey(year: 2027, month: 1, day: 31) < DayKey(year: 2027, month: 2, day: 1))
        XCTAssertEqual(DayKey(year: 2027, month: 3, day: 5).description, "2027-03-05")
    }

    func testYearMonthAdding() {
        XCTAssertEqual(YearMonth(year: 2026, month: 12).adding(months: 1), YearMonth(year: 2027, month: 1))
        XCTAssertEqual(YearMonth(year: 2027, month: 1).adding(months: -1), YearMonth(year: 2026, month: 12))
        XCTAssertEqual(YearMonth(year: 2027, month: 1).adding(months: 11), YearMonth(year: 2027, month: 12))
        XCTAssertEqual(YearMonth(year: 2027, month: 5).adding(months: -12), YearMonth(year: 2026, month: 5))
        XCTAssertEqual(YearMonth(year: 2027, month: 5).adding(months: 24), YearMonth(year: 2029, month: 5))
    }

    func testDayKeyRespectsTimeZone() {
        let cal = berlin()
        var utc = Calendar(identifier: .iso8601)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let lateUTC = date(utc, 2027, 6, 30, 23, 30)
        XCTAssertEqual(utc.dayKey(for: lateUTC), DayKey(year: 2027, month: 6, day: 30))
        XCTAssertEqual(cal.dayKey(for: lateUTC), DayKey(year: 2027, month: 7, day: 1))
    }
}

final class SpanTests: XCTestCase {
    func testAllDaySingleDayAsEventKitReportsIt() {
        let cal = berlin()
        let item = allDay(cal, "a", "Karfreitag", from: (2027, 3, 26), to: (2027, 3, 26))
        let span = YearLayout.span(of: item, calendar: cal)
        XCTAssertEqual(span, ItemSpan(first: DayKey(year: 2027, month: 3, day: 26), last: DayKey(year: 2027, month: 3, day: 26), style: .bar))
    }

    func testAllDayWithExclusiveMidnightEnd() {
        let cal = berlin()
        let item = CalendarItem(id: "a", title: "x", kind: .allDay, start: date(cal, 2027, 3, 26), end: date(cal, 2027, 3, 27), calendarID: "c")
        let span = YearLayout.span(of: item, calendar: cal)
        XCTAssertEqual(span.first, span.last)
    }

    func testAllDayOnDaylightSavingDays() {
        let cal = berlin()
        // 28 March 2027 has 23 hours, 31 October 2027 has 25 hours in Berlin.
        for (m, d) in [(3, 28), (10, 31)] {
            let item = allDay(cal, "a", "x", from: (2027, m, d), to: (2027, m, d))
            let span = YearLayout.span(of: item, calendar: cal)
            XCTAssertEqual(span.first, DayKey(year: 2027, month: m, day: d))
            XCTAssertEqual(span.last, DayKey(year: 2027, month: m, day: d))
        }
        let week = allDay(cal, "b", "x", from: (2027, 3, 26), to: (2027, 3, 30))
        let span = YearLayout.span(of: week, calendar: cal)
        XCTAssertEqual(span.last, DayKey(year: 2027, month: 3, day: 30))
    }

    func testTimedEvents() {
        let cal = berlin()
        let late = timed(cal, "a", "Party", start: date(cal, 2027, 5, 1, 22, 0), minutes: 180)
        XCTAssertEqual(YearLayout.span(of: late, calendar: cal), ItemSpan(first: DayKey(year: 2027, month: 5, day: 1), last: DayKey(year: 2027, month: 5, day: 1), style: .dot))

        let untilMidnight = timed(cal, "b", "Kino", start: date(cal, 2027, 5, 1, 20, 0), minutes: 240)
        XCTAssertEqual(YearLayout.span(of: untilMidnight, calendar: cal).style, .dot)

        let trip = timed(cal, "c", "Reise", start: date(cal, 2027, 5, 3, 10, 0), minutes: 50 * 60)
        XCTAssertEqual(YearLayout.span(of: trip, calendar: cal), ItemSpan(first: DayKey(year: 2027, month: 5, day: 3), last: DayKey(year: 2027, month: 5, day: 5), style: .bar))

        let dayAndABit = timed(cal, "d", "x", start: date(cal, 2027, 5, 3, 23, 0), minutes: 24.5 * 60)
        XCTAssertEqual(YearLayout.span(of: dayAndABit, calendar: cal), ItemSpan(first: DayKey(year: 2027, month: 5, day: 3), last: DayKey(year: 2027, month: 5, day: 4), style: .bar))
    }

    func testReminder() {
        let cal = berlin()
        let due = date(cal, 2027, 4, 10, 9, 0)
        let item = CalendarItem(id: "r", title: "Reifen", kind: .reminder, start: due, end: due, calendarID: "todo")
        XCTAssertEqual(YearLayout.span(of: item, calendar: cal), ItemSpan(first: DayKey(year: 2027, month: 4, day: 10), last: DayKey(year: 2027, month: 4, day: 10), style: .circle))
    }
}

final class LayoutTests: XCTestCase {
    func testGridShape() {
        let cal = berlin()
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [], today: day0, calendar: cal)
        XCTAssertEqual(layout.columns.count, 12)
        XCTAssertEqual(layout.columns[1].cells.count, 28)
        XCTAssertEqual(layout.columns[11].cells.count, 31)
        XCTAssertEqual(layout.firstDay, DayKey(year: 2027, month: 1, day: 1))
        XCTAssertEqual(layout.lastDay, DayKey(year: 2027, month: 12, day: 31))
        XCTAssertEqual(layout.columns.reduce(0) { $0 + $1.cells.count }, 365)

        let leap = YearLayout.build(start: YearMonth(year: 2028, month: 1), items: [], today: day0, calendar: cal)
        XCTAssertEqual(leap.columns[1].cells.count, 29)
        XCTAssertEqual(leap.columns.reduce(0) { $0 + $1.cells.count }, 366)
    }

    func testRollingRange() {
        let cal = berlin()
        let layout = YearLayout.build(start: YearMonth(year: 2026, month: 12), items: [], today: day0, calendar: cal)
        XCTAssertEqual(layout.columns[0].yearMonth, YearMonth(year: 2026, month: 12))
        XCTAssertEqual(layout.columns[11].yearMonth, YearMonth(year: 2027, month: 11))
        XCTAssertEqual(layout.firstDay, DayKey(year: 2026, month: 12, day: 1))
        XCTAssertEqual(layout.lastDay, DayKey(year: 2027, month: 11, day: 30))
        XCTAssertEqual(layout.columnIndex(for: DayKey(year: 2027, month: 1, day: 5)), 1)
        XCTAssertNil(layout.columnIndex(for: DayKey(year: 2027, month: 12, day: 5)))
    }

    func testCellFlags() {
        let cal = berlin()
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [], today: day0, calendar: cal)
        let yesterday = layout.cell(for: DayKey(year: 2027, month: 6, day: 14))!
        let today = layout.cell(for: day0)!
        let tomorrow = layout.cell(for: DayKey(year: 2027, month: 6, day: 16))!
        XCTAssertTrue(yesterday.isPast)
        XCTAssertFalse(yesterday.isToday)
        XCTAssertTrue(today.isToday)
        XCTAssertFalse(today.isPast)
        XCTAssertFalse(tomorrow.isPast)

        // 2 January 2027 is a Saturday, 4 January a Monday.
        XCTAssertTrue(layout.cell(for: DayKey(year: 2027, month: 1, day: 2))!.isWeekend)
        XCTAssertTrue(layout.cell(for: DayKey(year: 2027, month: 1, day: 3))!.isWeekend)
        XCTAssertFalse(layout.cell(for: DayKey(year: 2027, month: 1, day: 4))!.isWeekend)
        XCTAssertNil(layout.cell(for: DayKey(year: 2027, month: 2, day: 30)))
        XCTAssertNil(layout.cell(for: DayKey(year: 2028, month: 1, day: 1)))
    }

    func testIsoWeekNumbers() {
        let cal = berlin()
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [], today: day0, calendar: cal)
        let jan1 = layout.cell(for: DayKey(year: 2027, month: 1, day: 1))!
        let jan4 = layout.cell(for: DayKey(year: 2027, month: 1, day: 4))!
        let jan5 = layout.cell(for: DayKey(year: 2027, month: 1, day: 5))!
        XCTAssertEqual(jan1.weekOfYear, 53)
        XCTAssertFalse(jan1.isWeekStart)
        XCTAssertEqual(jan4.weekOfYear, 1)
        XCTAssertTrue(jan4.isWeekStart)
        XCTAssertFalse(jan5.isWeekStart)
        let mondays = layout.columns.flatMap { $0.cells }.filter { $0.isWeekStart }
        XCTAssertEqual(mondays.count, 52)
    }

    func testLanesStayFixedAndAreReused() {
        let cal = berlin()
        let a = allDay(cal, "a", "Sommerurlaub", from: (2027, 8, 2), to: (2027, 8, 20))
        let b = allDay(cal, "b", "Segeln", from: (2027, 8, 10), to: (2027, 8, 12))
        let c = allDay(cal, "c", "Besuch", from: (2027, 8, 21), to: (2027, 8, 25))
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [c, b, a], today: day0, calendar: cal)
        XCTAssertEqual(layout.laneCount, 2)

        for d in 2...20 {
            let cell = layout.cell(for: DayKey(year: 2027, month: 8, day: d))!
            XCTAssertEqual(cell.entries.first { $0.item.id == "a" }?.lane, 0, "day \(d)")
        }
        for d in 10...12 {
            let cell = layout.cell(for: DayKey(year: 2027, month: 8, day: d))!
            XCTAssertEqual(cell.entries.first { $0.item.id == "b" }?.lane, 1, "day \(d)")
            XCTAssertEqual(cell.entries.map { $0.item.id }, ["a", "b"])
        }
        let after = layout.cell(for: DayKey(year: 2027, month: 8, day: 21))!
        XCTAssertEqual(after.entries.map { $0.item.id }, ["c"])
        XCTAssertEqual(after.entries[0].lane, 0)
        XCTAssertTrue(layout.cell(for: DayKey(year: 2027, month: 8, day: 26))!.entries.isEmpty)
    }

    func testStripesAndTitlesOfOverlappingEvents() {
        let cal = berlin()
        let a = allDay(cal, "a", "Sommerurlaub", from: (2027, 8, 2), to: (2027, 8, 20))
        let b = allDay(cal, "b", "Segeln", from: (2027, 8, 10), to: (2027, 8, 12))
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [a, b], today: day0, calendar: cal)

        let first = layout.cell(for: DayKey(year: 2027, month: 8, day: 2))!.presentation()
        XCTAssertEqual(first.lanes.map { $0?.item.id }, ["a"])
        XCTAssertEqual(first.labelCandidates.map { $0.kind }, [.allDay])
        XCTAssertEqual(first.labelCandidates.map { $0.title }, ["Sommerurlaub"])

        let alone = layout.cell(for: DayKey(year: 2027, month: 8, day: 5))!.presentation()
        XCTAssertEqual(alone.lanes.map { $0?.item.id }, ["a"])
        XCTAssertTrue(alone.labelCandidates.isEmpty)
        XCTAssertEqual(alone.hiddenCount(showing: 0), 0)

        let start = layout.cell(for: DayKey(year: 2027, month: 8, day: 10))!.presentation()
        XCTAssertEqual(start.lanes.map { $0?.item.id }, ["a", "b"])
        XCTAssertEqual(start.labelCandidates.map { $0.entry.item.id }, ["b"])
        XCTAssertEqual(start.labelCandidates.map { $0.kind }, [.allDay])

        let both = layout.cell(for: DayKey(year: 2027, month: 8, day: 11))!.presentation()
        XCTAssertEqual(both.lanes.map { $0?.item.id }, ["a", "b"])
        XCTAssertTrue(both.labelCandidates.isEmpty)
    }

    func testFreeLaneKeepsHigherLaneInPlace() {
        let cal = berlin()
        let d = allDay(cal, "d", "Erste", from: (2027, 9, 1), to: (2027, 9, 10))
        let e = allDay(cal, "e", "Zweite", from: (2027, 9, 5), to: (2027, 9, 20))
        let t = timed(cal, "t", "Termin", start: date(cal, 2027, 9, 16, 9, 0), minutes: 60)
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [d, e, t], today: day0, calendar: cal)

        XCTAssertEqual(layout.cell(for: DayKey(year: 2027, month: 9, day: 3))!.presentation().lanes.map { $0?.item.id }, ["d"])
        XCTAssertEqual(layout.cell(for: DayKey(year: 2027, month: 9, day: 7))!.presentation().lanes.map { $0?.item.id }, ["d", "e"])

        // After the first event ends, the second one stays in lane 1 with lane 0 left free.
        let free = layout.cell(for: DayKey(year: 2027, month: 9, day: 15))!.presentation()
        XCTAssertEqual(free.lanes.map { $0?.item.id }, [nil, "e"])
        XCTAssertTrue(free.labelCandidates.isEmpty)

        let busy = layout.cell(for: DayKey(year: 2027, month: 9, day: 16))!.presentation()
        XCTAssertEqual(busy.lanes.map { $0?.item.id }, [nil, "e"])
        XCTAssertEqual(busy.labelCandidates.map { $0.entry.item.id }, ["t"])
        XCTAssertEqual(busy.labelCandidates.map { $0.kind }, [.entry])
    }

    func testHiddenCount() {
        let cal = berlin()
        let a = allDay(cal, "a", "Urlaub", from: (2027, 8, 2), to: (2027, 8, 20))
        let t1 = timed(cal, "t1", "Frühstück", start: date(cal, 2027, 8, 5, 8, 0), minutes: 30)
        let t2 = timed(cal, "t2", "Mittag", start: date(cal, 2027, 8, 5, 12, 0), minutes: 30)
        let t3 = timed(cal, "t3", "Abend", start: date(cal, 2027, 8, 5, 19, 0), minutes: 30)
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [t3, t2, a, t1], today: day0, calendar: cal)
        let cell = layout.cell(for: DayKey(year: 2027, month: 8, day: 5))!
        XCTAssertEqual(cell.entries.map { $0.item.id }, ["a", "t1", "t2", "t3"])

        let p = cell.presentation()
        XCTAssertEqual(p.lanes.map { $0?.item.id }, ["a"])
        XCTAssertEqual(p.labelCandidates.map { $0.entry.item.id }, ["t1", "t2", "t3"])
        XCTAssertEqual(p.hiddenCount(showing: 0), 3)
        XCTAssertEqual(p.hiddenCount(showing: 1), 2)
        XCTAssertEqual(p.hiddenCount(showing: 3), 0)
        XCTAssertEqual(p.hiddenCount(showing: 5), 0)
    }

    func testAllDayEventsAreNeverFoldedIntoTheCounter() {
        let cal = berlin()
        var items: [CalendarItem] = []
        for i in 1...6 {
            items.append(allDay(cal, "e\(i)", "Event \(i)", from: (2027, 7, i), to: (2027, 7, 10)))
        }
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: items, today: day0, calendar: cal)
        XCTAssertEqual(layout.laneCount, 6)

        // All six stripes are drawn, however many overlap.
        let middle = layout.cell(for: DayKey(year: 2027, month: 7, day: 8))!.presentation()
        XCTAssertEqual(middle.lanes.map { $0?.item.id }, ["e1", "e2", "e3", "e4", "e5", "e6"])
        XCTAssertTrue(middle.labelCandidates.isEmpty)
        XCTAssertEqual(middle.hiddenCount(showing: 0), 0)

        // An all-day title that does not fit is not counted either: its stripe is visible.
        let start = layout.cell(for: DayKey(year: 2027, month: 7, day: 3))!.presentation()
        XCTAssertEqual(start.labelCandidates.map { $0.entry.item.id }, ["e3"])
        XCTAssertEqual(start.hiddenCount(showing: 0), 0)
    }

    func testTitlePriorityMultiDayThenAllDayThenTimedThenReminder() {
        let cal = berlin()
        let running = allDay(cal, "run", "Läuft", from: (2027, 5, 1), to: (2027, 5, 20))
        let trip = allDay(cal, "trip", "Reise", from: (2027, 5, 10), to: (2027, 5, 14))
        let birthday = allDay(cal, "bday", "Mia", from: (2027, 5, 10), to: (2027, 5, 10))
        let meeting = timed(cal, "meet", "Termin", start: date(cal, 2027, 5, 10, 9, 0), minutes: 60)
        let due = date(cal, 2027, 5, 10, 8, 0)
        let todo = CalendarItem(id: "todo", title: "Aufgabe", kind: .reminder, start: due, end: due, calendarID: "todo")
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [todo, meeting, birthday, trip, running], today: day0, calendar: cal)

        let p = layout.cell(for: DayKey(year: 2027, month: 5, day: 10))!.presentation()
        // The single-day event has a lane and a stripe of its own, one row long.
        XCTAssertEqual(Set(p.lanes.compactMap { $0?.item.id }), ["run", "trip", "bday"])
        XCTAssertEqual(p.labelCandidates.map { $0.entry.item.id }, ["trip", "bday", "meet", "todo"])
        XCTAssertEqual(p.labelCandidates.map { $0.kind }, [.allDay, .allDay, .entry, .entry])
        // Only the timed event and the reminder can end up in "+n".
        XCTAssertEqual(p.hiddenCount(showing: 0), 2)
        XCTAssertEqual(p.hiddenCount(showing: 1), 2)
        XCTAssertEqual(p.hiddenCount(showing: 3), 1)

        let next = layout.cell(for: DayKey(year: 2027, month: 5, day: 11))!.presentation()
        XCTAssertEqual(Set(next.lanes.compactMap { $0?.item.id }), ["run", "trip"])
        XCTAssertTrue(next.labelCandidates.isEmpty)
    }

    func testLongerMultiDayEventComesFirst() {
        let cal = berlin()
        let long = allDay(cal, "long", "Lang", from: (2027, 5, 1), to: (2027, 5, 20))
        let short = allDay(cal, "short", "Kurz", from: (2027, 5, 10), to: (2027, 5, 11))
        let medium = allDay(cal, "medium", "Mittel", from: (2027, 5, 10), to: (2027, 5, 12))
        let longest = allDay(cal, "longest", "Am längsten", from: (2027, 5, 10), to: (2027, 5, 18))
        let oneDay = allDay(cal, "day", "Tag", from: (2027, 5, 10), to: (2027, 5, 10))
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [short, oneDay, medium, long, longest], today: day0, calendar: cal)
        let cell = layout.cell(for: DayKey(year: 2027, month: 5, day: 10))!
        XCTAssertEqual(cell.entries.first { $0.item.id == "longest" }?.lengthInDays, 9)
        XCTAssertEqual(cell.entries.first { $0.item.id == "day" }?.lengthInDays, 1)

        // Lanes: the longer an event starting that day, the further left.
        let p = cell.presentation()
        XCTAssertEqual(p.lanes.map { $0?.item.id }, ["long", "longest", "medium", "short", "day"])
        // Titles: longest multi-day first, single-day events after all multi-day ones.
        XCTAssertEqual(p.labelCandidates.map { $0.entry.item.id }, ["longest", "medium", "short", "day"])
    }

    func testTitleOnlyOnFirstDayEvenAcrossMonths() {
        let cal = berlin()
        let over = allDay(cal, "o", "Reise", from: (2027, 1, 30), to: (2027, 2, 3))
        let newYear = allDay(cal, "n", "Winterferien", from: (2026, 12, 29), to: (2027, 1, 3))
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [over, newYear], today: day0, calendar: cal)
        func kinds(_ month: Int, _ day: Int) -> [CellLabel.Kind] {
            layout.cell(for: DayKey(year: 2027, month: month, day: day))!.presentation().labelCandidates.map { $0.kind }
        }
        func lanes(_ month: Int, _ day: Int) -> [String?] {
            layout.cell(for: DayKey(year: 2027, month: month, day: day))!.presentation().lanes.map { $0?.item.id }
        }

        XCTAssertEqual(kinds(1, 30), [.allDay])
        XCTAssertEqual(kinds(1, 31), [])
        // At the top of the next month only the stripe continues; the title is not repeated.
        XCTAssertEqual(kinds(2, 1), [])
        XCTAssertEqual(lanes(2, 1), ["o"])
        XCTAssertEqual(layout.cell(for: DayKey(year: 2027, month: 2, day: 1))!.presentation().hiddenCount(showing: 0), 0)
        XCTAssertTrue(layout.cell(for: DayKey(year: 2027, month: 2, day: 4))!.entries.isEmpty)

        // An event that started before the grid begins is clipped and shows only its stripe.
        let jan1 = layout.cell(for: DayKey(year: 2027, month: 1, day: 1))!
        XCTAssertEqual(jan1.entries.count, 1)
        XCTAssertFalse(jan1.entries[0].isFirstDay)
        XCTAssertEqual(kinds(1, 1), [])
        XCTAssertEqual(lanes(1, 1), ["n"])
        XCTAssertTrue(layout.cell(for: DayKey(year: 2027, month: 1, day: 4))!.entries.isEmpty)
    }

    func testItemsOutsideGridAreIgnored() {
        let cal = berlin()
        let before = allDay(cal, "x", "Alt", from: (2026, 5, 1), to: (2026, 5, 3))
        let after = timed(cal, "y", "Neu", start: date(cal, 2028, 1, 1, 10, 0), minutes: 60)
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [before, after], today: day0, calendar: cal)
        XCTAssertTrue(layout.columns.flatMap { $0.cells }.allSatisfy { $0.entries.isEmpty })
        XCTAssertEqual(layout.laneCount, 0)
    }

    func testEventSpanningWholeYearsIsClipped() {
        let cal = berlin()
        let long = allDay(cal, "l", "Sabbatical", from: (2025, 1, 1), to: (2029, 12, 31))
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [long], today: day0, calendar: cal)
        XCTAssertTrue(layout.columns.flatMap { $0.cells }.allSatisfy { $0.entries.count == 1 })
    }

    func testSortingWithinADay() {
        let cal = berlin()
        let birthday = allDay(cal, "b", "Mia", from: (2027, 4, 14), to: (2027, 4, 14))
        let late = timed(cal, "l", "Kino", start: date(cal, 2027, 4, 14, 20, 0), minutes: 120)
        let early = timed(cal, "e", "Brunch", start: date(cal, 2027, 4, 14, 11, 0), minutes: 90)
        let due = date(cal, 2027, 4, 14, 9, 0)
        let todo = CalendarItem(id: "r", title: "Geschenk", kind: .reminder, start: due, end: due, calendarID: "todo")
        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: [todo, late, early, birthday], today: day0, calendar: cal)
        let cell = layout.cell(for: DayKey(year: 2027, month: 4, day: 14))!
        XCTAssertEqual(cell.entries.map { $0.item.id }, ["b", "e", "l", "r"])
        XCTAssertEqual(cell.entries.map { $0.style }, [.bar, .dot, .dot, .circle])
        XCTAssertEqual(cell.entries.map { $0.lane }, [0, nil, nil, nil])
    }

    func testAllDayOnlyHidesTimedAndReminders() {
        let cal = berlin()
        let items = SampleData.items(year: 2027, calendar: cal)
        let full = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: items, today: day0, calendar: cal)
        let reduced = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: items, today: day0, calendar: cal, allDayOnly: true)
        let key = DayKey(year: 2027, month: 4, day: 14)
        XCTAssertEqual(full.cell(for: key)!.entries.count, 4)
        XCTAssertEqual(reduced.cell(for: key)!.entries.map { $0.item.title }, ["Mia"])
        XCTAssertTrue(reduced.columns.flatMap { $0.cells }.flatMap { $0.entries }.allSatisfy { $0.style == .bar })
    }

    func testSampleDataLayout() {
        let cal = berlin()
        let items = SampleData.items(year: 2027, calendar: cal)
        XCTAssertEqual(Set(items.map { $0.id }).count, items.count)
        let known = Set(SampleData.calendars.map { $0.id })
        XCTAssertTrue(items.allSatisfy { known.contains($0.calendarID) })

        let layout = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: items, today: day0, calendar: cal)
        let christmas = layout.cell(for: DayKey(year: 2027, month: 12, day: 25))!.presentation()
        XCTAssertEqual(christmas.lanes.map { $0?.item.title }, ["Ferien", "Weihnachten"])
        XCTAssertEqual(christmas.labelCandidates.map { $0.title }, ["Weihnachten", "Familienessen"])
        XCTAssertEqual(christmas.labelCandidates.map { $0.kind }, [.allDay, .entry])
        XCTAssertEqual(christmas.hiddenCount(showing: 2), 0)

        // New Year's Eve party runs past midnight but stays a single timed entry on the 31st.
        let nye = layout.cell(for: DayKey(year: 2027, month: 12, day: 31))!
        XCTAssertEqual(nye.entries.map { $0.item.title }, ["Ferien", "Silvester"])
    }
}

final class LabelFitterTests: XCTestCase {
    private func count(_ titles: [String], available: Double, otherHidden: Int = 0) -> Int {
        LabelFitter.count(titles: titles, available: available, fontSize: 11, decoration: 9, spacing: 3, otherHidden: otherHidden)
    }

    func testNothingToShow() {
        XCTAssertEqual(count([], available: 100), 0)
    }

    func testFirstTitleIsAlwaysShown() {
        XCTAssertEqual(count(["Quartalsplanung"], available: 5), 1)
        XCTAssertEqual(count(["Quartalsplanung", "Kino"], available: 5, otherHidden: 3), 1)
    }

    func testSecondTitleOnlyWhenThereIsRoom() {
        XCTAssertEqual(count(["Gang Call", "Kino"], available: 110), 2)
        XCTAssertEqual(count(["Gang Call", "Kino"], available: 80), 1)
        // The "+n" counter needs room too.
        XCTAssertEqual(count(["Mia", "Brunch"], available: 50, otherHidden: 2), 1)
        XCTAssertEqual(count(["Mia", "Brunch"], available: 200, otherHidden: 2), 2)
    }

    func testCounterRoomOnlyWhenSomethingWouldVanish() {
        // Dropping an all-day title needs no "+n", so the first title gets the whole width budget.
        let titles = ["Gang Call", "Reise"]
        let withCounter = LabelFitter.count(titles: titles, available: 96, fontSize: 11, decoration: 9, spacing: 3, otherHidden: 0, maximum: 1)
        XCTAssertEqual(withCounter, 1)
        let tight = LabelFitter.count(titles: ["Mia", "Brunch", "Kino"], available: 82, fontSize: 11, decoration: 9, spacing: 3, otherHidden: 0, countsWhenHidden: [false, true, true])
        let roomy = LabelFitter.count(titles: ["Mia", "Brunch", "Reise"], available: 82, fontSize: 11, decoration: 9, spacing: 3, otherHidden: 0, countsWhenHidden: [false, true, false])
        XCTAssertEqual(tight, 1)
        XCTAssertEqual(roomy, 2)
    }

    func testUpToThreeOnWideColumns() {
        XCTAssertEqual(count(["Mia", "Brunch", "Kino", "Essen"], available: 400), 3)
        XCTAssertEqual(count(["Mia", "Brunch", "Kino"], available: 400), 3)
    }

    func testWidthEstimateGrowsWithText() {
        let short = LabelFitter.estimatedWidth(of: "Kino", fontSize: 11)
        let long = LabelFitter.estimatedWidth(of: "Quartalsplanung", fontSize: 11)
        XCTAssertGreaterThan(long, short * 2)
        XCTAssertGreaterThan(LabelFitter.estimatedWidth(of: "Kino", fontSize: 14), short)
    }
}

final class SearchTests: XCTestCase {
    func testTokensAndMatching() {
        let cal = berlin()
        let office = timed(cal, "a", "Besprechung Büro", start: date(cal, 2027, 1, 5, 9, 0), minutes: 60, location: "Raum Zürich")
        let cinema = timed(cal, "b", "Kino", start: date(cal, 2027, 1, 6, 20, 0), minutes: 120)

        XCTAssertEqual(Search.tokens("  Büro   Zürich "), ["buro", "zurich"])
        XCTAssertTrue(Search.matches(office, tokens: Search.tokens("buro")))
        XCTAssertTrue(Search.matches(office, tokens: Search.tokens("BESPRECHUNG zurich")))
        XCTAssertFalse(Search.matches(office, tokens: Search.tokens("buro kino")))
        XCTAssertFalse(Search.matches(cinema, tokens: Search.tokens("buro")))

        XCTAssertNil(Search.matchingIDs(in: [office, cinema], query: "   "))
        XCTAssertEqual(Search.matchingIDs(in: [office, cinema], query: "kin"), ["b"])
        XCTAssertEqual(Search.matchingIDs(in: [office, cinema], query: "xyz"), [])
    }
}

final class ColorTests: XCTestCase {
    func testHexRoundTrip() {
        XCTAssertEqual(RGB(hex: "#1D7CF2")?.hex, "#1D7CF2")
        XCTAssertEqual(RGB(hex: "00ff0a")?.hex, "#00FF0A")
        XCTAssertNil(RGB(hex: "#12345"))
        XCTAssertNil(RGB(hex: "nothex"))
        XCTAssertEqual(RGB.white.hex, "#FFFFFF")
    }

    func testContrast() {
        XCTAssertEqual(RGB.contrast(.white, .black), 21, accuracy: 0.01)
        XCTAssertEqual(RGB.contrast(.white, .white), 1, accuracy: 0.01)
    }

    func testBarTextIsReadableForAnyCalendarColour() {
        let hexes = ["#FFFFFF", "#000000", "#FFFF00", "#1D7CF2", "#F28C1D", "#2FA84F", "#9B51E0", "#E5484D", "#00E5FF", "#7F7F7F", "#FF2D55", "#34C759"]
        for hex in hexes {
            let color = RGB(hex: hex)!
            for dark in [false, true] {
                let fill = EventPalette.fill(for: color, dark: dark)
                let text = EventPalette.text(for: color, dark: dark)
                XCTAssertGreaterThanOrEqual(RGB.contrast(text, fill), 4.5, "\(hex) dark=\(dark)")
                let marker = EventPalette.marker(for: color, dark: dark)
                let background = dark ? EventPalette.darkBackground : EventPalette.lightBackground
                XCTAssertGreaterThanOrEqual(RGB.contrast(marker, background), 3.0, "\(hex) dark=\(dark)")
                let label = EventPalette.label(for: color, dark: dark)
                XCTAssertGreaterThanOrEqual(RGB.contrast(label, background), 4.5, "\(hex) dark=\(dark)")
            }
        }
    }
}

final class CalendarSetTests: XCTestCase {
    func testCodableRoundTrip() throws {
        let sets = [CalendarSet(id: "1", name: "Arbeit", visibleCalendarIDs: ["work", "holidays"])]
        let data = try JSONEncoder().encode(sets)
        XCTAssertEqual(try JSONDecoder().decode([CalendarSet].self, from: data), sets)
    }
}
