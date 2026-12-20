# ACYVO

Apple Calendar Year View Optimised: a small Mac app that shows a whole year of Apple Calendar at once, with months as columns and days 1–31 as rows, like a wall planner.

ACYVO only reads. It never creates, changes or deletes events or reminders; editing stays in Apple Calendar.

## What it does

- **Year grid:** twelve month columns, 31 day rows, weekends shaded, today outlined.
- **Live data:** events and reminders come straight from the system calendar store (iCloud, Exchange, Google, subscriptions) in their calendar colours, and update when something changes.
- **Entries, as in Apple Calendar's month view:**
  - All-day events, one day or several: title on a background in the calendar's colour, plus a bar at the side that is as long as the event. Events over several days keep a fixed lane down the column and show their title on the first day only.
  - Timed events: thin bar in the calendar's colour, title in normal text.
  - Reminders with a due date: open circle in the list's colour, title in normal text.
- **Busy days:** titles are shown in the order multi-day, all-day, timed, reminder, as many as fit readably. The bar of every all-day event is always drawn; only timed events and reminders are ever folded into "+n".
- **Preview:** point at a day and a list of everything on it opens beside it. Move the pointer into the list and it stays open; click an entry there to open it in Apple Calendar or Reminders. It closes when the pointer leaves the day and the list.
- **Which stripe is which:** pointing at a stripe, a title or a row in the preview highlights that event's stripe along its whole length. Click an entry to keep it marked; click the free part of a day or press Esc to clear. Double-click an entry to open it, or the free part of a day to open that day.
- **Calendar filter:** show or hide calendars and reminder lists in the sidebar. Save selections as calendar sets.
- **Search:** type in the search field to highlight matching titles and locations and fade everything else.
- **All-day only:** hides timed events and reminders, leaving trips, holidays and deadlines.
- **Rolling view:** twelve months starting at the current month instead of January to December.
- **Week numbers, dimmed past days:** both can be switched on and off in the View menu or under Options in the toolbar.
- **PDF export:** the current grid as a one-page landscape PDF in A4 or A3.

The interface is German when macOS is set to German, English otherwise.

## Keyboard

| Key | Action |
| --- | --- |
| ← / → | Previous / next year (or month in rolling view) |
| T | Jump to today |
| Esc | Close the preview, clear the marked entry and the search |
| ⌘F | Search |
| ⌘D | All-day only |
| ⌘R | Rolling view |
| ⇧⌘P | Dim past days on / off |
| ⌘E | Export PDF (A4) |
| ⌘[ / ⌘] / ⌘T | Previous / next / today from anywhere |

The plain keys (←, →, T, Esc) work while the grid has focus, so they do not interfere with typing in the search field.

## Build and install

Requirements: macOS 14 or newer, Xcode 16 or newer. No third-party dependencies.

1. Clone the repository and open `ACYVO.xcodeproj`.
2. Select the `ACYVO` scheme and press Run (⌘R).
3. On first launch, allow access to Calendars and Reminders.

To keep the app: Product › Archive › Distribute App › Custom › Copy App, then drag `ACYVO.app` into Applications. Building with Product › Build and copying the app from the Products folder works too.

Signing is set to "Sign to Run Locally", which needs no Apple account. With it, macOS may ask for calendar access again after a rebuild. Choosing your own team under Signing & Capabilities (a free Apple ID is enough) avoids that.

## Privacy

- The app is sandboxed. Its entitlements are calendar access, saving a file you choose (for the PDF), and sending Apple Calendar the command "show this date". For the last one macOS asks once whether ACYVO may control Calendar.
- It has no network access and sends nothing anywhere.
- Your events never enter this repository; they are read on your Mac at run time.

## Known limits

- Double-clicking the free part of a day asks Calendar to show that date, using Calendar's scripting command. Opening a single event or reminder relies on links that Apple does not document; if macOS does not accept one, ACYVO shows the event's day instead.
- Which calendars are ticked in Apple Calendar is not available to other apps, so ACYVO keeps its own selection.
- Only incomplete reminders with a due date are shown.
- A timed event counts as a multi-day event only if it lasts 24 hours or longer; a party that runs past midnight stays on its start day.
- Dates use the Gregorian calendar.
- There is no app icon yet.

## Project layout

| Path | Contents |
| --- | --- |
| `App/` | The app entry point (one file). |
| `Config/` | Permission texts (`Info.plist`) and sandbox entitlements. |
| `ACYVOPackage/Sources/ACYVOCore` | Grid, lanes, "+n" rule, search and colour logic. Plain Swift, no Apple UI frameworks. |
| `ACYVOPackage/Sources/ACYVOKit` | EventKit reader, app state, SwiftUI views, PDF export. |
| `ACYVOPackage/Sources/ACYVOSnapshot` | Command-line tool that renders the grid with made-up data to PNG and PDF. |
| `ACYVOPackage/Tests` | Unit tests for the core logic. |

## Development

Run the logic tests:

```sh
cd ACYVOPackage
swift test
```

Render the grid with sample data to `snapshots/` (macOS only):

```sh
cd ACYVOPackage
swift run ACYVOSnapshot ../snapshots
```

Launch the app with made-up data instead of your calendars by adding the launch arguments `-ACYVOSampleData YES -ACYVOYear 2027` in the scheme.

### CI

- `Core tests` runs the unit tests on Linux on every push that touches the package.
- `macOS build` builds the package, renders snapshots and, in `full` mode, builds the app with Xcode, launches it with sample data, operates it with real pointer and key events and counts SwiftUI runtime warnings. macOS runners are costly in private repositories, so it runs only when `.ci/mac-trigger` changes. The first line of that file is `snapshot` or `full`.
- Results are attached to the run and also pushed to a throwaway `ci-results` branch that is overwritten each time.

## Licence

GPL-3.0, see `LICENSE`.
