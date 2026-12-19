import AppKit
import CDavinci
import Foundation
import Input
import TerminalView
import Workspace

/// The pane surface: it owns the frame source, forwards committed text and
/// keys to the C client, and reports its measured size back to the daemon.
/// It also adapts the frame stream to the interaction models: local selection,
/// clipboard, incremental find and scrollback all resolve against stable row
/// identities from the mirror.
@MainActor
public final class TerminalPaneView: TerminalInputView, TerminalFrameSource, TerminalInputSink,
    TerminalMouseSelectionSink, TerminalMouseScrollSink, PasteSink,
    FindContentSource, NSMenuItemValidation {
    public let client: DavinciClient
    public let surface: TerminalView
    public private(set) var streamID: UInt64 = 0
    public private(set) var dirtyRows: [UInt32] = []
    public var onError: ((DavinciClientError) -> Void)?
    /// Called when a click or programmatic focus makes this pane first
    /// responder, so the workspace can follow focus in its model.
    public var onFocus: (() -> Void)?
    /// Called when the cell geometry changes, so the host can declare the
    /// pane's new exact grid through its one size path.
    public var onMetricsChanged: (() -> Void)?
    /// Called with the program's title each time the mirror's title changes,
    /// or nil when it is cleared. It runs on the frame path, so a program that
    /// retitles itself many times a second costs at most one call per drawn
    /// frame.
    public var onProgramTitleChanged: ((String?) -> Void)?
    private var programTitleBytes: [UInt8] = []

    /// Latest frame projected onto the interaction models. Row identities are
    /// the engine's, so a selection survives output arriving above it.
    public private(set) var content = TerminalFrameContent.empty
    public private(set) var contentVersion: UInt64 = 0

    private var retained = TerminalRetainedContent()
    private var selection = SelectionModel()
    private var scroll = ScrollModel(viewportLines: 0, totalLines: 0)
    private var lastSentScroll = 0
    private var findController: FindBarController?
    /// The find dim, held across incremental scans so typing cannot flicker it.
    private var findDimmed = false
    private var pendingFindRefresh = false

    public init(client: DavinciClient) {
        WorkspaceChrome.installDesignTokens()
        self.client = client
        self.surface = TerminalView(frame: .zero)
        super.init(frame: .zero, sink: nil, optionAsAlt: .none, contentView: surface)
        sink = self
        surface.frameSource = self
        surface.autoresizingMask = [.width, .height]
        surface.scrollLinesHandler = { [weak self] lines in
            self?.scrollTerminal(byLines: lines)
        }
        mouseGeometryProvider = { [weak self] in self?.mouseGeometry() }
        selectionSink = self
        scrollSink = self
        // The surface is the hit-tested view, and AppKit walks up to this
        // registered pane, so a drop anywhere over the grid lands here.
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        nil
    }

    /// Apply font and palette values from the settings file. The daemon is told
    /// the new view size after the cell metrics change.
    public func apply(
        fontFamily: String,
        fontSize: Double,
        weight: TerminalFontWeight,
        face: String = "",
        lineHeightPercent: Double = 0,
        theme: TerminalThemeVariant
    ) {
        let family = fontFamily
        let size = CGFloat(min(72, max(8, fontSize)))
        surface.apply(
            font: TerminalFont(
                family: family,
                size: size,
                weight: weight,
                face: face,
                lineHeightPercent: CGFloat(lineHeightPercent)
            )
        )
        surface.apply(theme: theme)
        onMetricsChanged?()
    }

    public func apply(theme: TerminalThemeVariant) {
        surface.apply(theme: theme)
    }

    /// The fill the surface paints behind text, for the card around it.
    public var backgroundColor: NSColor {
        NSColor(cgColor: surface.renderer.palette.background.cgColor) ?? .textBackgroundColor
    }

    public func begin(streamID: UInt64) {
        self.streamID = streamID
        resetInteraction()
        // A new view starts with a new mirror, which has no title yet.
        updateProgramTitle([])
        surface.invalidateFrame()
    }

    public func refresh() {
        surface.invalidateFrame()
    }

    /// The grid this pane's program should see: the exact cell advance and
    /// line height the renderer draws with against the surface's drawable
    /// bounds. This is the only place a pane's size is derived; the host
    /// forwards it through one coalesced writer.
    public func measuredViewSize() -> PaneViewSize {
        let metrics = surface.renderer.metrics
        let scale = max(1, metrics.scale)
        let bounds = surface.bounds.isEmpty ? frame : surface.bounds
        let columns = max(2, min(2000, Int(bounds.width / metrics.cellWidth)))
        let rows = max(1, min(1000, Int(bounds.height / metrics.cellHeight)))
        return PaneViewSize(
            cols: columns,
            rows: rows,
            cellWidth: max(1, Int((metrics.cellWidth * scale).rounded())),
            cellHeight: max(1, Int((metrics.cellHeight * scale).rounded()))
        )
    }

    /// A resize changes how many rows fit. Clamp the scroll position to the
    /// new viewport, then invalidate and report the size so a fresh frame
    /// arrives without waiting for output. A blank grid after a resize must
    /// never need a relaunch to recover. A frame change during a resize is a
    /// reflow, not program output.
    public override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        guard changed else { return }
        clampScrollAfterResize(height: newSize.height)
        surface.invalidateFrame()
    }

    public override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocus?() }
        return accepted
    }

    /// The window this pane last focused itself in. Moving a pane between
    /// split views removes and re-adds it inside the same window; that must
    /// not make an old pane grab focus back from the pane the user split.
    private weak var focusedWindow: NSWindow?

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, window !== focusedWindow else { return }
        focusedWindow = window
        if window.firstResponder == nil || window.firstResponder === window {
            window.makeFirstResponder(self)
        }
    }

    // MARK: - Clipboard

    /// `terminal.copyOnSelect`: finishing a mouse selection also copies it.
    public var copiesOnSelect = false

    /// Edit > Copy. The selection text is computed from retained rows, so it
    /// stays exact across soft wraps and wide cells.
    @objc public func copy(_ sender: Any?) {
        guard let text = selectionText(), !text.isEmpty else { return }
        Clipboard.setString(text)
    }

    /// Edit > Paste. `Paste` chunks on grapheme boundaries; the daemon wraps
    /// the run in bracketed paste when the program enabled it.
    @objc public func paste(_ sender: Any?) {
        guard let text = Clipboard.string(), !text.isEmpty else { return }
        insertPasteText(text)
    }

    /// Chunks the view received through `sendPaste` in the latest run. A
    /// file-drop check reads it to prove drops take the paste path; the app
    /// never reads it. A count keeps clipboard bytes out of long-lived state.
    private(set) var lastPasteChunkCount = 0

    /// Deliver text exactly as Edit > Paste does: one chunked paste run, with
    /// bracketed paste and the program's own handling left to the daemon.
    @discardableResult
    func insertPasteText(_ text: String) -> Int {
        guard streamID != 0, !text.isEmpty else { return 0 }
        jumpToBottomIfNeeded()
        lastPasteChunkCount = 0
        let firstID = UInt32.random(in: 1...UInt32.max)
        return Paste.send(text, to: self, startingAt: firstID)
    }

    // MARK: - File drops

    /// A file drag over the pane offers a copy. AppKit shows the copy cursor
    /// while `draggingEntered` returns it, so hovering alone shows a drop.
    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        droppedText(from: sender.draggingPasteboard) == nil ? [] : .copy
    }

    public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        droppedText(from: sender.draggingPasteboard) == nil ? [] : .copy
    }

    public override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        droppedText(from: sender.draggingPasteboard) != nil
    }

    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        performFileDrop(DragPasteboard.readFiles(from: sender.draggingPasteboard))
    }

    private func droppedText(from pasteboard: NSPasteboard) -> String? {
        droppedPathsText(for: DragPasteboard.readFiles(from: pasteboard))
    }

    /// The shell-quoted text a drop of `urls` would paste, or nil when the
    /// pane has no stream or the drop carries no local files.
    func droppedPathsText(for urls: [URL]) -> String? {
        guard streamID != 0 else { return nil }
        return DroppedFiles.quotedText(for: urls)
    }

    /// Take the paths before focusing, so a file dropped on an unfocused pane
    /// is typed into that pane rather than the one that had focus. Then use
    /// the paste path so the program receives one paste, not typed keys.
    @discardableResult
    func performFileDrop(_ urls: [URL]) -> Bool {
        guard let text = droppedPathsText(for: urls) else { return false }
        if let window {
            window.makeFirstResponder(self)
        }
        return insertPasteText(text) > 0
    }

    @objc public override func selectAll(_ sender: Any?) {
        guard streamID != 0 else { return }
        selection.selectAll(in: retained.lines)
        updateSelectionHighlights()
    }

    @objc public func showFind(_ sender: Any?) {
        findBarIfNeeded()?.toggle()
    }

    /// Edit > Find > Find Next. A closed bar opens first, so the command works
    /// from the menu without a separate Find step.
    @objc public func findNext(_ sender: Any?) {
        guard let controller = findBarIfNeeded() else { return }
        if controller.isVisible {
            controller.nextMatch()
        } else {
            controller.show()
        }
    }

    @objc public func findPrevious(_ sender: Any?) {
        guard let controller = findBarIfNeeded() else { return }
        if controller.isVisible {
            controller.previousMatch()
        } else {
            controller.show()
        }
    }

    /// Edit > Find > Use Selection for Find.
    @objc public func useSelectionForFind(_ sender: Any?) {
        guard let text = selectionText(), !text.isEmpty,
              let controller = findBarIfNeeded()
        else { return }
        controller.show()
        controller.setQuery(text)
    }

    private func findBarIfNeeded() -> FindBarController? {
        guard streamID != 0 else { return nil }
        if findController == nil {
            let controller = FindBarController(host: surface, source: self)
            surface.findStyle = TerminalFindStyle(
                dimAlpha: DesignTokens.Find.dimAlpha,
                matchAlpha: DesignTokens.Find.matchAlpha,
                currentMatchAlpha: DesignTokens.Find.currentMatchAlpha,
                cornerRadius: DesignTokens.Find.matchRadius,
                borderWidth: DesignTokens.Find.matchBorderWidth
            )
            controller.onHighlightsChanged = { [weak self] session in
                self?.applyFind(session)
            }
            findController = controller
        }
        return findController
    }

    /// True when the selection has at least one character. The Edit menu uses
    /// it to decide whether Copy is available.
    public var hasSelection: Bool {
        !(selectionText()?.isEmpty ?? true)
    }

    /// View > Scroll to Top. The daemon clamps to the retained history, so the
    /// app never invents a scroll position.
    public func scrollToTop() {
        guard streamID != 0 else { return }
        scroll.update(
            viewportLines: viewportRows,
            totalLines: Self.scrollbackLineCeiling
        )
        scroll.jumpToTop()
        do {
            try client.scroll(streamID: streamID, kind: .top)
        } catch let error as DavinciClientError {
            onError?(error)
        } catch {
            onError?(.status(DAVINCI_NOT_CONNECTED.rawValue))
        }
        lastSentScroll = Int(scroll.target.rounded())
    }

    /// View > Scroll to Bottom. Typing and new output also return here.
    public func scrollToBottom() {
        guard streamID != 0 else { return }
        do {
            try client.scroll(streamID: streamID, kind: .bottom)
        } catch let error as DavinciClientError {
            onError?(error)
        } catch {
            onError?(.status(DAVINCI_NOT_CONNECTED.rawValue))
        }
        scroll.jumpToBottom()
        lastSentScroll = 0
    }

    /// View > Scroll Page Up and Scroll Page Down.
    public func scrollPage(up: Bool) {
        scrollTerminal(byLines: Double(viewportRows) * (up ? 1 : -1))
    }

    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(copy(_:)):
            return !(selectionText()?.isEmpty ?? true)
        case #selector(paste(_:)):
            return streamID != 0 && !(Clipboard.string()?.isEmpty ?? true)
        case #selector(selectAll(_:)):
            return streamID != 0 && !retained.lines.isEmpty
        case #selector(showFind(_:)), #selector(findNext(_:)), #selector(findPrevious(_:)):
            return streamID != 0
        case #selector(useSelectionForFind(_:)):
            return streamID != 0 && !(selectionText()?.isEmpty ?? true)
        default:
            return true
        }
    }

    // MARK: - Selection

    public func beginSelection(at cell: TerminalMouseCell, clickCount: Int) {
        beginSelection(at: cell, clickCount: clickCount, modifiers: [])
    }

    public func beginSelection(
        at cell: TerminalMouseCell,
        clickCount: Int,
        modifiers: TerminalModifiers
    ) {
        guard let point = content.point(at: cell) else { return }
        var gestureModifiers: SelectionGestureModifiers = []
        if modifiers.contains(.shift) { gestureModifiers.insert(.shift) }
        if modifiers.contains(.option) { gestureModifiers.insert(.block) }
        selection.begin(
            at: point,
            clickCount: clickCount,
            modifiers: gestureModifiers,
            in: retained.lines
        )
        updateSelectionHighlights()
    }

    public func extendSelection(to cell: TerminalMouseCell) {
        guard let point = content.point(at: cell) else { return }
        selection.drag(to: point, in: retained.lines)
        updateSelectionHighlights()
    }

    public func endSelection(at cell: TerminalMouseCell) {
        if let point = content.point(at: cell) {
            selection.drag(to: point, in: retained.lines)
        }
        selection.endDrag()
        updateSelectionHighlights()
        if copiesOnSelect {
            copy(nil)
        }
    }

    private func selectionText() -> String? {
        selection.text(in: retained.lines)
    }

    private func updateSelectionHighlights() {
        let ranges = selection.ranges(in: retained.lines)
        let highlights = content.selectionHighlights(forRanges: ranges)
        if surface.selectionHighlights != highlights {
            surface.selectionHighlights = highlights
        }
    }

    // MARK: - Scrollback

    /// How far above the live bottom the viewport sits, in lines. Zero means
    /// the view follows live output.
    public var scrollbackDistance: Double { scroll.target }

    /// The scroll model's line ceiling. The mirror clamps every request to
    /// its real scrollback; the model needs a roomy upper bound so a wheel
    /// can cross history the mirror has not delivered as a frame yet. The
    /// grid never draws a scrollbar, so this is bookkeeping only.
    private static let scrollbackLineCeiling = 1_000_000

    /// The rows a wheel step counts against. A frame reports the live grid;
    /// before the first frame the measured view is the best estimate.
    private var viewportRows: Int {
        if content.viewportRows > 0 { return content.viewportRows }
        return measuredViewSize().rows
    }

    public func scrollTerminal(byLines lines: Double) {
        guard lines.isFinite, !mouse.alternateScreen else { return }
        scroll.update(
            viewportLines: viewportRows,
            totalLines: Self.scrollbackLineCeiling
        )
        scroll.scroll(byLines: lines)
        guard streamID != 0 else { return }
        applyScrollTarget()
    }

    /// The offset a resize keeps: a live view stays pinned to the bottom, a
    /// scrolled view keeps its top line, and the result never passes the
    /// content limit. Exposed so the resize contract is testable without a
    /// daemon.
    public static func resizedScrollOffset(
        target: Double,
        oldViewportRows: Int,
        newViewportRows: Int,
        maxOffset: Double
    ) -> Double {
        guard target.isFinite, maxOffset.isFinite else { return 0 }
        guard target > 0.000_001 else { return 0 }
        let oldRows = max(1, oldViewportRows)
        let newRows = max(1, newViewportRows)
        // The top line stays put, so a taller viewport hides fewer lines
        // below it and a shorter one hides more.
        let anchored = target + Double(oldRows - newRows)
        return min(max(0, anchored), max(0, maxOffset))
    }

    private func clampScrollAfterResize(height: CGFloat) {
        let metrics = surface.renderer.metrics
        let newRows = max(1, Int(height / max(1, metrics.cellHeight)))
        let oldRows = max(1, scroll.viewportLines)
        let ceiling = Self.scrollbackLineCeiling
        let resized = Self.resizedScrollOffset(
            target: scroll.target,
            oldViewportRows: oldRows,
            newViewportRows: newRows,
            maxOffset: Double(max(0, ceiling - newRows))
        )
        scroll.reset(viewportLines: newRows, totalLines: ceiling)
        scroll.scroll(toOffset: resized)
        // The mirror keeps its own position across a resize; from here the
        // next wheel step is measured from the same anchored row.
        lastSentScroll = Int(resized.rounded())
    }

    private func applyScrollTarget() {
        let desired = Int(scroll.target.rounded())
        guard desired != lastSentScroll else { return }
        let delta = desired - lastSentScroll
        let direction: TerminalScrollKind = delta > 0 ? .up : .down
        do {
            try client.scroll(
                streamID: streamID,
                kind: direction,
                value: Int32(clamping: abs(delta))
            )
            lastSentScroll = desired
        } catch let error as DavinciClientError {
            onError?(error)
        } catch {
            onError?(.status(DAVINCI_NOT_CONNECTED.rawValue))
        }
    }

    private func jumpToBottomIfNeeded() {
        guard streamID != 0, !scroll.isAtBottom else { return }
        do {
            try client.scroll(streamID: streamID, kind: .bottom)
            scroll.jumpToBottom()
            lastSentScroll = 0
        } catch let error as DavinciClientError {
            onError?(error)
        } catch {
            onError?(.status(DAVINCI_NOT_CONNECTED.rawValue))
        }
    }

    // MARK: - Find

    public var findContentVersion: UInt64 { contentVersion }

    public func findContentLines() -> [FindLine] {
        retained.lines.map(FindLine.init(line:))
    }

    private func applyFind(_ session: FindSession) {
        // Dim the grid only while there is something to point at. The state
        // sticks through an incremental scan, so typing does not flash the
        // dim on and off between keystrokes; it clears when the query is
        // empty or the finished scan has no matches.
        if session.query.isEmpty {
            findDimmed = false
        } else if !session.matches.isEmpty {
            findDimmed = true
        } else if !session.isSearching {
            findDimmed = false
        }
        surface.isFindActive = findController?.isVisible == true && findDimmed
        let highlights = content.findHighlights(for: session)
        if surface.findHighlights != highlights {
            surface.findHighlights = highlights
        }
    }

    private func scheduleFindRefresh() {
        guard findController?.isVisible == true, !pendingFindRefresh else { return }
        pendingFindRefresh = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingFindRefresh = false
            self.findController?.contentDidChange()
        }
    }

    // MARK: - PasteSink

    public func sendPaste(_ chunk: PasteChunk) {
        guard streamID != 0 else { return }
        lastPasteChunkCount += 1
        surface.noteInputActivity()
        do {
            try client.sendPaste(
                streamID: streamID,
                pasteID: chunk.id,
                text: chunk.text,
                isLast: chunk.isLast
            )
        } catch let error as DavinciClientError {
            onError?(error)
        } catch {
            onError?(.status(DAVINCI_NOT_CONNECTED.rawValue))
        }
    }

    // MARK: - TerminalFrameSource

    public func acquireFrame() -> TerminalFrame? {
        guard streamID != 0,
              let acquired = client.acquireTerminalFrame(streamID: streamID)
        else { return nil }
        dirtyRows = acquired.1
        apply(frame: acquired.0)
        if let title = client.programTitleBytes(streamID: streamID) {
            updateProgramTitle(title)
        }
        return acquired.0
    }

    private func updateProgramTitle(_ bytes: [UInt8]) {
        guard bytes != programTitleBytes else { return }
        programTitleBytes = bytes
        onProgramTitleChanged?(bytes.isEmpty ? nil : String(decoding: bytes, as: UTF8.self))
    }

    public func releaseFrame() {}

    private func apply(frame: TerminalFrame) {
        let next = TerminalFrameContent(frame: frame)
        mouse.alternateScreen = frame.screen == .alternate
        surface.scrollsHistory = frame.screen != .alternate
        surface.mouseReportingEnabled = mouse.tracking.reportsButtons
        guard next != content else { return }
        content = next
        if retained.merge(next.lines) {
            contentVersion &+= 1
        }
        scroll.update(
            viewportLines: max(1, next.viewportRows),
            totalLines: Self.scrollbackLineCeiling
        )
        updateSelectionHighlights()
        scheduleFindRefresh()
    }

    private func resetInteraction() {
        content = .empty
        contentVersion &+= 1
        retained.removeAll()
        selection.clear()
        scroll = ScrollModel(viewportLines: 0, totalLines: 0)
        lastSentScroll = 0
        lastPasteChunkCount = 0
        surface.selectionHighlights = []
        surface.findHighlights = []
        surface.isFindActive = false
        surface.scrollsHistory = true
        findController?.hide()
    }

    private func mouseGeometry() -> TerminalMouseGeometry? {
        let bounds = surface.bounds
        guard !bounds.isEmpty else { return nil }
        let metrics = surface.renderer.metrics
        let columns = content.columns > 0
            ? content.columns
            : max(1, Int(bounds.width / metrics.cellWidth))
        let rows = content.viewportRows > 0
            ? content.viewportRows
            : max(1, Int(bounds.height / metrics.cellHeight))
        return TerminalMouseGeometry(
            bounds: bounds,
            columns: columns,
            rows: rows,
            cellWidth: metrics.cellWidth,
            cellHeight: metrics.cellHeight
        )
    }

    // MARK: - TerminalInputSink

    public func send(_ event: TerminalInputEvent) {
        guard streamID != 0 else { return }
        surface.noteInputActivity()
        jumpToBottomIfNeeded()
        do {
            switch event {
            case .text(let text):
                try client.sendText(streamID: streamID, text: text)
            case .key(let key):
                try client.sendKey(streamID: streamID, event: key)
            }
        } catch let error as DavinciClientError {
            onError?(error)
        } catch {
            onError?(.status(DAVINCI_NOT_CONNECTED.rawValue))
        }
    }
}

