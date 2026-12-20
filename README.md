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
- **Which entry is which:** pointing at a bar, a title or a circle marks that entry's row in the preview. Double-click an entry to open it, or the free part of a day to jump to that day in Apple Calendar.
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
| Esc | Close the preview, clear the search |
| ⌘F | Search |
| ⌘D | All-day only |
| ⌘R | Rolling view |
| ⇧⌘P | Dim past days on / off |
| ⌘E | Export PDF (A4) |
| ⌘[ / ⌘] / ⌘T | Previous / next / today from anywhere |

The plain keys (←, →, T, Esc) work while the grid has focus, so they do not interfere with typing in the search field.

## Install

You do not need to develop anything to use ACYVO. There are two ways, both for macOS 14 or newer.

### A. Download the disk image

1. Open the repository's **Releases** page and download `ACYVO-<version>.dmg` from the newest release.
2. Open the disk image and drag **ACYVO** onto the **Applications** folder next to it.
3. Start ACYVO from Applications. The first time, macOS refuses, because the app is not registered with Apple (that requires a paid developer account). Click **Done**.
4. Open **System Settings › Privacy & Security**, scroll down to **Security** and click **Open Anyway** next to the note about ACYVO. Confirm with your password. The button is only there for about an hour after the refused start; if it is gone, start ACYVO once more.
5. Start ACYVO again and allow access to **Calendars** and **Reminders**.

Step 3 and 4 are needed once per downloaded version.

### B. Build it yourself, without opening Xcode

Xcode 16 or newer has to be installed, but you never have to open it.

```sh
git clone https://github.com/zabler/ACYVO.git
cd ACYVO
./scripts/build-app.sh --install
```

This builds the app and copies it to `/Applications/ACYVO.app`. An app built on your own Mac starts without the refusal described above. To get a newer version later, run `git pull` and the script again.

### Permissions ACYVO asks for

| Question from macOS | When | Why |
| --- | --- | --- |
| Access to Calendars | First start | To read your events. |
| Access to Reminders | First start | To read reminders with a due date. |
| Control "Calendar" | First double-click on the free part of a day | To make Apple Calendar jump to that day. |

After rebuilding the app yourself, macOS may ask these again, because every build counts as a new app. Choosing your own team under Signing & Capabilities in Xcode (a free Apple ID is enough) avoids that.

### Make your own disk image

```sh
./scripts/build-app.sh
./scripts/make-dmg.sh      # writes dist/ACYVO-<version>.dmg
```

## Develop

Open `ACYVO.xcodeproj` in Xcode 16 or newer, select the `ACYVO` scheme and press Run (⌘R). There are no third-party dependencies.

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

## Project layout

| Path | Contents |
| --- | --- |
| `App/` | The app entry point (one file). |
| `Config/` | Permission texts (`Info.plist`) and sandbox entitlements. |
| `ACYVOPackage/Sources/ACYVOCore` | Grid, lanes, "+n" rule, search and colour logic. Plain Swift, no Apple UI frameworks. |
| `ACYVOPackage/Sources/ACYVOKit` | EventKit reader, app state, SwiftUI views, PDF export. |
| `ACYVOPackage/Sources/ACYVOSnapshot` | Command-line tool that renders the grid with made-up data to PNG and PDF. |
| `ACYVOPackage/Tests` | Unit tests for the core logic. |
| `scripts/` | Build the app, pack a disk image, draw the icon. |

### Tests and sample data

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
- `Release` runs when a version tag is pushed (see below).

### Branches and releases

- `main` is the released state. Do not work on it directly.
- For a change, create a branch (`git switch -c my-change`), push it and open a pull request into `main`.
- To publish a version: set `MARKETING_VERSION` in the Xcode project (target ACYVO › General › Version), merge into `main`, then tag that commit:

  ```sh
  git switch main && git pull
  git tag v1.0.0
  git push origin v1.0.0
  ```

  The `Release` workflow then builds the app, packs the disk image and attaches it to a new GitHub release. The tag has to match the version number in the project.
- The app icon is drawn by `scripts/make_icon.py` (needs Python with `cairocffi`); run it with the path to `App/Assets.xcassets` to regenerate the images.

## Licence

GPL-3.0, see `LICENSE`.
