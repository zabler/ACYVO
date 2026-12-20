import Foundation

public enum ItemKind: String, Sendable, Codable {
    /// Event marked "all-day" in the calendar.
    case allDay
    /// Event with a start and end time.
    case timed
    /// Reminder with a due date.
    case reminder
}

/// A calendar or reminder list the user can show or hide.
public struct CalendarInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public var title: String
    public var color: RGB
    /// Account the calendar belongs to, e.g. "iCloud".
    public var sourceTitle: String
    public var isReminderList: Bool

    public init(id: String, title: String, color: RGB, sourceTitle: String, isReminderList: Bool) {
        self.id = id
        self.title = title
        self.color = color
        self.sourceTitle = sourceTitle
        self.isReminderList = isReminderList
    }
}

/// One event occurrence or reminder, already detached from EventKit.
public struct CalendarItem: Identifiable, Hashable, Sendable {
    /// Unique per occurrence (recurring events yield one item per occurrence).
    public let id: String
    /// Identifier used to open the item in Calendar or Reminders.
    public var externalID: String?
    public var title: String
    public var kind: ItemKind
    public var start: Date
    /// End instant. For reminders this equals `start`.
    public var end: Date
    public var calendarID: String
    public var location: String?
    /// For reminders: whether the due date carries a time of day.
    public var hasTime: Bool

    public init(
        id: String,
        externalID: String? = nil,
        title: String,
        kind: ItemKind,
        start: Date,
        end: Date,
        calendarID: String,
        location: String? = nil,
        hasTime: Bool = true
    ) {
        self.id = id
        self.externalID = externalID
        self.title = title
        self.kind = kind
        self.start = start
        self.end = end
        self.calendarID = calendarID
        self.location = location
        self.hasTime = hasTime
    }
}

/// A saved selection of visible calendars ("calendar set").
public struct CalendarSet: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var visibleCalendarIDs: [String]

    public init(id: String, name: String, visibleCalendarIDs: [String]) {
        self.id = id
        self.name = name
        self.visibleCalendarIDs = visibleCalendarIDs
    }
}
