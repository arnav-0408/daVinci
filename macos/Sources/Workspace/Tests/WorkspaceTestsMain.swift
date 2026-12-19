import AppKit
import Foundation

@MainActor
private final class Reporter {
    var checks = 0
    var failures = 0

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

@MainActor
private final class ResizeRecorder {
    var counts: [WorkspaceID: Int] = [:]
    var lastTick: [WorkspaceID: Int] = [:]
    var lastSize: [WorkspaceID: WorkspacePaneSize] = [:]
    var duplicateInTick = false
    var tick = 0

    func record(_ size: WorkspacePaneSize) {
        if lastTick[size.pane] == tick {
            duplicateInTick = true
        }
        lastTick[size.pane] = tick
        lastSize[size.pane] = size
        counts[size.pane, default: 0] += 1
    }
}

@main
struct WorkspaceTestsMain {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        let reporter = Reporter()

        splitChecks(reporter)
        closeChecks(reporter)
        ratioAndEqualizeChecks(reporter)
        neighborChecks(reporter)
        geometryChecks(reporter)
        coalescerChecks(reporter)
        viewChecks(reporter)
        viewGeometryChecks(reporter)
        splitDividerChecks(reporter)
        windowChromeChecks(reporter)
        paneHeaderChecks(reporter)
        resizeStormChecks(reporter)
        performanceChecks(reporter)
        paneFocusChecks(reporter)
        chromePixelChecks(reporter)
        paneGapChecks(reporter)
        compactDividerChecks(reporter)
        startupGapChecks(reporter)
        structuralMotionChecks(reporter)

        if reporter.failures == 0 {
            print("all \(reporter.checks) workspace tests passed")
            exit(0)
        }
        print("\(reporter.failures) of \(reporter.checks) workspace test(s) failed")
        exit(1)
    }

    // MARK: - Helpers

    @MainActor
    private static func id(_ value: UInt64) -> WorkspaceID {
        WorkspaceID(high: 0, low: value)
    }

    @MainActor
    private static func approx(_ lhs: Double, _ rhs: Double, _ epsilon: Double = 1e-9) -> Bool {
        abs(lhs - rhs) < epsilon
    }

    @MainActor
    private static func expectThrows<T>(
        _ name: String,
        _ expected: WorkspaceError,
        _ reporter: Reporter,
        _ body: () throws -> T
    ) {
        do {
            _ = try body()
            reporter.check(name, false, "no error")
        } catch let error as WorkspaceError {
            reporter.check(name, error == expected, "got \(error)")
        } catch {
            reporter.check(name, false, "unexpected \(error)")
        }
    }

    @MainActor
    private static func threePaneFixture() throws -> (
        layout: SplitLayout,
        a: WorkspaceID,
        b: WorkspaceID,
        c: WorkspaceID,
        root: WorkspaceID,
        nested: WorkspaceID
    ) {
        let a = id(1)
        var layout = SplitLayout(pane: a)
        let b = try layout.split(a, direction: .right, newPane: id(2), splitID: id(101))
        let c = try layout.split(b, direction: .down, newPane: id(3), splitID: id(102))
        guard case .split(let rootSplit) = layout.root,
              case .split(let nestedSplit) = rootSplit.second
        else {
            throw WorkspaceError.unknownSplit
        }
        return (layout, a, b, c, rootSplit.id, nestedSplit.id)
    }

    @MainActor
    private static func fourPaneFixture() throws -> (
        layout: SplitLayout,
        a: WorkspaceID,
        b: WorkspaceID,
        c: WorkspaceID,
        d: WorkspaceID,
        left: WorkspaceID,
        right: WorkspaceID
    ) {
        let a = id(1)
        var layout = SplitLayout(pane: a)
        let c = try layout.split(a, direction: .right, newPane: id(2), splitID: id(101))
        let b = try layout.split(a, direction: .down, newPane: id(3), splitID: id(102))
        let d = try layout.split(c, direction: .down, newPane: id(4), splitID: id(103))
        guard case .split(let rootSplit) = layout.root,
              case .split(let leftSplit) = rootSplit.first,
              case .split(let rightSplit) = rootSplit.second
        else {
            throw WorkspaceError.unknownSplit
        }
        return (layout, a, b, c, d, leftSplit.id, rightSplit.id)
    }

    @MainActor
    private static func balancedNode(
        _ paneIDs: [WorkspaceID],
        splitIDs: inout UInt64
    ) -> WorkspaceNode {
        if paneIDs.count == 1 {
            return .pane(WorkspacePane(id: paneIDs[0]))
        }
        let middle = paneIDs.count / 2
        let first = balancedNode(Array(paneIDs[0..<middle]), splitIDs: &splitIDs)
        let second = balancedNode(Array(paneIDs[middle...]), splitIDs: &splitIDs)
        let split = WorkspaceSplit(
            id: id(8_000 + splitIDs),
            axis: .horizontal,
            ratio: 0.5,
            first: first,
            second: second
        )
        splitIDs += 1
        return .split(split)
    }

    @MainActor
    private static func balancedFixture(
        panes: Int,
        splitBase: UInt64
    ) throws -> (layout: SplitLayout, panes: [WorkspaceID], leftSplit: WorkspaceID) {
        let paneIDs = (0..<panes).map { id(20 + UInt64($0)) }
        var splitCounter = splitBase
        let root = balancedNode(paneIDs, splitIDs: &splitCounter)
        let layout = try SplitLayout(root: root, focus: paneIDs[0])
        guard case .split(let rootSplit) = layout.root,
              case .split(let left) = rootSplit.first
        else {
            throw WorkspaceError.unknownSplit
        }
        return (layout, paneIDs, left.id)
    }

    @MainActor
    private static func combLayout(panes: Int, splitBase: UInt64) throws -> (SplitLayout, [WorkspaceID]) {
        var paneIDs = [id(10)]
        var layout = SplitLayout(pane: paneIDs[0])
        for index in 1..<panes {
            let added = try layout.split(
                paneIDs[index - 1],
                direction: .right,
                newPane: id(10 + UInt64(index)),
                splitID: id(splitBase + UInt64(index))
            )
            paneIDs.append(added)
        }
        return (layout, paneIDs)
    }

    // MARK: - Reducer

    @MainActor
    private static func splitChecks(_ reporter: Reporter) {
        let a = id(1)
        var layout = SplitLayout(pane: a)
        let b = try! layout.split(a, direction: .right, newPane: id(2), splitID: id(101))
        reporter.check("split focuses the new pane", layout.focus == b)
        reporter.check("split keeps first-child order", layout.paneIDs == [a, b])
        guard case .split(let root) = layout.root else {
            reporter.check("split creates a split root", false)
            return
        }
        reporter.check("right split is horizontal", root.axis == .horizontal)
        reporter.check("right split appends second", root.first.id == a && root.second.id == b)
        reporter.check("new split ratio starts even", root.ratio == 0.5)

        let left = try! layout.split(a, direction: .left, newPane: id(3), splitID: id(102))
        reporter.check("left split focuses the new pane", layout.focus == left)
        guard case .split(let outer) = layout.root, case .split(let inner) = outer.first else {
            reporter.check("left split nests at the old pane", false)
            return
        }
        reporter.check("left split puts the new pane first", inner.first.id == left && inner.second.id == a)
        reporter.check("left split keeps the rest in order", layout.paneIDs == [left, a, b])

        let up = try! layout.split(b, direction: .up, newPane: id(4), splitID: id(103))
        reporter.check("up split is vertical and first", {
            guard let split = layout.parentSplit(of: b) else { return false }
            return split.axis == .vertical && split.first.id == up && split.second.id == b
        }())
        reporter.check("split exits zoom", {
            var zoomed = layout
            zoomed.setZoom(true)
            _ = try? zoomed.split(up, direction: .down, newPane: id(5), splitID: id(104))
            return !zoomed.zoomed
        }())

        expectThrows("split rejects an unknown pane", .unknownPane, reporter) {
            try layout.split(id(99), direction: .right, newPane: id(50), splitID: id(150))
        }
        expectThrows("split rejects a duplicate pane ID", .duplicatePane, reporter) {
            try layout.split(up, direction: .right, newPane: a, splitID: id(151))
        }
        expectThrows("split rejects a duplicate split ID", .duplicatePane, reporter) {
            try layout.split(up, direction: .right, newPane: id(51), splitID: id(101))
        }
        expectThrows("layout rejects a split ID as focus", .invalidFocus, reporter) {
            try SplitLayout(root: layout.root, focus: id(101))
        }

        var deep = SplitLayout(pane: id(1))
        var last = deep.focus
        for index in 0..<WorkspaceLimits.maxSplitDepth {
            last = try! deep.split(
                last,
                direction: .right,
                newPane: id(1_000 + UInt64(index)),
                splitID: id(2_000 + UInt64(index))
            )
        }
        reporter.check("maximum split depth is reachable", deep.depth(of: last) == WorkspaceLimits.maxSplitDepth)
        expectThrows("split past maximum depth is rejected", .splitTooDeep, reporter) {
            try deep.split(last, direction: .right, newPane: id(9_999), splitID: id(8_888))
        }
    }

    @MainActor
    private static func closeChecks(_ reporter: Reporter) {
        let a = id(1)
        let b = id(2)
        let c = id(3)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        _ = try! layout.split(b, direction: .down, newPane: c, splitID: id(102))
        try! layout.close(c)
        reporter.check("closing a second child promotes its sibling", layout.paneIDs == [a, b])
        reporter.check("closing the focused pane focuses the promoted sibling", layout.focus == b)
        try! layout.close(b)
        reporter.check("closing down to one pane leaves the other focused", layout.paneIDs == [a] && layout.focus == a)
        expectThrows("closing the last pane is refused", .lastPane, reporter) {
            try layout.close(a)
        }
        expectThrows("closing an unknown pane is refused", .unknownPane, reporter) {
            try layout.close(id(99))
        }

        var keepFocus = SplitLayout(pane: a)
        _ = try! keepFocus.split(a, direction: .right, newPane: b, splitID: id(201))
        try! keepFocus.close(a)
        reporter.check("closing an unfocused pane keeps focus", keepFocus.focus == b && keepFocus.paneIDs == [b])

        var firstChild = SplitLayout(pane: a)
        let d = try! firstChild.split(a, direction: .up, newPane: id(4), splitID: id(301))
        reporter.check("closing first child promotes the last sibling pane", {
            try! firstChild.close(d)
            return firstChild.focus == a && firstChild.paneIDs == [a]
        }())

        var zoomed = SplitLayout(pane: a)
        _ = try! zoomed.split(a, direction: .right, newPane: b, splitID: id(401))
        zoomed.setZoom(true)
        try! zoomed.close(b)
        reporter.check("closing leaves zoom when the tab shrinks to one pane", !zoomed.zoomed)
    }

    @MainActor
    private static func ratioAndEqualizeChecks(_ reporter: Reporter) {
        let a = id(1)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: id(2), splitID: id(101))
        try! layout.setRatio(id(101), ratio: 0.9)
        reporter.check("ratio accepts a valid value", approx(layout.splitNode(id(101))!.ratio, 0.9))
        try! layout.setRatio(id(101), ratio: 100)
        reporter.check("ratio clamps high", layout.splitNode(id(101))!.ratio == WorkspaceLimits.maxRatio)
        try! layout.setRatio(id(101), ratio: -100)
        reporter.check("ratio clamps low", layout.splitNode(id(101))!.ratio == WorkspaceLimits.minRatio)
        expectThrows("ratio rejects non-finite values", .invalidRatio, reporter) {
            try layout.setRatio(id(101), ratio: .nan)
        }
        expectThrows("ratio rejects an unknown split", .unknownSplit, reporter) {
            try layout.setRatio(id(999), ratio: 0.5)
        }

