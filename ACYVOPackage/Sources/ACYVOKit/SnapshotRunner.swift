import AppKit
import SwiftUI
import ACYVOCore

/// Renders the grid with made-up data to image files. Used in CI to check the layout without a screen.
@MainActor
public enum SnapshotRunner {
    enum SnapshotError: Error {
        case couldNotRender(String)
    }

    public static func run(outputDirectory: URL) throws {
        _ = NSApplication.shared
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        // Check that the "show this day in Calendar" script is valid AppleScript on this system.
        if let script = NSAppleScript(source: ExternalOpener.calendarScript(for: DayKey(year: 2027, month: 3, day: 15))) {
            var error: NSDictionary?
            let compiled = script.compileAndReturnError(&error)
            print("calendar script compiles: " + String(compiled) + (error.map { " " + String(describing: $0) } ?? ""))
        }

        L.german = true
        var calendar = Calendar(identifier: .gregorian)
        let locale = Locale(identifier: "de_DE")
        calendar.locale = locale
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4

        let formatting = Formatting(calendar: calendar, locale: locale)
        let items = SampleData.items(year: 2026, calendar: calendar) + SampleData.items(year: 2027, calendar: calendar)
        let today = DayKey(year: 2027, month: 6, day: 15)

        var colors: [String: RGB] = [:]
        var titles: [String: String] = [:]
        for info in SampleData.calendars {
            colors[info.id] = info.color
            titles[info.id] = info.title
        }

        func config(dark: Bool, rolling: Bool = false, matchIDs: Set<String>? = nil, dimPast: Bool = true) -> GridConfig {
            GridConfig(
                dark: dark,
                rolling: rolling,
                showWeekNumbers: true,
                dimPast: dimPast,
                matchIDs: matchIDs,
                colors: colors,
                calendarTitles: titles,
                formatting: formatting
            )
        }

        let year = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: items, today: today, calendar: calendar)
        let allDayOnly = YearLayout.build(start: YearMonth(year: 2027, month: 1), items: items, today: today, calendar: calendar, allDayOnly: true)
        let rolling = YearLayout.build(start: YearMonth(year: 2026, month: 12), items: items, today: DayKey(year: 2026, month: 12, day: 20), calendar: calendar)

        let size = CGSize(width: 1440, height: 860)
        let small = GridMetrics.minSize()
        let wide = CGSize(width: 2560, height: 1300)

        try png(YearGridView(layout: year, config: config(dark: false)), size: size, name: "01-year-light", in: outputDirectory)
        try png(YearGridView(layout: year, config: config(dark: true)), size: size, name: "02-year-dark", in: outputDirectory)
        try png(
            YearGridView(layout: year, config: config(dark: false), staticPreview: DayKey(year: 2027, month: 4, day: 14)),
            size: size, name: "03-preview-below", in: outputDirectory
        )
        try png(
            YearGridView(layout: year, config: config(dark: true), staticPreview: DayKey(year: 2027, month: 12, day: 25)),
            size: size, name: "04-preview-above-dark", in: outputDirectory
        )
        try png(YearGridView(layout: allDayOnly, config: config(dark: false)), size: size, name: "05-all-day-only", in: outputDirectory)
        try png(
            YearGridView(layout: year, config: config(dark: false, matchIDs: Search.matchingIDs(in: items, query: "kino"))),
            size: size, name: "06-search-kino", in: outputDirectory
        )
        try png(YearGridView(layout: rolling, config: config(dark: false, rolling: true)), size: size, name: "07-rolling", in: outputDirectory)
        try png(YearGridView(layout: year, config: config(dark: false)), size: small, name: "08-minimum-size", in: outputDirectory)
        try png(YearGridView(layout: year, config: config(dark: false)), size: wide, name: "09-wide-display", scale: 1, in: outputDirectory)

        try PDFExporter.write(
            layout: year,
            config: config(dark: false),
            title: "2027",
            to: outputDirectory.appendingPathComponent("10-export-a4.pdf"),
            paper: .a4
        )
        var printConfig = config(dark: false, dimPast: false)
        printConfig.showToday = false
        try png(
            PrintPage(layout: year, config: printConfig, title: "2027"),
            size: PDFExporter.logicalSize, name: "11-print-page", scale: 1, in: outputDirectory
        )
    }

    private static func png<V: View>(_ view: V, size: CGSize, name: String, scale: CGFloat = 2, in directory: URL) throws {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = scale
        guard let image = renderer.cgImage else {
            throw SnapshotError.couldNotRender(name)
        }
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw SnapshotError.couldNotRender(name)
        }
        let url = directory.appendingPathComponent(name + ".png")
        try data.write(to: url)
        print("wrote " + url.path)
    }
}
