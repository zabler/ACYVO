import Foundation

/// Made-up calendars and entries, used for tests, snapshots and the `-ACYVOSampleData YES` launch option.
public enum SampleData {
    public static let calendars: [CalendarInfo] = [
        CalendarInfo(id: "private", title: "Privat", color: RGB(hex: "#1D7CF2")!, sourceTitle: "iCloud", isReminderList: false),
        CalendarInfo(id: "work", title: "Arbeit", color: RGB(hex: "#F28C1D")!, sourceTitle: "iCloud", isReminderList: false),
        CalendarInfo(id: "birthdays", title: "Geburtstage", color: RGB(hex: "#9B51E0")!, sourceTitle: "iCloud", isReminderList: false),
        CalendarInfo(id: "holidays", title: "Feiertage", color: RGB(hex: "#2FA84F")!, sourceTitle: "Abonniert", isReminderList: false),
        CalendarInfo(id: "todo", title: "Erinnerungen", color: RGB(hex: "#E5484D")!, sourceTitle: "iCloud", isReminderList: true),
    ]

    public static func items(year: Int, calendar: Calendar) -> [CalendarItem] {
        var result: [CalendarItem] = []
        var counter = 0

        func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
            var c = DateComponents()
            c.year = year
            c.month = month
            c.day = day
            c.hour = hour
            c.minute = minute
            return calendar.date(from: c) ?? Date(timeIntervalSince1970: 0)
        }
        func nextID() -> String {
            counter += 1
            return "sample-\(year)-\(counter)"
        }
        // All-day, first to last day inclusive (end is 23:59:59 of the last day, as EventKit reports it).
        func day(_ month: Int, _ first: Int, _ last: Int, _ title: String, _ calendarID: String) {
            let end = date(month, last).addingTimeInterval(24 * 3600 - 1)
            result.append(CalendarItem(id: nextID(), title: title, kind: .allDay, start: date(month, first), end: end, calendarID: calendarID))
        }
        func timed(_ month: Int, _ d: Int, _ hour: Int, _ minute: Int, _ durationMinutes: Int, _ title: String, _ calendarID: String, _ location: String? = nil) {
            let start = date(month, d, hour, minute)
            result.append(CalendarItem(
                id: nextID(), title: title, kind: .timed, start: start,
                end: start.addingTimeInterval(Double(durationMinutes) * 60),
                calendarID: calendarID, location: location
            ))
        }
        func todo(_ month: Int, _ d: Int, _ title: String) {
            let due = date(month, d, 9, 0)
            result.append(CalendarItem(id: nextID(), title: title, kind: .reminder, start: due, end: due, calendarID: "todo", hasTime: false))
        }

        day(1, 1, 1, "Neujahr", "holidays")
        day(1, 6, 6, "Heilige Drei Könige", "holidays")
        todo(1, 15, "Bericht abgeben")
        timed(1, 20, 14, 0, 45, "Friseur", "private")
        timed(1, 22, 19, 30, 120, "Abendessen", "private", "Zur Linde")
        todo(2, 8, "Pass verlängern")
        day(2, 13, 20, "Skiurlaub", "private")
        timed(2, 13, 7, 15, 30, "Abfahrt", "private")
        timed(3, 9, 8, 0, 60, "Werkstatt", "private")
        day(3, 10, 12, "Konferenz Berlin", "work")
        timed(3, 11, 16, 0, 45, "Vortrag", "work", "Saal 2")
        day(3, 26, 26, "Karfreitag", "holidays")
        day(3, 29, 29, "Ostermontag", "holidays")
        todo(4, 10, "Reifen wechseln")
        day(4, 14, 14, "Mia", "birthdays")
        timed(4, 14, 11, 0, 90, "Brunch", "private", "Café am Markt")
        todo(4, 14, "Geschenk abholen")
        timed(4, 14, 20, 0, 150, "Kino", "private")
        day(4, 21, 23, "Team-Offsite", "work")
        day(5, 1, 1, "Tag der Arbeit", "holidays")
        day(5, 6, 6, "Himmelfahrt", "holidays")
        timed(5, 15, 20, 0, 180, "Konzert", "private", "Stadthalle")
        day(5, 17, 17, "Pfingstmontag", "holidays")
        day(6, 5, 7, "Radtour", "private")
        day(6, 22, 22, "Jonas", "birthdays")
        timed(6, 26, 18, 0, 240, "Grillen", "private")
        day(7, 17, 17, "Umzug Lena", "private")
        todo(7, 31, "Steuererklärung")
        day(8, 2, 20, "Sommerurlaub", "private")
        timed(8, 2, 6, 40, 150, "Flug", "private")
        day(8, 10, 12, "Segeltörn", "private")
        timed(8, 20, 21, 10, 150, "Rückflug", "private")
        day(9, 11, 11, "Hochzeit", "private")
        timed(9, 14, 9, 0, 120, "Quartalsplanung", "work")
        todo(9, 30, "Projektabgabe")
        day(10, 3, 3, "Tag der Deutschen Einheit", "holidays")
        day(10, 9, 10, "Wandern", "private")
        day(11, 1, 1, "Allerheiligen", "holidays")
        timed(11, 5, 20, 15, 135, "Kino", "private")
        day(11, 18, 19, "Workshop", "work")
        day(12, 3, 3, "Papa", "birthdays")
        timed(12, 16, 18, 0, 240, "Weihnachtsfeier", "work")
        todo(12, 20, "Geschenke besorgen")
        day(12, 24, 31, "Ferien", "private")
        day(12, 25, 26, "Weihnachten", "holidays")
        timed(12, 25, 13, 0, 180, "Familienessen", "private")
        timed(12, 31, 19, 0, 360, "Silvester", "private")
        return result
    }
}
