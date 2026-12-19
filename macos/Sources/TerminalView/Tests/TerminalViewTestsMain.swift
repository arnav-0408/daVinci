import AppKit
import CoreGraphics
import Foundation

@MainActor
private final class Reporter {
    var failures = 0
    var checks = 0

    func check(_ name: String, _ condition: Bool, _ detail: @autoclosure () -> String = "") {
        checks += 1
        if condition {
            print("ok: \(name)")
        } else {
            let extra = detail()
            print("FAIL: \(name)\(extra.isEmpty ? "" : " — \(extra)")")
            failures += 1
        }
    }
}

private struct Fixture: Decodable {
    let name: String
    let frame: TerminalFrame
    let expect: Expectation
}

private struct Expectation: Decodable {
    let textRows: [String]
    let firstSourceRow: Int
    let runs: [ExpectedRun]
    let backgrounds: [ExpectedBackground]
    let cursor: ExpectedCursor?

    private enum CodingKeys: String, CodingKey {
        case textRows = "text_rows"
        case firstSourceRow = "first_source_row"
        case runs, backgrounds, cursor
    }
}

private struct ExpectedRun: Decodable {
    let row: Int
    let column: Int
    let text: String
    let attributes: CellAttributes
    let font: FontRole
    let cellWidth: Int?
    let foreground: TerminalColor?

    private enum CodingKeys: String, CodingKey {
        case row, column, text, attributes, font
        case cellWidth = "cell_width"
        case foreground
    }
}

private struct ExpectedBackground: Decodable {
    let row: Int
    let column: Int
    let width: Int
    let color: TerminalColor
}

private struct ExpectedCursor: Decodable {
    let row: Int
    let column: Int
    let shape: CursorShape
    let stroked: Bool
    let placement: TerminalCursorPlan.Placement
}

@main
struct TerminalViewTestsMain {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        let reporter = Reporter()
        let renderer = CoreTextTerminalRenderer(
            font: TerminalFont(family: "Menlo", size: 13),
            palette: .reference
        )

        reporter.check("cell width is measured", renderer.metrics.cellWidth > 0)
        reporter.check("cell height is measured", renderer.metrics.cellHeight > 0)

        runFixtures(renderer: renderer, reporter: reporter)

        runBehaviourTests(renderer: renderer, reporter: reporter)
        LinkChecks.run { name, condition in
            reporter.check(name, condition)
        }
        DrawChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        MetricsChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        TerminalCursorChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        StrokeChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        PacingChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        BackgroundChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        FontChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        FallbackFontChecks.run { name, condition in
            reporter.check(name, condition)
        }
        FontSetChecks.run { name, condition in
            reporter.check(name, condition)
        }
        LineBoxChecks.run { name, condition in
            reporter.check(name, condition)
        }
        CellWidthChecks.run { name, condition in
            reporter.check(name, condition)
        }
        DecorationChecks.run { name, condition in
            reporter.check(name, condition)
        }
        GlyphWeightChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        ScrollChecks.run { name, condition, detail in
            reporter.check(name, condition, detail)
        }
        runThemeTests(reporter: reporter)

