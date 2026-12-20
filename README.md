# ACYVO

Apple Calendar Year View Optimised: a small Mac app that shows a whole year of Apple Calendar at once, with months as columns and days 1–31 as rows, like a wall planner.

ACYVO only reads. It never creates, changes or deletes events or reminders; editing stays in Apple Calendar.

## What it does

- **Year grid:** twelve month columns, 31 day rows, weekends shaded, today outlined.
- **Live data:** events and reminders come straight from the system calendar store (iCloud, Exchange, Google, subscriptions) in their calendar colours, and update when something changes.
- **Four kinds of entries:** all-day events are filled pills, timed events are a dot with the title, reminders with a due date are an open circle. Events that run over several days are thin stripes in fixed lanes down the column, with the title as a pill on the first day and repeated at the top of each month.
- **Busy days:** each day shows as many titles as fit readably (usually one or two, up to three on wide windows) and "+n" for the rest. Up to four multi-day stripes are drawn side by side.
- **Preview:** hover a day to see everything on it. Click a day or an entry to pin the preview so you can click inside it; it lets go by itself once the pointer leaves the day and the preview. Double-click an entry to open it in Apple Calendar or Reminders, or double-click the free part of a day to open that day.
- **Which stripe is which:** pointing at a stripe, a title or a row in the preview highlights that event's stripe along its whole length and marks its row in the preview.
- **Calendar filter:** show or hide calendars and reminder lists in the sidebar. Save selections as calendar sets.
- **Search:** type in the search field to highlight matching titles and locations and fade everything else.
- **All-day only:** hides timed events and reminders, leaving trips, holidays and deadlines.
- **Rolling view:** twelve months starting at the current month instead of January to December.
- **Week numbers, dimmed past days:** both can be switched off under Options.
- **PDF export:** the current grid as a one-page landscape PDF in A4 or A3.

The interface is German when macOS is set to German, English otherwise.

## Keyboard

| Key | Action |
| --- | --- |
| ← / → | Previous / next year (or month in rolling view) |
| T | Jump to today |
| Esc | Close a pinned preview, clear the search |
| ⌘F | Search |
| ⌘D | All-day only |
| ⌘R | Rolling view |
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

- The app is sandboxed and its only entitlements are calendar access and saving a file you choose (for the PDF).
- It has no network access and sends nothing anywhere.
- Your events never enter this repository; they are read on your Mac at run time.

## Known limits

- Opening a specific day or entry in Apple Calendar relies on URL schemes that Apple does not document. If macOS does not accept them, ACYVO opens Calendar without jumping to the date.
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
