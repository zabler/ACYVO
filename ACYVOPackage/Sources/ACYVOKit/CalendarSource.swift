import Foundation
import ACYVOCore

public struct SourceAccess: Equatable {
    public var events: Bool
    public var reminders: Bool

    public init(events: Bool, reminders: Bool) {
        self.events = events
        self.reminders = reminders
    }
}

/// Where calendars, events and reminders come from. Read-only by design: there are no write methods.
@MainActor
public protocol CalendarSource: AnyObject {
    /// Called when the underlying data changed and should be loaded again.
    var onChange: (() -> Void)? { get set }
    func requestAccess() async -> SourceAccess
    func calendars() -> [CalendarInfo]
    func items(from: Date, to: Date) async -> [CalendarItem]
}

/// Made-up data for snapshots, tests and the `-ACYVOSampleData YES` launch option.
@MainActor
public final class SampleSource: CalendarSource {
    public var onChange: (() -> Void)?
    private let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    public func requestAccess() async -> SourceAccess {
        SourceAccess(events: true, reminders: true)
    }

    public func calendars() -> [CalendarInfo] {
        SampleData.calendars
    }

    public func items(from: Date, to: Date) async -> [CalendarItem] {
        let firstYear = calendar.component(.year, from: from)
        let lastYear = max(firstYear, calendar.component(.year, from: to))
        var result: [CalendarItem] = []
        for year in firstYear...lastYear {
            result += SampleData.items(year: year, calendar: calendar)
        }
        return result.filter { $0.end >= from && $0.start < to }
    }
}
