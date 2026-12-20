import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ACYVOCore

/// Exports the current grid as a one-page landscape PDF (wall planner).
@MainActor
public enum PDFExporter {
    public enum Paper: Sendable {
        case a4
        case a3

        /// Landscape page size in PDF points.
        var size: CGSize {
            switch self {
            case .a4: return CGSize(width: 841.89, height: 595.28)
            case .a3: return CGSize(width: 1190.55, height: 841.89)
            }
        }
    }

    enum ExportError: Error {
        case couldNotRender
    }

    /// Layout size the page is drawn at before it is scaled to the paper. Same √2 ratio as A-series paper.
    static let logicalSize = CGSize(width: 1587, height: 1122)

    static func exportWithPanel(model: AppModel, paper: Paper) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.pdf]
        panel.canCreateDirectories = true
        let safeTitle = model.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        panel.nameFieldStringValue = "ACYVO " + safeTitle + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try write(layout: model.layout, config: model.gridConfig(dark: false), title: model.title, to: url, paper: paper)
        } catch {
            let alert = NSAlert()
            alert.messageText = L.t("The PDF could not be saved.", "Das PDF konnte nicht gesichert werden.")
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    static func write(layout: YearLayout, config: GridConfig, title: String, to url: URL, paper: Paper) throws {
        var printConfig = config
        printConfig.dark = false
        printConfig.matchIDs = nil
        printConfig.dimPast = false
        printConfig.showToday = false
        let page = PrintPage(layout: layout, config: printConfig, title: title)
            .frame(width: logicalSize.width, height: logicalSize.height)
        let renderer = ImageRenderer(content: page)
        let paperSize = paper.size
        let scale = paperSize.width / logicalSize.width
        var succeeded = false
        renderer.render { _, draw in
            var box = CGRect(origin: .zero, size: paperSize)
            guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            context.scaleBy(x: scale, y: scale)
            draw(context)
            context.endPDFPage()
            context.closePDF()
            succeeded = true
        }
        if !succeeded {
            throw ExportError.couldNotRender
        }
    }
}

/// The printed page: a title line above the grid, always in the light palette.
struct PrintPage: View {
    let layout: YearLayout
    let config: GridConfig
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(config.theme.primaryText)
            YearGridView(layout: layout, config: config)
                .overlay(Rectangle().strokeBorder(config.theme.strongLine, lineWidth: 1))
        }
        .padding(28)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}
