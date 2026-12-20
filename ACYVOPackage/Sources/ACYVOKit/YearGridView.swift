import SwiftUI
import ACYVOCore

/// Sizes of the grid for a given available area. Shared by drawing and by the hover preview.
struct GridMetrics {
    static let dayColumnWidth: CGFloat = 30
    static let headerHeight: CGFloat = 26
    static let minColumnWidth: CGFloat = 86
    static let minRowHeight: CGFloat = 19
    static let rows = 31
    /// Multi-day events are thin stripes in fixed lanes at the left of each cell.
    static let stripeWidth: CGFloat = 5
    static let stripeGap: CGFloat = 2
    static let slotSpacing: CGFloat = 3
    static let maxLanes = 4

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
    /// Space above the first and below the last segment of a stripe, and around pills.
    var entryInset: CGFloat {
        max(2, (rowHeight - fontSize - 6) / 2)
    }

    /// Left edge of a lane's stripe, measured from the left edge of its cell.
    func laneOffset(_ lane: Int) -> CGFloat {
        4 + labelWidth + GridMetrics.slotSpacing + CGFloat(lane) * (GridMetrics.stripeWidth + GridMetrics.stripeGap)
    }

    func cellRect(column: Int, day: Int) -> CGRect {
        CGRect(
            x: GridMetrics.dayColumnWidth + CGFloat(column) * columnWidth,
            y: GridMetrics.headerHeight + CGFloat(day - 1) * rowHeight,
            width: columnWidth,
            height: rowHeight
        )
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
                .onContinuousHover { phase in
                    if case .active(let point) = phase {
                        hover?.track(point)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let hover {
                        LivePreviewOverlay(hover: hover, layout: layout, metrics: metrics, config: config, onOpenItem: onOpenItem)
                    } else if let staticPreview {
                        PreviewPlacement(day: staticPreview, interactive: false, layout: layout, metrics: metrics, config: config, onOpenItem: onOpenItem)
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
                                onOpenDay: onOpenDay,
                                onOpenItem: onOpenItem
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

/// One day: weekday (or week number), stripes for multi-day events, as many titles as fit, and "+n".
struct DayCellView: View {
    let cell: DayCell
    let metrics: GridMetrics
    let config: GridConfig
    let hover: HoverState?
    var onOpenDay: (DayKey) -> Void
    var onOpenItem: (CalendarItem) -> Void

    var body: some View {
        let theme = config.theme
        let presentation = cell.presentation(maxLanes: GridMetrics.maxLanes)
        let shownCount = labelCount(presentation)
        let labels = Array(presentation.labelCandidates.prefix(shownCount))
        let hidden = presentation.hiddenCount(showing: shownCount)
        let hasMatch = config.matchIDs != nil && cell.entries.contains { config.isMatch($0.item) }
        let dimmed = config.dimPast && cell.isPast && !hasMatch
        let hiddenMatch = hasHiddenMatch(presentation, labels: labels)

        HStack(spacing: GridMetrics.slotSpacing) {
            weekdayLabel
            if !presentation.lanes.isEmpty {
                lanesView(presentation.lanes)
            }
            ForEach(labels) { label in
                labelView(label)
            }
            if hidden > 0 {
                Text("+" + String(hidden))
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
            hover?.cellHover(cell.key, inside: inside, hasEntries: !cell.entries.isEmpty)
        }
        .onTapGesture(count: 2) {
            onOpenDay(cell.key)
        }
        .onTapGesture {
            // A click on the free part of a day clears the marked entry.
            hover?.selectedItemID = nil
        }
    }

    // MARK: Fitting

    private func lanesWidth(_ count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return CGFloat(count) * GridMetrics.stripeWidth + CGFloat(count - 1) * GridMetrics.stripeGap
    }

    /// How many titles to draw in this cell, so each one stays readable.
    private func labelCount(_ presentation: CellPresentation) -> Int {
        var available = metrics.columnWidth - 7 - metrics.labelWidth - GridMetrics.slotSpacing
        if !presentation.lanes.isEmpty {
            available -= lanesWidth(presentation.lanes.count) + GridMetrics.slotSpacing
        }
        return LabelFitter.count(
            titles: presentation.labelCandidates.map { $0.title },
            available: Double(available),
            fontSize: Double(metrics.fontSize),
            decoration: 9,
            spacing: Double(GridMetrics.slotSpacing),
            otherHidden: presentation.hiddenLaneCount
        )
    }

    private func hasHiddenMatch(_ presentation: CellPresentation, labels: [CellLabel]) -> Bool {
        guard let ids = config.matchIDs else { return false }
        var visible = Set(labels.map { $0.entry.item.id })
        for entry in presentation.lanes {
            if let entry {
                visible.insert(entry.item.id)
            }
        }
        return cell.entries.contains { ids.contains($0.item.id) && !visible.contains($0.item.id) }
    }

    // MARK: Clicking an entry

    /// Click on an entry: mark it, so its stripe stays highlighted. Click again to clear.
    private func select(_ entry: DayEntry) {
        guard let hover else { return }
        hover.selectedItemID = hover.selectedItemID == entry.item.id ? nil : entry.item.id
    }

    // MARK: Pieces

    @ViewBuilder
    private var weekdayLabel: some View {
        if config.showWeekNumbers && cell.isWeekStart {
            // The first day of a week shows the week number as a small badge instead of the weekday.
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

    /// Thin stripes, one per lane. A lane keeps its position for the whole length of its event.
    private func lanesView(_ lanes: [DayEntry?]) -> some View {
        HStack(spacing: GridMetrics.stripeGap) {
            ForEach(Array(lanes.enumerated()), id: \.offset) { pair in
                if let entry = pair.element {
                    stripe(entry)
                } else {
                    Color.clear.frame(width: GridMetrics.stripeWidth)
                }
            }
        }
    }

    private var verticalInset: CGFloat { metrics.entryInset }

    /// Tells the hover state which entry the pointer is on.
    private func hoverEntry(_ entry: DayEntry, _ inside: Bool) {
        guard let hover else { return }
        if inside {
            hover.hoveredItemID = entry.item.id
        } else if hover.hoveredItemID == entry.item.id {
            hover.hoveredItemID = nil
        }
    }

    private func stripe(_ entry: DayEntry) -> some View {
        let color = Color(rgb: EventPalette.marker(for: config.color(for: entry.item), dark: config.dark))
        let radius = GridMetrics.stripeWidth / 2
        return UnevenRoundedRectangle(
            topLeadingRadius: entry.isFirstDay ? radius : 0,
            bottomLeadingRadius: entry.isLastDay ? radius : 0,
            bottomTrailingRadius: entry.isLastDay ? radius : 0,
            topTrailingRadius: entry.isFirstDay ? radius : 0
        )
        .fill(color)
        .frame(width: GridMetrics.stripeWidth)
        .padding(.top, entry.isFirstDay ? verticalInset : 0)
        .padding(.bottom, entry.isLastDay ? verticalInset : 0)
        .opacity(config.isMatch(entry.item) ? 1 : 0.16)
        .contentShape(Rectangle())
        .onHover { inside in hoverEntry(entry, inside) }
        .onTapGesture(count: 2) { onOpenItem(entry.item) }
        .onTapGesture { select(entry) }
    }

    @ViewBuilder
    private func labelView(_ label: CellLabel) -> some View {
        switch label.kind {
        case .multiDayStart:
            // The bar of a multi-day event is its stripe in the lane; here only the title is added.
            coloredTitle(label.entry)
                .contentShape(Rectangle())
                .onHover { inside in hoverEntry(label.entry, inside) }
                .onTapGesture(count: 2) { onOpenItem(label.entry.item) }
                .onTapGesture { select(label.entry) }
        case .entry:
            if label.entry.style == .bar {
                allDayView(label.entry)
            } else {
                itemView(label.entry)
            }
        }
    }

    /// Title in the calendar's colour: used for everything that lasts the whole day.
    private func coloredTitle(_ entry: DayEntry) -> some View {
        let color = Color(rgb: EventPalette.label(for: config.color(for: entry.item), dark: config.dark))
        return Text(entry.item.title)
            .font(.system(size: metrics.fontSize, weight: .medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .opacity(config.isMatch(entry.item) ? 1 : 0.16)
    }

    /// Single all-day event: a short vertical bar, one row high, plus the title in the same colour.
    private func allDayView(_ entry: DayEntry) -> some View {
        let color = Color(rgb: EventPalette.marker(for: config.color(for: entry.item), dark: config.dark))
        return HStack(spacing: 3) {
            Capsule()
                .fill(color)
                .frame(width: GridMetrics.stripeWidth)
                .padding(.vertical, verticalInset)
                .opacity(config.isMatch(entry.item) ? 1 : 0.16)
            coloredTitle(entry)
        }
        .contentShape(Rectangle())
        .onHover { inside in hoverEntry(entry, inside) }
        .onTapGesture(count: 2) { onOpenItem(entry.item) }
        .onTapGesture { select(entry) }
    }

    private func itemView(_ entry: DayEntry) -> some View {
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
        .contentShape(Rectangle())
        .onHover { inside in hoverEntry(entry, inside) }
        .onTapGesture(count: 2) { onOpenItem(entry.item) }
        .onTapGesture { select(entry) }
    }
}

// MARK: - Preview

/// Follows the pointer: highlights the entry under it and shows the preview for the day it is on.
struct LivePreviewOverlay: View {
    @ObservedObject var hover: HoverState
    let layout: YearLayout
    let metrics: GridMetrics
    let config: GridConfig
    var onOpenItem: (CalendarItem) -> Void

    var body: some View {
        let emphasised = hover.emphasisedItemID
        ZStack(alignment: .topLeading) {
            // The clicked entry stays marked while the pointer explores other entries.
            if let selected = hover.selectedItemID, selected != hover.hoveredItemID {
                EventHighlight(itemID: selected, layout: layout, metrics: metrics, config: config)
            }
            if let hovered = hover.hoveredItemID {
                EventHighlight(itemID: hovered, layout: layout, metrics: metrics, config: config)
            }
            if let key = hover.shown {
                PreviewPlacement(
                    day: key,
                    interactive: true,
                    selectedItemID: emphasised,
                    layout: layout,
                    metrics: metrics,
                    config: config,
                    onOpenItem: onOpenItem,
                    onPanelHover: { inside in hover.panelHover(inside) },
                    onRowHover: { id in hover.hoveredItemID = id }
                )
            }
        }
    }
}

/// Redraws one multi-day event's stripe thicker and outlined along its whole length,
/// so it stands out from neighbouring stripes of the same colour.
struct EventHighlight: View {
    let itemID: String
    let layout: YearLayout
    let metrics: GridMetrics
    let config: GridConfig

    private struct Segment {
        let rect: CGRect
        let isFirst: Bool
        let isLast: Bool
    }

    private func segments() -> (segments: [Segment], color: RGB)? {
        var result: [Segment] = []
        var color: RGB?
        for (columnIndex, column) in layout.columns.enumerated() {
            for cell in column.cells {
                guard let entry = cell.entries.first(where: { $0.item.id == itemID }),
                      let lane = entry.lane, lane < GridMetrics.maxLanes else { continue }
                color = config.color(for: entry.item)
                let cellRect = metrics.cellRect(column: columnIndex, day: cell.key.day)
                var rect = CGRect(
                    x: cellRect.minX + metrics.laneOffset(lane),
                    y: cellRect.minY,
                    width: GridMetrics.stripeWidth,
                    height: cellRect.height
                )
                if entry.isFirstDay {
                    rect.origin.y += metrics.entryInset
                    rect.size.height -= metrics.entryInset
                }
                if entry.isLastDay {
                    rect.size.height -= metrics.entryInset
                }
                result.append(Segment(rect: rect, isFirst: entry.isFirstDay, isLast: entry.isLastDay))
            }
        }
        guard let color, !result.isEmpty else { return nil }
        return (result, color)
    }

    var body: some View {
        if let found = segments() {
            let outline = config.theme.primaryText
            let fill = Color(rgb: EventPalette.marker(for: found.color, dark: config.dark))
            Canvas { context, _ in
                // Outline first, then the stripe on top; neighbouring segments merge into one band.
                for segment in found.segments {
                    var rect = segment.rect.insetBy(dx: -3.5, dy: 0)
                    if segment.isFirst {
                        rect.origin.y -= 1.5
                        rect.size.height += 1.5
                    }
                    if segment.isLast {
                        rect.size.height += 1.5
                    }
                    context.fill(Path(rect), with: .color(outline))
                }
                for segment in found.segments {
                    context.fill(Path(segment.rect.insetBy(dx: -2, dy: 0)), with: .color(fill))
                }
            }
            .frame(width: metrics.size.width, height: metrics.size.height)
            .allowsHitTesting(false)
        }
    }
}

/// Draws the highlight ring around a day and places its preview panel beside it.
///
/// The panel sits flush against the day's right edge (left edge in the last columns), so the pointer
/// can move sideways straight into it while moving up or down the column stays free.
struct PreviewPlacement: View {
    let day: DayKey
    /// True on screen: the panel reacts to the pointer and its rows can be clicked.
    let interactive: Bool
    var selectedItemID: String?
    let layout: YearLayout
    let metrics: GridMetrics
    let config: GridConfig
    var onOpenItem: (CalendarItem) -> Void
    var onPanelHover: (Bool) -> Void = { _ in }
    var onRowHover: (String?) -> Void = { _ in }

    static let panelWidth: CGFloat = 270
    /// How far the panel reaches above (or below) the day's row.
    static let verticalLead: CGFloat = 8

    var body: some View {
        if let column = layout.columnIndex(for: day), let cell = layout.cell(for: day) {
            let rect = metrics.cellRect(column: column, day: day.day)
            let fitsRight = rect.maxX + PreviewPlacement.panelWidth <= metrics.size.width
            let x = fitsRight ? rect.maxX - 1 : max(0, rect.minX - PreviewPlacement.panelWidth + 1)
            // In the lower part of the grid the panel grows upwards from the day's row.
            let growsUp = day.day > 16
            let showPanel = !cell.entries.isEmpty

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
                    if showPanel && growsUp {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            panel(cell)
                        }
                        .frame(
                            width: PreviewPlacement.panelWidth,
                            height: min(metrics.size.height, rect.maxY + PreviewPlacement.verticalLead),
                            alignment: .bottom
                        )
                        .offset(x: x, y: 0)
                    } else if showPanel {
                        panel(cell)
                            .offset(x: x, y: max(0, rect.minY - PreviewPlacement.verticalLead))
                    }
                }
        }
    }

    private func panel(_ cell: DayCell) -> some View {
        DayPreviewPanel(
            cell: cell,
            config: config,
            interactive: interactive,
            selectedItemID: selectedItemID,
            onOpenItem: onOpenItem,
            onRowHover: onRowHover
        )
        .onHover { inside in onPanelHover(inside) }
        .allowsHitTesting(interactive)
    }
}

/// The floating list of everything on one day.
struct DayPreviewPanel: View {
    let cell: DayCell
    let config: GridConfig
    let interactive: Bool
    var selectedItemID: String?
    var onOpenItem: (CalendarItem) -> Void
    var onRowHover: (String?) -> Void = { _ in }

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
            .onHover { inside in onRowHover(inside ? entry.item.id : nil) }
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
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(theme.accent.opacity(entry.item.id == selectedItemID ? 0.22 : 0))
        )
        .padding(.horizontal, -4)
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
