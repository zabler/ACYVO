import SwiftUI
import ACYVOCore

/// Sizes of the grid for a given available area. Shared by drawing and by the hover preview.
struct GridMetrics {
    static let dayColumnWidth: CGFloat = 30
    static let headerHeight: CGFloat = 26
    static let minColumnWidth: CGFloat = 86
    static let minRowHeight: CGFloat = 19
    static let rows = 31

    let size: CGSize
    let columns: Int

    static func minSize(columns: Int = 12) -> CGSize {
        CGSize(
            width: dayColumnWidth + CGFloat(columns) * minColumnWidth,
            height: headerHeight + CGFloat(rows) * minRowHeight
        )
    }

    var columnWidth: CGFloat {
        max(1, (size.width - GridMetrics.dayColumnWidth) / CGFloat(max(1, columns)))
    }

    var rowHeight: CGFloat {
        max(1, (size.height - GridMetrics.headerHeight) / CGFloat(GridMetrics.rows))
    }

    var fontSize: CGFloat { min(12, max(9.5, rowHeight * 0.5)) }
    var labelWidth: CGFloat { fontSize * 1.75 }
    /// Wider columns may show three titles per day instead of two.
    var maxLabeled: Int { columnWidth >= 200 ? 3 : 2 }

    func cellRect(column: Int, day: Int) -> CGRect {
        CGRect(
            x: GridMetrics.dayColumnWidth + CGFloat(column) * columnWidth,
            y: GridMetrics.headerHeight + CGFloat(day - 1) * rowHeight,
            width: columnWidth,
            height: rowHeight
        )
    }
}

extension View {
    @ViewBuilder
    func slotWidth(narrow: Bool, width: CGFloat) -> some View {
        if narrow {
            self.frame(width: width)
        } else {
            self.frame(maxWidth: .infinity)
        }
    }
}

/// The year grid: months as columns, days 1 to 31 as rows.
/// Uses only plain SwiftUI drawing so it renders identically on screen, as an image and as PDF.
struct YearGridView: View {
    let layout: YearLayout
    let config: GridConfig
    var hover: HoverState?
    /// Shows a preview for this day without any pointer; used for snapshots.
    var staticPreview: DayKey?
    var onOpenDay: (DayKey) -> Void = { _ in }
    var onOpenItem: (CalendarItem) -> Void = { _ in }

    var body: some View {
        GeometryReader { geometry in
            let metrics = GridMetrics(size: geometry.size, columns: layout.columns.count)
            gridBody(metrics)
                .overlay(alignment: .topLeading) {
                    if let hover {
                        LivePreviewOverlay(hover: hover, layout: layout, metrics: metrics, config: config, onOpenItem: onOpenItem)
                    } else if let staticPreview {
                        PreviewPlacement(day: staticPreview, pinned: false, layout: layout, metrics: metrics, config: config, onOpenItem: onOpenItem)
                    }
                }
        }
        .background(config.theme.background)
    }

    private func headerTitle(_ ym: YearMonth) -> String {
        config.rolling ? config.formatting.shortMonthWithYear(ym) : config.formatting.monthName(ym)
    }

    @ViewBuilder
    private func gridBody(_ metrics: GridMetrics) -> some View {
        let theme = config.theme
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Color.clear.frame(width: GridMetrics.dayColumnWidth)
                ForEach(layout.columns) { column in
                    let isCurrent = config.showToday && column.cells.contains { $0.isToday }
                    Text(headerTitle(column.yearMonth))
                        .font(.system(size: metrics.fontSize + 1, weight: .semibold))
                        .foregroundStyle(isCurrent ? theme.accent : theme.primaryText)
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .frame(width: metrics.columnWidth, height: GridMetrics.headerHeight, alignment: .leading)
                        .background(alignment: .leading) {
                            Rectangle().fill(theme.gridLine).frame(width: 1)
                        }
                }
            }
            .frame(height: GridMetrics.headerHeight)
            .background(theme.headerBackground)
            .overlay(alignment: .bottom) {
                Rectangle().fill(theme.strongLine).frame(height: 1)
            }

