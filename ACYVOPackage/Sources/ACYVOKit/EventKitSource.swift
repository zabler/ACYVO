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
///
/// Jumping to a date uses Calendar's own scripting command "view calendar at", the documented way
/// on macOS. It only makes Calendar show a date; it reads and changes nothing.
@MainActor
enum ExternalOpener {
    private static var explainedPermission = false

    /// AppleScript that makes Calendar show the given day in whatever view it is in.
    static func calendarScript(for day: DayKey) -> String {
        // The day is set to 1 first so that changing year and month can never overflow.
        """
        tell application "Calendar"
            activate
            set theDate to current date
            set day of theDate to 1
            set year of theDate to \(day.year)
            set month of theDate to \(day.month)
            set day of theDate to \(day.day)
            set time of theDate to 43200
            view calendar at theDate
        end tell
        """
    }

    /// Asks Calendar to show the day. Returns the AppleScript error number on failure, `nil` on success.
    private static func showInCalendar(_ day: DayKey) -> Int? {
        guard let script = NSAppleScript(source: calendarScript(for: day)) else { return -1 }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        guard let error else { return nil }
        return (error[NSAppleScript.errorNumber] as? Int) ?? -1
    }

    /// Jumps to a day in Calendar. If macOS does not let ACYVO talk to Calendar, opens Calendar
    /// without jumping and explains once how to allow it.
    static func open(day: DayKey) {
        guard let failure = showInCalendar(day) else { return }
        openCalendarApp()
        // -1743: the user declined "ACYVO wants to control Calendar".
        if failure == -1743 && !explainedPermission {
            explainedPermission = true
            let alert = NSAlert()
            alert.messageText = L.t("ACYVO may not control Calendar", "ACYVO darf Kalender nicht steuern")
            alert.informativeText = L.t(
                "To jump to a day, allow ACYVO under System Settings › Privacy & Security › Automation.",
                "Damit der Sprung zu einem Tag klappt, erlaube ACYVO unter Systemeinstellungen › Datenschutz & Sicherheit › Automation."
            )
            alert.addButton(withTitle: L.t("Open System Settings", "Systemeinstellungen öffnen"))
            alert.addButton(withTitle: L.t("Cancel", "Abbrechen"))
            if alert.runModal() == .alertFirstButtonReturn,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Opens an entry. Events: Calendar first jumps to the event's day, then is asked to show the
    /// event itself. Reminders open in the Reminders app.
    static func open(item: CalendarItem, calendar: Calendar) {
        if item.kind == .reminder {
            if let id = item.externalID,
               let url = URL(string: "x-apple-reminderkit://REMCDReminder/" + id),
               NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
                NSWorkspace.shared.open(url)
            } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
            return
        }
        open(day: calendar.dayKey(for: item.start))
        // Not documented by Apple; where it works, Calendar also selects the event.
        if let id = item.externalID,
           let url = URL(string: "ical://ekevent/" + id + "?method=show&options=more"),
           NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
        }
    }

    static func openCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