        var equal = SplitLayout(pane: a)
        let b = try! equal.split(a, direction: .right, newPane: id(2), splitID: id(201))
        _ = try! equal.split(b, direction: .right, newPane: id(3), splitID: id(202))
        guard case .split(let root) = equal.root, case .split(let inner) = root.second else {
            reporter.check("equalize fixture has its expected topology", false)
            return
        }
        try! equal.setRatio(inner.id, ratio: 0.9)
        try! equal.setRatio(root.id, ratio: 0.2)
        equal.equalize()
        reporter.check("equalize balances the inner split", approx(equal.splitNode(inner.id)!.ratio, 0.5))
        reporter.check("equalize balances the root by track count", approx(equal.splitNode(root.id)!.ratio, 1.0 / 3.0))
        reporter.check("equalize preserves the topology", {
            guard case .split(let after) = equal.root, case .split = after.second else { return false }
            return after.first.id == a && after.second.id == inner.id
        }())
        let snapshot = equal
        equal.equalize()
        reporter.check("equalize is idempotent", equal == snapshot)
    }

    @MainActor
    private static func neighborChecks(_ reporter: Reporter) {
        do {
            let fixture = try fourPaneFixture()
            var layout = fixture.layout
            try layout.setRatio(fixture.left, ratio: 0.25)
            try layout.setRatio(fixture.right, ratio: 0.625)

            // b shares equal edge lengths with c and d; d's center is nearer.
            reporter.check(
                "focus right prefers the nearer center on equal edges",
                layout.neighbor(of: fixture.b, direction: .right) == fixture.d
            )
            reporter.check(
                "focus left prefers the larger shared edge",
                layout.neighbor(of: fixture.c, direction: .left) == fixture.b
            )
            reporter.check(
                "focus right from a narrow pane picks the overlapping pane",
                layout.neighbor(of: fixture.a, direction: .right) == fixture.c
            )
            reporter.check(
                "focus up uses shared edges only",
                layout.neighbor(of: fixture.b, direction: .up) == fixture.a
            )
            reporter.check(
                "focus down follows the sibling edge",
                layout.neighbor(of: fixture.c, direction: .down) == fixture.d
            )
            reporter.check(
                "no neighbor past the right edge",
                layout.neighbor(of: fixture.d, direction: .right) == nil
            )
            reporter.check(
                "a split ID is not a pane",
                layout.neighbor(of: fixture.right, direction: .left) == nil
            )

            // Corner contact excludes b when c and a share the same lower edge.
            try layout.setRatio(fixture.right, ratio: 0.25)
            reporter.check(
                "uneven grid excludes a corner-only candidate",
                layout.neighbor(of: fixture.c, direction: .left) == fixture.a
            )
            reporter.check(
                "uneven grid keeps the tall overlapping neighbor",
                layout.neighbor(of: fixture.d, direction: .left) == fixture.b
            )

            layout.setZoom(true)
            reporter.check("zoom shows only the focused pane", layout.visiblePaneIDs == [layout.focus])
            let stayed = layout.focus(direction: .right)
            reporter.check("focus direction with no neighbor keeps zoom", !stayed && layout.zoomed)
            let moved = layout.focus(direction: .left)
            reporter.check("focus direction out of zoom moves and unzooms", moved && !layout.zoomed)
            reporter.check("focus direction picks the shared-edge neighbor", layout.focus == fixture.b)
        } catch {
            reporter.check("uneven-grid fixture builds", false, "\(error)")
        }
    }

    @MainActor
    private static func geometryChecks(_ reporter: Reporter) {
        do {
            let fixture = try threePaneFixture()
            var layout = fixture.layout
            let viewport = WorkspaceViewport(width: 9, height: 7)
            let placements = WorkspaceGeometry.panes(of: layout, in: viewport)
            let expected = [
                WorkspacePanePlacement(pane: fixture.a, rect: WorkspaceRect(x: 0, y: 0, width: 4, height: 7)),
                WorkspacePanePlacement(pane: fixture.b, rect: WorkspaceRect(x: 4, y: 0, width: 5, height: 3)),
                WorkspacePanePlacement(pane: fixture.c, rect: WorkspaceRect(x: 4, y: 3, width: 5, height: 4)),
            ]
            reporter.check("geometry matches the P4.2 odd viewport fixture", placements == expected)
            let dividers = WorkspaceGeometry.dividers(of: layout, in: viewport)
            reporter.check("one divider per split", dividers.count == 2)
            reporter.check("dividers lie inside the viewport", dividers.allSatisfy {
                $0.frame.x >= 0 && $0.frame.y >= 0
                    && $0.frame.maxX <= 9 && $0.frame.maxY <= 7
            })

            let zero = WorkspaceGeometry.panes(of: layout, in: WorkspaceViewport(width: 0, height: 0))
            reporter.check("zero viewport still returns every pane", zero.count == 3)
            reporter.check("zero viewport has zero rectangles", zero.allSatisfy {
                $0.rect.x == 0 && $0.rect.y == 0 && $0.rect.width == 0 && $0.rect.height == 0
            })

            let maximum = WorkspaceViewport(width: Int(UInt32.max), height: Int(UInt32.max))
            let maxPanes = WorkspaceGeometry.panes(of: layout, in: maximum)
            reporter.check("maximum viewport reaches the far edge exactly", {
                guard let last = maxPanes.last else { return false }
                return last.rect.maxX == Int(UInt32.max) && last.rect.maxY == Int(UInt32.max)
            }())

            layout.setZoom(true)
            let zoomed = WorkspaceGeometry.panes(of: layout, in: viewport)
            reporter.check("zoomed geometry fills the viewport with focus", zoomed == [
                WorkspacePanePlacement(
                    pane: fixture.c,
                    rect: WorkspaceRect(x: 0, y: 0, width: 9, height: 7)
                )
            ])
            reporter.check("zoomed geometry has no dividers", WorkspaceGeometry.dividers(of: layout, in: viewport).isEmpty)

            try layout.close(fixture.c)
            let expanded = WorkspaceGeometry.panes(of: layout, in: viewport)
            reporter.check("closing c expands b to the full height", expanded.last == WorkspacePanePlacement(
                pane: fixture.b,
                rect: WorkspaceRect(x: 4, y: 0, width: 5, height: 7)
            ))
        } catch {
            reporter.check("geometry fixture builds", false, "\(error)")
        }
    }

    // MARK: - Coalescing and view

    @MainActor
    private static func coalescerChecks(_ reporter: Reporter) {
        let pane = id(1)
        var sent: [WorkspacePaneSize] = []
        let coalescer = PaneResizeCoalescer(interval: 0.016) { sent.append($0) }
        let rect = WorkspaceRect(x: 0, y: 0, width: 80, height: 160)
        let first = WorkspacePaneSize(pane: pane, rect: rect, metrics: .standard)
        let second = WorkspacePaneSize(
            pane: pane,
            rect: WorkspaceRect(x: 0, y: 0, width: 88, height: 160),
            metrics: .standard
        )
        let third = WorkspacePaneSize(
            pane: pane,
            rect: WorkspaceRect(x: 0, y: 0, width: 96, height: 160),
            metrics: .standard
        )

        coalescer.request(first)
        reporter.check("coalescer sends the first size immediately", coalescer.drain(at: 0) == 1)
        coalescer.request(second)
        reporter.check("coalescer holds a size inside the interval", coalescer.drain(at: 0.001) == 0)
        coalescer.request(third)
        reporter.check("coalescer sends the newest size at the tick", coalescer.drain(at: 0.016) == 1)
        reporter.check("coalescer sent the latest value", sent.last == third)
        coalescer.request(third)
        reporter.check("coalescer deduplicates an unchanged size", coalescer.drain(at: 0.032) == 0)
        reporter.check("coalescer does not queue an unchanged size", !coalescer.hasPending)

        let other = WorkspacePaneSize(pane: id(2), rect: rect, metrics: .standard)
        coalescer.request(other)
        coalescer.forget(id(2))
        reporter.check("forget drops a pending pane", coalescer.drain(at: 0.048, force: true) == 0)

        coalescer.request(second)
        reporter.check("force sends the final size regardless of interval", coalescer.drain(at: 0.05, force: true) == 1)
        reporter.check("force sent the final value", sent.last == second)
    }

    @MainActor
    private static func viewChecks(_ reporter: Reporter) {
        let a = id(1)
        let b = id(2)
        var layout = SplitLayout(pane: a)
        let view = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600),
            splitLayout: layout
        )
        view.isAutomaticResizeDraining = false
        var actions: [WorkspaceAction] = []
        var removed: [WorkspaceID] = []
        view.onAction = { actions.append($0) }
        view.onPaneRemoved = { removed.append($0) }
        view.flushResizes()

        let bSplit = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        _ = bSplit
        try! view.splitPane(a, direction: .right, newPane: b, splitID: id(101))
        reporter.check("split reports its action", actions.contains {
            if case .split(let pane, let direction, let newPane, let split, _) = $0 {
                return pane == a && direction == .right && newPane == b && split == id(101)
            }
            return false
        })

        reporter.check("focus left moves to the left pane", view.focus(direction: .left) && view.focusedPaneID == a)
        reporter.check("focus at the edge reports no move", !view.focus(direction: .left))
        view.setZoom(true)
        reporter.check("zoom shows one pane", view.panePlacements().count == 1)
        view.setZoom(false)
        view.equalize()
        reporter.check("equalize is a no-op on two even panes", {
            guard case .split(let split) = view.splitLayout.root else { return false }
            return split.ratio == 0.5
        }())

        let content = NSView(frame: .zero)
        view.setContentView(content, for: a)
        reporter.check("content view is installed", view.paneContentView(a) === content && content.superview === view)
        view.setContentView(nil, for: a)
        reporter.check("content view is removed", view.paneContentView(a) == nil && content.superview == nil)

        view.previewDividerRatio(id(101), ratio: 0.8)
        reporter.check("divider preview updates the local mirror", {
            guard case .split(let split) = view.splitLayout.root else { return false }
            return approx(split.ratio, 0.8)
        }())
        view.previewDividerRatio(id(101), ratio: 20)
        reporter.check("divider preview clamps to the accepted range", {
            guard case .split(let split) = view.splitLayout.root else { return false }
            return split.ratio == WorkspaceLimits.maxRatio
        }())
        view.endDividerDrag()
        reporter.check("divider drag reports the final ratio once", actions.filter {
            if case .setRatio(let split, let ratio) = $0 {
                return split == id(101) && ratio == WorkspaceLimits.maxRatio
            }
            return false
        }.count == 1)

        actions.removeAll()
        view.previewDividerRatio(id(101), ratio: 0.6)
        try! view.closePane(b)
        reporter.check("close reports its action", actions.contains(.close(pane: b)))
        actions.removeAll()
        view.endDividerDrag()
        reporter.check("a pending ratio is dropped when its split disappears", !actions.contains {
            if case .setRatio = $0 { return true }
            return false
        })
        reporter.check("closing the second pane reports removal", removed == [b])
    }

    @MainActor
    private static func viewGeometryChecks(_ reporter: Reporter) {
        let a = id(1)
        let b = id(2)
        let c = id(3)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        _ = try! layout.split(b, direction: .down, newPane: c, splitID: id(102))
        try! layout.setRatio(id(101), ratio: 0.3)
        try! layout.setRatio(id(102), ratio: 0.6)
        try! layout.focus(a)

        let view = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 1_000, height: 600),
            splitLayout: layout
        )
        view.isAutomaticResizeDraining = false
        let placements = view.panePlacements()
        reporter.check("view geometry keeps every pane", placements.count == 3)
        guard let left = placements.first(where: { $0.pane == a }),
              let upper = placements.first(where: { $0.pane == b }),
              let lower = placements.first(where: { $0.pane == c })
        else {
            reporter.check("view geometry finds each pane", false)
            return
        }
        reporter.check(
            "view geometry honors an uneven horizontal ratio",
            left.rect.width == 300 && upper.rect.width == 700 && lower.rect.width == 700
        )
        reporter.check(
            "view geometry honors an uneven vertical ratio",
            upper.rect.height == 360 && lower.rect.height == 240
        )
        reporter.check(
            "view geometry tiles without overlap",
            !overlaps(left.rect, upper.rect)
                && !overlaps(left.rect, lower.rect)
                && !overlaps(upper.rect, lower.rect)
        )
        reporter.check(
            "view geometry fills the viewport",
            upper.rect.maxX == 1_000 && lower.rect.maxY == 600
        )

        for placement in placements {
            let content = NSView(frame: .zero)
            view.setContentView(content, for: placement.pane)
            reporter.check(
                "content view matches its pane rectangle",
                content.frame == NSRect(
                    x: CGFloat(placement.rect.x),
                    y: CGFloat(placement.rect.y),
                    width: CGFloat(placement.rect.width),
                    height: CGFloat(placement.rect.height)
                )
            )
        }

        let twoPane = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 1_000, height: 600),
            splitLayout: SplitLayout(pane: a)
        )
        twoPane.isAutomaticResizeDraining = false
        _ = try! twoPane.splitPane(a, direction: .right, newPane: b, splitID: id(201))
        twoPane.minimumPaneWidth = 200
        twoPane.minimumPaneHeight = 120
        twoPane.previewDividerRatio(id(201), ratio: 0.01)
        reporter.check(
            "width clamp keeps a left-side minimum",
            twoPane.splitLayout.splitNode(id(201))?.ratio == 0.2
        )
        twoPane.previewDividerRatio(id(201), ratio: 0.99)
        reporter.check(
            "width clamp keeps a right-side minimum",
            twoPane.splitLayout.splitNode(id(201))?.ratio == 0.8
        )

        let vertical = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 1_000, height: 600),
            splitLayout: SplitLayout(pane: a)
        )
        vertical.isAutomaticResizeDraining = false
        _ = try! vertical.splitPane(a, direction: .down, newPane: b, splitID: id(203))
        vertical.minimumPaneWidth = 200
        vertical.minimumPaneHeight = 120
        vertical.previewDividerRatio(id(203), ratio: 0.01)
        reporter.check(
            "height clamp keeps a top-side minimum",
            approx(vertical.splitLayout.splitNode(id(203))?.ratio ?? 0, 0.2)
        )
        vertical.previewDividerRatio(id(203), ratio: 0.99)
        reporter.check(
            "height clamp keeps a bottom-side minimum",
            approx(vertical.splitLayout.splitNode(id(203))?.ratio ?? 0, 0.8)
        )

        let cramped = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 300, height: 600),
            splitLayout: SplitLayout(pane: a)
        )
        cramped.isAutomaticResizeDraining = false
        _ = try! cramped.splitPane(a, direction: .right, newPane: b, splitID: id(202))
        cramped.minimumPaneWidth = 200
        cramped.minimumPaneHeight = 120
        cramped.previewDividerRatio(id(202), ratio: 0.01)
        reporter.check(
            "a view too small for two minimums falls back to the model range",
            cramped.splitLayout.splitNode(id(202))?.ratio == WorkspaceLimits.minRatio
        )
    }

    /// The model owns one ratio per split. Moving or equalizing one split must
    /// leave its parent and its sibling's nested split untouched.
    @MainActor
    private static func splitDividerChecks(_ reporter: Reporter) {
        do {
            let fixture = try fourPaneFixture()
            var layout = fixture.layout
            try layout.setRatio(fixture.left, ratio: 0.8)
            reporter.check(
                "a nested split keeps its own ratio",
                approx(layout.splitNode(fixture.left)?.ratio ?? 0, 0.8)
            )
            reporter.check(
                "a nested split leaves its sibling's ratio alone",
                layout.splitNode(fixture.right)?.ratio == 0.5
            )
            reporter.check(
                "a nested split leaves the parent ratio alone",
                layout.splitNode(id(101))?.ratio == 0.5
            )
            try layout.setRatio(fixture.right, ratio: 0.25)
            reporter.check(
                "the other nested split still keeps its ratio",
                approx(layout.splitNode(fixture.left)?.ratio ?? 0, 0.8)
            )
            reporter.check(
                "a nested split change leaves the parent ratio alone",
                layout.splitNode(id(101))?.ratio == 0.5
            )

            var parent = fixture.layout
            try parent.setRatio(id(101), ratio: 0.3)
            reporter.check(
                "a parent ratio change leaves both nested splits alone",
                parent.splitNode(fixture.left)?.ratio == 0.5
                    && parent.splitNode(fixture.right)?.ratio == 0.5
            )

            // Geometry clamps the drawn and reported placements without
            // rewriting the model ratios.
            var squeezed = fixture.layout
            try squeezed.setRatio(id(101), ratio: WorkspaceLimits.minRatio)
            try squeezed.setRatio(fixture.left, ratio: WorkspaceLimits.minRatio)
            let minimum = WorkspacePaneMinimum(width: 280, height: 160)
            let viewport = WorkspaceViewport(width: 1_000, height: 600)
            let placements = WorkspaceGeometry.panes(
                of: squeezed,
                in: viewport,
                minimum: minimum
            )
            reporter.check(
                "clamped geometry keeps every pane width",
                placements.allSatisfy { $0.rect.width >= 280 },
                placements.map { "\($0.rect.width)" }.joined(separator: ",")
            )
            reporter.check(
                "clamped geometry keeps every pane height",
                placements.allSatisfy { $0.rect.height >= 160 },
                placements.map { "\($0.rect.height)" }.joined(separator: ",")
            )
            let ratios = WorkspaceGeometry.clampedRatios(
                of: squeezed,
                in: viewport,
                minimum: minimum
            )
            reporter.check(
                "the clamped ratio is not written back to the model",
                squeezed.splitNode(id(101))?.ratio == WorkspaceLimits.minRatio
                    && squeezed.splitNode(fixture.left)?.ratio == WorkspaceLimits.minRatio
            )
            reporter.check(
                "each split clamps against its own axis",
                approx(ratios[fixture.left] ?? 0, 161.0 / 600.0, 0.001)
                    && approx(ratios[fixture.right] ?? 0, 0.5, 0.001)
                    && approx(ratios[id(101)] ?? 0, 281.0 / 1_000.0, 0.001)
            )
            let clampedDividers = WorkspaceGeometry.dividers(
                of: squeezed,
                in: viewport,
                minimum: minimum
            )
            reporter.check(
                "clamped dividers are still one per split",
                clampedDividers.count == 3
            )
        } catch {
            reporter.check("2x2 fixture builds", false, "\(error)")
        }

        // The real split views: dragging one column's row divider leaves the
        // other column's row divider and the parent divider where they were.
        let a = id(1)
        let right = id(2)
        let leftLower = id(3)
        let rightLower = id(4)
        var layout = SplitLayout(pane: a)
        let c = try! layout.split(a, direction: .right, newPane: right, splitID: id(101))
        _ = try! layout.split(a, direction: .down, newPane: leftLower, splitID: id(102))
        _ = try! layout.split(c, direction: .down, newPane: rightLower, splitID: id(103))
        try! layout.focus(a)

        let size = NSSize(width: 1_200, height: 800)
        let view = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: size),
            splitLayout: layout
        )
        view.isAutomaticResizeDraining = false
        view.cardStyle = .standard
        view.minimumPaneWidth = 280
        view.minimumPaneHeight = 160
        view.headerProvider = { _ in WorkspacePaneHeader(title: "pane") }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        defer { window.close() }

        guard let leftPos = view.dividerPositionForCheck(id(102)),
              let rightPos = view.dividerPositionForCheck(id(103)),
              let rootPos = view.dividerPositionForCheck(id(101)),
              let leftExtent = view.splitExtentForCheck(id(102)),
              let rightExtent = view.splitExtentForCheck(id(103)) else {
            reporter.check("2x2 split views exist", false)
            return
        }
        view.simulateDividerDragForCheck(id(102), to: leftExtent * 0.75)
        view.layoutSubtreeIfNeeded()
        let leftAfter = view.dividerPositionForCheck(id(102)) ?? -1
        let rightAfter = view.dividerPositionForCheck(id(103)) ?? -1
        let rootAfter = view.dividerPositionForCheck(id(101)) ?? -1
        reporter.check(
            "dragging the left row divider moves it",
            leftAfter > leftPos + 10,
            "left \(leftPos) -> \(leftAfter)"
        )
        reporter.check(
            "dragging the left row divider leaves the right row divider alone",
            abs(rightAfter - rightPos) <= 1,
            "right \(rightPos) -> \(rightAfter) of \(rightExtent)"
        )
        reporter.check(
            "dragging a nested divider leaves the parent divider alone",
            abs(rootAfter - rootPos) <= 1,
            "root \(rootPos) -> \(rootAfter)"
        )
        reporter.check(
            "dragging a nested divider keeps the sibling nested ratio",
            view.splitLayout.splitNode(id(103))?.ratio == 0.5
        )
        reporter.check(
            "dragging a nested divider keeps the parent ratio",
            view.splitLayout.splitNode(id(101))?.ratio == 0.5
        )

        // A nested ratio survives a parent resize. Only its pixel position
        // scales with the parent; the value stays.
        view.simulateDividerDragForCheck(id(103), to: rightExtent * 0.7)
        let nestedBefore = view.splitLayout.splitNode(id(103))?.ratio ?? 0
        let rightExtentBefore = view.splitExtentForCheck(id(103)) ?? 0
        let rightPositionBefore = view.dividerPositionForCheck(id(103)) ?? 0
        view.setFrameSize(NSSize(width: 1_500, height: 900))
        view.layoutSubtreeIfNeeded()
        let nestedAfter = view.splitLayout.splitNode(id(103))?.ratio ?? 0
        let rightExtentAfter = view.splitExtentForCheck(id(103)) ?? 0
        let rightPositionAfter = view.dividerPositionForCheck(id(103)) ?? 0
        reporter.check(
            "a parent resize keeps the nested model ratio",
            approx(nestedAfter, nestedBefore),
            "\(nestedBefore) -> \(nestedAfter)"
        )
        reporter.check(
            "a parent resize scales the nested divider by its own ratio",
            approx(
                Double(rightPositionAfter / max(rightExtentAfter, 1)),
                nestedBefore,
                0.01
            ),
            "before \(rightPositionBefore)/\(rightExtentBefore) after \(rightPositionAfter)/\(rightExtentAfter)"
        )
        reporter.check(
            "the resized divider stays within the height minimum",
            rightPositionAfter >= 160 - 1
        )

        // Both axes clamp a real drag, not just the model helper.
        view.setFrameSize(size)
        view.layoutSubtreeIfNeeded()
        let fullHeight = view.splitExtentForCheck(id(103)) ?? 0
        view.simulateDividerDragForCheck(id(103), to: 0)
        view.layoutSubtreeIfNeeded()
        let topRatio = view.splitLayout.splitNode(id(103))?.ratio ?? 0
        reporter.check(
            "a real drag clamps at the height minimum",
            approx(topRatio, 160.0 / Double(fullHeight), 0.01),
            "\(topRatio) for \(fullHeight)"
        )
        let fullWidth = view.splitExtentForCheck(id(101)) ?? 0
        view.simulateDividerDragForCheck(id(101), to: 0)
        view.layoutSubtreeIfNeeded()
        let columnRatio = view.splitLayout.splitNode(id(101))?.ratio ?? 0
        reporter.check(
            "a real drag clamps at the width minimum",
            approx(columnRatio, 280.0 / Double(fullWidth), 0.01),
            "\(columnRatio) for \(fullWidth)"
        )

        // The sizes sent to the daemon come from the same clamped geometry.
        let recorder = ResizeRecorder()
        view.resizeSink = { recorder.record($0) }
        let clamped = view.panePlacements()
        reporter.check(
            "clamped placements keep the width minimum",
            clamped.allSatisfy { $0.rect.width >= 280 || $0.rect.width == 0 },
            clamped.map { "\($0.rect.width)" }.joined(separator: ",")
        )
        reporter.check(
            "clamped placements keep the height minimum",
            clamped.allSatisfy { $0.rect.height >= 160 || $0.rect.height == 0 },
            clamped.map { "\($0.rect.height)" }.joined(separator: ",")
        )
        view.flushResizes()
        reporter.check(
            "the clamped geometry reaches the size sink",
            recorder.counts.count == 4,
            "\(recorder.counts.count) panes"
        )

        // A window too small for two minimums still drags.
        let tiny = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 300, height: 200),
            splitLayout: SplitLayout(pane: a)
        )
        tiny.isAutomaticResizeDraining = false
        _ = try! tiny.splitPane(a, direction: .right, newPane: id(90), splitID: id(901))
        tiny.minimumPaneWidth = 280
        tiny.minimumPaneHeight = 160
        tiny.previewDividerRatio(id(901), ratio: 0.2)
        reporter.check(
            "a small window keeps the model ratio range",
            tiny.splitLayout.splitNode(id(901))?.ratio == 0.2
        )
    }

    @MainActor
    private static func windowChromeChecks(_ reporter: Reporter) {
        reporter.check(
            "title-bar double-click defaults to zoom",
            TitleBarDoubleClickAction(preference: nil) == .zoom
                && TitleBarDoubleClickAction(preference: "Maximize") == .zoom
                && TitleBarDoubleClickAction(preference: "Something") == .zoom
        )
        reporter.check(
            "title-bar double-click follows Minimize and None",
            TitleBarDoubleClickAction(preference: "Minimize") == .minimize
                && TitleBarDoubleClickAction(preference: "None") == .none
        )

        let a = id(1)
        let b = id(2)
        let c = id(3)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        _ = try! layout.split(b, direction: .down, newPane: c, splitID: id(102))
        let view = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 1_000, height: 600),
            splitLayout: layout
        )
        view.isAutomaticResizeDraining = false
        view.cardStyle = .standard
        view.headerProvider = { _ in WorkspacePaneHeader(title: "zsh", subtitle: "~") }
        // AppKit's unified toolbar puts the close button 19 pt from the window
        // edge; with the 6 pt pane inset that is a 13 pt inset in the card.
        let buttons = NSRect(x: 19, y: 19, width: 60, height: 14)
        view.windowButtonsFrame = buttons
        view.layoutSubtreeIfNeeded()

        guard let left = view.paneCard(a), let right = view.paneCard(b), let lower = view.paneCard(c) else {
            reporter.check("title-bar fixture built", false)
            return
        }
        let style = WorkspacePaneCardStyle.standard
        let clearance = WorkspaceChrome.current.windowButtonGap
        let expectedHeader = (buttons.midY - style.topInset) * 2
        let leftFrame = left.convert(left.bounds, to: view)
        let rightFrame = right.convert(right.bounds, to: view)
        let leftTitle = left.convert(left.headerTitleFrame, to: view)
        let rightTitle = right.convert(right.headerTitleFrame, to: view)
        let lowerTitle = lower.convert(lower.headerTitleFrame, to: view)
        let leftMark = left.convert(left.headerMarkFrame, to: view)
        let rightMark = right.convert(right.headerMarkFrame, to: view)
        let lowerMark = lower.convert(lower.headerMarkFrame, to: view)

        reporter.check(
            "the top row keeps the window gap",
            approx(Double(leftFrame.minY), Double(style.topInset), 0.01)
                && approx(Double(rightFrame.minY), Double(style.topInset), 0.01)
                && approx(Double(leftFrame.minX), Double(style.outerInset), 0.01)
        )
        reporter.check(
            "the first card's band contains the window buttons",
            leftFrame.contains(buttons)
        )
        reporter.check(
            "every card shares one header height",
            approx(Double(left.headerFrame.height), Double(expectedHeader), 0.01)
                && approx(Double(right.headerFrame.height), Double(expectedHeader), 0.01)
                && approx(Double(lower.headerFrame.height), Double(expectedHeader), 0.01),
            "heights \(left.headerFrame.height), \(right.headerFrame.height), \(lower.headerFrame.height)"
        )
        reporter.check(
            "every header row shares the window buttons' centre",
            approx(Double(leftTitle.midY), Double(buttons.midY), 0.5)
                && approx(Double(rightTitle.midY), Double(buttons.midY), 0.5)
                && approx(
                    Double(lowerTitle.midY - lowerFrame(lower, view).minY),
                    Double(expectedHeader / 2),
                    0.5
                )
        )
        let leftLeading = leftMark.isEmpty ? leftTitle : leftMark
        let rightLeading = rightMark.isEmpty ? rightTitle : rightMark
        let lowerLeading = lowerMark.isEmpty ? lowerTitle : lowerMark
        reporter.check(
            "the first card starts its content after the window buttons",
            approx(Double(leftLeading.minX), Double(buttons.maxX + clearance), 0.5),
            "leading \(leftLeading) buttons \(buttons)"
        )
        reporter.check(
            "every other leading slot or title aligns with the terminal grid",
            approx(Double(rightLeading.minX - rightFrame.minX), Double(style.padding), 0.5)
                && approx(Double(rightLeading.minX - rightFrame.minX), Double(right.bodyRect.minX), 0.5)
                && approx(Double(lowerLeading.minX - lowerFrame(lower, view).minX), Double(style.padding), 0.5)
                && approx(Double(lowerLeading.minX - lowerFrame(lower, view).minX), Double(lower.bodyRect.minX), 0.5)
        )
        reporter.check(
            "only the top row acts as the title bar",
            left.isTitleBarRow && right.isTitleBarRow && !lower.isTitleBarRow
        )

        // A frame lower in the title bar moves the measured header centre but
        // never the window gap around the cards.
        let lowerButtons = NSRect(x: 19, y: 25, width: 60, height: 14)
        view.windowButtonsFrame = lowerButtons
        view.layoutSubtreeIfNeeded()
        let lowerTopLeft = left.convert(left.bounds, to: view)
        let lowerTopRight = right.convert(right.bounds, to: view)
        let loweredHeader = (lowerButtons.midY - style.topInset) * 2
        reporter.check(
            "a lower button frame keeps the gap and moves the header row",
            approx(Double(lowerTopLeft.minY), Double(style.topInset), 0.5)
                && approx(Double(lowerTopRight.minY), Double(style.topInset), 0.5)
                && approx(Double(lowerTopLeft.minX), Double(style.outerInset), 0.5)
                && approx(Double(left.headerFrame.height), Double(loweredHeader), 0.5)
        )

        view.windowButtonsFrame = nil
        view.layoutSubtreeIfNeeded()
        reporter.check(
            "without a measurement the gap stays and the last centre stays",
            approx(Double(left.convert(left.bounds, to: view).minY), Double(style.topInset), 0.5)
                && approx(Double(left.headerFrame.height), Double(loweredHeader), 0.5)
        )
    }

    @MainActor
    private static func lowerFrame(_ card: WorkspacePaneCardView, _ view: SplitWorkspaceView) -> NSRect {
        card.convert(card.bounds, to: view)
    }

    @MainActor
    private static func allSubviews(of root: NSView) -> [NSView] {
        var views: [NSView] = []
        var pending = root.subviews
        while let view = pending.popLast() {
            views.append(view)
            pending.append(contentsOf: view.subviews)
        }
        return views
    }

    @MainActor
    private static func paneHeaderChecks(_ reporter: Reporter) {
        let saved = WorkspaceChrome.current
        defer { WorkspaceChrome.current = saved }
        WorkspaceChrome.current = .fallback

        let header = WorkspacePaneHeader(
            title: "zsh",
            subtitle: "~/src/daVinci",
            fullPath: "/Users/example/src/daVinci",
            shortcuts: [.splitRight: "⌘D", .splitDown: "⇧⌘D", .close: "⌥⌘W"]
        )
        let a = id(1)
        let b = id(2)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        try! layout.focus(a)
        let size = NSSize(width: 800, height: 400)
        let view = SplitWorkspaceView(frame: NSRect(origin: .zero, size: size), splitLayout: layout)
        view.isAutomaticResizeDraining = false
        view.cardStyle = .standard
        view.paneBackgroundColor = .textBackgroundColor
        for pane in [a, b] {
            view.setContentView(NSView(), for: pane)
        }
        view.headerProvider = { _ in header }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        defer { window.close() }

        guard let focused = view.paneCard(a), let unfocused = view.paneCard(b) else {
            reporter.check("pane header: cards exist", false)
            return
        }
        focused.layoutSubtreeIfNeeded()
        unfocused.layoutSubtreeIfNeeded()

        reporter.check(
            "pane header: no program image icon",
            allSubviews(of: focused)
                .compactMap { $0 as? NSImageView }
                .allSatisfy { $0.isHidden }
        )

        let buttons = focused.headerControlButtons
        reporter.check(
            "pane header: four controls",
            buttons.count == 4 && buttons.allSatisfy { $0.frame.width > 0 && $0.frame.height > 0 },
            "\(buttons.count)"
        )
        let identifiers = buttons.compactMap { $0.accessibilityIdentifier() }
        reporter.check(
            "pane header: control identifiers",
            identifiers == [
                "pane.header.splitRight", "pane.header.splitDown",
                "pane.header.zoom", "pane.header.close",
            ],
            identifiers.joined(separator: ", ")
        )
        let labels = buttons.compactMap { $0.accessibilityLabel() }
        reporter.check(
            "pane header: control labels",
            labels == ["Split Right", "Split Down", "Zoom Pane", "Close"],
            labels.joined(separator: ", ")
        )
        reporter.check(
            "pane header: tooltips show the bound shortcuts",
            buttons[0].toolTip == "Split Right (⌘D)"
                && buttons[1].toolTip == "Split Down (⇧⌘D)"
                && buttons[2].toolTip == "Zoom Pane"
                && buttons[3].toolTip == "Close (⌥⌘W)"
        )
        reporter.check(
            "pane header: controls rest in the secondary text colour",
            buttons.allSatisfy { $0.contentTintColor == .secondaryLabelColor }
        )
        focused.setHeaderHoveredForCheck(true)
        reporter.check(
            "pane header: hover lifts the controls to the primary text colour",
            buttons.allSatisfy { $0.contentTintColor == .labelColor }
        )
        reporter.check(
            "pane header: a hovered control sits on the paper blend",
            buttons.allSatisfy {
                sameColor(
                    layerFill($0),
                    expectedControlFill(
                        focused,
                        button: $0,
                        fraction: WorkspaceChrome.current.headerControlHover
                    )
                )
            }
        )
        focused.setHeaderHoveredForCheck(false)
        reporter.check(
            "pane header: leaving hover restores the resting tint",
            buttons.allSatisfy { $0.contentTintColor == .secondaryLabelColor }
        )
        reporter.check(
            "pane header: a resting control has no fill",
            buttons.allSatisfy { sameColor(layerFill($0), .clear) }
        )
        focused.setHeaderPressedForCheck(true)
        reporter.check(
            "pane header: a pressed control sits on the stronger blend",
            sameColor(
                layerFill(buttons[0]),
                expectedControlFill(
                    focused,
                    button: buttons[0],
                    fraction: WorkspaceChrome.current.headerControlPressed
                )
            )
        )
        reporter.check(
            "pane header: every control fill is a circle",
            buttons.allSatisfy {
                abs(($0.layer?.cornerRadius ?? 0) - $0.bounds.height / 2) < 0.01
            }
        )
        focused.setHeaderPressedForCheck(false)

        let controlSize = WorkspaceChrome.current.controlSize
        reporter.check(
            "pane header: every control is the 22 pt box",
            controlSize == 22
                && buttons.allSatisfy {
                    abs($0.frame.width - controlSize) < 0.01
                        && abs($0.frame.height - controlSize) < 0.01
                },
            "size \(controlSize), frames \(buttons.map(\.frame))"
        )
        reporter.check(
            "pane header: controls use the 11 pt symbol",
            WorkspaceChrome.current.symbolPointSize == 11
                && focused.headerControlSymbolSizes.allSatisfy {
                    $0 == WorkspaceChrome.current.symbolPointSize
                },
            "\(focused.headerControlSymbolSizes)"
        )

        let frames = focused.headerControlFrames.sorted { $0.minX < $1.minX }
        let gap = WorkspaceChrome.current.headerControls
        var separated = frames.count == 4
        for (index, frame) in frames.enumerated() {
            if frame.width <= 0 || frame.height <= 0 { separated = false }
            guard index > 0 else { continue }
            if frames[index - 1].intersects(frame) { separated = false }
            if frame.minX - frames[index - 1].maxX < gap - 0.01 { separated = false }
        }
        reporter.check(
            "pane header: control frames never overlap and keep the token gap",
            separated
        )

        let menu = focused.headerContextMenu
        reporter.check(
            "pane header: the header menu holds Zoom Pane and New Window",
            menu.items.count == 2
                && menu.items[0].title == "Zoom Pane"
                && menu.items[1].title == "New Window"
        )
        reporter.check("pane header: the header menu starts with Zoom Pane unchecked", menu.items[0].state == .off)
        focused.apply(header: header, zoomed: true)
        reporter.check("pane header: the header menu checks Zoom Pane while zoomed", menu.items[0].state == .on)
        reporter.check(
            "pane header: a zoomed pane shows the restore symbol and label",
            buttons[2].accessibilityLabel() == "Restore Pane"
                && buttons[2].toolTip == "Restore Pane"
        )
        focused.apply(header: header, zoomed: false)
        reporter.check("pane header: the header menu clears Zoom Pane when restored", menu.items[0].state == .off)

        let title = allSubviews(of: focused)
            .first { $0.accessibilityIdentifier() == "pane.header.title" } as? NSTextField
        let path = allSubviews(of: focused)
            .first { $0.accessibilityIdentifier() == "pane.header.path" } as? NSTextField
        reporter.check(
            "pane header: title and path use their text styles",
            title?.font == WorkspaceChrome.current.headerFont
                && path?.font == WorkspaceChrome.current.subtitleFont
        )
        reporter.check(
            "pane header: title truncates at the tail and path in the middle",
            title?.lineBreakMode == .byTruncatingTail
                && path?.lineBreakMode == .byTruncatingMiddle
        )
        reporter.check(
            "pane header: the focused title is primary and an unfocused one secondary",
            title?.textColor == .labelColor
                && allSubviews(of: unfocused)
                    .first { $0.accessibilityIdentifier() == "pane.header.title" }
                    .flatMap { ($0 as? NSTextField)?.textColor } == .secondaryLabelColor
                && path?.textColor == .secondaryLabelColor
        )
        reporter.check(
            "pane header: path tooltip is the full path",
            focused.headerPathToolTip == "/Users/example/src/daVinci",
            focused.headerPathToolTip ?? "nil"
        )
        reporter.check(
            "pane header: an unfocused pane hides its controls",
            !unfocused.areControlsVisible
        )
        unfocused.setHeaderHoveredForCheck(true)
        reporter.check(
            "pane header: hover shows an unfocused pane's controls",
            unfocused.areControlsVisible
        )

        reporter.check(
            "pane header: an unbundled program gets no invented mark",
            focused.headerMarkFrame == .zero
                && allSubviews(of: focused)
                    .compactMap { $0 as? NSImageView }
                    .allSatisfy { $0.isHidden },
            "mark \(focused.headerMarkFrame)"
        )
        reporter.check(
            "pane header: with no leading slot the title starts at the grid",
            approx(Double(focused.headerTitleFrame.minX), Double(focused.bodyRect.minX), 0.5),
            "title \(focused.headerTitleFrame.minX) grid \(focused.bodyRect.minX)"
        )

        var progressHeader = header
        progressHeader.progress = WorkspacePaneProgress(state: .indeterminate)
        focused.apply(header: progressHeader, zoomed: false)
        focused.layoutSubtreeIfNeeded()
        let spinner = allSubviews(of: focused)
            .first { $0.accessibilityIdentifier() == "pane.header.activity" } as? NSProgressIndicator
        reporter.check(
            "pane header: program progress occupies the slot before the title",
            approx(Double(focused.headerMarkFrame.minX), Double(focused.bodyRect.minX), 0.5)
                && focused.headerTitleFrame.minX > focused.headerMarkFrame.maxX,
            "mark \(focused.headerMarkFrame) title \(focused.headerTitleFrame.minX)"
        )
        reporter.check(
            "pane header: progress is a native spinner while indeterminate",
            spinner?.style == .spinning && spinner?.isAccessibilityElement() == true
        )
        focused.apply(header: header, zoomed: false)

        let longHeader = WorkspacePaneHeader(
            title: "a very long program name",
            subtitle: "~/src/daVinci"
        )
        // At the narrowest width that still fits the four controls, the text
        // gives way entirely and the cluster stays inside the header.
        let narrow = WorkspacePaneCardView(pane: a, style: .standard)
        narrow.frame = NSRect(x: 0, y: 0, width: 140, height: 200)
        narrow.apply(header: longHeader, zoomed: false)
        narrow.layoutSubtreeIfNeeded()
        let narrowFrames = narrow.headerControlFrames
        let inset = WorkspaceChrome.current.panePadding
        let narrowFirst = narrowFrames.map(\.minX).min() ?? 0
        let narrowLast = narrowFrames.map(\.maxX).max() ?? 0
        reporter.check(
            "pane header: truncation keeps the controls clear at the narrowest width",
            narrow.areControlsVisible
                && narrow.headerTitleFrame.maxX <= narrowFirst + 0.5
                && narrowLast <= narrow.bounds.width - inset + 0.5,
            "title \(narrow.headerTitleFrame), controls \(narrowFrames)"
        )

        // Below the width that fits the cluster, it starts at the leading
        // edge and clips at the card instead of spilling into the neighbour.
        let cramped = WorkspacePaneCardView(pane: a, style: .standard)
        cramped.frame = NSRect(x: 0, y: 0, width: 80, height: 200)
        cramped.apply(header: longHeader, zoomed: false)
        cramped.layoutSubtreeIfNeeded()
        let crampedFrames = cramped.headerControlFrames.sorted { $0.minX < $1.minX }
        reporter.check(
            "pane header: a cramped cluster starts at the leading edge",
            crampedFrames.count == 4
                && (crampedFrames.first?.minX ?? -1) >= inset - 0.5,
            "controls \(crampedFrames)"
        )

        // With a little more room the title truncates and still leaves the
        // token gap before the controls.
        let snug = WorkspacePaneCardView(pane: a, style: .standard)
        snug.frame = NSRect(x: 0, y: 0, width: 240, height: 200)
        snug.apply(header: longHeader, zoomed: false)
        snug.layoutSubtreeIfNeeded()
        let snugFrames = snug.headerControlFrames
        let snugFirst = snugFrames.map(\.minX).min() ?? 0
        reporter.check(
            "pane header: a long title truncates before the control gap",
            snug.areControlsVisible
                && snug.headerTitleFrame.width < 180
                && snug.headerTitleFrame.maxX
                    <= snugFirst - WorkspaceChrome.current.textGap + 0.5,
            "title \(snug.headerTitleFrame), controls \(snugFrames)"
        )
    }

    @MainActor
    private static func overlaps(_ lhs: WorkspaceRect, _ rhs: WorkspaceRect) -> Bool {
        lhs.x < rhs.maxX && rhs.x < lhs.maxX && lhs.y < rhs.maxY && rhs.y < lhs.maxY
    }

    @MainActor
    private static func viewport(of view: SplitWorkspaceView) -> WorkspaceViewport {
        WorkspaceViewport(
            width: Int(view.bounds.width.rounded(.down)),
            height: Int(view.bounds.height.rounded(.down))
        )
    }

    @MainActor
    private static func resizeStormChecks(_ reporter: Reporter) {
        do {
            let fixture = try balancedFixture(panes: 16, splitBase: 5_000)
            let view = SplitWorkspaceView(
                frame: NSRect(x: 0, y: 0, width: 1_600, height: 1_000),
                splitLayout: fixture.layout,
                metricsProvider: { _ in WorkspaceCellMetrics(cellWidth: 8, cellHeight: 16) },
                now: { 0 }
            )
            view.isAutomaticResizeDraining = false
            let recorder = ResizeRecorder()
            view.resizeSink = { recorder.record($0) }
            view.flushResizes()
            reporter.check("sixteen panes receive an initial size", recorder.counts.count == 16)

            recorder.counts.removeAll()
            recorder.lastTick.removeAll()
            recorder.duplicateInTick = false
            recorder.tick = 0

            let dragSplit = fixture.leftSplit
            let affected = Set(fixture.panes[0..<8])

            var nextTick = 0.0
            let steps = 300
            for step in 0..<steps {
                let time = 0.5 * Double(step) / Double(steps - 1)
                let ratio = 0.5 + 0.3 * sin(Double(step) * 0.7)
                view.previewDividerRatio(dragSplit, ratio: ratio)
                if time >= nextTick {
                    recorder.tick += 1
                    _ = view.drainResizes(at: nextTick)
                    nextTick += 0.016
                }
            }
            recorder.tick += 1
            view.endDividerDrag()

            reporter.check(
                "a divider drag only resizes panes in that split",
                fixture.panes.allSatisfy { affected.contains($0) || recorder.counts[$0] == nil }
            )
            reporter.check(
                "affected panes are resized during the drag",
                affected.allSatisfy { (recorder.counts[$0] ?? 0) > 0 }
            )
            reporter.check(
                "no pane receives more than one resize per tick",
                !recorder.duplicateInTick
            )
            reporter.check(
                "a 120 Hz drag is coalesced to at most one resize per 16 ms tick",
                recorder.counts.values.allSatisfy { $0 <= 35 },
                "\(recorder.counts.values.max() ?? 0) sends"
            )
            reporter.check(
                "the final size always reaches every pane",
                WorkspaceGeometry.panes(of: view.splitLayout, in: viewport(of: view)).allSatisfy { placement in
                    guard let size = recorder.lastSize[placement.pane] else { return false }
                    let expected = WorkspacePaneSize(
                        pane: placement.pane,
                        rect: placement.rect,
                        metrics: WorkspaceCellMetrics(cellWidth: 8, cellHeight: 16)
                    )
                    return size == expected
                }
            )
        } catch {
            reporter.check("sixteen-pane fixture builds", false, "\(error)")
        }
    }

    @MainActor
    private static func performanceChecks(_ reporter: Reporter) {
        do {
            let (layout, _) = try combLayout(panes: 16, splitBase: 7_000)
            let viewport = WorkspaceViewport(width: 1_600, height: 1_000)
            var placements: [WorkspacePanePlacement] = []
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<10_000 {
                placements = WorkspaceGeometry.panes(of: layout, in: viewport)
            }
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            reporter.check("sixteen-pane geometry returns every pane", placements.count == 16)
            reporter.check(
                "16-pane geometry is cheap enough for live resizing",
                elapsed < 2_000,
                String(format: "10,000 passes took %.1f ms", elapsed)
            )
            print(String(format: "16-pane geometry: 10,000 passes in %.1f ms", elapsed))
        } catch {
            reporter.check("performance fixture builds", false, "\(error)")
        }
    }

    // MARK: - Chrome pixels

    private struct Pixel {
        var r: Int, g: Int, b: Int
        func distance(to other: Pixel) -> Int {
            max(abs(r - other.r), abs(g - other.g), abs(b - other.b))
        }
        var luminance: Double { 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b) }
        var text: String { String(format: "#%02X%02X%02X", r, g, b) }
    }

    @MainActor
    private static func layerFill(_ view: NSView) -> NSColor? {
        guard let fill = view.layer?.backgroundColor else { return nil }
        return NSColor(cgColor: fill)
    }

    @MainActor
    private static func resolvedColor(_ color: NSColor, in view: NSView) -> NSColor? {
        var resolved: NSColor?
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB)
        }
        return resolved
    }

    /// The circular fill a control should draw: the card's live paper blended
    /// toward the label by the token fraction.
    @MainActor
    private static func expectedControlFill(
        _ card: WorkspacePaneCardView,
        button: NSView,
        fraction: CGFloat
    ) -> NSColor? {
        var expected: NSColor?
        button.effectiveAppearance.performAsCurrentDrawingAppearance {
            let paper = card.paperColor.usingColorSpace(.sRGB) ?? card.paperColor
            let label = NSColor.labelColor.usingColorSpace(.sRGB) ?? .labelColor
            expected = paper.blended(withFraction: fraction, of: label)
        }
        return expected
    }

    @MainActor
    private static func sameColor(_ lhs: NSColor?, _ rhs: NSColor?) -> Bool {
        guard let left = lhs?.usingColorSpace(.sRGB),
              let right = rhs?.usingColorSpace(.sRGB)
        else { return lhs == nil && rhs == nil }
        return abs(left.redComponent - right.redComponent) < 0.01
            && abs(left.greenComponent - right.greenComponent) < 0.01
            && abs(left.blueComponent - right.blueComponent) < 0.01
            && abs(left.alphaComponent - right.alphaComponent) < 0.01
    }

    @MainActor
    private static func rgb(_ color: NSColor, in appearance: NSAppearance) -> Pixel {
        var pixel = Pixel(r: 0, g: 0, b: 0)
        appearance.performAsCurrentDrawingAppearance {
            guard let resolved = color.usingColorSpace(.sRGB) else { return }
            pixel = Pixel(
                r: Int((resolved.redComponent * 255).rounded()),
                g: Int((resolved.greenComponent * 255).rounded()),
                b: Int((resolved.blueComponent * 255).rounded())
            )
        }
        return pixel
    }

    @MainActor
    private static func chromePixelChecks(_ reporter: Reporter) {
        let saved = WorkspaceChrome.current
        defer { WorkspaceChrome.current = saved }
        WorkspaceChrome.current = .fallback

        let appearance = NSAppearance(named: .darkAqua)!
        let paper = WorkspaceChrome.current.panePaper
        let focusedPaper = WorkspaceChrome.current.focusedPaper
        let a = id(1)
        let b = id(2)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        try! layout.focus(a)
        let size = NSSize(width: 400, height: 200)
        let view = SplitWorkspaceView(frame: NSRect(origin: .zero, size: size), splitLayout: layout)
        view.appearance = appearance
        view.isAutomaticResizeDraining = false
        view.paneBackgroundColor = paper
        view.cardStyle = .standard
        for pane in [a, b] {
            let body = NSView()
            body.wantsLayer = true
            body.layer?.backgroundColor = paper.cgColor
            view.setContentView(body, for: pane)
        }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        // The offscreen layer render has no behind-window material, so paint
        // the token window base into the fixture.
        view.setWindowBaseForCheck(WorkspaceChrome.fallbackWindowTone, appearance: appearance)
        defer { window.close() }

        guard let focused = view.paneCard(a), let other = view.paneCard(b) else {
            reporter.check("chrome: cards exist", false)
            return
        }
        reporter.check(
            "chrome: header plus content gap is 41 pt",
            abs(focused.bodyRect.minY - 41) <= 1,
            "\(focused.bodyRect.minY)"
        )
        reporter.check("chrome: focused pane shows controls", focused.areControlsVisible)
        reporter.check("chrome: unfocused pane hides controls", !other.areControlsVisible)
        let minimum = WorkspacePaneCardStyle.standard.bodyRect(in: CGSize(width: 80, height: 80))
        reporter.check("chrome: an 80 pt pane keeps a body", minimum.height > 0 && minimum.width > 0)

        // Pixel checks read the paper without a material behind it; the Glass
        // alpha and the Reduce Transparency fallback are checks of their own.
        view.paneMaterial = .glass
        reporter.check(
            "chrome: glass draws the paper at the token alpha",
            focused.paperAlpha == WorkspaceChrome.current.paneTintAlpha
        )
        WorkspaceMotion.reduceTransparencyOverride = true
        focused.refreshForAccessibilityDisplay()
        reporter.check(
            "chrome: reduce transparency falls back to paper",
            focused.paperAlpha == 1
        )
        WorkspaceMotion.reduceTransparencyOverride = nil
        view.paneMaterial = .paper
        focused.refreshForAccessibilityDisplay()
        reporter.check("chrome: paper draws an opaque card", focused.paperAlpha == 1)

        WorkspaceMotion.increaseContrastOverride = false
        defer { WorkspaceMotion.increaseContrastOverride = nil }

        func capture() -> ((CGFloat, CGFloat) -> Pixel)? {
            CATransaction.flush()
            let scale: CGFloat = 2
            let width = Int(size.width * scale)
            let height = Int(size.height * scale)
            guard let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ), let root = view.layer else {
                return nil
            }
            // Layers are flipped like the view; draw top-left origin.
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: scale, y: -scale)
            view.effectiveAppearance.performAsCurrentDrawingAppearance {
                root.render(in: context)
            }
            guard let data = context.data else { return nil }
            let bytes = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
            return { x, y in
                // CGContext memory starts at the top row.
                let px = min(width - 1, Int(x * scale))
                let py = min(height - 1, Int(y * scale))
                let offset = (py * width + px) * 4
                return Pixel(r: Int(bytes[offset]), g: Int(bytes[offset + 1]), b: Int(bytes[offset + 2]))
            }
        }

        guard let pixel = capture() else {
            reporter.check("chrome: offscreen context", false)
            return
        }

        let gutter = pixel(1, 100)
        let windowColor = rgb(WorkspaceChrome.fallbackWindowTone, in: appearance)
        reporter.check("chrome: gap is the window surface", gutter.distance(to: windowColor) <= 2, gutter.text)
        let frame = focused.convert(focused.bounds, to: view)
        let otherFrame = other.convert(other.bounds, to: view)
        // The header sits directly on the card's paper, so it is a clean
        // sample of the pane surface without the program's body in between.
        let focusedHeader = pixel(frame.midX, frame.minY + 8)
        let unfocusedHeader = pixel(otherFrame.midX, otherFrame.minY + 8)
        let focusedPaperColor = rgb(focusedPaper, in: appearance)
        // The card's material can shift the last few levels in an offscreen
        // layer render, so the paper is compared against the window surface
        // and the card's own token rather than one exact pixel.
        reporter.check(
            "chrome: the focused pane draws the pane paper",
            focused.paperColor == WorkspaceChrome.current.focusedPaper
                && focusedHeader.distance(to: focusedPaperColor) <= 2,
            "\(focusedHeader.text), paper \(focusedPaperColor.text)"
        )
        reporter.check(
            "chrome: focus shades one paper instead of lifting it",
            focused.paperColor == WorkspaceChrome.current.focusedPaper
                && other.paperColor == WorkspaceChrome.current.panePaper
                && !sameColor(focused.paperColor, other.paperColor)
                && focusedHeader.luminance < unfocusedHeader.luminance
        )
        let lift = unfocusedHeader.luminance - focusedHeader.luminance
        reporter.check(
            "chrome: the unfocused pane is only slightly lighter",
            lift >= 4 && lift <= 6.01,
            "focused \(focusedHeader.text) unfocused \(unfocusedHeader.text) lift \(lift)"
        )

        let edge = pixel(frame.minX, frame.midY)
        reporter.check(
            "chrome: draws the pane edge at rest",
            edge.distance(to: focusedPaperColor) > 2 && edge.distance(to: windowColor) > 2,
            edge.text
        )

        WorkspaceMotion.increaseContrastOverride = true
        focused.refreshForAccessibilityDisplay()
        guard let contrastPixel = capture() else {
            reporter.check("chrome: increase contrast render", false)
            return
        }
        let contrastEdge = contrastPixel(frame.minX, frame.midY)
        reporter.check(
            "chrome: increase contrast strengthens the pane edge",
            contrastEdge.distance(to: focusedPaperColor) > edge.distance(to: focusedPaperColor),
            contrastEdge.text
        )
        WorkspaceMotion.increaseContrastOverride = false
        focused.refreshForAccessibilityDisplay()

        view.setZoom(true)
        view.layoutSubtreeIfNeeded()
        let zoomed = focused.convert(focused.bounds, to: view)
        let inset = WorkspacePaneCardStyle.standard.outerInset
        reporter.check(
            "chrome: zoom fills the workspace",
            abs(zoomed.minX - inset) <= 1
                && abs(zoomed.minY - inset) <= 1
                && abs(zoomed.maxX - (size.width - inset)) <= 1
                && abs(zoomed.maxY - (size.height - inset)) <= 1,
            "\(zoomed)"
        )
        reporter.check("chrome: zoom leaves the pane unveiled", focused.veilAlphaValue == 0)
        view.setZoom(false)
        view.layoutSubtreeIfNeeded()
        let restoredFrame = focused.convert(focused.bounds, to: view)
        reporter.check(
            "chrome: unzoom returns the card to its split",
            abs(restoredFrame.minX - frame.minX) <= 0.5
                && abs(restoredFrame.minY - frame.minY) <= 0.5
                && abs(restoredFrame.width - frame.width) <= 0.5
                && abs(restoredFrame.height - frame.height) <= 0.5,
            "\(restoredFrame) vs \(frame)"
        )
        print("chrome pixels: gap \(gutter.text) focused \(focusedHeader.text) unfocused \(unfocusedHeader.text) edge \(edge.text)")
    }

    /// A split grows the new card out of the shared edge, the old card
    /// springs to its smaller frame, and the body takes its final size at the
    /// start. Close contracts the closing card while its sibling expands.
    @MainActor
    private static func structuralMotionChecks(_ reporter: Reporter) {
        let savedChrome = WorkspaceChrome.current
        defer {
            WorkspaceChrome.current = savedChrome
            WorkspaceMotion.reduceMotionOverride = nil
        }
        WorkspaceChrome.current = .fallback
        WorkspaceMotion.reduceMotionOverride = false

        let a = id(1)
        let b = id(2)
        let windowSize = NSSize(width: 900, height: 600)
        let view = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: windowSize),
            splitLayout: SplitLayout(pane: a)
        )
        view.isAutomaticResizeDraining = false
        view.cardStyle = .standard
        view.headerProvider = { _ in WorkspacePaneHeader(title: "pane") }
        view.setContentView(NSView(), for: a)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        defer { window.close() }

        guard let cardA = view.paneCard(a) else {
            reporter.check("motion: the first card exists", false)
            return
        }
        let oldA = cardA.convert(cardA.bounds, to: view)
        try? view.splitPane(a, direction: .right, newPane: b, splitID: id(101))
        view.layoutSubtreeIfNeeded()
        guard let motionA = view.structuralMotionForCheck(a),
              let motionB = view.structuralMotionForCheck(b),
              let cardB = view.paneCard(b) else {
            reporter.check("motion: split records both cards", false)
            return
        }
        let finalA = cardA.convert(cardA.bounds, to: view)
        let finalB = cardB.convert(cardB.bounds, to: view)
        reporter.check(
            "motion: the focused card springs to its smaller frame",
            approx(Double(motionA.from.width), Double(oldA.width), 0.5)
                && approx(Double(motionA.to.width), Double(finalA.width), 0.5)
                && finalA.width < oldA.width
        )
        reporter.check(
            "motion: the new card grows from a hair smaller and fades in",
            motionB.fadesIn
                && motionB.from.width < finalB.width
                && motionB.from.height < finalB.height
                && approx(Double(motionB.from.midX), Double(finalB.midX), 0.5)
                && approx(Double(motionB.from.midY), Double(finalB.midY), 0.5)
                && approx(Double(motionB.to.width), Double(finalB.width), 0.5)
        )
        reporter.check(
            "motion: both cards carry a bounds and position spring",
            view.structuralAnimationKeysForCheck(a).contains("pane.structural.bounds")
                && view.structuralAnimationKeysForCheck(a).contains("pane.structural.position")
                && view.structuralAnimationKeysForCheck(b).contains("pane.structural.bounds")
                && view.structuralAnimationKeysForCheck(b).contains("pane.structural.position")
                && view.structuralAnimationKeysForCheck(b).contains("pane.structural.opacity")
        )
        let body = cardB.body
        reporter.check(
            "motion: the terminal takes its final size at the start",
            body != nil
                && approx(Double(body?.frame.width ?? -1), Double(cardB.bodyRect.width), 0.5)
                && approx(Double(body?.frame.height ?? -1), Double(cardB.bodyRect.height), 0.5),
            "body \(body?.frame ?? .zero) rect \(cardB.bodyRect)"
        )
        reporter.check(
            "motion: the spring has no bounce and the token duration",
            WorkspaceMotion.springAnimation().bounce == 0
                && WorkspaceMotion.springAnimation().perceptualDuration == 0.24
        )

        // A second change while the first spring is still in flight clears
        // the old animations and retargets from the presented frame.
        let c = id(3)
        try? view.splitPane(b, direction: .down, newPane: c, splitID: id(102))
        view.layoutSubtreeIfNeeded()
        let finalC = view.paneCard(c)
        reporter.check(
            "motion: an interrupted split retargets the moving cards",
            view.structuralMotionForCheck(b) != nil
                && view.structuralMotionForCheck(c) != nil
                && view.structuralAnimationKeysForCheck(b).contains("pane.structural.bounds")
                && view.structuralAnimationKeysForCheck(b).contains("pane.structural.position")
                && view.structuralAnimationKeysForCheck(c).contains("pane.structural.bounds")
                && finalC.map { motion in
                    approx(Double(view.structuralMotionForCheck(c)?.to.width ?? -1),
                           Double(motion.convert(motion.bounds, to: view).width),
                           0.5)
                } ?? false
        )

        // Reduce Motion is a cross-fade with no frame animation.
        let reduced = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: windowSize),
            splitLayout: SplitLayout(pane: a)
        )
        reduced.isAutomaticResizeDraining = false
        reduced.cardStyle = .standard
        reduced.headerProvider = { _ in WorkspacePaneHeader(title: "pane") }
        reduced.setContentView(NSView(), for: a)
        let reducedWindow = NSWindow(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        reducedWindow.isReleasedWhenClosed = false
        reducedWindow.contentView = reduced
        reduced.layoutSubtreeIfNeeded()
        defer { reducedWindow.close() }
        WorkspaceMotion.reduceMotionOverride = true
        try? reduced.splitPane(a, direction: .right, newPane: b, splitID: id(201))
        reporter.check(
            "motion: Reduce Motion records a fade and no frame animation",
            reduced.structuralMotionForCheck(b)?.fadesIn == true
                && !reduced.structuralAnimationKeysForCheck(a).contains("pane.structural.bounds")
                && !reduced.structuralAnimationKeysForCheck(b).contains("pane.structural.bounds")
        )
        WorkspaceMotion.reduceMotionOverride = false

        // Closing two panes contracts the closing card and expands the
        // sibling. The closing card is removed when its animation ends.
        let closeView = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: windowSize),
            splitLayout: SplitLayout(pane: a)
        )
        closeView.isAutomaticResizeDraining = false
        closeView.cardStyle = .standard
        closeView.headerProvider = { _ in WorkspacePaneHeader(title: "pane") }
        for pane in [a] { closeView.setContentView(NSView(), for: pane) }
        let closeWindow = NSWindow(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        closeWindow.isReleasedWhenClosed = false
        closeWindow.contentView = closeView
        closeView.layoutSubtreeIfNeeded()
        defer { closeWindow.close() }
        try? closeView.splitPane(a, direction: .right, newPane: b, splitID: id(301))
        closeView.layoutSubtreeIfNeeded()
        guard let closingCard = closeView.paneCard(b) else {
            reporter.check("motion: the closing card exists", false)
            return
        }
        let openB = closingCard.convert(closingCard.bounds, to: closeView)
        try? closeView.closePane(b)
        reporter.check(
            "motion: the closing card leaves at once without a motion record",
            closeView.structuralMotionForCheck(b) == nil
                && !closeView.subviews.contains { $0 === closingCard }
        )
        reporter.check(
            "motion: the sibling expands into the space",
            closeView.structuralMotionForCheck(a).map { motion in
                motion.to.width > motion.from.width && motion.to.width > openB.width
            } ?? false
        )
    }

    /// Every edge keeps one gap: the outer inset on the window edges and the
    /// same value between cards, at rest and at each step of a divider drag.
    @MainActor
    private static func paneGapChecks(_ reporter: Reporter) {
        let a = id(1)
        let b = id(2)
        let c = id(3)
        let d = id(4)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        _ = try! layout.split(a, direction: .down, newPane: c, splitID: id(102))
        _ = try! layout.split(b, direction: .down, newPane: d, splitID: id(103))
        try! layout.focus(a)

        let size = NSSize(width: 1_200, height: 800)
        let view = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: size),
            splitLayout: layout
        )
        view.isAutomaticResizeDraining = false
        view.cardStyle = .standard
        view.minimumPaneWidth = 280
        view.minimumPaneHeight = 160
        view.headerProvider = { _ in WorkspacePaneHeader(title: "pane") }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        defer { window.close() }

        guard let rest = cardFrames(view) else {
            reporter.check("gaps: cards exist", false)
            return
        }
        let style = WorkspacePaneCardStyle.standard
        let tolerance = 0.5
        let backingScale = window.backingScaleFactor > 0 ? window.backingScaleFactor : 1

        func snapsToBackingPixel(_ value: CGFloat) -> Bool {
            let pixels = value * backingScale
            return abs(pixels - pixels.rounded()) < 0.01
        }

        func checkGaps(_ label: String, _ frames: [WorkspaceID: NSRect]) {
            let outerLeft = frames[a]!.minX
            let outerTop = frames[a]!.minY
            let outerRight = view.bounds.width - frames[b]!.maxX
            let outerBottom = view.bounds.height - frames[c]!.maxY
            let columnGapTop = frames[b]!.minX - frames[a]!.maxX
            let columnGapBottom = frames[d]!.minX - frames[c]!.maxX
            let rowGapLeft = frames[c]!.minY - frames[a]!.maxY
            let rowGapRight = frames[d]!.minY - frames[b]!.maxY
            let gaps = [
                outerLeft, outerTop, outerRight, outerBottom,
                columnGapTop, columnGapBottom, rowGapLeft, rowGapRight,
            ]
            reporter.check(
                "gaps \(label): every edge keeps one gap",
                gaps.allSatisfy { abs($0 - style.gap) <= tolerance },
                gaps.map { String(format: "%.2f", $0) }.joined(separator: ", ")
            )
            let edges = frames.values.flatMap { [$0.minX, $0.maxX, $0.minY, $0.maxY] }
            reporter.check(
                "gaps \(label): card edges land on the backing pixel",
                edges.allSatisfy(snapsToBackingPixel),
                edges.map { String(format: "%.2f", Double($0)) }.joined(separator: ", ")
            )
        }

        checkGaps("at rest", rest)
        let rootExtent = view.splitExtentForCheck(id(101)) ?? size.width
        for ratio in [0.3, 0.301, 0.497, 0.5, 0.7, 0.703] {
            view.simulateDividerDragForCheck(id(101), to: rootExtent * CGFloat(ratio))
            view.layoutSubtreeIfNeeded()
            guard let frames = cardFrames(view) else {
                reporter.check("gaps drag \(ratio): cards exist", false)
                return
            }
            checkGaps("drag \(ratio)", frames)
            view.endDividerDrag()
        }
        let rowExtent = view.splitExtentForCheck(id(102)) ?? size.height
        for ratio in [0.3, 0.301, 0.497, 0.5, 0.7, 0.703] {
            view.simulateDividerDragForCheck(id(102), to: rowExtent * CGFloat(ratio))
            view.layoutSubtreeIfNeeded()
            guard let frames = cardFrames(view) else {
                reporter.check("gaps stacked drag \(ratio): cards exist", false)
                return
            }
            checkGaps("stacked drag \(ratio)", frames)
            view.endDividerDrag()
        }

        // A shape that does not divide evenly, at a point size that is not a
        // multiple of the grid, must still keep one gap on every edge.
        view.frame = NSRect(x: 0, y: 0, width: 1_201, height: 799)
        view.layoutSubtreeIfNeeded()
        if let frames = cardFrames(view) {
            checkGaps("odd window size", frames)
        } else {
            reporter.check("gaps odd window size: cards exist", false)
        }
    }

    /// Compact spacing: the cards meet the window edge and each other,
    /// square and flush, split by one `separatorColor` hairline. The parser
    /// checks the geometry at rest, through resizes and at each drag step,
    /// and the rendered bitmap checks the one-device-pixel line in dark and
    /// light at 1× and 2×. The hairline follows an appearance change and
    /// compact cards draw no second edge under Increase Contrast.
    @MainActor
    private static func compactDividerChecks(_ reporter: Reporter) {
        let saved = WorkspaceChrome.current
        defer {
            WorkspaceChrome.current = saved
            WorkspaceMotion.increaseContrastOverride = nil
            WorkspaceMotion.reduceTransparencyOverride = nil
            WorkspaceMotion.reduceMotionOverride = nil
        }
        WorkspaceChrome.current = .fallback
        WorkspaceMotion.reduceTransparencyOverride = false

        let a = id(1)
        let b = id(2)
        let c = id(3)
        let d = id(4)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        _ = try! layout.split(a, direction: .down, newPane: c, splitID: id(102))
        _ = try! layout.split(b, direction: .down, newPane: d, splitID: id(103))
        try! layout.focus(a)

        let size = NSSize(width: 1_200, height: 800)
        let dark = NSAppearance(named: .darkAqua)!
        let light = NSAppearance(named: .aqua)!

        struct RGBA {
            var r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat
        }

        func resolved(_ color: NSColor, in appearance: NSAppearance) -> RGBA? {
            var result: NSColor?
            appearance.performAsCurrentDrawingAppearance {
                result = NSColor(cgColor: color.cgColor)?.usingColorSpace(.sRGB)
                    ?? color.usingColorSpace(.sRGB)
            }
            guard let c = result else { return nil }
            return RGBA(
                r: c.redComponent,
                g: c.greenComponent,
                b: c.blueComponent,
                a: c.alphaComponent
            )
        }

        for scale in [CGFloat(1), CGFloat(2)] {
            let view = SplitWorkspaceView(
                frame: NSRect(origin: .zero, size: size),
                splitLayout: layout
            )
            view.isAutomaticResizeDraining = false
            view.cardStyle = .standard
            view.minimumPaneWidth = 280
            view.minimumPaneHeight = 160
            view.backingScaleForCheck = scale
            view.paneGap = 0
            view.paneMaterial = .paper
            view.headerProvider = { _ in WorkspacePaneHeader(title: "pane") }
            for pane in layout.paneIDs {
                view.setContentView(NSView(), for: pane)
            }
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.appearance = dark
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            defer { window.close() }

            let baseColor = WorkspaceChrome.current.focusVeil
            view.setWindowBaseForCheck(baseColor, appearance: dark)
            window.displayIfNeeded()
            CATransaction.flush()

            let labelScale = scale == 1 ? "1×" : "2×"

            func setAppearance(_ appearance: NSAppearance) {
                view.appearance = appearance
                window.appearance = appearance
                view.setWindowBaseForCheck(baseColor, appearance: appearance)
                view.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                CATransaction.flush()
            }

            func checkGeometry(_ label: String) -> [WorkspaceID: NSRect]? {
                guard let frames = cardFrames(view), frames.count == 4 else {
                    reporter.check("compact \(labelScale) \(label): cards exist", false)
                    return nil
                }
                let pixel = 1 / scale
                let outer = [
                    frames[a]!.minX,
                    frames[a]!.minY,
                    view.bounds.width - frames[b]!.maxX,
                    view.bounds.height - frames[c]!.maxY,
                ]
                let inner = [
                    frames[b]!.minX - frames[a]!.maxX,
                    frames[d]!.minX - frames[c]!.maxX,
                    frames[c]!.minY - frames[a]!.maxY,
                    frames[d]!.minY - frames[b]!.maxY,
                ]
                reporter.check(
                    "compact \(labelScale) \(label): cards meet the window edge",
                    outer.allSatisfy { abs($0) <= 0.01 },
                    outer.map { String(format: "%.3f", $0) }.joined(separator: ", ")
                )
                reporter.check(
                    "compact \(labelScale) \(label): cards are one device pixel apart",
                    inner.allSatisfy { abs($0 - pixel) <= 0.001 },
                    inner.map { String(format: "%.3f", $0) }.joined(separator: ", ")
                )
                let edges = frames.values.flatMap { [$0.minX, $0.maxX, $0.minY, $0.maxY] }
                reporter.check(
                    "compact \(labelScale) \(label): every card edge lands on the backing pixel",
                    edges.allSatisfy { abs($0 * scale - ($0 * scale).rounded()) <= 0.001 },
                    edges.map { String(format: "%.3f", Double($0)) }.joined(separator: ", ")
                )
                return frames
            }

            func capture(_ appearance: NSAppearance) -> ((Int, Int) -> Pixel)? {
                CATransaction.flush()
                let width = Int((view.bounds.width * scale).rounded())
                let height = Int((view.bounds.height * scale).rounded())
                guard let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ), let root = view.layer else { return nil }
                context.translateBy(x: 0, y: CGFloat(height))
                context.scaleBy(x: scale, y: -scale)
                view.effectiveAppearance.performAsCurrentDrawingAppearance {
                    root.render(in: context)
                }
                guard let data = context.data else { return nil }
                let bytes = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
                return { x, y in
                    let px = min(max(x, 0), width - 1)
                    let py = min(max(y, 0), height - 1)
                    let offset = (py * width + px) * 4
                    return Pixel(r: Int(bytes[offset]), g: Int(bytes[offset + 1]), b: Int(bytes[offset + 2]))
                }
            }

            func expectedLine(_ appearance: NSAppearance) -> Pixel? {
                guard let base = resolved(baseColor, in: appearance),
                      let separator = resolved(.separatorColor, in: appearance) else { return nil }
                let alpha = separator.a
                return Pixel(
                    r: Int(((separator.r * alpha + base.r * (1 - alpha)) * 255).rounded()),
                    g: Int(((separator.g * alpha + base.g * (1 - alpha)) * 255).rounded()),
                    b: Int(((separator.b * alpha + base.b * (1 - alpha)) * 255).rounded())
                )
            }

            /// Checks both divider axes on the rendered bitmap: exactly one
            /// device pixel of the expected separator tone and paper on both
            /// sides.
            func checkPixels(_ label: String, frames: [WorkspaceID: NSRect], appearance: NSAppearance) {
                guard let sample = capture(appearance),
                      let expected = expectedLine(appearance) else {
                    reporter.check("compact \(labelScale) \(label): pixel capture", false)
                    return
                }
                // Vertical divider between the top-left and top-right cards.
                let column = Int((frames[a]!.maxX * scale).rounded())
                let row = Int((frames[a]!.midY * scale).rounded(.down))
                let left = sample(column - 1, row)
                let line = sample(column, row)
                let right = sample(column + 1, row)
                reporter.check(
                    "compact \(labelScale) \(label): side-by-side divider is one separator pixel",
                    line.distance(to: expected) <= 3
                        && line.distance(to: left) > 6
                        && line.distance(to: right) > 6,
                    "expected \(expected.text), left \(left.text), line \(line.text), right \(right.text)"
                )
                // Horizontal divider between the two left-column cards.
                let dividerRow = Int((frames[a]!.maxY * scale).rounded())
                let columnAtRow = Int((frames[a]!.midX * scale).rounded(.down))
                let above = sample(columnAtRow, dividerRow - 1)
                let horizontalLine = sample(columnAtRow, dividerRow)
                let below = sample(columnAtRow, dividerRow + 1)
                reporter.check(
                    "compact \(labelScale) \(label): stacked divider is one separator pixel",
                    horizontalLine.distance(to: expected) <= 3
                        && horizontalLine.distance(to: above) > 6
                        && horizontalLine.distance(to: below) > 6,
                    "expected \(expected.text), above \(above.text), line \(horizontalLine.text), below \(below.text)"
                )
            }

            guard let rest = checkGeometry("rest") else { continue }
            reporter.check(
                "compact \(labelScale) rest: cards are square and the split draws the divider",
                [a, b, c, d].allSatisfy { (view.paneCard($0)?.layer?.cornerRadius ?? -1) == 0 }
            )
            view.setWindowBaseForCheck(baseColor, appearance: dark)
            checkPixels("dark", frames: rest, appearance: dark)
            setAppearance(light)
            checkPixels("light", frames: rest, appearance: light)
            // Changing appearance again resolves the dynamic separator anew.
            setAppearance(dark)
            checkPixels("dark again", frames: rest, appearance: dark)

            let rootExtent = view.splitExtentForCheck(id(101)) ?? size.width
            for ratio in [0.3, 0.301, 0.497, 0.5, 0.7, 0.703] {
                view.simulateDividerDragForCheck(id(101), to: rootExtent * CGFloat(ratio))
                view.layoutSubtreeIfNeeded()
                guard let frames = checkGeometry("drag \(ratio)") else { break }
                if ratio == 0.497 {
                    checkPixels("drag side-by-side", frames: frames, appearance: dark)
                }
                view.endDividerDrag()
            }
            let rowExtent = view.splitExtentForCheck(id(102)) ?? size.height
            for ratio in [0.3, 0.301, 0.497, 0.5, 0.7, 0.703] {
                view.simulateDividerDragForCheck(id(102), to: rowExtent * CGFloat(ratio))
                view.layoutSubtreeIfNeeded()
                guard let frames = checkGeometry("stacked drag \(ratio)") else { break }
                if ratio == 0.497 {
                    checkPixels("drag stacked", frames: frames, appearance: dark)
                }
                view.endDividerDrag()
            }

            view.frame = NSRect(x: 0, y: 0, width: 1_201, height: 799)
            view.layoutSubtreeIfNeeded()
            if let frames = checkGeometry("odd resize") {
                checkPixels("odd resize", frames: frames, appearance: dark)
            }
            view.frame = NSRect(origin: .zero, size: size)
            view.paneGap = 6
            view.layoutSubtreeIfNeeded()
            let comfortableFrames = cardFrames(view)
            reporter.check(
                "compact \(labelScale): switching to comfortable restores the rounded gap",
                comfortableFrames.map { frames in
                    abs(frames[a]!.minX - 6) <= 0.01
                        && abs(frames[a]!.minY - 6) <= 0.01
                        && abs((frames[b]!.minX - frames[a]!.maxX) - 6) <= 0.01
                        && (view.paneCard(a)?.layer?.cornerRadius ?? 0) > 0
                } ?? false,
                comfortableFrames.map { frames in "\(frames[a]!) \(frames[b]!)" } ?? "no cards"
            )
            view.paneGap = 0
            view.layoutSubtreeIfNeeded()
            _ = checkGeometry("switched back to compact")

            WorkspaceMotion.increaseContrastOverride = true
            for pane in [a, b, c, d] {
                view.paneCard(pane)?.refreshForAccessibilityDisplay()
            }
            reporter.check(
                "compact \(labelScale): Increase Contrast keeps one divider and no card edge",
                [a, b, c, d].allSatisfy { pane in
                    let backing = view.paneCard(pane)?.layer
                    return (backing?.borderWidth ?? -1) == 0
                }
            )
            WorkspaceMotion.increaseContrastOverride = false
        }
    }

    /// A workspace built before its gap and window-button frame are known
    /// must keep every card and divider on the gap in effect, and settle on
    /// the frames a workspace gets when the values arrive first.
    @MainActor
    private static func startupGapChecks(_ reporter: Reporter) {
        let saved = WorkspaceChrome.current
        defer { WorkspaceChrome.current = saved }
        WorkspaceChrome.current = .fallback

        let a = id(1)
        let b = id(2)
        let c = id(3)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        _ = try! layout.split(b, direction: .down, newPane: c, splitID: id(102))
        try! layout.focus(a)

        let size = NSSize(width: 1_180, height: 780)
        let buttons = NSRect(x: 12, y: 8, width: 62, height: 14)

        func makeView() -> (SplitWorkspaceView, NSWindow) {
            let view = SplitWorkspaceView(
                frame: NSRect(origin: .zero, size: size),
                splitLayout: layout
            )
            view.isAutomaticResizeDraining = false
            view.minimumPaneWidth = 280
            view.minimumPaneHeight = 160
            view.headerProvider = { _ in WorkspacePaneHeader(title: "pane") }
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = view
            return (view, window)
        }

        func checkGaps(_ label: String, _ view: SplitWorkspaceView, want: CGFloat) {
            guard let frames = cardFrames(view) else {
                reporter.check("startup \(label): cards exist", false)
                return
            }
            let edges = [
                frames[a]!.minX,
                frames[a]!.minY,
                view.bounds.width - frames[b]!.maxX,
                view.bounds.height - frames[c]!.maxY,
                frames[b]!.minX - frames[a]!.maxX,
                frames[c]!.minY - frames[b]!.maxY,
            ]
            reporter.check(
                "startup \(label): every edge keeps gap \(want)",
                edges.allSatisfy { abs($0 - want) <= 0.5 },
                edges.map { String(format: "%.2f", $0) }.joined(separator: ", ")
            )
        }

        func checkCompactGaps(_ label: String, _ view: SplitWorkspaceView, scale: CGFloat) {
            guard let frames = cardFrames(view) else {
                reporter.check("startup \(label): cards exist", false)
                return
            }
            let pixel = 1 / scale
            let outer = [
                frames[a]!.minX,
                frames[a]!.minY,
                view.bounds.width - frames[b]!.maxX,
                view.bounds.height - frames[c]!.maxY,
            ]
            let inner = [
                frames[b]!.minX - frames[a]!.maxX,
                frames[c]!.minY - frames[b]!.maxY,
            ]
            reporter.check(
                "startup \(label): compact cards meet the window edge",
                outer.allSatisfy { abs($0) <= 0.01 },
                outer.map { String(format: "%.2f", $0) }.joined(separator: ", ")
            )
            reporter.check(
                "startup \(label): compact cards are one device pixel apart",
                inner.allSatisfy { abs($0 - pixel) <= 0.001 },
                inner.map { String(format: "%.2f", $0) }.joined(separator: ", ")
            )
        }

        let (startup, startupWindow) = makeView()
        startup.backingScaleForCheck = 2
        startup.cardStyle = .standard
        for pane in layout.paneIDs {
            startup.setContentView(NSView(), for: pane)
        }
        startup.layoutSubtreeIfNeeded()
        checkGaps("before values", startup, want: WorkspaceChrome.current.paneGap)

        startup.paneGap = 6
        startup.windowButtonsFrame = buttons
        startup.layoutSubtreeIfNeeded()
        checkGaps("comfortable", startup, want: 6)

        startup.paneGap = 0
        startup.layoutSubtreeIfNeeded()
        checkCompactGaps("compact", startup, scale: 2)
        let settled = cardFrames(startup)

        let (ready, readyWindow) = makeView()
        ready.backingScaleForCheck = 2
        ready.paneGap = 0
        ready.windowButtonsFrame = buttons
        ready.cardStyle = .standard
        for pane in layout.paneIDs {
            ready.setContentView(NSView(), for: pane)
        }
        ready.layoutSubtreeIfNeeded()
        checkCompactGaps("values first", ready, scale: 2)
        let reference = cardFrames(ready)
        defer {
            startupWindow.close()
            readyWindow.close()
        }

        guard let settled, let reference else {
            reporter.check("startup: both workspaces have cards", false)
            return
        }
        let same = layout.paneIDs.allSatisfy { pane in
            guard let one = settled[pane], let other = reference[pane] else { return false }
            return abs(one.minX - other.minX) < 0.01
                && abs(one.minY - other.minY) < 0.01
                && abs(one.width - other.width) < 0.01
                && abs(one.height - other.height) < 0.01
        }
        reporter.check(
            "startup: late values settle on the ready frames",
            same,
            settled.keys.sorted { $0.description < $1.description }.map {
                let one = settled[$0]!
                let other = reference[$0]!
                return "\($0.shortPrefix): \(Int(one.minX)),\(Int(one.minY)),\(Int(one.width)),\(Int(one.height)) vs \(Int(other.minX)),\(Int(other.minY)),\(Int(other.width)),\(Int(other.height))"
            }.joined(separator: "; ")
        )
    }

    @MainActor
    private static func cardFrames(_ view: SplitWorkspaceView) -> [WorkspaceID: NSRect]? {
        var frames: [WorkspaceID: NSRect] = [:]
        for placement in view.panePlacements() {
            guard let card = view.paneCard(placement.pane) else { return nil }
            frames[placement.pane] = card.convert(card.bounds, to: view)
        }
        return frames
    }

    /// The focus veil follows the same visibility rule as the contract: two
    /// or more panes, this pane unfocused, and Dim inactive panes on.
    @MainActor
    private static func paneFocusChecks(_ reporter: Reporter) {
        let saved = WorkspaceChrome.current
        defer {
            WorkspaceChrome.current = saved
            WorkspaceMotion.increaseContrastOverride = nil
            WorkspaceMotion.reduceMotionOverride = nil
        }
        WorkspaceChrome.current = .fallback

        let a = id(1)
        let b = id(2)
        var layout = SplitLayout(pane: a)
        _ = try! layout.split(a, direction: .right, newPane: b, splitID: id(101))
        try! layout.focus(a)
        let size = NSSize(width: 800, height: 600)
        let view = SplitWorkspaceView(frame: NSRect(origin: .zero, size: size), splitLayout: layout)
        view.isAutomaticResizeDraining = false
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = view
        view.paneBackgroundColor = .textBackgroundColor
        view.cardStyle = .standard
        view.headerProvider = { _ in WorkspacePaneHeader(title: "zsh") }
        for pane in [a, b] {
            view.setContentView(NSView(), for: pane)
        }
        view.layoutSubtreeIfNeeded()
        defer { window.close() }

        guard let focused = view.paneCard(a), let unfocused = view.paneCard(b) else {
            reporter.check("focus: cards exist", false)
            return
        }
        let style = WorkspacePaneCardStyle.standard
        let dim = WorkspaceChrome.current.focusDim
        reporter.check(
            "focus: the unfocused pane is dimmed",
            unfocused.veilAlphaValue == dim && focused.veilAlphaValue == 0,
            "focused \(focused.veilAlphaValue) unfocused \(unfocused.veilAlphaValue) want \(dim)"
        )
        reporter.check(
            "focus: the focused pane is shaded darker than the others",
            !sameColor(focused.paperColor, unfocused.paperColor)
                && focused.paperColor == WorkspaceChrome.current.focusedPaper,
            "\(focused.paperColor) vs \(unfocused.paperColor)"
        )
        reporter.check(
            "focus: the veil is the window base tone",
            sameColor(WorkspaceChrome.current.focusVeil, WorkspaceChrome.fallbackWindowTone)
        )
        reporter.check(
            "focus: the top inset matches the side inset",
            style.topInset == style.outerInset
        )
        reporter.check(
            "focus: the veil ignores hit testing",
            unfocused.veilHitTest(NSPoint(x: unfocused.bounds.midX, y: unfocused.bounds.midY)) == nil
        )

        view.focusPane(b)
        reporter.check(
            "focus: the veil follows focus",
            focused.veilAlphaValue == dim && unfocused.veilAlphaValue == 0
        )

        view.dimsInactivePanes = false
        reporter.check(
            "focus: dimming off leaves every pane clear",
            focused.veilAlphaValue == 0 && unfocused.veilAlphaValue == 0
        )
        view.dimsInactivePanes = true
        reporter.check("focus: dimming on dims the unfocused pane", focused.veilAlphaValue == dim)

        view.setZoom(true)
        view.layoutSubtreeIfNeeded()
        reporter.check(
            "focus: a zoomed pane is never dimmed",
            unfocused.veilAlphaValue == 0,
            "\(unfocused.veilAlphaValue)"
        )
        view.setZoom(false)
        view.layoutSubtreeIfNeeded()
        reporter.check("focus: unzoom restores the veil", focused.veilAlphaValue == dim)

        try! view.closePane(a)
        reporter.check(
            "focus: a single visible pane is never dimmed",
            unfocused.veilAlphaValue == 0
        )

        reporter.check(
            "chrome: the pane gap equals the inset",
            style.gap == style.outerInset,
            "\(style.gap) vs \(style.outerInset)"
        )

        func borderWidth(of view: NSView) -> CGFloat {
            let backing = view.layer
            return backing?.borderWidth ?? 0
        }
        let edgeView = WorkspacePaneCardView(pane: a, style: style)
        WorkspaceMotion.increaseContrastOverride = false
        edgeView.refreshForAccessibilityDisplay()
        reporter.check(
            "chrome: a card draws one plain separator hairline at rest",
            abs(borderWidth(of: edgeView) - WorkspacePaneEdgeStyle.fallback.width) < 0.01
        )
        WorkspaceMotion.increaseContrastOverride = true
        edgeView.refreshForAccessibilityDisplay()
        reporter.check(
            "chrome: increase contrast widens the plain hairline",
            abs(borderWidth(of: edgeView) - WorkspacePaneEdgeStyle.fallback.increaseContrastWidth) < 0.01
        )
        WorkspaceMotion.increaseContrastOverride = false
        edgeView.refreshForAccessibilityDisplay()
        reporter.check(
            "chrome: the plain hairline returns at rest",
            abs(borderWidth(of: edgeView) - WorkspacePaneEdgeStyle.fallback.width) < 0.01
        )

        WorkspaceMotion.reduceMotionOverride = true
        reporter.check("motion: Reduce Motion override is respected", WorkspaceMotion.reduceMotion)
        WorkspaceMotion.reduceMotionOverride = false
        reporter.check("motion: Reduce Motion off is respected", !WorkspaceMotion.reduceMotion)
        reporter.check(
            "motion: focus and structural durations come from the tokens",
            WorkspaceMotion.focusDuration == 0.15 && WorkspaceMotion.duration == 0.24
        )
    }
}