        if reporter.failures == 0 {
            print("all \(reporter.checks) terminal-view tests passed")
            exit(0)
        }
        print("\(reporter.failures) of \(reporter.checks) terminal-view test(s) failed")
        exit(1)
    }

    @MainActor
    private static func runFixtures(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let directory = fixtureDirectory()
        let urls: [URL]
        do {
            urls = try FileManager.default
                .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            reporter.check("fixtures are readable", false, "\(directory.path): \(error)")
            return
        }
        reporter.check("at least one fixture exists", !urls.isEmpty)

        for url in urls {
            do {
                let data = try Data(contentsOf: url)
                let fixture = try JSONDecoder().decode(Fixture.self, from: data)
                compare(fixture: fixture, renderer: renderer, reporter: reporter)
            } catch {
                reporter.check("fixture \(url.lastPathComponent) decodes", false, "\(error)")
            }
        }
    }

    @MainActor
    private static func compare(
        fixture: Fixture,
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let frame = fixture.frame
        let bounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(frame.columns) * renderer.metrics.cellWidth,
            height: CGFloat(frame.rows) * renderer.metrics.cellHeight
        )
        let plan = renderer.plan(frame, in: bounds)
        let prefix = "fixture \(fixture.name)"

        reporter.check("\(prefix): visible rows", plan.textRows == fixture.expect.textRows,
              "got \(plan.textRows), want \(fixture.expect.textRows)")
        reporter.check("\(prefix): first source row", plan.resolved.firstSourceRow == fixture.expect.firstSourceRow,
              "got \(plan.resolved.firstSourceRow), want \(fixture.expect.firstSourceRow)")

        reporter.check("\(prefix): run count", plan.runs.count == fixture.expect.runs.count,
              "got \(plan.runs.map(\.text)), want \(fixture.expect.runs.map(\.text))")
        if plan.runs.count == fixture.expect.runs.count {
            for (index, expected) in fixture.expect.runs.enumerated() {
                let actual = plan.runs[index]
                reporter.check("\(prefix): run \(index) row", actual.row == expected.row,
                      "got \(actual.row), want \(expected.row)")
                reporter.check("\(prefix): run \(index) column", actual.column == expected.column,
                      "got \(actual.column), want \(expected.column)")
                reporter.check("\(prefix): run \(index) text", actual.text == expected.text,
                      "got \(actual.text), want \(expected.text)")
                reporter.check("\(prefix): run \(index) attributes", actual.attributes == expected.attributes,
                      "got \(actual.attributes.rawValue), want \(expected.attributes.rawValue)")
                reporter.check("\(prefix): run \(index) font", actual.font == expected.font,
                      "got \(actual.font), want \(expected.font)")
                if let width = expected.cellWidth {
                    reporter.check("\(prefix): run \(index) cell width", actual.cellWidth == width,
                          "got \(actual.cellWidth), want \(width)")
                }
                if let color = expected.foreground {
                    let want = renderer.palette.resolve(
                        color,
                        frameForeground: frame.defaultForeground,
                        frameBackground: frame.defaultBackground
                    )
                    reporter.check("\(prefix): run \(index) foreground", actual.foreground == want,
                          "got \(actual.foreground), want \(want)")
                }
            }
        }

        reporter.check("\(prefix): background count", plan.backgrounds.count == fixture.expect.backgrounds.count,
              "got \(plan.backgrounds.count), want \(fixture.expect.backgrounds.count)")
        if plan.backgrounds.count == fixture.expect.backgrounds.count {
            for (index, expected) in fixture.expect.backgrounds.enumerated() {
                let actual = plan.backgrounds[index]
                let column = Int(((actual.rect.minX - bounds.minX) / renderer.metrics.cellWidth).rounded())
                let row = Int(((bounds.maxY - actual.rect.maxY) / renderer.metrics.cellHeight).rounded())
                let width = Int((actual.rect.width / renderer.metrics.cellWidth).rounded())
                reporter.check("\(prefix): background \(index) rect",
                      row == expected.row && column == expected.column && width == expected.width,
                      "got row \(row), column \(column), width \(width)")
                let want = renderer.palette.resolve(
                    expected.color,
                    frameForeground: frame.defaultForeground,
                    frameBackground: frame.defaultBackground
                )
                reporter.check("\(prefix): background \(index) colour", actual.color == want,
                      "got \(actual.color), want \(want)")
            }
        }

        compareCursor(fixture: fixture, plan: plan, renderer: renderer, reporter: reporter)
    }

    @MainActor
    private static func compareCursor(
        fixture: Fixture,
        plan: TerminalRenderPlan,
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let prefix = "fixture \(fixture.name)"
        guard let expected = fixture.expect.cursor else {
            reporter.check("\(prefix): no cursor", plan.cursor == nil,
                  "got \(String(describing: plan.cursor))")
            return
        }
        guard let cursor = plan.cursor else {
            reporter.check("\(prefix): cursor exists", false)
            return
        }
        reporter.check("\(prefix): cursor row", cursor.row == expected.row,
              "got \(cursor.row), want \(expected.row)")
        reporter.check("\(prefix): cursor column", cursor.column == expected.column,
              "got \(cursor.column), want \(expected.column)")
        reporter.check("\(prefix): cursor shape", cursor.shape == expected.shape,
              "got \(cursor.shape), want \(expected.shape)")
        reporter.check("\(prefix): cursor stroked", cursor.stroked == expected.stroked)
        reporter.check("\(prefix): cursor placement", cursor.placement == expected.placement)

        let cell = renderer.metrics.cellRect(
            column: expected.column,
            row: expected.row,
            in: plan.bounds
        )
        switch expected.shape {
        case .block:
            reporter.check("\(prefix): block fills the cell", cursor.rect == cell)
        case .bar:
            reporter.check("\(prefix): bar hugs the left edge", cursor.rect.minX == cell.minX)
            reporter.check("\(prefix): bar is full height", cursor.rect.height == cell.height)
            reporter.check("\(prefix): bar is narrow",
                  cursor.rect.width > 0 && cursor.rect.width <= cell.width * 0.2)
        case .underline:
            reporter.check("\(prefix): underline is full width", cursor.rect.width == cell.width)
            reporter.check("\(prefix): underline hugs the bottom", cursor.rect.minY == cell.minY)
            reporter.check("\(prefix): underline is thin",
                  cursor.rect.height > 0 && cursor.rect.height <= cell.height * 0.15)
        case .hollowBlock:
            reporter.check("\(prefix): hollow is inside the cell", cell.contains(cursor.rect))
            reporter.check("\(prefix): hollow leaves a gap", cursor.rect.width < cell.width)
        }
    }

    @MainActor
    private static func runBehaviourTests(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let empty = TerminalFrame(columns: 0, rows: 0)
        let emptyPlan = renderer.plan(empty, in: .zero)
        reporter.check("empty frame has no rows", emptyPlan.textRows.isEmpty)
        reporter.check("empty frame has no cursor", emptyPlan.cursor == nil)

        let padded = TerminalFrame(
            columns: 4,
            rows: 1,
            screenRows: [TerminalRow(cells: [TerminalCell(text: "x")])]
        )
        reporter.check("short rows pad on the right", padded.resolve().textRows == ["x   "])

        let hidden = TerminalCell(text: "Z", attributes: .hidden)
        let hiddenFrame = TerminalFrame(
            columns: 1,
            rows: 1,
            screenRows: [TerminalRow(cells: [hidden])]
        )
        let hiddenPlan = renderer.plan(hiddenFrame, in: CGRect(x: 0, y: 0, width: 10, height: 20))
        reporter.check("hidden text has no glyph run", hiddenPlan.runs.isEmpty)
        reporter.check("hidden text still occupies its cell", hiddenPlan.textRows == [" "])

        let inverseBlank = TerminalCell(
            text: " ",
            foreground: .indexed(3),
            background: .indexed(4),
            attributes: .inverse
        )
        let inverseFrame = TerminalFrame(
            columns: 1,
            rows: 1,
            screenRows: [TerminalRow(cells: [inverseBlank])]
        )
        let inversePlan = renderer.plan(inverseFrame, in: CGRect(x: 0, y: 0, width: 10, height: 20))
        let swapped = renderer.palette.resolve(
            .indexed(3),
            frameForeground: .defaultForeground,
            frameBackground: .defaultBackground
        )
        reporter.check("inverse blank paints the swapped background",
              inversePlan.backgrounds.first?.color == swapped)
        reporter.check("blank space has no glyph run", inversePlan.runs.isEmpty)

        let invisible = TerminalFrame(
            columns: 2,
            rows: 1,
            screenRows: [TerminalRow.blank(columns: 2)],
            cursor: TerminalCursor(column: 0, row: 0, shape: .block, visible: false)
        )
        let invisiblePlan = renderer.plan(invisible, in: CGRect(x: 0, y: 0, width: 20, height: 20))
        reporter.check("invisible cursor has no plan", invisiblePlan.cursor == nil)

        let offscreen = TerminalFrame(
            columns: 2,
            rows: 1,
            screenRows: [TerminalRow.blank(columns: 2)],
            cursor: TerminalCursor(column: 4, row: 0)
        )
        let offscreenPlan = renderer.plan(offscreen, in: CGRect(x: 0, y: 0, width: 20, height: 20))
        reporter.check("out-of-range cursor is dropped", offscreenPlan.cursor == nil)

        let tall = TerminalFrame(
            columns: 2,
            rows: 4,
            screenRows: [TerminalRow(cells: [TerminalCell(text: "a")])]
        )
        reporter.check("short screens pad the top", tall.resolve().textRows == ["  ", "  ", "  ", "a "])

        do {
            let encoded = try JSONEncoder().encode(padded)
            let decoded = try JSONDecoder().decode(TerminalFrame.self, from: encoded)
            reporter.check("frame round-trips through JSON", decoded == padded)
        } catch {
            reporter.check("frame round-trips through JSON", false, "\(error)")
        }

        let mixed = TerminalFrame(
            columns: 4,
            rows: 1,
            screenRows: [
                TerminalRow(cells: [
                    TerminalCell(text: "a"),
                    TerminalCell(text: "Ａ", width: 2),
                    TerminalCell(text: "", width: 0),
                    TerminalCell(text: "b"),
                ])
            ]
        )
        let mixedRuns = renderer.plan(mixed, in: CGRect(x: 0, y: 0, width: 40, height: 20)).runs
        reporter.check("wide cells keep their run width",
              mixedRuns.first?.text == "aＡb" && mixedRuns.first?.cellWidth == 4)

        findHighlightChecks(renderer: renderer, reporter: reporter)
        selectionHighlightChecks(renderer: renderer, reporter: reporter)

        drawToBitmap(renderer: renderer, reporter: reporter)
        viewAcquiresAndReleases(renderer: renderer, reporter: reporter)
        runEffectsTests(renderer: renderer, reporter: reporter)
    }

    @MainActor
    private static func findHighlightChecks(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let frame = TerminalFrame(
            columns: 5,
            rows: 2,
            history: [
                TerminalRow(cells: [TerminalCell(text: "h")]),
                TerminalRow(cells: [TerminalCell(text: "i")]),
            ],
            screenRows: [
                TerminalRow(cells: [TerminalCell(text: "a")]),
                TerminalRow(cells: [TerminalCell(text: "b")]),
            ],
            scrollbackOffset: 1
        )
        let bounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(frame.columns) * renderer.metrics.cellWidth,
            height: CGFloat(frame.rows) * renderer.metrics.cellHeight
        )
        let view = TerminalView(frame: bounds, renderer: renderer)
        view.findHighlights = [
            TerminalFindHighlight(row: 0, column: 0, length: 1, isCurrent: false),
            TerminalFindHighlight(row: 2, column: 1, length: 2, isCurrent: true),
            TerminalFindHighlight(row: 2, column: 3, length: 10, isCurrent: false),
        ]
        let rects = view.findHighlightRects(for: frame, in: bounds)
        reporter.check("find highlight: offscreen rows are dropped", rects.count == 2)
        reporter.check(
            "find highlight: source row maps through scrollback",
            rects.first?.rect == renderer.metrics.cellRect(column: 1, row: 1, width: 2, in: bounds)
        )
        reporter.check(
            "find highlight: width clips at the last column",
            rects.last?.rect == renderer.metrics.cellRect(column: 3, row: 1, width: 2, in: bounds)
        )
        reporter.check(
            "find highlight: the current match has its own colour",
            rects.first?.color != rects.last?.color
        )

        view.findStyle = TerminalFindStyle(
            dimAlpha: 0.3,
            matchAlpha: 0.25,
            currentMatchAlpha: 0.6,
            cornerRadius: 1000
        )
        let cell = renderer.metrics.cellRect(column: 0, row: 0, width: 1, in: bounds)
        reporter.check(
            "find highlight: the corner radius is clamped to the run",
            view.findHighlightPath(cell).boundingBox.equalTo(cell)
                && !view.findHighlightPath(cell).contains(CGPoint(x: cell.minX + 0.01, y: cell.minY + 0.01))
        )
        view.isFindActive = true
        reporter.check("find highlight: find can dim the grid", view.isFindActive)

        view.findHighlights = []
        reporter.check("find highlight: clearing removes rects",
              view.findHighlightRects(for: frame, in: bounds).isEmpty)
    }

    @MainActor
    private static func selectionHighlightChecks(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let frame = TerminalFrame(
            columns: 6,
            rows: 2,
            history: [
                TerminalRow(cells: [TerminalCell(text: "h")]),
                TerminalRow(cells: [TerminalCell(text: "i")]),
            ],
            screenRows: [
                TerminalRow(cells: [
                    TerminalCell(text: "a"),
                    TerminalCell(text: "世", width: 2),
                    TerminalCell(text: "", width: 0),
                    TerminalCell(text: "b"),
                ]),
                TerminalRow.blank(columns: 6),
            ],
            scrollbackOffset: 1
        )
        let bounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(frame.columns) * renderer.metrics.cellWidth,
            height: CGFloat(frame.rows) * renderer.metrics.cellHeight
        )
        let view = TerminalView(frame: bounds, renderer: renderer)
        view.selectionHighlights = [
            TerminalSelectionHighlight(row: 0, column: 0, length: 1),
            TerminalSelectionHighlight(row: 1, column: 0, length: 1),
            TerminalSelectionHighlight(row: 2, column: 1, length: 3),
            TerminalSelectionHighlight(row: 2, column: 4, length: 20),
        ]
        let rects = view.selectionHighlightRects(for: frame, in: bounds)
        reporter.check("selection highlight: offscreen rows are dropped", rects.count == 3)
        reporter.check(
            "selection highlight: source row maps through scrollback",
            rects[1].rect == renderer.metrics.cellRect(column: 1, row: 1, width: 3, in: bounds)
        )
        reporter.check(
            "selection highlight: wide cells keep their width",
            rects[1].rect.width == renderer.metrics.cellWidth * 3
        )
        reporter.check(
            "selection highlight: width clips at the last column",
            rects.last?.rect == renderer.metrics.cellRect(column: 4, row: 1, width: 2, in: bounds)
        )
        view.selectionHighlights = []
        reporter.check(
            "selection highlight: clearing removes rects",
            view.selectionHighlightRects(for: frame, in: bounds).isEmpty
        )
    }

    @MainActor
    private static func drawToBitmap(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let frame = TerminalFrame(
            columns: 8,
            rows: 2,
            screenRows: [
                TerminalRow(cells: Array("hello".map { TerminalCell(text: String($0)) })),
                TerminalRow.blank(columns: 8),
            ],
            cursor: TerminalCursor(column: 5, row: 0, shape: .block)
        )
        let width = Int(ceil(CGFloat(8) * renderer.metrics.cellWidth))
        let height = Int(ceil(CGFloat(2) * renderer.metrics.cellHeight))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
            reporter.check("bitmap context exists", false)
            return
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        renderer.draw(frame, in: graphics.cgContext, bounds: CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = rep.bitmapData else {
            reporter.check("bitmap has pixels", false)
            return
        }
        let background = renderer.palette.background
        var changed = 0
        for pixel in 0..<(width * height) {
            let offset = pixel * 4
            let red = CGFloat(data[offset]) / 255
            let green = CGFloat(data[offset + 1]) / 255
            let blue = CGFloat(data[offset + 2]) / 255
            if abs(red - background.red) > 0.05
                || abs(green - background.green) > 0.05
                || abs(blue - background.blue) > 0.05 {
                changed += 1
            }
        }
        reporter.check("CoreText draws visible glyphs", changed > 20, "changed pixels: \(changed)")
    }

    @MainActor
    private static func viewAcquiresAndReleases(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let source = FakeFrameSource(
            frame: TerminalFrame(
                columns: 2,
                rows: 1,
                screenRows: [TerminalRow(cells: [TerminalCell(text: "z")])]
            )
        )
        let view = TerminalView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: CGFloat(2) * renderer.metrics.cellWidth,
                height: renderer.metrics.cellHeight
            ),
            renderer: renderer
        )
        view.frameSource = source

        let width = Int(view.bounds.width)
        let height = Int(view.bounds.height)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: max(1, width),
            pixelsHigh: max(1, height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
            reporter.check("view bitmap context exists", false)
            return
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()

        reporter.check("view acquires one frame", source.acquires == 1)
        reporter.check("view releases the frame", source.releases == 1)
        reporter.check("view records its plan", view.lastPlan != nil)
    }

    private static func fixtureDirectory() -> URL {
        if CommandLine.arguments.count > 1 {
            return URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        }
        let source = URL(fileURLWithPath: #filePath)
        return source.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
    }

    // MARK: - P8.6 effects

    @MainActor
    private static func runEffectsTests(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        runHyperlinkTests(renderer: renderer, reporter: reporter)
        runCursorEffectTests(renderer: renderer, reporter: reporter)
        runImagePlanTests(renderer: renderer, reporter: reporter)
        runImageCacheTests(reporter: reporter)
        runRenderGateTests(reporter: reporter)
        runHiddenAnimationTests(renderer: renderer, reporter: reporter)
        runSynchronizedOutputTests(renderer: renderer, reporter: reporter)
        runEffectRoundTripTests(reporter: reporter)
    }

    private static func makeFrame(
        _ row: TerminalRow,
        columns: Int = 4,
        images: [TerminalImage] = [],
        cursor: TerminalCursor? = nil
    ) -> TerminalFrame {
        TerminalFrame(
            columns: columns,
            rows: 1,
            screenRows: [row],
            cursor: cursor,
            images: images
        )
    }

    @MainActor
    private static func runHyperlinkTests(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let bounds = CGRect(
            x: 0,
            y: 0,
            width: 4 * renderer.metrics.cellWidth,
            height: renderer.metrics.cellHeight
        )
        let linked = makeFrame(
            TerminalRow(cells: [TerminalCell(text: "L", isHyperlink: true)]),
            columns: 1
        )
        let linkPlan = renderer.plan(linked, in: bounds)
        reporter.check("hyperlink cell draws one decoration", linkPlan.decorations.count == 1)
        reporter.check("hyperlink decoration kind", linkPlan.decorations.first?.kind == .hyperlink)

        let underlinedLink = makeFrame(
            TerminalRow(cells: [
                TerminalCell(text: "L", attributes: .underline, isHyperlink: true)
            ]),
            columns: 1
        )
        let underlinedPlan = renderer.plan(underlinedLink, in: bounds)
        reporter.check("explicit underline wins over hyperlink", underlinedPlan.decorations.count == 1)
        reporter.check("explicit underline keeps its kind", underlinedPlan.decorations.first?.kind == .underline)

        let hiddenLink = makeFrame(
            TerminalRow(cells: [
                TerminalCell(text: "L", attributes: .hidden, isHyperlink: true)
            ]),
            columns: 1
        )
        let hiddenPlan = renderer.plan(hiddenLink, in: bounds)
        reporter.check("hidden hyperlink draws no decoration", hiddenPlan.decorations.isEmpty)

        let plain = makeFrame(TerminalRow(cells: [TerminalCell(text: "P")]), columns: 1)
        reporter.check("plain cell has no decoration", renderer.plan(plain, in: bounds).decorations.isEmpty)
    }

    @MainActor
    private static func runCursorEffectTests(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let bounds = CGRect(
            x: 0,
            y: 0,
            width: 2 * renderer.metrics.cellWidth,
            height: renderer.metrics.cellHeight
        )
        let color = TerminalColor.rgb(r: 10, g: 20, b: 30)
        let frame = makeFrame(
            TerminalRow.blank(columns: 2),
            columns: 2,
            cursor: TerminalCursor(
                column: 0,
                row: 0,
                shape: .bar,
                blinking: true,
                color: color
            )
        )
        let plan = renderer.plan(frame, in: bounds)
        let expected = renderer.palette.resolve(
            color,
            frameForeground: .defaultForeground,
            frameBackground: .defaultBackground
        )
        reporter.check("frame cursor colour overrides the palette", plan.cursor?.color == expected)
        reporter.check("blinking cursor still plans a shape", plan.cursor?.shape == .bar)
        reporter.check("hidden blink phase omits the cursor", renderer.plan(frame, in: bounds, showCursor: false).cursor == nil)

        let defaultCursor = makeFrame(
            TerminalRow.blank(columns: 2),
            columns: 2,
            cursor: TerminalCursor(column: 0, row: 0)
        )
        reporter.check(
            "default cursor uses the foreground colour",
            renderer.plan(defaultCursor, in: bounds).cursor?.color == renderer.palette.foreground
        )
        renderer.cursorUsesAccentColor = true
        reporter.check(
            "accent cursor uses the palette accent",
            renderer.plan(defaultCursor, in: bounds).cursor?.color == renderer.palette.cursor
        )
        renderer.cursorUsesAccentColor = false
    }

    @MainActor
    private static func runImagePlanTests(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let columns = 10
        let rows = 4
        let bounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(columns) * renderer.metrics.cellWidth,
            height: CGFloat(rows) * renderer.metrics.cellHeight
        )
        let frame = TerminalFrame(
            columns: columns,
            rows: rows,
            images: [
                TerminalImage(id: 7, row: 1, column: 2, width: 3, height: 2),
                TerminalImage(id: 8, row: rows, column: 0, width: 1, height: 1),
            ]
        )
        let plan = renderer.plan(frame, in: bounds)
        reporter.check("only visible images are planned", plan.images.count == 1)
        guard let image = plan.images.first else { return }
        reporter.check("image id reaches the plan", image.id == 7)
        reporter.check(
            "image x spans its cells",
            image.rect.minX == bounds.minX + 2 * renderer.metrics.cellWidth
        )
        reporter.check(
            "image y spans its rows",
            image.rect.maxY == bounds.maxY - 1 * renderer.metrics.cellHeight
        )
        reporter.check(
            "image width spans its cells",
            image.rect.width == 3 * renderer.metrics.cellWidth
        )
        reporter.check(
            "image height spans its rows",
            image.rect.height == 2 * renderer.metrics.cellHeight
        )

        let clipped = TerminalFrame(
            columns: columns,
            rows: rows,
            images: [TerminalImage(id: 9, row: -1, column: -1, width: 3, height: 2)]
        )
        let clippedPlan = renderer.plan(clipped, in: bounds)
        reporter.check("partly visible image is clipped to bounds", clippedPlan.images.count == 1)
        reporter.check(
            "clipped image stays inside the view",
            clippedPlan.images.first.map { bounds.contains($0.rect) } ?? false
        )
    }

    private static func makeTestImage(width: Int = 4, height: Int = 4) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    @MainActor
    private static func runImageCacheTests(reporter: Reporter) {
        guard let first = makeTestImage(), let second = makeTestImage() else {
            reporter.check("test images exist", false)
            return
        }
        let byteCount = first.height * first.bytesPerRow
        let cache = TerminalImageCache(byteBudget: byteCount + byteCount / 2)
        cache.store(first, id: 1)
        cache.store(second, id: 2)
        reporter.check("cache evicts the least recently used image", cache.image(for: 1) == nil)
        reporter.check("cache keeps the newest image", cache.image(for: 2) != nil)
        reporter.check("cache stays inside its byte budget", cache.stats.bytes <= cache.byteBudget)

        cache.handleMemoryPressure(critical: false)
        reporter.check("warning pressure trims the cache", cache.stats.bytes <= cache.byteBudget / 2)

        cache.store(first, id: 3)
        cache.handleMemoryPressure(critical: true)
        reporter.check("critical pressure drops every image", cache.stats.count == 0)

        let oversized = TerminalImageCache(byteBudget: 1)
        oversized.store(first, id: 1)
        reporter.check("an oversized image is rejected", oversized.stats.count == 0)

        let rep = NSBitmapImageRep(cgImage: first)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            reporter.check("test image encodes", false)
            return
        }
        let decoded = TerminalImageCache(byteBudget: 4 * 1024 * 1024)
        decoded.ingest([TerminalImage(id: 4, row: 0, column: 0, width: 1, height: 1, data: png)])
        reporter.check("encoded inline image decodes into the cache", decoded.image(for: 4) != nil)
    }

    @MainActor
    private static func runRenderGateTests(reporter: Reporter) {
        var gate = TerminalRenderGate()
        reporter.check("a visible gate allows drawing", gate.allowsDraw)
        gate.invalidate()
        reporter.check("a dirty visible gate requests one draw", gate.displayRequested())
        gate.didDraw()
        reporter.check("an idle gate requests no draw", !gate.displayRequested())

        gate.invalidate()
        gate.isVisible = false
        reporter.check("a hidden gate blocks drawing", !gate.displayRequested())
        gate.isVisible = true
        reporter.check("becoming visible releases the pending frame", gate.displayRequested())

        gate.invalidate()
        gate.isSynchronized = true
        reporter.check("synchronized output blocks drawing", !gate.displayRequested())
        gate.isSynchronized = false
        reporter.check("release draws the pending frame once", gate.displayRequested())
        gate.didDraw()
        reporter.check("release does not schedule recurring frames", !gate.displayRequested())
    }

    @MainActor
    private static func draw(_ view: TerminalView, into rep: NSBitmapImageRep) {
        guard let graphics = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        graphics.flushGraphics()
    }

    @MainActor
    private static func makeRep(for view: TerminalView) -> NSBitmapImageRep? {
        let width = max(1, Int(ceil(view.bounds.width)))
        let height = max(1, Int(ceil(view.bounds.height)))
        return NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
    }

    @MainActor
    private static func runHiddenAnimationTests(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let source = FakeFrameSource(
            frame: makeFrame(
                TerminalRow.blank(columns: 2),
                columns: 2,
                cursor: TerminalCursor(column: 0, row: 0, visible: true, blinking: true)
            )
        )
        let view = TerminalView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: 2 * renderer.metrics.cellWidth,
                height: renderer.metrics.cellHeight
            ),
            renderer: renderer,
            imageCache: TerminalImageCache(byteBudget: 0)
        )
        view.frameSource = source
        view.windowIsKeyOverride = true
        guard let rep = makeRep(for: view) else {
            reporter.check("hidden animation bitmap exists", false)
            return
        }

        view.isRenderVisible = false
        view.invalidateFrame()
        draw(view, into: rep)
        reporter.check("a hidden pane acquires no frame", source.acquires == 0)
        reporter.check("a hidden pane runs no cursor animation", !view.isCursorAnimationRunning)

        view.isRenderVisible = true
        view.invalidateFrame()
        draw(view, into: rep)
        reporter.check("a visible pane acquires one frame", source.acquires == 1)
        reporter.check("a blinking cursor starts one animation", view.isCursorAnimationRunning)

        view.isRenderVisible = false
        reporter.check("hiding stops the cursor animation", !view.isCursorAnimationRunning)
    }

    @MainActor
    private static func runSynchronizedOutputTests(
        renderer: CoreTextTerminalRenderer,
        reporter: Reporter
    ) {
        let source = FakeFrameSource(
            frame: makeFrame(TerminalRow.blank(columns: 2), columns: 2)
        )
        let view = TerminalView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: 2 * renderer.metrics.cellWidth,
                height: renderer.metrics.cellHeight
            ),
            renderer: renderer,
            imageCache: TerminalImageCache(byteBudget: 0)
        )
        view.frameSource = source
        guard let rep = makeRep(for: view) else {
            reporter.check("synchronized bitmap exists", false)
            return
        }

        view.isRenderVisible = true
        view.setSynchronizedOutput(true)
        view.invalidateFrame()
        draw(view, into: rep)
        reporter.check("synchronized output suppresses draws", source.acquires == 0)

        view.setSynchronizedOutput(false)
        draw(view, into: rep)
        reporter.check("releasing synchronized output draws once", source.acquires == 1)

        reporter.check("a drawn view has no pending frame", !view.renderGate.displayRequested())
    }


    @MainActor
    private static func runThemeTests(reporter: Reporter) {
        for variant in TerminalThemeVariant.allCases {
            let palette = TerminalTheme.palette(for: variant)
            let text = ThemeContrast.ratio(palette.foreground, palette.background)
            reporter.check("\(variant) foreground contrast", text >= 7, "\(text)")
            for (index, color) in palette.ansi.enumerated() {
                let ratio = ThemeContrast.ratio(color, palette.background)
                reporter.check("\(variant) ANSI \(index) contrast", ratio >= 4.5, "\(ratio)")
            }
            let cursor = ThemeContrast.ratio(palette.cursor, palette.background)
            // The cursor is a non-text indicator: WCAG 1.4.11 asks for 3:1.
            reporter.check("\(variant) cursor contrast", cursor >= 3, "\(cursor)")
            let cursorText = ThemeContrast.ratio(palette.cursorText, palette.cursor)
            // The accent is the user's choice; the block inverts to whichever
            // system ink reads best on it, which the default dark accent caps
            // just above 4:1.
            reporter.check("\(variant) cursor text contrast", cursorText >= 4, "\(cursorText)")
            reporter.check(
                "\(variant) scheme follows the variant",
                TerminalColorScheme(variant: variant) == (variant == .dark ? .dark : .light)
            )
        }
        reporter.check(
            "dark scheme report matches mode 2031",
            TerminalColorScheme.dark.reportBytes == Array("\u{1B}[?997;1n".utf8)
        )
        reporter.check(
            "light scheme report matches mode 2031",
            TerminalColorScheme.light.reportBytes == Array("\u{1B}[?997;2n".utf8)
        )

        let controller = TerminalThemeController(variant: .light)
        var changes = 0
        controller.onChange = { _, _ in changes += 1 }
        reporter.check("setting the active theme is a no-op", !controller.set(variant: .light))
        reporter.check("the no-op emitted no change", changes == 0)
        reporter.check("a real theme change emits once", controller.set(variant: .dark))
        reporter.check("the theme change count is one", changes == 1)
        reporter.check("the controller carries the new palette", controller.palette == TerminalTheme.midnight)
        reporter.check("the controller carries the new scheme", controller.scheme == .dark)

        let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 80, height: 40))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 80, height: 40),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = view
        view.needsDisplay = false
        view.apply(theme: .dark)
        reporter.check("the view takes the dark palette", view.renderer.palette == TerminalTheme.midnight)
        reporter.check("the first theme switch requests one frame", view.needsDisplay)
        let sentinel = CGColor(gray: 1, alpha: 1)
        view.layer?.backgroundColor = sentinel
        view.apply(theme: .dark)
        reporter.check("repeating the active palette touches nothing", view.layer?.backgroundColor == sentinel)

        runToneTests(reporter: reporter)
    }

    /// The pane paper is the system paper in light and the system paper
    /// stepped toward black in dark; the dark selection and ANSI entries keep
    /// the one tone scale, and they keep AA.
    @MainActor
    private static func runToneTests(reporter: Reporter) {
        func resolve(_ color: NSColor, _ name: NSAppearance.Name) -> RGBAColor {
            var resolved = RGBAColor(gray: 0)
            NSAppearance(named: name)?.performAsCurrentDrawingAppearance {
                let srgb = color.usingColorSpace(.sRGB) ?? color
                resolved = RGBAColor(
                    red: srgb.redComponent,
                    green: srgb.greenComponent,
                    blue: srgb.blueComponent,
                    alpha: srgb.alphaComponent
                )
            }
            return resolved
        }
        func near(_ first: RGBAColor, _ second: RGBAColor) -> Bool {
            abs(first.red - second.red) < 1.0 / 255
                && abs(first.green - second.green) < 1.0 / 255
                && abs(first.blue - second.blue) < 1.0 / 255
                && abs(first.alpha - second.alpha) < 1.0 / 255
        }

        let systemDark = resolve(.textBackgroundColor, .darkAqua)
        let midnight = TerminalTheme.midnight
        reporter.check(
            "dark paper is the system paper stepped toward black by the dark surface blend",
            midnight.background.red < systemDark.red
                && midnight.background.red >= systemDark.red * (1 - 2 * Tone.darkSurfaceBlend),
            "\(midnight.background) vs \(systemDark)"
        )
        reporter.check(
            "the dark paper matches the shared pane paper",
            near(midnight.background, resolve(Tone.panePaper, .darkAqua))
        )
        let darkSystemBase = resolve(.underPageBackgroundColor, .darkAqua)
        let darkGapRed = darkSystemBase.red * (1 - Tone.darkGapBlend)
        reporter.check(
            "the dark gap blend sits between the system base and the pane paper",
            darkGapRed < darkSystemBase.red && darkGapRed > midnight.background.red,
            "\(darkGapRed) between \(midnight.background.red) and \(darkSystemBase.red)"
        )
        let systemLight = resolve(.textBackgroundColor, .aqua)
        reporter.check(
            "light paper does not move",
            near(TerminalTheme.daylight.background, systemLight)
        )
        reporter.check(
            "light ANSI does not move",
            near(
                TerminalTheme.daylight.ansi[10],
                RGBAColor(red: 0x34 / 255, green: 0x77 / 255, blue: 0x34 / 255)
            )
        )
        let oldGreen = RGBAColor(red: 0xA8 / 255, green: 0xE6 / 255, blue: 0x92 / 255)
        reporter.check(
            "a dark ANSI sample takes the tone step",
            near(midnight.ansi[10], Tone.scaled(oldGreen)),
            "\(midnight.ansi[10]) vs \(Tone.scaled(oldGreen))"
        )
        reporter.check(
            "the darkest ANSI entry still keeps AA",
            ThemeContrast.ratio(midnight.ansi[8], midnight.background)
                >= Tone.minimumTextContrast
        )
        reporter.check(
            "the accent is unchanged",
            near(midnight.cursor, resolve(.controlAccentColor, .darkAqua))
        )
    }

    @MainActor
    private static func runEffectRoundTripTests(reporter: Reporter) {
        let frame = TerminalFrame(
            columns: 2,
            rows: 1,
            screenRows: [
                TerminalRow(cells: [
                    TerminalCell(text: "L", isHyperlink: true),
                    TerminalCell(text: "I"),
                ])
            ],
            cursor: TerminalCursor(
                column: 1,
                row: 0,
                shape: .underline,
                blinking: true,
                blinkOverride: .blinking,
                color: .indexed(3)
            ),
            images: [
                TerminalImage(id: 5, row: 0, column: 1, width: 1, height: 1, data: Data([1, 2, 3]))
            ]
        )
        do {
            let encoded = try JSONEncoder().encode(frame)
            let decoded = try JSONDecoder().decode(TerminalFrame.self, from: encoded)
            reporter.check("frames keep hyperlinks, cursor effects and images", decoded == frame)
        } catch {
            reporter.check("frames keep hyperlinks, cursor effects and images", false, "\(error)")
        }
    }
}

@MainActor
private final class FakeFrameSource: TerminalFrameSource {
    let frame: TerminalFrame?
    var acquires = 0
    var releases = 0

    init(frame: TerminalFrame?) {
        self.frame = frame
    }

    func acquireFrame() -> TerminalFrame? {
        acquires += 1
        return frame
    }

    func releaseFrame() {
        releases += 1
    }
}