extension TerminalPaneView: WorkspacePaneFocusable {
    public func workspacePaneFocusChanged(_ focused: Bool) {
        surface.isCursorFocused = focused
    }

    /// The card draws the paper for the whole card; the grid stays clear so
    /// the header and the cells read as one surface. Text, ANSI, cursor and
    /// selection colours do not change.
    public func workspacePanePaperChanged(_ paper: NSColor, bodyAlpha: CGFloat) {
        if surface.surfaceColor != paper {
            surface.surfaceColor = paper
        }
        if surface.backgroundAlpha != bodyAlpha {
            surface.backgroundAlpha = bodyAlpha
        }
    }
}

extension WorkspaceChrome {
    /// Workspace cannot import the tokens, so the app hands them over before
    /// the first pane card is built. A pane exists before its workspace, so
    /// the pane is where that happens; repeat calls are cheap and idempotent.
    @MainActor static func installDesignTokens() {
        guard !installed else { return }
        installed = true
        let tokens = DesignTokens.self
        current = WorkspaceChrome(
            headerFont: tokens.Font.paneTitle,
            subtitleFont: tokens.Font.body,
            titleToPath: tokens.Space.titleToPath,
            textGap: tokens.Space.s,
            titleMark: tokens.Space.paneTitleMark,
            headerControls: tokens.Space.headerControls,
            controlSize: tokens.Height.paneControl,
            symbolPointSize: tokens.Icon.paneControl,
            programIconSize: tokens.Icon.paneProgram,
            windowButtonGap: tokens.Space.windowButtonClearance,
            paneInset: tokens.Space.paneInset,
            paneGap: tokens.Space.paneGap,
            paneRadius: tokens.Radius.pane,
            paneHeaderHeight: tokens.Height.paneHeader,
            panePadding: tokens.Space.panePadding,
            paneContentGap: tokens.Space.paneContentGap,
            focusDim: tokens.Focus.inactiveDim,
            focusDuration: tokens.Motion.focus.duration,
            structuralDuration: tokens.Motion.structural.duration,
            cardCloseScale: tokens.Motion.cardCloseScale,
            focusVeil: tokens.Focus.veil,
            windowBaseAlpha: tokens.Surface.windowBaseAlpha,
            panePaper: tokens.Surface.pane,
            focusedPaper: tokens.Surface.paneFocused,
            paneTintAlpha: tokens.Surface.paneGlassTint,
            paneGlassTintAlpha: tokens.Glass.paneTintAlpha,
            paneGlassFocusTintStep: tokens.Glass.paneFocusTintAlphaStep,
            makePaneSurface: { content, radius, tint in
                GlassSurface.makePane(content: content, cornerRadius: radius, tint: tint)
            },
            headerControlHover: tokens.Fill.headerControlHover,
            headerControlPressed: tokens.Fill.headerControlPressed,
            headerControlHoverIncreaseContrast: tokens.Fill.headerControlHoverIncreaseContrast,
            headerControlPressedIncreaseContrast: tokens.Fill.headerControlPressedIncreaseContrast,
            applyEdge: { view, draws, increaseContrast in
                tokens.applyPaneEdge(
                    to: view,
                    showsEdge: draws,
                    increaseContrast: increaseContrast
                )
            }
        )
    }

    @MainActor private static var installed = false
}
