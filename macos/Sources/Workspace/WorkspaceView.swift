import AppKit

/// One card's structural motion, recorded for the workspace checks.
struct WorkspaceCardMotion: Equatable, Sendable {
    let pane: WorkspaceID
    let from: CGRect
    let to: CGRect
    let fadesIn: Bool
}

/// Draws the split tree, hosts one content view per pane, and turns divider
/// drags into throttled ratio and size updates. The daemon still owns the
/// tree, so `onAction` reports intent and the host replaces `splitLayout` from the
/// daemon's reply.
///
/// In card mode each split is a real `NSSplitView` and each pane is a card
/// inside a slot. The split view owns dragging, the resize cursor and the
/// accessible splitter, while the model keeps the ratios the daemon reports.
@MainActor
public final class SplitWorkspaceView: NSView {
    public private(set) var splitLayout: SplitLayout
    public var metricsProvider: (WorkspaceID) -> WorkspaceCellMetrics
    public var now: () -> TimeInterval

    public var onAction: ((WorkspaceAction) -> Void)?
    public var onLayoutChanged: ((SplitLayout) -> Void)?
    public var onPaneRemoved: ((WorkspaceID) -> Void)?

    /// Neither side of a divider may be dragged below this many points. The
    /// model's 0.05 ratio alone lets a wide window squeeze a pane to a sliver.
    /// The app installs `Size.paneMinimumWidth` and
    /// `Height.paneMinimumHeight`; zero leaves the model range.
    public var minimumPaneWidth: CGFloat = 0
    public var minimumPaneHeight: CGFloat = 0

    /// The minimum a pane's layout slot must keep, in view points.
    private var paneMinimum: WorkspacePaneMinimum {
        WorkspacePaneMinimum(
            width: Int(minimumPaneWidth.rounded(.up)),
            height: Int(minimumPaneHeight.rounded(.up))
        )
    }

    public var resizeSink: ((WorkspacePaneSize) -> Void)? {
        didSet { coalescer.send = resizeSink }
    }

    /// Tests turn this off and drive `drainResizes` themselves.
    public var isAutomaticResizeDraining = true

    /// Draws each pane as a card. Nil tiles content edge to edge with a
    /// single focus ring, which the geometry checks use.
    public var cardStyle: WorkspacePaneCardStyle? {
        didSet {
            guard cardStyle != oldValue else { return }
            rebuildCards()
        }
    }

    /// The fill behind each card's title line and content. Hosts set it to
    /// the terminal background so the title line and text read as one surface.
    public var paneBackgroundColor: NSColor = .textBackgroundColor {
        didSet {
            for card in cards.values {
                card.paneBackgroundColor = paneBackgroundColor
            }
        }
    }

    /// `pane.dimInactive`: dim unfocused panes while two or more are visible.
    public var dimsInactivePanes = true {
        didSet {
            guard dimsInactivePanes != oldValue else { return }
            for card in cards.values {
                card.dimsInactivePanes = dimsInactivePanes
            }
        }
    }

    /// Glass draws the terminal paper over a system material; Paper paints it
    /// opaque. Reduce Transparency falls back to Paper at render time.
    public var paneMaterial: PaneMaterial = .glass {
        didSet {
            guard paneMaterial != oldValue else { return }
            for card in cards.values {
                card.paneMaterial = paneMaterial
            }
            needsLayout = true
        }
    }

    /// `pane.headerControls = always`: show every pane's header controls.
    public var headerControlsAlways = false {
        didSet {
            guard headerControlsAlways != oldValue else { return }
            for card in cards.values {
                card.headerControlsAlways = headerControlsAlways
            }
        }
    }

    /// `pane.spacing`: the one gap around and between cards, or zero for
    /// compact flush panes split by the one device-pixel divider. Nil follows
    /// the installed tokens; a comfortable value keeps the inset, gap and
    /// divider equal.
    public var paneGap: CGFloat? {
        didSet {
            guard paneGap != oldValue else { return }
            refreshHeaderMetrics()
            updateFrames()
        }
    }

    /// The compact divider is one device pixel (`Line.compactDivider`).
    /// Workspace cannot import the token module; one device pixel is the
    /// invariant the token records.
    private static let compactDividerPixels: CGFloat = 1

    /// Test access: the backing scale the compact divider is measured at, so
    /// the hairline can be checked at 1× and 2× offscreen.
    var backingScaleForCheck: CGFloat? {
        didSet {
            guard backingScaleForCheck != oldValue else { return }
            updateFrames()
        }
    }

    private var backingScale: CGFloat {
        if let scale = backingScaleForCheck, scale > 0 { return scale }
        if let scale = window?.backingScaleFactor, scale > 0 { return scale }
        if let scale = NSScreen.main?.backingScaleFactor, scale > 0 { return scale }
        return 1
    }

    private var isCompactSpacing: Bool { paneGap == 0 }

    /// `pane.dimAmount`: the veil alpha over an unfocused pane. Nil follows
    /// the installed token.
    public var dimAmount: CGFloat? {
        didSet {
            guard dimAmount != oldValue else { return }
            for card in cards.values {
                card.dimAmount = dimAmount
            }
        }
    }

    /// The pre-v2 name for reading the old `pane.translucent` value: true is
    /// Glass, false is Paper. New callers set `paneMaterial`.
    public var translucentPanes: Bool {
        get { paneMaterial == .glass }
        set { paneMaterial = newValue ? .glass : .paper }
    }

    /// Supplies each pane's header. Call `refreshHeaders` when it changes.
    public var headerProvider: ((WorkspaceID) -> WorkspacePaneHeader)? {
        didSet { refreshHeaders() }
    }

    /// A header control was used. The host routes it like the matching menu
    /// command, after focusing the pane.
    public var onHeaderCommand: ((WorkspaceID, WorkspacePaneHeaderCommand) -> Void)?

    /// The standard window buttons' union frame in this view's coordinates.
    /// The host re-measures it whenever the title bar can have moved and
    /// passes nil while the window is in full screen.
    public var windowButtonsFrame: NSRect? {
        didSet {
            guard windowButtonsFrame != oldValue else { return }
            updateFrames()
        }
    }

    private let coalescer: PaneResizeCoalescer
    private let zoomHost = NSView(frame: .zero)
    /// The window base: a behind-window material that gives the gutter the
    /// wallpaper tint and quiets itself when the window is inactive.
    private let material = NSVisualEffectView()
    /// A token fill behind the material for offscreen renders, where
    /// WindowServer cannot draw a material. `NSBox` draws it through the
    /// normal view tree, so `cacheDisplay` includes it too.
    private let windowBaseForCheck = NSBox()
    private var contentViews: [WorkspaceID: NSView] = [:]
    private var placeholders: [WorkspaceID: WorkspacePanePlaceholderView] = [:]
    private var pendingRatios: [WorkspaceID: Double] = [:]
    private var lastRatioDrain: TimeInterval = -.infinity
    private var resizeTimer: Timer?
    private var dragEndTimer: Timer?
    private var cards: [WorkspaceID: WorkspacePaneCardView] = [:]
    private var slots: [WorkspaceID: WorkspacePaneSlotView] = [:]
    /// The card state before a structural change, kept so the cards can move
    /// from where they were drawn, including an interrupted animation.
    private struct StructuralStart {
        var frames: [WorkspaceID: NSRect]
        var cards: [WorkspaceID: WorkspacePaneCardView]
        var closing: Set<WorkspaceID>
    }
    private(set) var lastStructuralMotions: [WorkspaceID: WorkspaceCardMotion] = [:]
    private var structuralClosingCards: [WorkspaceID: WorkspacePaneCardView] = [:]
    private var splitViews: [WorkspaceID: WorkspaceSplitView] = [:]
    private var rootSplitView: WorkspaceSplitView?
    private var treeSignature: [WorkspaceID] = []
    private var hasBuiltTree = false
    fileprivate var isLayingOutSplitTree = false
    fileprivate var isSimulatingDividerDragForCheck = false
    private var isDraggingDivider = false
    /// The split the pointer is moving. Its frames belong to AppKit for the
    /// duration of the drag; re-applying the model position from inside the
    /// split view's resize callback would fight the drag and warn.
    private var activeDragSplit: WorkspaceID?
    private var hasLaidOutCards = false
    private var isFullScreen = false
    /// A test renders the full-screen layout without entering a real space,
    /// so the window's style must not undo it when the fixture attaches.
    private var forcedFullScreenForCheck = false
    /// The header row's centre below a card's top edge, measured from AppKit's
    /// window buttons. It is kept through full screen and before a first
    /// measurement the token height supplies it.
    private var measuredHeaderCentre: CGFloat?