            ForEach(1...GridMetrics.rows, id: \.self) { day in
                HStack(spacing: 0) {
                    Text(String(day))
                        .font(.system(size: metrics.fontSize, weight: .semibold).monospacedDigit())
                        .foregroundStyle(theme.primaryText)
                        .frame(width: GridMetrics.dayColumnWidth - 7, height: metrics.rowHeight, alignment: .trailing)
                        .padding(.trailing, 7)
                        .background(theme.headerBackground)
                    ForEach(layout.columns) { column in
                        if day <= column.cells.count {
                            DayCellView(
                                cell: column.cells[day - 1],
                                metrics: metrics,
                                config: config,
                                hover: hover,
                                onOpenDay: onOpenDay
                            )
                        } else {
                            theme.invalidBackground
                                .frame(width: metrics.columnWidth, height: metrics.rowHeight)
                        }
                    }
                }
            }
        }
    }
}

/// One day: weekday (or week number), up to a few entries, and "+n" for the rest.
struct DayCellView: View {
    let cell: DayCell
    let metrics: GridMetrics
    let config: GridConfig
    let hover: HoverState?
    var onOpenDay: (DayKey) -> Void

    var body: some View {
        let theme = config.theme
        let presentation = cell.presentation(maxLabeled: metrics.maxLabeled, maxLanes: 2)
        let hasMatch = config.matchIDs != nil && cell.entries.contains { config.isMatch($0.item) }
        let dimmed = config.dimPast && cell.isPast && !hasMatch
        let hiddenMatch = hasHiddenMatch(presentation)

        HStack(spacing: 3) {
            label
            ForEach(presentation.slots) { slot in
                slotView(slot)
            }
            if presentation.hiddenCount > 0 {
                Text("+" + String(presentation.hiddenCount))
                    .font(.system(size: metrics.fontSize - 1, weight: .bold).monospacedDigit())
                    .foregroundStyle(hiddenMatch ? theme.accent : theme.secondaryText)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 3)
        .opacity(dimmed ? 0.55 : 1)
        .frame(width: metrics.columnWidth, height: metrics.rowHeight, alignment: .leading)
        .background(alignment: .top) {
            if cell.isWeekStart && config.showWeekNumbers {
                Rectangle().fill(theme.strongLine).frame(height: 1)
            }
        }
        .background(alignment: .bottom) {
            Rectangle().fill(theme.gridLine).frame(height: 1)
        }
        .background(alignment: .leading) {
            Rectangle().fill(theme.gridLine).frame(width: 1)
        }
        .background(cell.isWeekend ? theme.weekendBackground : theme.background)
        .overlay {
            if cell.isToday && config.showToday {
                Rectangle().strokeBorder(theme.today, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
        .onHover { inside in
            guard let hover else { return }
            if inside {
                hover.hovered = cell.key
            } else if hover.hovered == cell.key {
                hover.hovered = nil
            }
        }
        .onTapGesture(count: 2) {
            onOpenDay(cell.key)
        }
        .onTapGesture {
            guard let hover else { return }
            hover.pinned = hover.pinned == cell.key ? nil : cell.key
        }
    }

    private func hasHiddenMatch(_ presentation: CellPresentation) -> Bool {
        guard let ids = config.matchIDs else { return false }
        let shown = Set(presentation.slots.compactMap { $0.entry?.item.id })
        return cell.entries.contains { ids.contains($0.item.id) && !shown.contains($0.item.id) }
    }

    @ViewBuilder
    private var label: some View {
        if config.showWeekNumbers && cell.isWeekStart {
            // Mondays show the week number as a small badge instead of the weekday.
            Text(String(cell.weekOfYear))
                .font(.system(size: metrics.fontSize - 2, weight: .semibold).monospacedDigit())
                .foregroundStyle(config.theme.primaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 2)
                .frame(minWidth: metrics.labelWidth - 2)
                .background(RoundedRectangle(cornerRadius: 3).fill(config.theme.strongLine.opacity(0.35)))
                .frame(width: metrics.labelWidth, alignment: .leading)
        } else {
            Text(config.formatting.weekdayShort(cell.weekday))
                .font(.system(size: metrics.fontSize - 1.5))
                .foregroundStyle(config.theme.secondaryText)
                .lineLimit(1)
                .fixedSize()
                .frame(width: metrics.labelWidth, alignment: .leading)
        }
    }

    @ViewBuilder
    private func slotView(_ slot: CellSlot) -> some View {
        if let entry = slot.entry {
            switch slot.kind {
            case .bar:
                barView(entry: entry, showsLabel: slot.showsLabel, narrow: slot.isNarrow, multiDay: true)
            case .item:
                if entry.style == .bar {
                    barView(entry: entry, showsLabel: true, narrow: false, multiDay: false)
                } else {
                    itemView(entry: entry)
                }
            case .spacer:
                Color.clear.slotWidth(narrow: slot.isNarrow, width: 8)
            }
        } else {
            Color.clear.slotWidth(narrow: slot.isNarrow, width: 8)
        }
    }

    private func barView(entry: DayEntry, showsLabel: Bool, narrow: Bool, multiDay: Bool) -> some View {
        let color = config.color(for: entry.item)
        let fill = Color(rgb: EventPalette.fill(for: color, dark: config.dark))
        let textColor = Color(rgb: EventPalette.text(for: color, dark: config.dark))
        let roundTop = !multiDay || entry.isFirstDay
        let roundBottom = !multiDay || entry.isLastDay
        let inset = max(2, (metrics.rowHeight - metrics.fontSize - 6) / 2)
        return UnevenRoundedRectangle(
            topLeadingRadius: roundTop ? 3 : 0,
            bottomLeadingRadius: roundBottom ? 3 : 0,
            bottomTrailingRadius: roundBottom ? 3 : 0,
            topTrailingRadius: roundTop ? 3 : 0
        )
        .fill(fill)
        .overlay(alignment: .leading) {
            if showsLabel {
                Text(entry.item.title)
                    .font(.system(size: metrics.fontSize, weight: .medium))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
            }
        }
        .clipped()
        .padding(.top, roundTop ? inset : 0)
        .padding(.bottom, roundBottom ? inset : 0)
        .slotWidth(narrow: narrow, width: 8)
        .opacity(config.isMatch(entry.item) ? 1 : 0.16)
    }

    private func itemView(entry: DayEntry) -> some View {
        let color = config.color(for: entry.item)
        let marker = Color(rgb: EventPalette.marker(for: color, dark: config.dark))
        let diameter = max(5, metrics.fontSize * 0.55)
        return HStack(spacing: 3) {
            if entry.style == .circle {
                Circle()
                    .strokeBorder(marker, lineWidth: 1.5)
                    .frame(width: diameter + 2, height: diameter + 2)
            } else {
                Circle()
                    .fill(marker)
                    .frame(width: diameter, height: diameter)
            }
            Text(entry.item.title)
                .font(.system(size: metrics.fontSize))
                .foregroundStyle(config.theme.primaryText)
                .lineLimit(1)
        }
        .opacity(config.isMatch(entry.item) ? 1 : 0.16)
    }
}

// MARK: - Preview

/// Follows the pointer: shows the preview for the hovered or pinned day.
struct LivePreviewOverlay: View {
    @ObservedObject var hover: HoverState
    let layout: YearLayout
    let metrics: GridMetrics
    let config: GridConfig
    var onOpenItem: (CalendarItem) -> Void

    var body: some View {
        if let key = hover.pinned ?? hover.hovered {
            PreviewPlacement(
                day: key,
                pinned: hover.pinned != nil,
                layout: layout,
                metrics: metrics,
                config: config,
                onOpenItem: onOpenItem
            )
        }
    }
}

/// Draws the highlight ring around a day and places its preview panel next to it.
struct PreviewPlacement: View {
    let day: DayKey
    let pinned: Bool
    let layout: YearLayout
    let metrics: GridMetrics
    let config: GridConfig
    var onOpenItem: (CalendarItem) -> Void

    static let panelWidth: CGFloat = 270

    var body: some View {
        if let column = layout.columnIndex(for: day), let cell = layout.cell(for: day) {
            let rect = metrics.cellRect(column: column, day: day.day)
            let x = min(max(0, rect.minX), max(0, metrics.size.width - PreviewPlacement.panelWidth - 4))
            let above = day.day > 18
            let showPanel = pinned || !cell.entries.isEmpty

            Color.clear
                .frame(width: metrics.size.width, height: metrics.size.height)
                .allowsHitTesting(false)
                .overlay(alignment: .topLeading) {
                    Rectangle()
                        .strokeBorder(config.theme.accent, lineWidth: 2)
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .topLeading) {
                    if showPanel && above {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            DayPreviewPanel(cell: cell, config: config, interactive: pinned, onOpenItem: onOpenItem)
                        }
                        .frame(width: PreviewPlacement.panelWidth, height: max(0, rect.minY - 4), alignment: .bottom)
                        .offset(x: x, y: 0)
                        .allowsHitTesting(pinned)
                    } else if showPanel {
                        DayPreviewPanel(cell: cell, config: config, interactive: pinned, onOpenItem: onOpenItem)
                            .offset(x: x, y: rect.maxY + 4)
                            .allowsHitTesting(pinned)
                    }
                }
        }
    }
}

/// The floating list of everything on one day.
struct DayPreviewPanel: View {
    let cell: DayCell
    let config: GridConfig
    let interactive: Bool
    var onOpenItem: (CalendarItem) -> Void

    static let maxRows = 12

    var body: some View {
        let theme = config.theme
        let shown = Array(cell.entries.prefix(DayPreviewPanel.maxRows))
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(config.formatting.fullDate(cell.key))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text(L.t("W", "KW") + " " + String(cell.weekOfYear))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize()
            }
            Rectangle().fill(theme.gridLine).frame(height: 1)
            if cell.entries.isEmpty {
                Text(L.t("No entries", "Keine Einträge"))
                    .font(.system(size: 12))
                    .foregroundStyle(theme.secondaryText)
            }
            ForEach(shown) { entry in
                row(entry)
            }
            if cell.entries.count > shown.count {
                Text("+" + String(cell.entries.count - shown.count) + " " + L.t("more", "weitere"))
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .padding(10)
        .frame(width: PreviewPlacement.panelWidth, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(theme.panelBackground))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(theme.panelBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.22), radius: 12, x: 0, y: 5)
    }

    @ViewBuilder
    private func row(_ entry: DayEntry) -> some View {
        if interactive {
            Button {
                onOpenItem(entry.item)
            } label: {
                rowContent(entry)
            }
            .buttonStyle(.plain)
            .help(L.t("Open in Calendar", "In Kalender öffnen"))
        } else {
            rowContent(entry)
        }
    }

    private func rowContent(_ entry: DayEntry) -> some View {
        let theme = config.theme
        let marker = Color(rgb: EventPalette.marker(for: config.color(for: entry.item), dark: config.dark))
        let calendarTitle = config.calendarTitles[entry.item.calendarID] ?? ""
        let location = entry.item.location ?? ""
        let detail = [calendarTitle, location].filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(alignment: .top, spacing: 7) {
            Group {
                switch entry.style {
                case .bar:
                    RoundedRectangle(cornerRadius: 3).fill(marker)
                case .dot:
                    Circle().fill(marker).padding(1)
                case .circle:
                    Circle().strokeBorder(marker, lineWidth: 1.5)
                }
            }
            .frame(width: 10, height: 10)
            .padding(.top, 2.5)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.item.title)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(2)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            Text(timeText(entry))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(theme.secondaryText)
                .lineLimit(1)
                .fixedSize()
        }
        .contentShape(Rectangle())
        .opacity(config.isMatch(entry.item) ? 1 : 0.45)
    }

    private func timeText(_ entry: DayEntry) -> String {
        let format = config.formatting
        switch entry.style {
        case .bar:
            if entry.isMultiDay {
                return format.dayMonth(entry.spanStart) + " – " + format.dayMonth(entry.spanEnd)
            }
            return L.t("all-day", "ganztägig")
        case .dot:
            return format.time(entry.item.start) + "–" + format.time(entry.item.end)
        case .circle:
            return entry.item.hasTime ? format.time(entry.item.start) : L.t("Reminder", "Erinnerung")
        }
    }
}
