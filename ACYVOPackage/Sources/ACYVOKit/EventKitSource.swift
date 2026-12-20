import AppKit
import EventKit
import Foundation
import ACYVOCore

/// Reads events and reminders from the system calendar store. Never writes.
@MainActor
public final class EventKitSource: CalendarSource {
    public var onChange: (() -> Void)?

    private let store = EKEventStore()
    private var observer: NSObjectProtocol?
    private var eventsGranted = false
    private var remindersGranted = false

    public init() {
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.onChange?()
            }
        }
    }

    public func requestAccess() async -> SourceAccess {
        do {
            eventsGranted = try await store.requestFullAccessToEvents()
        } catch {
            eventsGranted = false
        }
        do {
            remindersGranted = try await store.requestFullAccessToReminders()
        } catch {
            remindersGranted = false
        }
        return SourceAccess(events: eventsGranted, reminders: remindersGranted)
    }

    public func calendars() -> [CalendarInfo] {
        var result: [CalendarInfo] = []
        if eventsGranted {
            for calendar in store.calendars(for: .event) {
                result.append(info(for: calendar, isReminderList: false))
            }
        }
        if remindersGranted {
            for calendar in store.calendars(for: .reminder) {
                result.append(info(for: calendar, isReminderList: true))
            }
        }
        return result
    }

    private func info(for calendar: EKCalendar, isReminderList: Bool) -> CalendarInfo {
        var color = RGB.gray
        if let ns = calendar.color, let srgb = ns.usingColorSpace(.sRGB) {
            color = RGB(r: Double(srgb.redComponent), g: Double(srgb.greenComponent), b: Double(srgb.blueComponent))
        }
        let source: String = calendar.source?.title ?? ""
        return CalendarInfo(
            id: calendar.calendarIdentifier,
            title: calendar.title,
            color: color,
            sourceTitle: source,
            isReminderList: isReminderList
        )
    }

    public func items(from: Date, to: Date) async -> [CalendarItem] {
        var result: [CalendarItem] = []

        if eventsGranted {
            let calendars = store.calendars(for: .event)
            if !calendars.isEmpty {
                let predicate = store.predicateForEvents(withStart: from, end: to, calendars: calendars)
                for event in store.events(matching: predicate) {
                    if event.status == .canceled { continue }
                    guard let start = event.startDate, let end = event.endDate, let calendar = event.calendar else { continue }
                    let base: String = event.calendarItemIdentifier
                    let title: String = event.title ?? ""
                    result.append(CalendarItem(
                        id: "ev|" + base + "|" + String(Int(start.timeIntervalSinceReferenceDate)),
                        externalID: base,
                        title: title,
                        kind: event.isAllDay ? .allDay : .timed,
                        start: start,
                        end: end,
                        calendarID: calendar.calendarIdentifier,
                        location: event.location
                    ))
                }
            }
        }

        if remindersGranted {
            let lists = store.calendars(for: .reminder)
            if !lists.isEmpty {
                let predicate = store.predicateForIncompleteReminders(withDueDateStarting: from, ending: to, calendars: lists)
                let system = Calendar.current
                let reminders: [CalendarItem] = await withCheckedContinuation { continuation in
                    self.store.fetchReminders(matching: predicate) { found in
                        var mapped: [CalendarItem] = []
                        for reminder in found ?? [] {
                            guard let components = reminder.dueDateComponents,
                                  let due = system.date(from: components),
                                  let list = reminder.calendar else { continue }
                            let base: String = reminder.calendarItemIdentifier
                            let title: String = reminder.title ?? ""
                            mapped.append(CalendarItem(
                                id: "rem|" + base,
                                externalID: base,
                                title: title,
                                kind: .reminder,
                                start: due,
                                end: due,
                                calendarID: list.calendarIdentifier,
                                hasTime: components.hour != nil
                            ))
                        }
                        continuation.resume(returning: mapped)
                    }
                }
                result += reminders
            }
        }

        return result
    }
}

/// Opens an entry or a day in Apple's Calendar or Reminders app.
@MainActor
enum ExternalOpener {
    static func open(item: CalendarItem) {
        guard let id = item.externalID else {
            openCalendarApp()
            return
        }
        let text = item.kind == .reminder
            ? "x-apple-reminderkit://REMCDReminder/" + id
            : "ical://ekevent/" + id + "?method=show&options=more"
        if let url = URL(string: text), NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
        } else {
            openCalendarApp()
        }
    }

    /// Jumps to a day. Falls back to the day's first event, then to simply opening Calendar.
    static func open(day: DayKey, calendar: Calendar, firstEvent: CalendarItem?) {
        let seconds = Int(calendar.startDate(of: day).timeIntervalSinceReferenceDate)
        if let url = URL(string: "calshow:" + String(seconds)), NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
            return
        }
        if let firstEvent, firstEvent.kind != .reminder {
            open(item: firstEvent)
            return
        }
        openCalendarApp()
    }

    static func openCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
