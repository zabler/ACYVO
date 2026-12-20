import SwiftUI
import ACYVOCore

/// Fixed light and dark palettes, so on-screen, snapshot and PDF rendering look the same.
struct Theme {
    let dark: Bool

    init(dark: Bool) {
        self.dark = dark
    }

    var background: Color { Color(rgb: dark ? EventPalette.darkBackground : EventPalette.lightBackground) }
    var headerBackground: Color { dark ? Color(white: 0.165) : Color(white: 0.96) }
    var weekendBackground: Color { dark ? Color(white: 0.16) : Color(white: 0.945) }
    var invalidBackground: Color { dark ? Color(white: 0.085) : Color(white: 0.885) }
    var gridLine: Color { dark ? Color(white: 0.23) : Color(white: 0.895) }
    var strongLine: Color { dark ? Color(white: 0.42) : Color(white: 0.66) }
    var primaryText: Color { dark ? Color(white: 0.93) : Color(white: 0.11) }
    var secondaryText: Color { dark ? Color(white: 0.66) : Color(white: 0.37) }
    var today: Color { dark ? Color(red: 1.0, green: 0.27, blue: 0.23) : Color(red: 0.84, green: 0.0, blue: 0.08) }
    var accent: Color { dark ? Color(red: 0.25, green: 0.56, blue: 1.0) : Color(red: 0.04, green: 0.39, blue: 0.84) }
    var panelBackground: Color { dark ? Color(white: 0.17) : Color.white }
    var panelBorder: Color { dark ? Color(white: 0.32) : Color(white: 0.82) }
}

extension Color {
    init(rgb: RGB) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
    }
}

/// Two-language strings: German when the system's first language is German, English otherwise.
public enum L {
    public static var german: Bool = (Locale.preferredLanguages.first ?? "en").hasPrefix("de")

    static func t(_ english: String, _ german: String) -> String {
        L.german ? german : english
    }
}

/// Localised month names, weekday abbreviations and date / time strings.
struct Formatting {
    let calendar: Calendar
    let locale: Locale
    private let monthNames: [String]
    private let shortMonthNames: [String]
    private let weekdayNames: [String]
    private let fullDateFormatter: DateFormatter
    private let timeFormatter: DateFormatter
    private let dayMonthFormatter: DateFormatter

    init(calendar: Calendar, locale: Locale) {
        self.calendar = calendar
        self.locale = locale

        let symbols = DateFormatter()
        symbols.locale = locale
        symbols.calendar = calendar
        monthNames = symbols.standaloneMonthSymbols ?? []
        shortMonthNames = symbols.shortStandaloneMonthSymbols ?? []
        weekdayNames = symbols.shortStandaloneWeekdaySymbols ?? []

        let full = DateFormatter()
        full.locale = locale
        full.calendar = calendar
        full.timeZone = calendar.timeZone
        full.dateStyle = .full
        full.timeStyle = .none
        fullDateFormatter = full

        let time = DateFormatter()
        time.locale = locale
        time.calendar = calendar
        time.timeZone = calendar.timeZone
        time.dateStyle = .none
        time.timeStyle = .short
        timeFormatter = time

        let dayMonth = DateFormatter()
        dayMonth.locale = locale
        dayMonth.calendar = calendar
        dayMonth.timeZone = calendar.timeZone
        dayMonth.setLocalizedDateFormatFromTemplate("dMMM")
        dayMonthFormatter = dayMonth
    }

    func monthName(_ ym: YearMonth) -> String {
        let i = ym.month - 1
        return monthNames.indices.contains(i) ? monthNames[i] : String(ym.month)
    }

    private func shortMonth(_ ym: YearMonth) -> String {
        let i = ym.month - 1
        var name = shortMonthNames.indices.contains(i) ? shortMonthNames[i] : String(ym.month)
        if name.hasSuffix(".") { name.removeLast() }
        return name
    }

    /// Short month plus abbreviated year, e.g. "Dez ’26". The apostrophe keeps it from reading as a day.
    func shortMonthWithYear(_ ym: YearMonth) -> String {
        let yy = ((ym.year % 100) + 100) % 100
        return shortMonth(ym) + " ’" + (yy < 10 ? "0" : "") + String(yy)
    }

    /// Short month plus full year, e.g. "Dez 2026".
    func shortMonthFullYear(_ ym: YearMonth) -> String {
        shortMonth(ym) + " " + String(ym.year)
    }

    /// Two-letter weekday, e.g. "Mo". `weekday` is 1 = Sunday ... 7 = Saturday.
    func weekdayShort(_ weekday: Int) -> String {
        let i = weekday - 1
        guard weekdayNames.indices.contains(i) else { return "" }
        return String(weekdayNames[i].prefix(2))
    }

    func fullDate(_ key: DayKey) -> String {
        fullDateFormatter.string(from: calendar.noon(of: key))
    }

    func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    func dayMonth(_ key: DayKey) -> String {
        dayMonthFormatter.string(from: calendar.noon(of: key))
    }
}
