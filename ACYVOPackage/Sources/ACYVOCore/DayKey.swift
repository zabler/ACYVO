import Foundation

/// A month of a specific year, e.g. March 2027.
public struct YearMonth: Hashable, Comparable, Sendable, Codable {
    public let year: Int
    /// 1 = January ... 12 = December
    public let month: Int

    public init(year: Int, month: Int) {
        precondition((1...12).contains(month), "month out of range")
        self.year = year
        self.month = month
    }

    var index: Int { year * 12 + (month - 1) }

    public static func < (a: YearMonth, b: YearMonth) -> Bool { a.index < b.index }

    public func adding(months: Int) -> YearMonth {
        let i = index + months
        var y = i / 12
        var m = i % 12
        if m < 0 {
            m += 12
            y -= 1
        }
        return YearMonth(year: y, month: m + 1)
    }

    public var dayCount: Int { DayKey.daysInMonth(year: year, month: month) }
    public var firstDay: DayKey { DayKey(year: year, month: month, day: 1) }
    public var lastDay: DayKey { DayKey(year: year, month: month, day: dayCount) }
}

/// A calendar day in the Gregorian calendar, independent of time zone.
public struct DayKey: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func < (a: DayKey, b: DayKey) -> Bool {
        if a.year != b.year { return a.year < b.year }
        if a.month != b.month { return a.month < b.month }
        return a.day < b.day
    }

    public var description: String {
        func pad(_ v: Int, _ n: Int) -> String {
            let s = String(v)
            return String(repeating: "0", count: max(0, n - s.count)) + s
        }
        return pad(year, 4) + "-" + pad(month, 2) + "-" + pad(day, 2)
    }

    public var yearMonth: YearMonth { YearMonth(year: year, month: month) }

    public static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        default: return isLeapYear(year) ? 29 : 28
        }
    }

    /// The following day.
    public var next: DayKey {
        if day < DayKey.daysInMonth(year: year, month: month) {
            return DayKey(year: year, month: month, day: day + 1)
        }
        if month < 12 {
            return DayKey(year: year, month: month + 1, day: 1)
        }
        return DayKey(year: year + 1, month: 1, day: 1)
    }

    /// Days since 1970-01-01 (which is 0). Lets us take differences and weekdays without a Calendar.
    public var ordinal: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    /// 1 = Sunday ... 7 = Saturday, same numbering as `Calendar`.
    public var weekday: Int {
        let o = ordinal
        let r = ((o % 7) + 7) % 7
        return (r + 4) % 7 + 1
    }
}

extension Calendar {
    /// The day a moment falls on in this calendar's time zone.
    public func dayKey(for date: Date) -> DayKey {
        let c = dateComponents([.year, .month, .day], from: date)
        return DayKey(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Start of the given day in this calendar's time zone.
    public func startDate(of key: DayKey) -> Date {
        var c = DateComponents()
        c.year = key.year
        c.month = key.month
        c.day = key.day
        return date(from: c) ?? Date(timeIntervalSince1970: Double(key.ordinal) * 86400)
    }

    /// Noon of the given day; safe to use for weekday / week lookups around DST changes.
    public func noon(of key: DayKey) -> Date {
        var c = DateComponents()
        c.year = key.year
        c.month = key.month
        c.day = key.day
        c.hour = 12
        return date(from: c) ?? startDate(of: key).addingTimeInterval(12 * 3600)
    }
}