    public init(
        frame: NSRect = .zero,
        splitLayout: SplitLayout,
        metricsProvider: @escaping (WorkspaceID) -> WorkspaceCellMetrics = { _ in .standard },
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.splitLayout = splitLayout
        self.metricsProvider = metricsProvider
        self.now = now
        self.coalescer = PaneResizeCoalescer()
        super.init(frame: frame)
        coalescer.send = { [weak self] size in
            self?.resizeSink?(size)
        }
        material.material = .windowBackground
        material.blendingMode = .behindWindow
        // The cards keep the same tone when the window is inactive, so the
        // window base must not fall back to the flat inactive fill either.
        material.state = .active
        // The window's Surface.window background shows through the material at
        // this alpha so the gap takes the token tone while keeping a little
        // of the system material's wallpaper tint.
        material.alphaValue = WorkspaceChrome.current.windowBaseAlpha
        material.autoresizingMask = [.width, .height]
        addSubview(material)
        zoomHost.isHidden = true
        // The host is placed by frame; a generated autoresizing constraint
        // from a zero-size view would pin the window to its current size.
        zoomHost.translatesAutoresizingMaskIntoConstraints = false
        addSubview(zoomHost)
        updateFrames()
    }

    /// Full screen keeps the same gap around the panes; only the window-button
    /// logic switches off because the system takes the buttons back.
    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didEnterFullScreenNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didExitFullScreenNotification, object: nil)
        guard let window else { return }
        for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowFullScreenChanged(_:)), name: name, object: window
            )
        }
        setFullScreen(forcedFullScreenForCheck || window.styleMask.contains(.fullScreen))
        updateFrames()
    }

    /// A move between displays at another scale redraws the compact divider
    /// as one device pixel and snaps its position again.
    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateFrames()
    }

    @objc private func windowFullScreenChanged(_ note: Notification) {
        guard !forcedFullScreenForCheck else { return }
        setFullScreen(window?.styleMask.contains(.fullScreen) ?? false)
    }

    private func setFullScreen(_ fullScreen: Bool) {
        guard fullScreen != isFullScreen else { return }
        isFullScreen = fullScreen
        updateFrames()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        nil
    }

    public override var isFlipped: Bool { true }

    public override func layout() {
        super.layout()
        material.frame = bounds
        updateFrames()
    }

    public override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        _ = drainResizes(force: true)
    }

    public override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            stopResizeTimer()
            stopDragEndTimer()
            NotificationCenter.default.removeObserver(self, name: NSWindow.didEnterFullScreenNotification, object: nil)
            NotificationCenter.default.removeObserver(self, name: NSWindow.didExitFullScreenNotification, object: nil)
        }
        super.viewWillMove(toWindow: newWindow)
    }

    // MARK: - Public state

    public var focusedPaneID: WorkspaceID {
        splitLayout.focus
    }

    /// True when focus is shown: in card mode two or more panes are visible,
    /// so the unfocused cards carry the focus veil.
    public var isFocusRingVisible: Bool {
        cardStyle != nil
            && splitLayout.visiblePaneCount > 1
            && cards[splitLayout.focus]?.isHidden == false
    }

    /// The rectangle a pane's program is sized to: its placement, less the
    /// gutter and header in card mode.
    public func contentRect(for placement: WorkspacePanePlacement) -> WorkspaceRect {
        guard let style = effectiveCardStyle else { return placement.rect }
        return cardBodyRect(placement, style: style)
    }

    public func panePlacements() -> [WorkspacePanePlacement] {
        WorkspaceGeometry.panes(of: splitLayout, in: viewport, minimum: paneMinimum)
    }

    public func dividerPlacements() -> [WorkspaceDividerPlacement] {
        WorkspaceGeometry.dividers(of: splitLayout, in: viewport, minimum: paneMinimum)
    }

    public func paneContentView(_ pane: WorkspaceID) -> NSView? {
        contentViews[pane]
    }

    /// Replace the mirror after a daemon reply. This never reports an action.
    public func setLayout(_ newLayout: SplitLayout) {
        let previous = splitLayout
        splitLayout = newLayout
        let start = makeStructuralStart(previous: previous)
        discardRemovedPanes(previous: previous)
        prunePendingRatios()
        updateFrames(animated: start != nil, start: start)
        onLayoutChanged?(splitLayout)
    }

    public func setContentView(_ view: NSView?, for pane: WorkspaceID) {
        if let view {
            if let old = contentViews[pane], old !== view {
                old.removeFromSuperview()
            }
            contentViews[pane] = view
            placeholders[pane]?.removeFromSuperview()
            placeholders[pane] = nil
            if cardStyle != nil, let paneModel = splitLayout.pane(pane) {
                card(for: paneModel).setBody(view)
            } else {
                // Content sits behind every divider, even when it is installed
                // after the split view was laid out.
                addSubview(view, positioned: .above, relativeTo: material)
            }
        } else {
            contentViews[pane]?.removeFromSuperview()
            contentViews[pane] = nil
        }
        updateFrames()
    }

    // MARK: - Actions

    @discardableResult
    public func splitPane(
        _ pane: WorkspaceID,
        direction: WorkspaceDirection,
        newPane: WorkspaceID,
        splitID: WorkspaceID = .random(),
        kind: WorkspacePaneKind = .terminal
    ) throws -> WorkspaceID {
        let previous = splitLayout
        let result = try splitLayout.split(
            pane,
            direction: direction,
            newPane: newPane,
            splitID: splitID,
            kind: kind
        )
        changed(from: previous, action: .split(
            pane: pane,
            direction: direction,
            newPane: newPane,
            split: splitID,
            kind: kind
        ))
        return result
    }

    public func closePane(_ pane: WorkspaceID) throws {
        let previous = splitLayout
        try splitLayout.close(pane)
        changed(from: previous, action: .close(pane: pane))
    }

    public func closeFocusedPane() throws {
        try closePane(splitLayout.focus)
    }

    public func focusPane(_ pane: WorkspaceID) {
        let previous = splitLayout
        guard (try? splitLayout.focus(pane)) != nil else { return }
        changed(from: previous, action: .focus(pane: pane))
    }

    @discardableResult
    public func focus(direction: WorkspaceDirection) -> Bool {
        let previous = splitLayout
        guard splitLayout.focus(direction: direction) else { return false }
        changed(from: previous, action: .focusDirection(direction))
        return true
    }

    public func setZoom(_ value: Bool) {
        let previous = splitLayout
        splitLayout.setZoom(value)
        guard splitLayout != previous else { return }
        changed(from: previous, action: .setZoom(splitLayout.zoomed))
    }

    public func equalize() {
        let previous = splitLayout
        splitLayout.equalize()
        guard splitLayout != previous else { return }
        changed(from: previous, action: .equalize)
    }

    /// A real `NSSplitView` moved its divider. The model and the daemon sizes
    /// follow; the split view has already laid out its child frames.
    fileprivate func splitDividerMoved(_ split: WorkspaceID, to ratio: Double) {
        let clamped = clampedRatio(split, ratio: ratio)
        guard let current = splitLayout.splitNode(split)?.ratio, abs(current - clamped) > 0.0005 else { return }
        do {
            try splitLayout.setRatio(split, ratio: clamped)
        } catch {
            return
        }
        isDraggingDivider = true
        // AppKit has already moved the two slots to the pointer's position.
        // Do not set the divider from the model inside this callback; the
        // model follows the drag, not the other way round.
        activeDragSplit = split
        pendingRatios[split] = clamped
        updateFrames()
        scheduleResizeTimer()
        scheduleDragEndTimer()
    }

    /// Clamps the model ratio and keeps the minimum pane extent on both sides.
    /// Width and height have their own minimums, so a short or narrow pane is
    /// refused in the axis that would be squeezed. A view too small for two
    /// minimums falls back to the model range so the divider still moves.
    private func clampedRatio(_ split: WorkspaceID, ratio: Double) -> Double {
        let modelClamped = min(
            max(ratio.isFinite ? ratio : 0.5, WorkspaceLimits.minRatio),
            WorkspaceLimits.maxRatio
        )
        guard let divider = dividerPlacements().first(where: { $0.split == split }) else {
            return modelClamped
        }
        let isHorizontal = divider.axis == .horizontal
        let extent = isHorizontal
            ? CGFloat(divider.splitBounds.width)
            : CGFloat(divider.splitBounds.height)
        let minimum = isHorizontal ? minimumPaneWidth : minimumPaneHeight
        guard extent > 0, minimum > 0 else { return modelClamped }
        let minimumRatio = Double(minimum) / Double(extent)
        let lower = max(WorkspaceLimits.minRatio, minimumRatio)
        let upper = min(WorkspaceLimits.maxRatio, 1 - minimumRatio)
        guard lower <= upper else { return modelClamped }
        return min(max(modelClamped, lower), upper)
    }

    /// Moves a divider's local mirror immediately. Program-facing sizes and the
    /// ratio request stay coalesced, so a 120 Hz drag does not become a storm.
    public func previewDividerRatio(_ split: WorkspaceID, ratio: Double) {
        let clamped = clampedRatio(split, ratio: ratio)
        do {
            try splitLayout.setRatio(split, ratio: clamped)
        } catch {
            return
        }
        pendingRatios[split] = clamped
        updateFrames()
        scheduleResizeTimer()
    }

    public func endDividerDrag() {
        isDraggingDivider = false
        activeDragSplit = nil
        stopDragEndTimer()
        _ = drainResizes(force: true)
        onLayoutChanged?(splitLayout)
    }

    @discardableResult
    public func drainResizes(at time: TimeInterval? = nil, force: Bool = false) -> Int {
        let moment = time ?? now()
        let sent = coalescer.drain(at: moment, force: force)
        sendPendingRatios(at: moment, force: force)
        if coalescer.hasPending || !pendingRatios.isEmpty {
            scheduleResizeTimer()
        } else {
            stopResizeTimer()
        }
        return sent
    }

    public func flushResizes() {
        _ = drainResizes(force: true)
    }

    // MARK: - Frames and sizes

    private var viewport: WorkspaceViewport {
        WorkspaceViewport(
            width: Int(bounds.width.rounded(.down)),
            height: Int(bounds.height.rounded(.down))
        )
    }

    private func changed(from previous: SplitLayout, action: WorkspaceAction) {
        let start = makeStructuralStart(previous: previous)
        discardRemovedPanes(previous: previous)
        prunePendingRatios()
        updateFrames(animated: start != nil, start: start)
        onLayoutChanged?(splitLayout)
        onAction?(action)
    }

    /// A split can disappear while its drag is still coalescing. Drop that
    /// stale intent so a daemon reply never receives a ratio for a missing split.
    private func prunePendingRatios() {
        for split in pendingRatios.keys where splitLayout.splitNode(split) == nil {
            pendingRatios[split] = nil
        }
    }

    private func discardRemovedPanes(previous: SplitLayout) {
        let current = Set(splitLayout.paneIDs)
        for pane in previous.paneIDs where !current.contains(pane) {
            if let slot = slots.removeValue(forKey: pane) {
                slot.removeFromSuperview()
            }
            if let card = cards.removeValue(forKey: pane) {
                card.body?.removeFromSuperview()
                card.removeFromSuperview()
            } else {
                contentViews[pane]?.removeFromSuperview()
                placeholders[pane]?.removeFromSuperview()
            }
            contentViews[pane] = nil
            placeholders[pane] = nil
            coalescer.forget(pane)
            onPaneRemoved?(pane)
        }
    }

    private func contentView(for pane: WorkspacePane) -> NSView {
        if let view = contentViews[pane.id] {
            return view
        }
        if let placeholder = placeholders[pane.id] {
            return placeholder
        }
        let placeholder = WorkspacePanePlaceholderView(pane: pane)
        placeholders[pane.id] = placeholder
        if cardStyle != nil {
            card(for: pane).setBody(placeholder)
        } else {
            addSubview(placeholder, positioned: .above, relativeTo: material)
        }
        return placeholder
    }

    private func updateFrames(animated: Bool = false, start: StructuralStart? = nil) {
        refreshHeaderMetrics()
        let size = viewport
        let placements = WorkspaceGeometry.panes(of: splitLayout, in: size, minimum: paneMinimum)
        let visible = Set(placements.map(\.pane))

        if let style = effectiveCardStyle {
            updateSplitTree(style: style)
            let appearing = start.map { st in
                Set(placements.map(\.pane)).subtracting(Set(st.frames.keys))
            } ?? []
            updateCards(placements, style: style, animated: animated, appearing: appearing)
            layoutSplitTree(placements, style: style)
            for slot in slots.values {
                slot.layoutSubtreeIfNeeded()
            }
            if let start {
                animateStructuralChange(start)
            }
            finishUpdate(placements, size: size, sizeRect: { [self] placement in
                cardBodyRect(placement, style: style)
            })
            return
        }

        for placement in placements {
            guard let pane = splitLayout.pane(placement.pane) else { continue }
            let view = contentView(for: pane)
            view.frame = nsRect(placement.rect)
            view.isHidden = false
        }
        for (pane, view) in contentViews where !visible.contains(pane) {
            view.isHidden = true
        }
        for (pane, view) in placeholders where !visible.contains(pane) {
            view.isHidden = true
        }

        finishUpdate(placements, size: size, sizeRect: { $0.rect })
    }

    private func finishUpdate(
        _ placements: [WorkspacePanePlacement],
        size: WorkspaceViewport,
        sizeRect: (WorkspacePanePlacement) -> WorkspaceRect
    ) {
        for placement in placements {
            let metrics = metricsProvider(placement.pane)
            guard metrics.cellWidth > 0, metrics.cellHeight > 0 else { continue }
            coalescer.request(
                WorkspacePaneSize(pane: placement.pane, rect: sizeRect(placement), metrics: metrics)
            )
        }
        for pane in coalescer.trackedPanes where !splitLayout.contains(pane) {
            coalescer.forget(pane)
        }
        if coalescer.hasPending || !pendingRatios.isEmpty {
            scheduleResizeTimer()
        }

        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Workspace")
        let count = placements.count
        setAccessibilityValue("\(count) pane\(count == 1 ? "" : "s")")
    }

    private func nsRect(_ rect: WorkspaceRect) -> NSRect {
        NSRect(x: CGFloat(rect.x), y: CGFloat(rect.y), width: CGFloat(rect.width), height: CGFloat(rect.height))
    }

    // MARK: - Cards and splits

    public func refreshHeaders() {
        guard let headerProvider else { return }
        for (pane, card) in cards {
            card.apply(header: headerProvider(pane), zoomed: splitLayout.zoomed)
        }
    }

    /// One pane's header, for a change that touches only that pane, such as
    /// its program retitling itself on every frame.
    public func refreshHeader(for pane: WorkspaceID) {
        guard let headerProvider, let card = cards[pane] else { return }
        card.apply(header: headerProvider(pane), zoomed: splitLayout.zoomed)
    }

    private func isStructuralChange(from previous: SplitLayout) -> Bool {
        previous.paneIDs != splitLayout.paneIDs
            || previous.zoomed != splitLayout.zoomed
            || previous.focus != splitLayout.focus
            || previous.visiblePaneCount != splitLayout.visiblePaneCount
    }

    private var canAnimate: Bool {
        window != nil && !inLiveResize && !isDraggingDivider && hasLaidOutCards
    }

    /// Full screen changes only the window-button logic: the system owns the
    /// buttons again, while the cards keep the same gap on every edge.
    /// Compact (zero gap) makes the cards flush and square, separated by one
    /// device-pixel divider; the window's own corner clips their outer edges.
    private var effectiveCardStyle: WorkspacePaneCardStyle? {
        guard var style = cardStyle else { return nil }
        if let paneGap {
            style.outerInset = paneGap
            style.topInset = paneGap
            if paneGap == 0 {
                style.gap = Self.compactDividerPixels / backingScale
                style.cornerRadius = 0
            } else {
                style.gap = paneGap
            }
        }
        if let centre = measuredHeaderCentre {
            style.headerHeight = centre * 2
        }
        return style
    }

    /// Read the buttons AppKit owns and derive the shared header centre from
    /// them. The card keeps the one window gap on every side, so the buttons
    /// only shape the header row, never the outer inset. Nothing is moved.
    private func refreshHeaderMetrics() {
        guard !isFullScreen,
              let buttons = windowButtonsFrame,
              let style = effectiveCardStyle
        else { return }
        measuredHeaderCentre = buttons.midY - style.topInset
    }

    /// The card for a pane, for offscreen chrome checks.
    func paneCard(_ pane: WorkspaceID) -> WorkspacePaneCardView? {
        cards[pane]
    }

    /// Test access: render the full-screen layout without a real space.
    func setFullScreenForCheck(_ value: Bool) {
        forcedFullScreenForCheck = value
        setFullScreen(value)
    }

    /// Test access: an offscreen render cannot show the behind-window
    /// material, so it paints the window base token instead.
    func setWindowBaseForCheck(_ color: NSColor?, appearance: NSAppearance) {
        material.isHidden = color != nil
        guard let color else {
            windowBaseForCheck.removeFromSuperview()
            return
        }
        windowBaseForCheck.frame = bounds
        windowBaseForCheck.autoresizingMask = [.width, .height]
        windowBaseForCheck.boxType = .custom
        windowBaseForCheck.titlePosition = .noTitle
        windowBaseForCheck.borderWidth = 0
        windowBaseForCheck.contentViewMargins = .zero
        windowBaseForCheck.isTransparent = false
        if windowBaseForCheck.superview == nil {
            addSubview(windowBaseForCheck, positioned: .below, relativeTo: material)
        }
        appearance.performAsCurrentDrawingAppearance {
            let resolved = color.usingColorSpace(.sRGB) ?? color
            windowBaseForCheck.fillColor = resolved
            wantsLayer = true
            layer?.backgroundColor = resolved.cgColor
        }
    }

    var isFullScreenForChecks: Bool { isFullScreen }

    /// Test access: the behind-window material's activity state. The cards
    /// and the gap keep one tone when the window resigns key.
    var windowBaseStateForCheck: NSVisualEffectView.State { material.state }

    /// Test access: a split view's divider coordinate in its own bounds.
    func dividerPositionForCheck(_ split: WorkspaceID) -> CGFloat? {
        splitViews[split]?.position
    }

    /// Test access: the extent a split view clamps its divider against.
    func splitExtentForCheck(_ split: WorkspaceID) -> CGFloat? {
        guard let view = splitViews[split] else { return nil }
        return view.isVertical ? view.bounds.width : view.bounds.height
    }

    /// Test access: move a divider as a pointer drag does. The delegate only
    /// counts a resize as a drag while the pointer is down, which a test
    /// cannot press, so the flag stands in for the button state.
    func simulateDividerDragForCheck(_ split: WorkspaceID, to position: CGFloat) {
        guard let view = splitViews[split] else { return }
        isSimulatingDividerDragForCheck = true
        defer { isSimulatingDividerDragForCheck = false }
        view.setPosition(view.snappedPosition(position), ofDividerAt: 0)
    }

    private func card(for pane: WorkspacePane) -> WorkspacePaneCardView {
        if let card = cards[pane.id] {
            return card
        }
        let card = WorkspacePaneCardView(
            pane: pane.id,
            kind: pane.kind,
            style: effectiveCardStyle ?? .standard
        )
        card.paneBackgroundColor = paneBackgroundColor
        card.dimsInactivePanes = dimsInactivePanes
        card.dimAmount = dimAmount
        card.paneMaterial = paneMaterial
        card.headerControlsAlways = headerControlsAlways
        let id = pane.id
        card.onActivate = { [weak self] in
            self?.activate(id)
        }
        card.onCommand = { [weak self] command in
            guard let self else { return }
            activate(id)
            onHeaderCommand?(id, command)
        }
        card.isHidden = true
        cards[pane.id] = card
        if let headerProvider {
            card.apply(header: headerProvider(pane.id), zoomed: splitLayout.zoomed)
        } else {
            card.apply(header: WorkspacePaneHeader(title: "Pane \(pane.id.shortPrefix)"), zoomed: splitLayout.zoomed)
        }
        return card
    }

    private func slot(for pane: WorkspacePane, style: WorkspacePaneCardStyle) -> WorkspacePaneSlotView {
        if let slot = slots[pane.id] {
            slot.style = style
            return slot
        }
        let slot = WorkspacePaneSlotView(pane: pane.id, card: card(for: pane), style: style)
        slots[pane.id] = slot
        return slot
    }

    /// Focus through the responder chain when the content can take it, so
    /// the host hears about the change exactly as it does for a click inside.
    private func activate(_ pane: WorkspaceID) {
        if let body = contentViews[pane], body.acceptsFirstResponder, let window {
            if window.firstResponder !== body {
                window.makeFirstResponder(body)
            }
        }
        if splitLayout.focus != pane {
            focusPane(pane)
        }
    }

    private func rebuildCards() {
        for split in splitViews.values {
            split.removeFromSuperview()
        }
        splitViews.removeAll()
        rootSplitView = nil
        treeSignature = []
        hasBuiltTree = false
        for slot in slots.values {
            slot.removeFromSuperview()
        }
        slots.removeAll()
        for card in cards.values {
            card.body?.removeFromSuperview()
            card.removeFromSuperview()
        }
        cards.removeAll()
        hasLaidOutCards = false
        for (pane, view) in contentViews {
            view.removeFromSuperview()
            if cardStyle != nil, let model = splitLayout.pane(pane) {
                card(for: model).setBody(view)
            } else {
                addSubview(view, positioned: .above, relativeTo: material)
            }
        }
        for (pane, view) in placeholders {
            view.removeFromSuperview()
            if cardStyle != nil, let model = splitLayout.pane(pane) {
                card(for: model).setBody(view)
            } else {
                addSubview(view, positioned: .above, relativeTo: material)
            }
        }
        updateFrames()
    }

    /// Rebuilds the split view hierarchy when the tree shape changes. Ratios,
    /// focus and zoom reuse the existing views.
    private func updateSplitTree(style: WorkspacePaneCardStyle) {
        let signature = Self.splitSignature(of: splitLayout.root)
        guard !hasBuiltTree || signature != treeSignature else {
            for split in splitViews.values {
                split.gap = style.gap
                split.drawsDivider = isCompactSpacing
                split.backingScale = backingScale
            }
            for slot in slots.values { slot.style = style }
            return
        }
        treeSignature = signature
        hasBuiltTree = true
        for split in splitViews.values {
            split.removeFromSuperview()
        }
        splitViews.removeAll()
        rootSplitView = nil

        switch splitLayout.root {
        case .pane(let pane):
            let slot = slot(for: pane, style: style)
            addSubview(slot, positioned: .below, relativeTo: zoomHost)
            slot.frame = bounds
        case .split(let split):
            let root = makeSplitView(split, style: style)
            rootSplitView = root
            addSubview(root, positioned: .below, relativeTo: zoomHost)
        }
    }

    /// Creates a split view and its whole subtree. The model's order is the
    /// subview order: `first` is the leading or top pane.
    private func makeSplitView(_ split: WorkspaceSplit, style: WorkspacePaneCardStyle) -> WorkspaceSplitView {
        let view = WorkspaceSplitView(
            split: split.id,
            gap: style.gap,
            drawsDivider: isCompactSpacing,
            backingScale: backingScale
        )
        view.workspace = self
        view.autosaveName = nil
        view.dividerStyle = .thin
        view.isVertical = split.axis == .horizontal
        view.autoresizingMask = [.width, .height]
        view.delegate = view
        splitViews[split.id] = view
        for child in [split.first, split.second] {
            switch child {
            case .pane(let pane):
                view.addArrangedSubview(slot(for: pane, style: style))
            case .split(let nested):
                view.addArrangedSubview(makeSplitView(nested, style: style))
            }
        }
        return view
    }

    private static func splitSignature(of node: WorkspaceNode) -> [WorkspaceID] {
        switch node {
        case .pane:
            return []
        case .split(let split):
            return [split.id] + splitSignature(of: split.first) + splitSignature(of: split.second)
        }
    }

    /// Applies the model's ratios to the real split views and moves the
    /// focused pane into the zoom host when one pane fills the workspace.
    private func layoutSplitTree(_ placements: [WorkspacePanePlacement], style: WorkspacePaneCardStyle) {
        isLayingOutSplitTree = true
        defer { isLayingOutSplitTree = false }
        if splitLayout.zoomed {
            guard let slot = slots[splitLayout.focus] else { return }
            rootSplitView?.isHidden = true
            zoomHost.isHidden = false
            zoomHost.frame = bounds
            if slot.superview !== zoomHost {
                zoomHost.addSubview(slot)
            }
            slot.frame = zoomHost.bounds
            return
        }

        zoomHost.isHidden = true
        zoomHost.frame = bounds
        if let focused = slots[splitLayout.focus], focused.superview === zoomHost {
            focused.removeFromSuperview()
            if let parentID = splitLayout.parentSplit(of: splitLayout.focus)?.id,
               let parent = splitViews[parentID] {
                let index = parentIndex(of: splitLayout.focus) ?? 0
                parent.insertArrangedSubview(focused, at: index)
            } else {
                addSubview(focused, positioned: .below, relativeTo: zoomHost)
            }
        }
        if let root = rootSplitView {
            root.isHidden = false
            root.frame = bounds
            let ratios = WorkspaceGeometry.clampedRatios(
                of: splitLayout,
                in: viewport,
                minimum: paneMinimum
            )
            applyPositions(root, ratios: ratios, style: style)
        } else if let pane = placements.first?.pane, let slot = slots[pane] {
            slot.frame = bounds
        }
    }

    /// Which side of its parent split the pane is on: 0 for `first`.
    private func parentIndex(of pane: WorkspaceID) -> Int? {
        guard let parent = splitLayout.parentSplit(of: pane) else { return nil }
        return parent.first.id == pane ? 0 : 1
    }

    private func applyPositions(
        _ split: WorkspaceSplitView,
        ratios: [WorkspaceID: Double],
        style: WorkspacePaneCardStyle
    ) {
        guard let model = splitLayout.splitNode(split.splitID) else { return }
        let extent = split.isVertical ? split.bounds.width : split.bounds.height
        guard extent > 0 else { return }
        // The model ratio is clamped for the current viewport so a resized
        // window cannot draw a pane below its readable minimum. The ratio is
        // still the split's own value; no other split reads or writes it.
        let ratio = ratios[model.id] ?? model.ratio
        let position = CGFloat(ratio) * extent - style.gap / 2
        // The dragged split is already where the pointer put it. Applying the
        // model ratio again from this resize callback rounds the slot frames
        // and can make the gap move under the pointer.
        if split.splitID != activeDragSplit {
            split.apply(position: position)
        }
        for child in [model.first, model.second] {
            if case .split(let nested) = child, let view = splitViews[nested.id] {
                applyPositions(view, ratios: ratios, style: style)
            }
        }
    }

    /// Re-attaches a slot that was zoomed, then hides the host.
    private func restoreZoomedSlot() {
        guard let slot = slots[splitLayout.focus], slot.superview === zoomHost else { return }
        slot.removeFromSuperview()
    }

    private func updateCards(
        _ placements: [WorkspacePanePlacement],
        style: WorkspacePaneCardStyle,
        animated requested: Bool,
        appearing: Set<WorkspaceID> = []
    ) {
        let animated = requested && canAnimate
        let visible = Set(placements.map(\.pane))

        for placement in placements {
            guard let pane = splitLayout.pane(placement.pane) else { continue }
            // A card that is playing its close animation is no longer in the
            // model; never re-show it from a layout pass.
            if structuralClosingCards[placement.pane] != nil { continue }
            let card = card(for: pane)
            if card.style != style {
                card.style = style
            }
            let slot = slot(for: pane, style: style)
            slot.edges = WorkspaceEdgeFlags(
                leading: placement.rect.x <= 0,
                trailing: placement.rect.maxX >= viewport.width,
                top: placement.rect.y <= 0,
                bottom: placement.rect.maxY >= viewport.height
            )
            slot.needsLayout = true
            _ = contentView(for: pane)
            // Appearing cards are shown by the structural animation; a zoom
            // that hides a card still fades it out here.
            card.isHidden = false
            // An appearing card is faded in by the structural animation; it
            // must not be painted once at full opacity before that starts.
            card.alphaValue = appearing.contains(placement.pane) ? 0 : 1
            card.dimsInactivePanes = dimsInactivePanes
            card.dimAmount = dimAmount
            card.paneMaterial = paneMaterial
            card.setFocus(
                placement.pane == splitLayout.focus,
                showsFocus: placements.count > 1,
                animated: hasLaidOutCards && window != nil
            )
        }

        var hiding: [WorkspacePaneCardView] = []
        for (pane, card) in cards where !visible.contains(pane) && !card.isHidden {
            if animated {
                hiding.append(card)
            } else {
                card.isHidden = true
            }
        }

        if animated, !hiding.isEmpty {
            WorkspaceMotion.animate(WorkspaceMotion.duration, {
                for card in hiding {
                    card.animator().alphaValue = 0
                }
            }, completion: { [weak self] in
                guard let self else { return }
                let visible = Set(self.panePlacements().map(\.pane))
                for card in hiding where !visible.contains(card.pane) {
                    card.isHidden = true
                    card.alphaValue = 1
                }
            })
        }
        if window != nil && !placements.isEmpty {
            hasLaidOutCards = true
        }
        updateWindowButtonInsets(placements, style: style)
    }


    // MARK: - Structural motion

    /// Captures where each visible card is drawn right now, including an
    /// in-flight animation, and the cards that the new layout closes. The
    /// caller takes this before `discardRemovedPanes`.
    private func makeStructuralStart(previous: SplitLayout) -> StructuralStart? {
        guard canAnimate, isStructuralChange(from: previous) else { return nil }
        var frames: [WorkspaceID: NSRect] = [:]
        var captured: [WorkspaceID: WorkspacePaneCardView] = [:]
        for (pane, card) in cards where !card.isHidden {
            frames[pane] = presentedFrame(of: card)
            captured[pane] = card
        }
        let closing = Set(previous.paneIDs).subtracting(Set(splitLayout.paneIDs))
        return StructuralStart(frames: frames, cards: captured, closing: closing)
    }

    /// The frame the card's layer is presenting, in the workspace's
    /// coordinates. Reading the presentation layer lets an interrupted
    /// animation retarget from where it is drawn, not from its model frame.
    private func presentedFrame(of card: NSView) -> NSRect {
        guard let superview = card.superview else {
            return card.convert(card.bounds, to: self)
        }
        guard let layer = card.layer, let presentation = layer.presentation() else {
            return card.convert(card.bounds, to: self)
        }
        return superview.convert(presentation.frame, to: self)
    }

    /// The first frame of a card that grows out of a split edge: a zero-width
    /// or zero-height rect on the edge shared with its sibling. The card's
    /// content is already at its final size and is revealed by the card's
    /// clipping, so no glyph ever reflows.
    private func appearingStartRect(for pane: WorkspaceID, final: NSRect) -> NSRect {
        guard let split = splitLayout.parentSplit(of: pane) else {
            return NSRect(x: final.minX, y: final.minY, width: 0, height: final.height)
        }
        let isFirst = split.first.id == pane
        switch split.axis {
        case .horizontal:
            return NSRect(
                x: isFirst ? final.maxX : final.minX,
                y: final.minY,
                width: 0,
                height: final.height
            )
        case .vertical:
            return NSRect(
                x: final.minX,
                y: isFirst ? final.maxY : final.minY,
                width: final.width,
                height: 0
            )
        }
    }

    /// Runs one structural change. Existing cards spring from their presented
    /// frame to the new one, a new card grows out of the split edge and fades
    /// in, and a closing card contracts a little while its siblings expand.
    private func animateStructuralChange(_ start: StructuralStart) {
        lastStructuralMotions.removeAll(keepingCapacity: true)
        structuralClosingCards.removeAll(keepingCapacity: true)
        let reduce = WorkspaceMotion.reduceMotion
        let visible = Set(panePlacements().map(\.pane))
        for (pane, card) in cards where visible.contains(pane) && !card.isHidden {
            guard let superview = card.superview else { continue }
            let finalFrame = card.convert(card.bounds, to: self)
            if let old = start.frames[pane] {
                let oldInSuper = superview.convert(old, from: self)
                guard !Self.rectsMatch(oldInSuper, card.frame) else { continue }
                if reduce {
                    removeStructuralAnimations(card)
                } else {
                    animate(card, from: oldInSuper, to: card.frame, fadeFrom: nil)
                }
                lastStructuralMotions[pane] = WorkspaceCardMotion(
                    pane: pane,
                    from: old,
                    to: finalFrame,
                    fadesIn: false
                )
            } else {
                // Start from the card's own final rect, a hair smaller. The
                // old zero-width slot start made a new pane span the gap for
                // one frame and then snap inward.
                let startRect = finalFrame.insetBy(
                    dx: finalFrame.width * 0.01,
                    dy: finalFrame.height * 0.01
                )
                let startInSuper = superview.convert(startRect, from: self)
                if reduce {
                    removeStructuralAnimations(card)
                    fade(card, to: 1, from: 0)
                } else {
                    animate(card, from: startInSuper, to: card.frame, fadeFrom: 0)
                }
                lastStructuralMotions[pane] = WorkspaceCardMotion(
                    pane: pane,
                    from: startRect,
                    to: finalFrame,
                    fadesIn: true
                )
            }
        }

        // A closed pane is gone in the same layout pass. Re-adding its old
        // card to animate it out painted the pane and its header controls for
        // a frame or two before the fade, which read as a flicker.
        for pane in start.closing {
            guard let card = start.cards[pane] else { continue }
            card.ignoresHitTesting = true
            card.removeFromSuperview()
        }
    }

    /// A zero-bounce system spring for a card's bounds and position. The model
    /// frame already has the final value; only the presentation moves, so the
    /// terminal never lays out per animation frame.
    private func animate(
        _ card: NSView,
        from start: NSRect,
        to end: NSRect,
        fadeFrom: CGFloat? = nil,
        fadeTo: CGFloat? = nil,
        completion: (@MainActor @Sendable () -> Void)? = nil
    ) {
        guard let layer = card.layer else {
            completion?()
            return
        }
        removeStructuralAnimations(card)
        // The content is laid out at its final size and pinned top-left. A
        // fill layer covers the union of the two frames, behind the content,
        // so the part revealed or not yet clipped away is the card's own
        // surface, never the gap. The card layer's mask does the clipping.
        let fill = CALayer()
        if let paneCard = card as? WorkspacePaneCardView {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            fill.frame = CGRect(
                origin: .zero,
                size: CGSize(
                    width: max(start.width, end.width),
                    height: max(start.height, end.height)
                )
            )
            var fillColor = paneCard.paperColor
            if !paneCard.isPaneActiveForChecks {
                fillColor = fillColor.blended(
                    withFraction: WorkspaceChrome.current.focusDim,
                    of: WorkspaceChrome.current.focusVeil
                ) ?? fillColor
            }
            card.effectiveAppearance.performAsCurrentDrawingAppearance {
                fill.backgroundColor = fillColor
                    .withAlphaComponent(paneCard.paperAlpha)
                    .cgColor
            }
            layer.insertSublayer(fill, at: 0)
            CATransaction.commit()
        }
        let anchor = layer.anchorPoint
        let boundsOrigin = layer.bounds.origin
        let spring = WorkspaceMotion.springAnimation()
        let bounds = spring.copy() as? CASpringAnimation
        bounds?.keyPath = "bounds"
        bounds?.fromValue = NSValue(rect: CGRect(origin: boundsOrigin, size: start.size))
        bounds?.toValue = NSValue(rect: CGRect(origin: boundsOrigin, size: end.size))
        let position = spring.copy() as? CASpringAnimation
        position?.keyPath = "position"
        position?.fromValue = NSValue(point: CGPoint(
            x: start.minX + start.width * anchor.x,
            y: start.minY + start.height * anchor.y
        ))
        position?.toValue = NSValue(point: CGPoint(
            x: end.minX + end.width * anchor.x,
            y: end.minY + end.height * anchor.y
        ))
        let fade = fadeFrom ?? fadeTo
        let opacity: CABasicAnimation? = fade.map { _ in
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = fadeFrom ?? 1
            animation.toValue = fadeTo ?? 1
            animation.duration = spring.duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            return animation
        }
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                fill.removeFromSuperlayer()
                completion?()
            }
        }
        if let bounds { layer.add(bounds, forKey: "pane.structural.bounds") }
        if let position { layer.add(position, forKey: "pane.structural.position") }
        if let opacity { layer.add(opacity, forKey: "pane.structural.opacity") }
        CATransaction.commit()
    }

    private func removeStructuralAnimations(_ card: NSView) {
        card.layer?.removeAnimation(forKey: "pane.structural.bounds")
        card.layer?.removeAnimation(forKey: "pane.structural.position")
        card.layer?.removeAnimation(forKey: "pane.structural.opacity")
    }

    /// The Reduce Motion path: a plain cross-fade with no frame motion.
    private func fade(
        _ card: NSView,
        to alpha: CGFloat,
        from: CGFloat? = nil,
        completion: (@MainActor @Sendable () -> Void)? = nil
    ) {
        if let from {
            card.alphaValue = from
        }
        let handler: (@Sendable () -> Void)?
        if let completion {
            handler = { @Sendable in
                MainActor.assumeIsolated { completion() }
            }
        } else {
            handler = nil
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = WorkspaceMotion.duration
            context.timingFunction = WorkspaceMotion.timingFunction
            card.animator().alphaValue = alpha
        }, completionHandler: handler)
    }

    private static func rectsMatch(_ first: NSRect, _ second: NSRect) -> Bool {
        abs(first.minX - second.minX) < 0.5
            && abs(first.minY - second.minY) < 0.5
            && abs(first.width - second.width) < 0.5
            && abs(first.height - second.height) < 0.5
    }


    /// Test access: draw the last structural motion at a fixed progress
    /// without waiting for the display link. The card layers get the
    /// interpolated presentation frame; the views, and so the terminal
    /// content, keep their final layout. Used for the offscreen frame
    /// sequence, never in the app.
    @discardableResult
    func setStructuralMotionProgressForCheck(_ progress: CGFloat) -> Bool {
        let t = 1 - pow(1 - min(max(progress, 0), 1), 3)
        var applied = false
        for (pane, motion) in lastStructuralMotions {
            guard let card = cards[pane] ?? structuralClosingCards[pane],
                  let layer = card.layer,
                  let superview = card.superview else { continue }
            let from = superview.convert(motion.from, from: self)
            let to = superview.convert(motion.to, from: self)
            let rect = NSRect(
                x: from.minX + (to.minX - from.minX) * t,
                y: from.minY + (to.minY - from.minY) * t,
                width: from.width + (to.width - from.width) * t,
                height: from.height + (to.height - from.height) * t
            )
            let anchor = layer.anchorPoint
            layer.bounds = CGRect(origin: layer.bounds.origin, size: rect.size)
            layer.position = CGPoint(
                x: rect.minX + rect.width * anchor.x,
                y: rect.minY + rect.height * anchor.y
            )
            let alpha = motion.fadesIn ? CGFloat(t) : (1 - CGFloat(t))
            if structuralClosingCards[pane] != nil {
                layer.opacity = Float(alpha)
            } else if motion.fadesIn {
                layer.opacity = Float(alpha)
            }
            applied = true
        }
        return applied
    }

    /// Test access: the card for a pane, including a closing card that has
    /// left the live tree.
    func structuralCardForCheck(_ pane: WorkspaceID) -> WorkspacePaneCardView? {
        cards[pane] ?? structuralClosingCards[pane]
    }

    /// Test access: the last structural motion recorded for a pane.
    func structuralMotionForCheck(_ pane: WorkspaceID) -> WorkspaceCardMotion? {
        lastStructuralMotions[pane]
    }

    /// Test access: the card currently playing a structural animation.
    func structuralAnimationKeysForCheck(_ pane: WorkspaceID) -> [String] {
        cards[pane]?.layer?.animationKeys()?.sorted() ?? []
    }

    /// The top row stands in for the title bar. The standard window buttons
    /// sit inside the first card with equal leading and top insets, and the
    /// header row shares their vertical centre in every pane, so every header
    /// has the same geometry. The headers drag the window and follow the
    /// double-click preference; full screen has no buttons and no title row.
    private func updateWindowButtonInsets(
        _ placements: [WorkspacePanePlacement],
        style: WorkspacePaneCardStyle
    ) {
        let buttons = isFullScreen ? nil : windowButtonsFrame
        for placement in placements {
            guard let card = cards[placement.pane] else { continue }
            let isTopRow = !isFullScreen && placement.rect.y <= 0
            card.isTitleBarRow = isTopRow
            let isTopLeft = isTopRow && placement.rect.x <= 0
            if isTopLeft, let buttons {
                let frame = cardFrame(placement.rect, style: style)
                let clearance = WorkspaceChrome.current.windowButtonGap
                card.titleLeading = max(style.padding, buttons.maxX - frame.minX + clearance)
            } else {
                card.titleLeading = style.padding
            }
        }
    }

    private func cardFrame(_ rect: WorkspaceRect, style: WorkspacePaneCardStyle) -> NSRect {
        // The split views already take the gap out of a slot on internal
        // edges; only the window edge gets the outer inset.
        let half = style.gap / 2
        let left = rect.x <= 0 ? style.outerInset : half
        let top = rect.y <= 0 ? style.topInset : half
        let right = rect.maxX >= viewport.width ? style.outerInset : half
        let bottom = rect.maxY >= viewport.height ? style.outerInset : half
        return NSRect(
            x: CGFloat(rect.x) + left,
            y: CGFloat(rect.y) + top,
            width: max(0, CGFloat(rect.width) - left - right),
            height: max(0, CGFloat(rect.height) - top - bottom)
        )
    }

    private func cardBodyRect(
        _ placement: WorkspacePanePlacement,
        style: WorkspacePaneCardStyle
    ) -> WorkspaceRect {
        let frame = cardFrame(placement.rect, style: style)
        let body = style.bodyRect(in: frame.size)
        return WorkspaceRect(
            x: Int(frame.minX + body.minX),
            y: Int(frame.minY + body.minY),
            width: Int(body.width.rounded(.down)),
            height: Int(body.height.rounded(.down))
        )
    }

    // MARK: - Timers

    private func scheduleResizeTimer() {
        guard isAutomaticResizeDraining, resizeTimer == nil,
              coalescer.hasPending || !pendingRatios.isEmpty else { return }
        let timer = Timer(
            timeInterval: coalescer.interval,
            target: self,
            selector: #selector(resizeTimerFired(_:)),
            userInfo: nil,
            repeats: true
        )
        resizeTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopResizeTimer() {
        resizeTimer?.invalidate()
        resizeTimer = nil
    }

    @objc private func resizeTimerFired(_ timer: Timer) {
        _ = drainResizes()
    }

    /// A native split drag has no mouse-up callback, so a short quiet period
    /// closes the drag and reports the layout once.
    private func scheduleDragEndTimer() {
        stopDragEndTimer()
        let timer = Timer(
            timeInterval: 0.15,
            target: self,
            selector: #selector(dragEndTimerFired(_:)),
            userInfo: nil,
            repeats: false
        )
        dragEndTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopDragEndTimer() {
        dragEndTimer?.invalidate()
        dragEndTimer = nil
    }

    @objc private func dragEndTimerFired(_ timer: Timer) {
        dragEndTimer = nil
        endDividerDrag()
    }

    private func sendPendingRatios(at time: TimeInterval, force: Bool) {
        guard !pendingRatios.isEmpty else { return }
        if !force && time - lastRatioDrain < coalescer.interval { return }
        for (split, ratio) in pendingRatios {
            onAction?(.setRatio(split: split, ratio: ratio))
        }
        pendingRatios.removeAll(keepingCapacity: true)
        lastRatioDrain = time
    }
}

/// A split in the model, drawn by AppKit. Comfortable reserves `gap` points
/// between the cards and draws nothing; compact reserves one device pixel and
/// draws AppKit's thin divider in `separatorColor`, with the same effective
/// hit area the system thin divider gives.
@MainActor
private final class WorkspaceSplitView: NSSplitView, NSSplitViewDelegate {
    let splitID: WorkspaceID
    weak var workspace: SplitWorkspaceView?
    var gap: CGFloat {
        didSet {
            if gap != oldValue {
                needsLayout = true
                needsDisplay = true
            }
        }
    }
    /// Compact draws the divider line; comfortable leaves its gap empty.
    var drawsDivider = false {
        didSet {
            if drawsDivider != oldValue { needsDisplay = true }
        }
    }
    /// The backing scale the divider thickness and position snap to.
    var backingScale: CGFloat {
        didSet {
            if backingScale != oldValue, backingScale > 0 {
                needsLayout = true
                needsDisplay = true
            }
        }
    }
    private var isApplyingPosition = false
    private var hasAdjusted = false

    init(split: WorkspaceID, gap: CGFloat, drawsDivider: Bool, backingScale: CGFloat) {
        self.splitID = split
        self.gap = gap
        self.drawsDivider = drawsDivider
        self.backingScale = max(backingScale, 1)
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var dividerThickness: CGFloat { gap }

    /// The dynamic separator colour, resolved again in the drawing appearance.
    override var dividerColor: NSColor { .separatorColor }

    override func drawDivider(in rect: NSRect) {
        guard drawsDivider else { return }
        super.drawDivider(in: rect)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if drawsDivider { needsDisplay = true }
    }

    var position: CGFloat {
        guard let first = subviews.first else { return 0 }
        return isVertical ? first.frame.maxX : first.frame.maxY
    }

    /// Snaps a divider origin to the backing pixel grid and keeps the gap
    /// inside the view.
    func snappedPosition(_ position: CGFloat) -> CGFloat {
        let extent = isVertical ? bounds.width : bounds.height
        let scale = max(backingScale, 1)
        let pixel = 1 / scale
        let maximum = max(0, extent - gap)
        let clamped = min(max(position, 0), maximum)
        return min(max((clamped / pixel).rounded() * pixel, 0), maximum)
    }

    func apply(position: CGFloat) {
        let snapped = snappedPosition(position)
        if !hasAdjusted {
            // A fresh split view has no child frames until it lays them out
            // once; a position set before that is ignored.
            isApplyingPosition = true
            adjustSubviews()
            isApplyingPosition = false
            hasAdjusted = true
        }
        guard abs(snapped - self.position) > 0.001 else { return }
        isApplyingPosition = true
        setPosition(snapped, ofDividerAt: 0)
        isApplyingPosition = false
    }

    func splitView(_ splitView: NSSplitView, canCollapseSubview subview: NSView) -> Bool {
        false
    }

    /// The minimum slot along this split's axis. Width and height are
    /// separate so a narrow column and a short row each keep their own
    /// readable size.
    private var minimumAlongAxis: CGFloat {
        guard let workspace else { return 0 }
        return isVertical ? workspace.minimumPaneWidth : workspace.minimumPaneHeight
    }

    /// The divider range that keeps both children at the minimum. Nil when
    /// the split view is too small for two minimums; the drag then keeps the
    /// model's ratio range instead of trapping the divider.
    private var dividerBounds: ClosedRange<CGFloat>? {
        let extent = isVertical ? bounds.width : bounds.height
        let minimum = minimumAlongAxis
        let maximum = extent - gap - minimum
        guard minimum > 0, maximum >= minimum else { return nil }
        return minimum...maximum
    }

    func splitView(
        _ splitView: NSSplitView,
        constrainMinCoordinate proposedMinimumPosition: CGFloat,
        ofSubviewAt dividerIndex: Int
    ) -> CGFloat {
        guard let limits = dividerBounds else {
            return max(proposedMinimumPosition, 0)
        }
        return max(proposedMinimumPosition, limits.lowerBound)
    }

    func splitView(
        _ splitView: NSSplitView,
        constrainMaxCoordinate proposedMaximumPosition: CGFloat,
        ofSubviewAt dividerIndex: Int
    ) -> CGFloat {
        let extent = isVertical ? bounds.width : bounds.height
        guard let limits = dividerBounds else {
            return min(proposedMaximumPosition, max(0, extent - gap))
        }
        return min(proposedMaximumPosition, limits.upperBound)
    }

    /// Every dragged step lands on a backing pixel, and both panes keep their
    /// minimum.
    func splitView(
        _ splitView: NSSplitView,
        constrainSplitPosition proposedPosition: CGFloat,
        ofSubviewAt dividerIndex: Int
    ) -> CGFloat {
        var snapped = snappedPosition(proposedPosition)
        if let limits = dividerBounds {
            snapped = min(max(snapped, limits.lowerBound), limits.upperBound)
        }
        return snapped
    }

    func splitViewDidResizeSubviews(_ notification: Notification) {
        guard !isApplyingPosition,
              let workspace,
              !workspace.isLayingOutSplitTree,
              // Programmatic insertions and window resizes also resize the
              // children; only a pointer drag moves a divider.
              NSEvent.pressedMouseButtons & 1 != 0 || workspace.isSimulatingDividerDragForCheck,
              !workspace.inLiveResize,
              let model = workspace.splitLayout.splitNode(splitID) else {
            return
        }
        let extent = isVertical ? bounds.width : bounds.height
        guard extent > 0 else { return }
        let modelPosition = CGFloat(model.ratio) * extent - gap / 2
        // Window resizing also lands here; only a real move past the model
        // position counts as a drag. Compact measures that in device pixels
        // so one step of its hairline divider still reports.
        let tolerance = drawsDivider ? gap / 2 : 1
        guard abs(position - modelPosition) > tolerance else { return }
        workspace.splitDividerMoved(splitID, to: Double((position + gap / 2) / extent))
    }
}

/// One pane's card inside the split view. The split view sizes the slot; the
/// slot keeps the card off the window edge.
@MainActor
private final class WorkspacePaneSlotView: NSView {
    let pane: WorkspaceID
    let card: WorkspacePaneCardView
    var style: WorkspacePaneCardStyle
    var edges = WorkspaceEdgeFlags() {
        didSet { if edges != oldValue { needsLayout = true } }
    }

    init(pane: WorkspaceID, card: WorkspacePaneCardView, style: WorkspacePaneCardStyle) {
        self.pane = pane
        self.card = card
        self.style = style
        super.init(frame: .zero)
        card.autoresizingMask = [.width, .height]
        addSubview(card)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let top = edges.top ? style.topInset : 0
        card.frame = NSRect(
            x: edges.leading ? style.outerInset : 0,
            y: top,
            width: max(0, bounds.width
                - (edges.leading ? style.outerInset : 0)
                - (edges.trailing ? style.outerInset : 0)),
            height: max(0, bounds.height
                - top
                - (edges.bottom ? style.outerInset : 0))
        )
    }
}

struct WorkspaceEdgeFlags: Equatable {
    var leading = false
    var trailing = false
    var top = false
    var bottom = false
}

/// Internal rather than private so the design render checks can show it.
@MainActor
final class WorkspacePanePlaceholderView: NSView {
    let pane: WorkspacePane
    private var paper: NSColor = WorkspaceChrome.current.panePaper
    private var paperAlpha: CGFloat = 1

    init(pane: WorkspacePane) {
        self.pane = pane
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Pane \(pane.id.shortPrefix)")
        setAccessibilityHelp("\(pane.kind.rawValue) pane")
        wantsLayer = true
        let label = NSTextField(labelWithString: "Pane \(pane.id.shortPrefix)")
        let callout = NSFont.preferredFont(forTextStyle: .callout)
        label.font = callout.fontDescriptor.withDesign(.monospaced)
            .flatMap { NSFont(descriptor: $0, size: 0) } ?? callout
        label.textColor = .secondaryLabelColor
        label.setAccessibilityElement(false)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let fill = paperAlpha < 1
            ? paper.withAlphaComponent(paperAlpha)
            : paper
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = fill.cgColor
        }
    }

    /// The card passes its paper and Glass alpha, so the placeholder reads as
    /// the same surface until the terminal attaches.
    func setPaper(_ color: NSColor, alpha: CGFloat) {
        guard paper != color || paperAlpha != alpha else { return }
        paper = color
        paperAlpha = alpha
        needsDisplay = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

}
