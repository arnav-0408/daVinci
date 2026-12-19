import AppKit
@testable import BrowserPane
import CDavinci
@testable import DaVinciKit
import TerminalView
@testable import Workspace

/// `davinci-app-test --design`: renders the real chrome views offscreen at 2×,
/// writes PNGs and asserts the pixel rules in `docs/design.md` section 6.
///
/// Screen Recording is not needed: every view is drawn through its own layer
/// tree into an sRGB bitmap, so the pixels are the token values themselves.
@MainActor
enum DesignRenderChecks {
    static var scale: CGFloat = 2

    /// Runs the checks and returns the number of failures.
    static func run(arguments: [String]) -> Int {
        let out = outputDirectory(arguments)
        do {
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        } catch {
            print("FAIL: cannot create \(out.path): \(error.localizedDescription)")
            return 1
        }
        print("design: writing PNGs to \(out.path)")
        WorkspaceChrome.installDesignTokens()
        // WindowServer owns the pane material; an offscreen render shows the
        // paper tint that sits over it. Use a plain host so the pixel checks
        // are the same on every runner.
        WorkspaceChrome.current.makePaneSurface = { _, _, _ in
            WorkspacePaneSurface(view: NSView(), appliesTint: false, installsContent: false)
        }
        // The offscreen evidence shows the Glass design even on a runner that
        // turns Reduce Transparency on. The fallback has its own check below.
        WorkspaceMotion.reduceTransparencyOverride = false
        // WindowServer composites the system glass and the window buttons, so
        // a layer render cannot show them. Render the 14–15 material path,
        // whose paper tint is a normal layer, for the pixel assertions.
        GlassSurface.forcesFallback = true
        defer {
            WorkspaceMotion.reduceTransparencyOverride = nil
            GlassSurface.forcesFallback = false
        }

        var failures = 0
        func report(_ name: String, _ problems: [String]) {
            if problems.isEmpty {
                print("ok: \(name)")
            } else {
                for problem in problems { print("FAIL: \(name): \(problem)") }
                failures += 1
            }
        }

        report("terminal: the C frame keeps every cell background", terminalBridgeProblems())
        report(
            "pane progress: an unchanged value never repaints the indicator",
            progressPollProblems()
        )
        report(
            "pane progress: one control spans a whole progress run",
            markContinuityProblems()
        )
        report(
            "pane program: the mark follows only the program's own state",
            programMarkProblems()
        )
        report(
            "pane program: one kind holds across alternating answers",
            programMarkStabilityProblems()
        )

        for appearance in Appearance.allCases {
            for panes in 1...5 {
                guard let render = renderWindow(appearance: appearance, panes: panes) else {
                    print("skip: window \(panes) pane \(appearance.name) could not be rendered")
                    continue
                }
                let rep = render.shot
                let plural = panes == 1 ? "pane" : "panes"
                save(rep, "window-\(panes)-\(plural)-\(appearance.name)", in: out)
                if panes == 3 {
                    save(rep, "window-\(appearance.name)", in: out)
                }
                report("window \(panes) \(plural) \(appearance.name) header geometry", render.problems)
                print("ok: window \(panes) \(plural) \(appearance.name) rendered")
            }
            var restEdges: [String: PaneEdgeMeasurement] = [:]
            for material in [Workspace.PaneMaterial.paper, .glass] {
                let materialName = material == .paper ? "paper" : "glass"
                for checkScale in [1, 2] {
                    scale = CGFloat(checkScale)
                    let render = renderWindow(
                        appearance: appearance,
                        panes: 3,
                        material: material,
                        checkEdges: true
                    )
                    scale = 2
                    guard let render, let edge = render.edge else {
                        print("skip: pane edges \(materialName) \(appearance.name) \(checkScale)x could not be rendered")
                        continue
                    }
                    if checkScale == 2 {
                        restEdges[materialName] = edge
                        if material == .paper {
                            save(render.shot, "window-3-panes-paper-\(appearance.name)", in: out)
                        }
                    }
                    report(
                        "pane edges \(materialName) \(appearance.name) \(checkScale)x at rest are visible",
                        edge.problems
                    )
                    print(edge.summary)
                }
                guard let rest = restEdges[materialName] else { continue }
                let high = renderWindow(
                    appearance: appearance,
                    panes: 3,
                    material: material,
                    increaseContrast: true,
                    checkEdges: true
                )
                guard let highEdge = high?.edge else {
                    print("skip: pane edges \(materialName) \(appearance.name) increase contrast could not be rendered")
                    continue
                }
                var problems = highEdge.problems
                let stronger = highEdge.maximumWidth > rest.maximumWidth
                    || highEdge.minimumPaperStep > rest.minimumPaperStep
                if !stronger {
                    problems.append(
                        "Increase Contrast edge is not stronger than rest (width \(highEdge.maximumWidth) vs \(rest.maximumWidth), paper step \(highEdge.minimumPaperStep) vs \(rest.minimumPaperStep))"
                    )
                }
                report(
                    "pane edges \(materialName) \(appearance.name) increase contrast is stronger",
                    problems
                )
                print(highEdge.summary)
            }
            // The same pixel gaps at 1×: a divider snapped only for Retina
            // would pass 2× and still show an uneven point at 1×.
            for panes in [1, 2, 4] {
                scale = 1
                let atOne = renderWindow(appearance: appearance, panes: panes)
                scale = 2
                guard let atOne else {
                    print("skip: window \(panes) pane \(appearance.name) at 1x could not be rendered")
                    continue
                }
                let plural = panes == 1 ? "pane" : "panes"
                report(
                    "window \(panes) \(plural) \(appearance.name) 1x gaps match paneGap",
                    atOne.gapProblems
                )
            }
            for clamped in [false, true] {
                guard let render = renderSplitLimits(appearance: appearance, clamped: clamped) else {
                    print("skip: split limits \(clamped ? "after" : "before") \(appearance.name) could not be rendered")
                    continue
                }
                save(
                    render.shot,
                    "split-limits-\(clamped ? "after" : "before")-\(appearance.name)",
                    in: out
                )
                if clamped {
                    report(
                        "split minimums \(appearance.name) keep every pane readable",
                        splitLimitProblems(render.workspace)
                    )
                }
            }
            let focused = renderPane(focused: true, appearance: appearance)
            let unfocused = renderPane(focused: false, appearance: appearance)
            let hovered = renderPane(focused: false, appearance: appearance, hovered: true)
            let pressed = renderPane(focused: true, appearance: appearance, pressed: true)
            let progress = renderPane(
                focused: true,
                appearance: appearance,
                progress: WorkspacePaneProgress(state: .indeterminate)
            )
            let programSpinner = renderPane(
                focused: true,
                appearance: appearance,
                title: "Inspect repository purpose",
                progress: WorkspacePaneProgress(state: .indeterminate)
            )
            let programIcon = renderPane(
                focused: true,
                appearance: appearance,
                title: "Calculator",
                subtitle: nil,
                executable: Self.programIconExecutable
            )
            let programShell = renderPane(
                focused: true,
                appearance: appearance,
                title: "zsh",
                subtitle: "~/src"
            )
            let programBareProgress = renderPane(
                focused: true,
                appearance: appearance,
                title: "Inspect repository purpose",
                subtitle: nil,
                progress: WorkspacePaneProgress(state: .normal)
            )
            save(programSpinner.shot, "pane-program-progress-\(appearance.name)", in: out)
            save(programIcon.shot, "pane-program-icon-\(appearance.name)", in: out)
            save(programShell.shot, "pane-program-shell-\(appearance.name)", in: out)
            save(programBareProgress.shot, "pane-program-bare-\(appearance.name)", in: out)
            report(
                "pane program \(appearance.name) draws only the program's indeterminate spinner",
                progressProblems(
                    programSpinner.card,
                    progress: WorkspacePaneProgress(state: .indeterminate)
                )
            )
            report(
                "pane program \(appearance.name) draws a bundled program's own icon",
                programIconProblems(programIcon.card)
            )
            report(
                "pane program \(appearance.name) draws nothing for a plain program",
                progressProblems(programShell.card, progress: nil)
            )
            report(
                "pane program \(appearance.name) draws nothing without a value",
                progressProblems(
                    programBareProgress.card,
                    progress: WorkspacePaneProgress(state: .normal)
                )
            )
            let determinate = renderPane(
                focused: true,
                appearance: appearance,
                progress: WorkspacePaneProgress(state: .normal, percent: 40)
            )
            for (state, render) in [
                ("focused", focused), ("unfocused", unfocused),
                ("hovered", hovered), ("pressed", pressed),
            ] {
                save(render.shot, "pane-\(state)-\(appearance.name)", in: out)
                report(
                    "pane \(state) \(appearance.name) draws the edge at rest",
                    edgeProblems(render.shot, card: render.card, expectsEdge: true)
                )
                report(
                    "pane \(state) \(appearance.name) has no accent chrome",
                    accentProblems(render.shot, allowed: nil)
                )
                report(
                    "pane \(state) \(appearance.name) header matches the spec",
                    headerProblems(
                        render.card,
                        active: render.card.isPaneActiveForChecks,
                        controlsVisible: state != "unfocused",
                        hovered: state == "hovered",
                        pressed: state == "pressed"
                    )
                )
            }
            save(progress.shot, "pane-progress-\(appearance.name)", in: out)
            report(
                "pane progress \(appearance.name) header matches the spec",
                headerProblems(progress.card, active: true, controlsVisible: true)
            )
            report(
                "pane progress \(appearance.name) shows the native spinner",
                progressProblems(progress.card, progress: .init(state: .indeterminate))
            )
            report(
                "pane idle \(appearance.name) draws no progress",
                progressProblems(focused.card, progress: nil)
            )
            report(
                "pane \(appearance.name) reserves the leading slot before the title",
                progressReserveProblems(idle: focused.card, progress: progress.card)
            )
            save(determinate.shot, "pane-determinate-\(appearance.name)", in: out)
            report(
                "pane determinate \(appearance.name) shows a circular indicator",
                progressProblems(
                    determinate.card,
                    progress: .init(state: .normal, percent: 40)
                )
            )
            // The same ring at a second reported percent, so the evidence
            // shows the indicator following the program's value.
            let advanced = renderPane(
                focused: true,
                appearance: appearance,
                progress: WorkspacePaneProgress(state: .normal, percent: 70)
            )
            save(advanced.shot, "pane-determinate-70-\(appearance.name)", in: out)
            report(
                "pane determinate 70 \(appearance.name) shows the advanced value",
                progressProblems(
                    advanced.card,
                    progress: .init(state: .normal, percent: 70)
                )
            )
            let progressReduced = renderPane(
                focused: true,
                appearance: appearance,
                progress: WorkspacePaneProgress(state: .indeterminate),
                reduceMotion: true
            )
            report(
                "pane progress \(appearance.name) keeps the spinner with Reduce Motion",
                progressProblems(progressReduced.card, progress: .init(state: .indeterminate))
            )
            report(
                "pane focused \(appearance.name) carries no veil",
                focused.card.veilAlphaValue == 0 ? [] : ["veil is \(focused.card.veilAlphaValue)"]
            )
            report(
                "pane unfocused \(appearance.name) carries the focus veil",
                unfocused.card.veilAlphaValue == DesignTokens.Focus.inactiveDim
                    ? []
                    : ["veil is \(unfocused.card.veilAlphaValue), want \(DesignTokens.Focus.inactiveDim)"]
            )
            report(
                "pane focused \(appearance.name) draws the pane paper",
                paperProblems(focused.card, expectFocused: true)
            )
            report(
                "pane unfocused \(appearance.name) draws the pane paper",
                paperProblems(unfocused.card, expectFocused: false)
            )
            report(
                "pane \(appearance.name) focus is the one documented shade",
                focusShadeProblems(focused: focused.card, unfocused: unfocused.card)
            )
            report(
                "pane glass \(appearance.name) draws the paper at the token alpha",
                focused.card.paperAlpha == DesignTokens.Surface.paneGlassTint
                    ? []
                    : ["alpha is \(focused.card.paperAlpha)"]
            )
            WorkspaceMotion.reduceTransparencyOverride = true
            let reduced = renderPane(focused: true, appearance: appearance)
            report(
                "pane \(appearance.name) reduce transparency falls back to paper",
                reduced.card.paperAlpha == 1 && reduced.card.effectivePaneMaterial == .paper
                    ? []
                    : ["alpha is \(reduced.card.paperAlpha)"]
            )
            WorkspaceMotion.reduceTransparencyOverride = false
            report(
                "two pane cards \(appearance.name): focus is subtle and darker",
                focusToneProblems(focused: focused, unfocused: unfocused, appearance: appearance)
            )
            if appearance == .light {
                report(
                    "two pane cards \(appearance.name): the unfocused text has less contrast",
                    textContrastProblems(focused: focused, unfocused: unfocused)
                )
            }
            print(String(
                format: "focus %@: fill %.1f focused / %.1f unfocused; ink %.1f / %.1f",
                appearance.name,
                fillLuminance(focused), fillLuminance(unfocused),
                titleInkLuminance(focused), titleInkLuminance(unfocused)
            ))
            let highContrast = renderPane(focused: true, appearance: appearance, increaseContrast: true)
            let highContrastUnfocused = renderPane(
                focused: false,
                appearance: appearance,
                increaseContrast: true
            )
            save(highContrast.shot, "pane-increase-contrast-\(appearance.name)", in: out)
            report(
                "pane \(appearance.name) increase contrast keeps the focus step at least as strong",
                focusContrastProblems(
                    focused: focused,
                    unfocused: unfocused,
                    highFocused: highContrast,
                    highUnfocused: highContrastUnfocused,
                    appearance: appearance
                )
            )
            report(
                "pane \(appearance.name) draws the edge with Increase Contrast",
                edgeProblems(
                    highContrast.shot,
                    card: highContrast.card,
                    expectsEdge: true,
                    increaseContrast: true
                )
            )
            report(
                "tokens: the pane gap equals the inset",
                DesignTokens.Space.paneGap == DesignTokens.Space.paneInset
                    ? []
                    : ["gap \(DesignTokens.Space.paneGap), inset \(DesignTokens.Space.paneInset)"]
            )
            report(
                "tokens: the terminal mono face is 12 pt",
                DesignTokens.Font.monoSize == 12 ? [] : ["mono \(DesignTokens.Font.monoSize)"]
            )
            report(
                "tone \(appearance.name) matches the contract",
                toneProblems(appearance)
            )

            if let render = renderFullScreen(appearance: appearance) {
                save(render.shot, "window-fullscreen-1470-\(appearance.name)", in: out)
                report(
                    "full screen \(appearance.name) drops the pane inset",
                    fullScreenProblems(render)
                )
            }

            if let shot = renderQuickConnect(appearance: appearance, state: .open) {
                save(shot, "quick-connect-open-\(appearance.name)", in: out)
                report(
                    "quick connect open \(appearance.name) has no accent chrome",
                    accentProblems(shot, allowed: nil)
                )
            }
            report(
                "quick connect field \(appearance.name): standard inset, text after the magnifier and fill",
                quickConnectFieldProblems(appearance: appearance)
            )
            if let shot = renderQuickConnect(appearance: appearance, state: .result) {
                save(shot, "quick-connect-result-\(appearance.name)", in: out)
                report(
                    "quick connect result \(appearance.name) has no accent chrome",
                    accentProblems(shot, allowed: nil)
                )
            }
            if let shot = renderQuickConnect(appearance: appearance, state: .hover) {
                save(shot, "quick-connect-hover-\(appearance.name)", in: out)
                report(
                    "quick connect hover \(appearance.name) has no accent chrome",
                    accentProblems(shot, allowed: nil)
                )
            }
            if let shot = renderQuickConnect(appearance: appearance, state: .invalid) {
                save(shot, "quick-connect-invalid-\(appearance.name)", in: out)
                report(
                    "quick connect invalid \(appearance.name) has no accent chrome",
                    accentProblems(shot, allowed: nil)
                )
            }
            if let shot = RenameSheetChecks.renderPanelBesideHost(appearance: appearance) {
                save(shot, "rename-panel-beside-host-\(appearance.name)", in: out)
            }
            save(
                renderConnectionToast(appearance: appearance),
                "connection-toast-\(appearance.name)",
                in: out
            )

            if let shot = renderPalette(appearance: appearance) {
                save(shot, "palette-\(appearance.name)", in: out)
                report("palette \(appearance.name) has no accent chrome", accentProblems(shot, allowed: nil))
            } else {
                print("skip: palette \(appearance.name): content could not be instantiated")
            }

            let translucent = renderTranslucentPane(appearance: appearance)
            save(translucent.shot, "pane-translucent-\(appearance.name)", in: out)
            report(
                "pane translucent \(appearance.name) draws one paper layer",
                translucent.problems
            )
            let glass = glassBackdropChecks(appearance: appearance)
            report(
                "pane glass \(appearance.name) is translucent and legible over black and white",
                glass.problems
            )
            if glass.shots.count == 2 {
                save(glass.shots[0], "glass-black-\(appearance.name)", in: out)
                save(glass.shots[1], "glass-white-\(appearance.name)", in: out)
            }
            print(glass.summary)

            let edge = paneEdgeChecks(appearance: appearance)
            report("pane card \(appearance.name) draws one plain separator hairline", edge.problems)
            print(edge.summary)
            report(
                "pane card \(appearance.name) compact spacing draws no card edge",
                compactCardEdgeProblems(appearance: appearance)
            )

            let surface = paneSurfaceChecks(appearance: appearance)
            report(
                "pane surface \(appearance.name) uses system glass on macOS 26 and one plain hairline in fallback",
                surface.problems
            )
            print(surface.summary)

            if let band = renderTerminalBand(appearance: appearance) {
                save(band.shot, "terminal-band-\(appearance.name)", in: out)
                report("terminal band \(appearance.name) paints every cell background", band.problems)
            } else {
                print("skip: terminal band \(appearance.name): view could not be rendered")
            }

            let surfaces: [(String, Shot)] = [
                ("find-bar", renderFindBar(appearance: appearance)),
                ("find-match", renderFindMatch(appearance: appearance)),
                ("rename-sheet", renderRenameSheet(appearance: appearance)),
                ("first-run", renderFirstRun(appearance: appearance)),
                ("failure-banner", renderFailure(.exited(.exited(code: 0)), appearance: appearance)),
                ("failure-full", renderFailure(.daemonLost, appearance: appearance)),
                ("undo-toast", renderUndoToast(appearance: appearance)),
                ("terminal-status", renderTerminalStatus(appearance: appearance)),
                ("pane-placeholder", renderPanePlaceholder(appearance: appearance)),
                ("browser-chrome", renderBrowserChrome(appearance: appearance)),
                ("browser-security", renderBrowserSecurity(appearance: appearance)),
            ]
            for (name, shot) in surfaces {
                save(shot, "\(name)-\(appearance.name)", in: out)
            }
            if let shot = AboutChecks.renderDesignShot(appearance: appearance) {
                save(shot, "about-\(appearance.name)", in: out)
            }
        }
        return failures
    }

    private static func outputDirectory(_ arguments: [String]) -> URL {
        if let index = arguments.firstIndex(of: "--out"), arguments.indices.contains(index + 1) {
            return URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        }
        return URL(fileURLWithPath: ".context/design-shots/current", isDirectory: true)
    }

    // MARK: Appearance

    enum Appearance: CaseIterable {
        case dark, light

        var name: String { self == .dark ? "dark" : "light" }
        var appearance: NSAppearance {
            NSAppearance(named: self == .dark ? .darkAqua : .aqua)!
        }

        func resolve(_ color: NSColor) -> RGB {
            var rgb = RGB(0, 0, 0)
            appearance.performAsCurrentDrawingAppearance {
                // `usingColorSpace` on a dynamic colour does not resolve the
                // appearance reliably; the CGColor does.
                let c = NSColor(cgColor: color.cgColor)?.usingColorSpace(.sRGB)
                    ?? color.usingColorSpace(.sRGB)
                    ?? .black
                rgb = RGB(
                    Int((c.redComponent * 255).rounded()),
                    Int((c.greenComponent * 255).rounded()),
                    Int((c.blueComponent * 255).rounded())
                )
            }
            return rgb
        }
    }

    // MARK: Rendering

    static func renderPane(
        focused: Bool,
        appearance: Appearance,
        increaseContrast: Bool = false,
        hovered: Bool = false,
        pressed: Bool = false,
        title: String = "zsh",
        subtitle: String? = "~/src",
        executable: String? = nil,
        progress: WorkspacePaneProgress? = nil,
        reduceMotion: Bool = false
    ) -> PaneRender {
        WorkspaceMotion.increaseContrastOverride = increaseContrast
        WorkspaceMotion.reduceMotionOverride = reduceMotion
        defer {
            WorkspaceMotion.increaseContrastOverride = nil
            WorkspaceMotion.reduceMotionOverride = nil
        }
        let size = NSRect(x: 0, y: 0, width: 600, height: 400)
        let container = backdrop(size, appearance: appearance)
        let card = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 1),
            style: WorkspacePaneCardStyle.standard
        )
        card.frame = size
        card.paneMaterial = .glass
        container.addSubview(card)
        card.apply(
            header: WorkspacePaneHeader(
                title: title,
                subtitle: subtitle,
                executable: executable,
                progress: progress
            ),
            zoomed: false
        )
        // `showsFocus` is true for the contract's two-or-more-panes case.
        card.setFocus(focused, showsFocus: true, animated: false)
        card.setHeaderHoveredForCheck(hovered)
        card.setHeaderPressedForCheck(pressed)
        card.refreshForAccessibilityDisplay()
        card.layoutSubtreeIfNeeded()
        if executable != nil {
            let deadline = Date().addingTimeInterval(1)
            while Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                card.layoutSubtreeIfNeeded()
                if !card.headerMarkFrame.isEmpty { break }
            }
        }
        let shot = progress != nil || executable != nil
            ? snapshotCached(container, appearance: appearance)
            : snapshot(container, appearance: appearance)
        return PaneRender(shot: shot, card: card)
    }

    struct PaneRender {
        let shot: Shot
        let card: WorkspacePaneCardView
    }

    /// The quick-connect content in its two evidence states: opened with a
    /// saved host, and typed to a valid destination with its Connect row.
    enum QuickConnectState {
        case open
        case result
        case hover
        case invalid
    }

    static func renderQuickConnect(appearance: Appearance, state: QuickConnectState) -> Shot? {
        let host = MachineHost(rawValue: "deploy@build.example")
        let panel = QuickConnectPanel(
            savedMachines: host.map { [SavedMachine(host: $0, identityFile: nil)] } ?? []
        )
        switch state {
        case .result:
            panel.enter("ci@build.example")
        case .hover:
            panel.enter("build")
            panel.hover(row: 1)
        case .invalid:
            panel.enter("bad host")
        case .open:
            break
        }
        guard let content = panel.contentView else { return nil }
        let size = content.fittingSize
        content.removeFromSuperview()
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.appearance = appearance.appearance
        container.wantsLayer = true
        appearance.appearance.performAsCurrentDrawingAppearance {
            container.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        content.frame = container.bounds
        container.addSubview(content)
        return snapshot(container, appearance: appearance)
    }

    /// The quick-connect field row keeps the panel's standard inset, its one
    /// quiet fill spans the whole row with the field centred on it, and the
    /// text and field editor start after the magnifier and stop before the
    /// clear button. This reads the live editor's origin in the field rather
    /// than trusting the cell alone.
    static func quickConnectFieldProblems(appearance: Appearance) -> [String] {
        let panel = QuickConnectPanel()
        defer { panel.close() }
        guard let window = panel.window, let content = panel.contentView else {
            return ["the panel has no content"]
        }
        window.appearance = appearance.appearance
        content.layoutSubtreeIfNeeded()
        guard let field = allSubviews(content).compactMap({ $0 as? NSSearchField }).first else {
            return ["the panel has no search field"]
        }
        guard let cell = field.cell as? NSSearchFieldCell else {
            return ["the search field has no search cell"]
        }
        // The panel makes the field first responder when it opens. A hidden
        // window still creates the field editor, so the geometry is the same
        // one the user sees.
        _ = window.makeFirstResponder(field)
        content.layoutSubtreeIfNeeded()

        var problems: [String] = []
        let fieldFrame = field.convert(field.bounds, to: content)
        guard let fill = allSubviews(content).first(where: {
            $0.accessibilityIdentifier() == "quick-connect.field.fill"
        }) as? NSBox else {
            return ["the field has no quiet fill behind it"]
        }
        // The fill is the field's one visible shape, so the panel inset is
        // measured on it; the field spans its width and sits on its centre.
        let fillFrame = fill.convert(fill.bounds, to: content)
        let inset = DesignTokens.Space.m
        let leading = fillFrame.minX
        let trailing = content.bounds.maxX - fillFrame.maxX
        let top = content.bounds.maxY - fillFrame.maxY
        if abs(leading - inset) > 0.5 {
            problems.append(String(format: "the field starts %.1f pt in, not %.1f", leading, inset))
        }
        if abs(trailing - inset) > 0.5 {
            problems.append(String(format: "the field ends %.1f pt in, not %.1f", trailing, inset))
        }
        if abs(top - inset) > 0.5 {
            problems.append(String(format: "the field top inset is %.1f, not %.1f", top, inset))
        }

        let button = cell.searchButtonRect(forBounds: field.bounds)
        let glyphWidth = cell.searchButtonCell?.image?.size.width ?? 0
        let magnifierEnd = button.midX + glyphWidth / 2
        let text = cell.searchTextRect(forBounds: field.bounds)
        if text.minX < magnifierEnd {
            problems.append(
                String(
                    format: "the cell text starts at %.1f, before the magnifier ends at %.1f",
                    text.minX, magnifierEnd
                )
            )
        }
        var editorOrigin = CGFloat.zero
        if let editor = field.currentEditor() as? NSTextView {
            editorOrigin = field.convert(editor.textContainerOrigin, from: editor).x
        } else {
            problems.append("the field has no editor to measure")
        }
        if abs(editorOrigin - text.minX) > 0.5 {
            problems.append(
                String(format: "the field editor text starts at %.1f, not %.1f", editorOrigin, text.minX)
            )
        }

        if abs(fillFrame.height - DesignTokens.Height.quickConnectField) > 0.5 {
            problems.append(
                String(format: "the fill is %.1f pt tall, not the field row's %.1f",
                       fillFrame.height, DesignTokens.Height.quickConnectField)
            )
        }
        if abs(fillFrame.minX - fieldFrame.minX) > 0.5
            || abs(fillFrame.width - fieldFrame.width) > 0.5
            || abs(fillFrame.midY - fieldFrame.midY) > 0.5
            || fieldFrame.height > fillFrame.height + 0.5 {
            problems.append(
                String(
                    format: "the field %@ does not sit centred across the fill %@",
                    NSStringFromRect(fieldFrame), NSStringFromRect(fillFrame)
                )
            )
        }
        if abs(fill.cornerRadius - fillFrame.height / 2) > 0.5 {
            problems.append(
                String(format: "the fill radius is %.1f, not half the field height %.1f",
                       fill.cornerRadius, fillFrame.height / 2)
            )
        }
        if !colorsMatch(fill.fillColor, DesignTokens.Fill.field, in: appearance.appearance) {
            problems.append("the fill is not the Fill.field token")
        }
        return problems
    }

    /// A Glass pane card over a distinct test backdrop. Offscreen renders
    /// cannot show a real material, so the check is the layer invariant: the
    /// card paints one paper over the whole card and the terminal paints none.
    static func renderTranslucentPane(appearance: Appearance) -> (shot: Shot, problems: [String]) {
        let size = NSRect(x: 0, y: 0, width: 600, height: 400)
        let container = NSView(frame: size)
        container.appearance = appearance.appearance
        container.wantsLayer = true
        appearance.appearance.performAsCurrentDrawingAppearance {
            container.layer?.backgroundColor = NSColor.systemBlue.cgColor
        }
        let card = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 2),
            style: WorkspacePaneCardStyle.standard
        )
        let terminal = TerminalView(frame: .zero)
        card.frame = size
        card.paneMaterial = .glass
        container.addSubview(card)
        card.apply(header: WorkspacePaneHeader(title: "zsh", subtitle: "~"), zoomed: false)
        card.setBody(terminal)
        card.setFocus(true, showsFocus: true, animated: false)
        terminal.surfaceColor = card.paperColor
        terminal.backgroundAlpha = 0
        // The render shows Glass even where the runner has Reduce
        // Transparency on; the fallback has its own check.
        terminal.reduceTransparencyOverride = false
        card.layoutSubtreeIfNeeded()

        var problems: [String] = []
        if abs(card.paperAlpha - DesignTokens.Surface.paneGlassTint) > 0.01 {
            problems.append("the card alpha is \(card.paperAlpha)")
        }
        if abs(card.paperLayerAlpha - DesignTokens.Surface.paneGlassTint) > 0.01 {
            problems.append("the card paper alpha is \(card.paperLayerAlpha)")
        }
        if !card.paperCoversCard {
            problems.append("the card paper does not cover the header and the grid")
        }
        if (terminal.layer?.backgroundColor?.alpha ?? 1) > 0.01 {
            problems.append("the terminal paints a second paper over the card")
        }
        if terminal.surfaceColor != card.paperColor {
            problems.append("the terminal paper is not the card's paper")
        }
        let shot = snapshot(container, appearance: appearance)
        terminal.reduceTransparencyOverride = nil
        return (shot, problems)
    }

    /// A whole window: AppKit's standard window buttons in their title bar,
    /// one to four pane cards and the system surfaces around them. `cacheDisplay`
    /// draws the titlebar hierarchy, which `layer.render` cannot, so the
    /// buttons appear as AppKit draws them.
    struct WindowRender {
        let shot: NSBitmapImageRep
        let problems: [String]
        let gapProblems: [String]
        var edge: PaneEdgeMeasurement? = nil
    }

    static func renderWindow(
        appearance: Appearance,
        panes: Int = 3,
        material: Workspace.PaneMaterial = .glass,
        increaseContrast: Bool = false,
        checkEdges: Bool = false
    ) -> WindowRender? {
        WorkspaceMotion.increaseContrastOverride = increaseContrast
        defer { WorkspaceMotion.increaseContrastOverride = nil }
        let first = WorkspaceID(high: 0, low: 1)
        let right = WorkspaceID(high: 0, low: 2)
        let lower = WorkspaceID(high: 0, low: 3)
        let leftLower = WorkspaceID(high: 0, low: 4)
        let rightTop = WorkspaceID(high: 0, low: 5)
        var layout = SplitLayout(pane: first)
        if panes >= 2 {
            guard let rightSplit = try? layout.split(
                first,
                direction: .right,
                newPane: right,
                splitID: WorkspaceID(high: 0, low: 101)
            ) else { return nil }
            try? layout.setRatio(WorkspaceID(high: 0, low: 101), ratio: 0.56)
            if panes >= 3 {
                guard (try? layout.split(
                    rightSplit,
                    direction: .down,
                    newPane: lower,
                    splitID: WorkspaceID(high: 0, low: 102)
                )) != nil else { return nil }
                try? layout.setRatio(WorkspaceID(high: 0, low: 101), ratio: 0.56)
                try? layout.setRatio(WorkspaceID(high: 0, low: 102), ratio: 0.5)
            }
            if panes >= 4 {
                guard (try? layout.split(
                    first,
                    direction: .down,
                    newPane: leftLower,
                    splitID: WorkspaceID(high: 0, low: 103)
                )) != nil else { return nil }
                try? layout.setRatio(WorkspaceID(high: 0, low: 103), ratio: 0.5)
            }
            if panes >= 5 {
                guard (try? layout.split(
                    right,
                    direction: .right,
                    newPane: rightTop,
                    splitID: WorkspaceID(high: 0, low: 104)
                )) != nil else { return nil }
                try? layout.setRatio(WorkspaceID(high: 0, low: 104), ratio: 0.5)
            }
        }
        try? layout.focus(first)

        let window = AppWindow.make(version: "dev")
        window.appearance = appearance.appearance
        let size = NSSize(width: 1100, height: 620)
        window.setContentSize(size)
        // Keep the test window away from the pointer so hover does not show
        // an unfocused pane's controls, and away from the display.
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        let workspace = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: size),
            splitLayout: layout
        )
        workspace.cardStyle = .standard
        workspace.paneMaterial = material
        workspace.paneBackgroundColor = DesignTokens.Surface.pane
        var headers: [WorkspaceID: WorkspacePaneHeader] = [
            first: WorkspacePaneHeader(title: "zsh", subtitle: "~"),
            right: WorkspacePaneHeader(
                title: "make",
                subtitle: "~/src",
                progress: WorkspacePaneProgress(state: .normal, percent: 40)
            ),
            lower: WorkspacePaneHeader(title: "nvim", subtitle: "README.md"),
        ]
        if panes >= 4 {
            headers[leftLower] = WorkspacePaneHeader(title: "npm", subtitle: "~/src/app")
        }
        if panes >= 5 {
            headers[rightTop] = WorkspacePaneHeader(title: "top", subtitle: "~")
        }
        workspace.headerProvider = { headers[$0] ?? WorkspacePaneHeader(title: "zsh") }
        for pane in layout.paneIDs {
            // The real grid leaves the paper to the card, so the fixture body
            // does too.
            let body = NSView()
            body.wantsLayer = true
            body.layer?.backgroundColor = NSColor.clear.cgColor
            workspace.setContentView(body, for: pane)
        }
        window.contentView = workspace
        workspace.layoutSubtreeIfNeeded()
        workspace.setWindowBaseForCheck(DesignTokens.Surface.window, appearance: appearance.appearance)
        let chrome = WindowChrome(window: window)
        workspace.windowButtonsFrame = chrome.buttonsFrame(in: workspace)
        workspace.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        // Let the header re-layout and the control fade settle before the
        // pixels are read.
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))

        guard let theme = workspace.superview,
              let rep = theme.bitmapImageRepForCachingDisplay(in: theme.bounds)
        else { return nil }
        theme.cacheDisplay(in: theme.bounds, to: rep)
        var problems = reportWindowButtons(window: window, workspace: workspace, rep: rep)
        problems += windowChromeProblems(window: window, workspace: workspace)
        // The gap/pane pixels come from a layer render of the workspace: the
        // window-server material and the title-bar hierarchy are not needed,
        // and `cacheDisplay` cannot draw the glass paper offscreen on every
        // runner.
        let gapShot = snapshot(workspace, appearance: appearance)
        problems += gapProblems(appearance: appearance, workspace: workspace, shot: gapShot)
        let renderedGaps = renderedGapProblems(
            appearance: appearance,
            workspace: workspace,
            shot: gapShot
        )
        problems += renderedGaps
        let edge = checkEdges
            ? measurePaneEdges(
                appearance: appearance,
                workspace: workspace,
                shot: gapShot,
                material: material,
                increaseContrast: increaseContrast
            )
            : nil
        window.contentView = nil
        window.close()
        return WindowRender(shot: rep, problems: problems, gapProblems: renderedGaps, edge: edge)
    }

    /// The standard buttons stay AppKit's own views, sit inside the first card
    /// with equal leading and top insets, and every header row shares their
    /// vertical centre.
    private static func reportWindowButtons(
        window: NSWindow,
        workspace: SplitWorkspaceView,
        rep: NSBitmapImageRep
    ) -> [String] {
        guard let close = window.standardWindowButton(.closeButton),
              let zoom = window.standardWindowButton(.zoomButton)
        else {
            return ["the standard buttons are missing"]
        }
        var ancestor: NSView? = close.superview
        while let view = ancestor {
            if view === workspace || view.isDescendant(of: workspace) {
                return ["the close button is inside the workspace"]
            }
            ancestor = view.superview
        }
        guard close.superview === zoom.superview else {
            return ["the buttons do not share AppKit's container"]
        }
        print("window: render \(rep.pixelsWide)×\(rep.pixelsHigh)")
        return []
    }

    /// The derived geometry read back from the live frames: equal insets,
    /// one header row across every pane, and the title clear of the buttons.
    private static func windowChromeProblems(
        window: NSWindow,
        workspace: SplitWorkspaceView
    ) -> [String] {
        var problems: [String] = []
        let chrome = WindowChrome(window: window)
        guard let buttons = chrome.buttonsFrame(in: workspace),
              let card = workspace.paneCard(workspace.focusedPaneID)
        else { return ["the offscreen window has no button frames"] }
        let style = WorkspacePaneCardStyle.standard
        let cardFrame = card.convert(card.bounds, to: workspace)
        var cardProblems: [String] = []
        if !cardFrame.contains(buttons) {
            cardProblems.append("the first card does not hold the buttons")
        }
        if abs(cardFrame.minX - style.outerInset) > 0.5 {
            cardProblems.append("the first card starts at \(cardFrame.minX), want \(style.outerInset)")
        }
        if abs(cardFrame.minY - style.topInset) > 0.5 {
            cardProblems.append("the top row starts at \(cardFrame.minY), want \(style.topInset)")
        }
        let titleFrame = card.convert(card.headerTitleFrame, to: workspace)
        let markFrame = card.convert(card.headerMarkFrame, to: workspace)
        let controlFrames = card.headerControlFrames.map { card.convert($0, to: workspace) }
        if abs(titleFrame.midY - buttons.midY) > 0.5 {
            cardProblems.append("title centre \(titleFrame.midY) is not the buttons' \(buttons.midY)")
        }
        if controlFrames.contains(where: { abs($0.midY - buttons.midY) > 0.5 }) {
            cardProblems.append("a header control is off the button row")
        }
        let clearance = WorkspaceChrome.current.windowButtonGap
        let leadingFrame = markFrame.isEmpty ? titleFrame : markFrame
        if leadingFrame.minX < buttons.maxX + clearance - 0.5 {
            cardProblems.append(
                "the leading content starts at \(leadingFrame.minX), before the buttons' \(buttons.maxX) plus \(clearance)"
            )
        }
        for frame in [titleFrame, markFrame] + controlFrames {
            let overlap = frame.intersection(buttons)
            if !overlap.isNull, overlap.width > 0.01, overlap.height > 0.01 {
                cardProblems.append("header content overlaps a window button")
            }
        }
        if !cardProblems.isEmpty {
            problems += cardProblems
        }
        // Every top-row card shares one top, and every card one header height.
        let topRow = workspace.panePlacements().filter { $0.rect.y <= 0 }
        let tops = topRow.compactMap { placement in
            workspace.paneCard(placement.pane).map {
                $0.convert($0.bounds, to: workspace).minY
            }
        }
        if let firstTop = tops.first, tops.contains(where: { abs($0 - firstTop) > 0.5 }) {
            problems.append("top-row cards do not share a top")
        }
        if let firstTop = tops.first, abs(firstTop - style.topInset) > 0.5 {
            problems.append("the top row starts at \(firstTop), want \(style.topInset)")
        }
        let heights = workspace.panePlacements().compactMap {
            workspace.paneCard($0.pane)?.headerFrame.height
        }
        if let firstHeight = heights.first,
           heights.contains(where: { abs($0 - firstHeight) > 0.5 }) {
            problems.append("pane headers do not share one height")
        }
        let expectedHeader = (buttons.midY - (cardFrame.minY)) * 2
        if abs((heights.first ?? 0) - expectedHeader) > 0.5 {
            problems.append("the header is \(heights.first ?? 0) pt, want \(expectedHeader)")
        }
        return problems
    }

    /// The gap and the pane must read as two surfaces in the pixel evidence.
    private static func gapProblems(
        appearance: Appearance,
        workspace: SplitWorkspaceView,
        shot: Shot
    ) -> [String] {
        guard let card = workspace.paneCard(workspace.focusedPaneID) else {
            return ["no focused card"]
        }
        let cardFrame = card.convert(card.bounds, to: workspace)
        let gap = shot[Int(3 * scale), Int((workspace.bounds.height / 2) * scale)]
        let pane = shot[
            Int(cardFrame.midX * scale),
            Int((cardFrame.minY + 8) * scale)
        ]
        let delta = abs(gap.luminance - pane.luminance)
        var problems: [String] = []
        if delta < 6 {
            problems.append(
                String(format: "gap %@ %.1f, pane %@ %.1f, delta %.1f", gap.hex, gap.luminance, pane.hex, pane.luminance, delta)
            )
        }
        if appearance == .dark, gap.luminance <= pane.luminance {
            problems.append("the gap is not lighter than the pane in dark")
        }
        if appearance == .light, gap.luminance >= pane.luminance {
            problems.append("the gap is not darker than the pane in light")
        }
        print(String(
            format: "gap %@: gap %@ %.1f, pane %@ %.1f, delta %.1f",
            appearance.name, gap.hex, gap.luminance, pane.hex, pane.luminance, delta
        ))
        return problems
    }

    /// Measure every window gap from the rendered pixels. The token is the
    /// expectation only; the pixels decide. A wrong edge is named so a failure
    /// points at the source, and the same check runs at 2× and 1×.
    private static func renderedGapProblems(
        appearance: Appearance,
        workspace: SplitWorkspaceView,
        shot: Shot
    ) -> [String] {
        let placements = workspace.panePlacements()
        guard !placements.isEmpty else { return ["no panes to measure"] }
        let want = DesignTokens.Space.paneGap
        let tolerance: CGFloat = 0.5
        let windowBase = shot[1, 1]
        var frames: [WorkspaceID: NSRect] = [:]
        for placement in placements {
            guard let card = workspace.paneCard(placement.pane) else {
                return ["missing card for \(placement.pane.shortPrefix)"]
            }
            frames[placement.pane] = card.convert(card.bounds, to: workspace)
        }

        func pixelX(_ value: CGFloat) -> Int {
            min(max(Int((value * scale).rounded()), 0), shot.width - 1)
        }
        func pixelY(_ value: CGFloat) -> Int {
            min(max(Int((value * scale).rounded()), 0), shot.height - 1)
        }
        func isBackdrop(_ color: RGB) -> Bool {
            color.distance(to: windowBase) <= 2
        }
        // The plain separatorColor hairline in light sits within a few levels
        // of the window base, so a colour-only boundary cannot tell it from
        // the gap. The frame boundary names the first gap pixel; every pixel
        // up to the next boundary must be the window base, and the run is
        // measured in device pixels.
        func edgeGap(_ frame: NSRect, _ edge: GapEdge) -> CGFloat {
            switch edge {
            case .left:
                let y = pixelY(frame.midY)
                let limit = pixelX(frame.minX)
                var x = 0
                while x < limit, isBackdrop(shot[x, y]) { x += 1 }
                return CGFloat(x) / scale
            case .right:
                let y = pixelY(frame.midY)
                let limit = pixelX(frame.maxX)
                var x = shot.width - 1
                while x >= limit, isBackdrop(shot[x, y]) { x -= 1 }
                return CGFloat(shot.width - 1 - x) / scale
            case .top:
                let x = pixelX(frame.midX)
                let limit = pixelY(frame.minY)
                var y = 0
                while y < limit, isBackdrop(shot[x, y]) { y += 1 }
                return CGFloat(y) / scale
            case .bottom:
                let x = pixelX(frame.midX)
                let limit = pixelY(frame.maxY)
                var y = shot.height - 1
                while y >= limit, isBackdrop(shot[x, y]) { y -= 1 }
                return CGFloat(shot.height - 1 - y) / scale
            }
        }
        func backdropRun(from start: Int, to limit: Int, step: Int, sample: (Int) -> RGB) -> Int {
            var index = start
            var length = 0
            while index != limit, index >= 0, index < shot.width, isBackdrop(sample(index)) {
                index += step
                length += 1
            }
            return length
        }
        func internalGap(_ first: NSRect, _ second: NSRect, sideBySide: Bool) -> CGFloat? {
            if sideBySide {
                let top = max(first.minY, second.minY)
                let bottom = min(first.maxY, second.maxY)
                guard bottom - top > 8 else { return nil }
                let y = pixelY((top + bottom) / 2)
                // Confirm the sample sits between two cards' papers, two
                // points inside each frame, so header text cannot be sampled.
                let firstInside = max(pixelX(first.maxX) - Int(2 * scale), 0)
                let secondInside = min(pixelX(second.minX) + Int(2 * scale), shot.width - 1)
                guard !isBackdrop(shot[firstInside, y]),
                      !isBackdrop(shot[secondInside, y]) else {
                    return nil
                }
                let pixels = backdropRun(
                    from: pixelX(first.maxX),
                    to: pixelX(second.minX),
                    step: 1
                ) { shot[$0, y] }
                return pixels > 0 ? CGFloat(pixels) / scale : nil
            }
            let left = max(first.minX, second.minX)
            let right = min(first.maxX, second.maxX)
            guard right - left > 8 else { return nil }
            let x = pixelX((left + right) / 2)
            let firstInside = max(pixelY(first.maxY) - Int(2 * scale), 0)
            let secondInside = min(pixelY(second.minY) + Int(2 * scale), shot.height - 1)
            guard !isBackdrop(shot[x, firstInside]),
                  !isBackdrop(shot[x, secondInside]) else {
                return nil
            }
            let pixels = backdropRun(
                from: pixelY(first.maxY),
                to: pixelY(second.minY),
                step: 1
            ) { shot[x, $0] }
            return pixels > 0 ? CGFloat(pixels) / scale : nil
        }

        var problems: [String] = []
        let ordered = placements.compactMap { frames[$0.pane] }
        func check(_ name: String, _ measured: CGFloat) {
            guard abs(measured - want) > tolerance else { return }
            problems.append(
                String(format: "%@ is %.2f pt, want %.2f pt", name, measured, want)
            )
        }
        if let left = ordered.min(by: { $0.minX < $1.minX }) {
            check("left edge", edgeGap(left, .left))
        }
        if let right = ordered.max(by: { $0.maxX < $1.maxX }) {
            check("right edge", edgeGap(right, .right))
        }
        if let top = ordered.min(by: { $0.minY < $1.minY }) {
            check("top edge", edgeGap(top, .top))
        }
        if let bottom = ordered.max(by: { $0.maxY < $1.maxY }) {
            check("bottom edge", edgeGap(bottom, .bottom))
        }
        for first in ordered {
            for second in ordered where second != first {
                if second.minX > first.maxX, second.minX - first.maxX < 20,
                   min(first.maxY, second.maxY) - max(first.minY, second.minY) > 4 {
                    if let gap = internalGap(first, second, sideBySide: true) {
                        check("side-by-side gap", gap)
                    }
                }
                if second.minY > first.maxY, second.minY - first.maxY < 20,
                   min(first.maxX, second.maxX) - max(first.minX, second.minX) > 4 {
                    if let gap = internalGap(first, second, sideBySide: false) {
                        check("stacked gap", gap)
                    }
                }
            }
        }
        if !problems.isEmpty {
            problems.insert("window \(placements.count) panes \(appearance.name):", at: 0)
        }
        return problems
    }

    private enum GapEdge {
        case left, right, top, bottom
    }

    struct SplitLimitsRender {
        let shot: NSBitmapImageRep
        let workspace: SplitWorkspaceView
    }

    /// A 2×2 workspace with one column squeezed to the model's 0.05 ratio.
    /// Without a pane minimum the left column is a sliver; with the app's
    /// tokens it stops at a readable width. The pair documents the change.
    static func renderSplitLimits(
        appearance: Appearance,
        clamped: Bool
    ) -> SplitLimitsRender? {
        let first = WorkspaceID(high: 0, low: 1)
        let right = WorkspaceID(high: 0, low: 2)
        let leftLower = WorkspaceID(high: 0, low: 3)
        let rightLower = WorkspaceID(high: 0, low: 4)
        let root = WorkspaceID(high: 0, low: 101)
        let left = WorkspaceID(high: 0, low: 102)
        let rightNested = WorkspaceID(high: 0, low: 103)
        var layout = SplitLayout(pane: first)
        guard let rightSplit = try? layout.split(
            first,
            direction: .right,
            newPane: right,
            splitID: root
        ),
            (try? layout.split(
                first,
                direction: .down,
                newPane: leftLower,
                splitID: left
            )) != nil,
            (try? layout.split(
                rightSplit,
                direction: .down,
                newPane: rightLower,
                splitID: rightNested
            )) != nil
        else { return nil }
        try? layout.setRatio(left, ratio: 0.5)
        try? layout.setRatio(rightNested, ratio: 0.5)
        try? layout.setRatio(root, ratio: WorkspaceLimits.minRatio)
        try? layout.focus(first)

        let window = AppWindow.make(version: "dev")
        window.appearance = appearance.appearance
        let size = NSSize(width: 1100, height: 620)
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        let workspace = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: size),
            splitLayout: layout
        )
        workspace.cardStyle = .standard
        workspace.paneBackgroundColor = .textBackgroundColor
        workspace.minimumPaneWidth = clamped ? DesignTokens.Size.paneMinimumWidth : 0
        workspace.minimumPaneHeight = clamped ? DesignTokens.Height.paneMinimumHeight : 0
        let headers: [WorkspaceID: WorkspacePaneHeader] = [
            first: WorkspacePaneHeader(title: "zsh", subtitle: "~"),
            right: WorkspacePaneHeader(title: "make", subtitle: "~/src"),
            leftLower: WorkspacePaneHeader(title: "git", subtitle: "~/src/daVinci"),
            rightLower: WorkspacePaneHeader(title: "nvim", subtitle: "README.md"),
        ]
        workspace.headerProvider = { headers[$0] ?? WorkspacePaneHeader(title: "zsh") }
        for pane in layout.paneIDs {
            // The card draws the paper; the grid only shows it.
            let body = NSView()
            body.wantsLayer = true
            body.layer?.backgroundColor = NSColor.clear.cgColor
            workspace.setContentView(body, for: pane)
        }
        window.contentView = workspace
        workspace.layoutSubtreeIfNeeded()
        workspace.setWindowBaseForCheck(DesignTokens.Surface.window, appearance: appearance.appearance)
        let chrome = WindowChrome(window: window)
        workspace.windowButtonsFrame = chrome.buttonsFrame(in: workspace)
        workspace.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))

        guard let theme = workspace.superview,
              let rep = theme.bitmapImageRepForCachingDisplay(in: theme.bounds)
        else { return nil }
        theme.cacheDisplay(in: theme.bounds, to: rep)
        _ = reportWindowButtons(window: window, workspace: workspace, rep: rep)
        window.contentView = nil
        window.close()
        return SplitLimitsRender(shot: rep, workspace: workspace)
    }

    /// The pane placements must keep the installed minimums after the clamp.
    static func splitLimitProblems(_ workspace: SplitWorkspaceView) -> [String] {
        let minimumWidth = Int(DesignTokens.Size.paneMinimumWidth.rounded(.up))
        let minimumHeight = Int(DesignTokens.Height.paneMinimumHeight.rounded(.up))
        return workspace.panePlacements().flatMap { placement -> [String] in
            var problems: [String] = []
            if placement.rect.width < minimumWidth {
                problems.append("pane \(placement.pane.shortPrefix) is \(placement.rect.width) wide")
            }
            if placement.rect.height < minimumHeight {
                problems.append("pane \(placement.pane.shortPrefix) is \(placement.rect.height) high")
            }
            return problems
        }
    }

    /// A full-screen window: the same three panes with the window edge
    /// dropped, no title bar and no window buttons. The system reveals the
    /// buttons with the menu bar in a real full-screen space.
    struct FullScreenRender {
        let shot: Shot
        let card: WorkspacePaneCardView
        let workspace: SplitWorkspaceView
    }

    static func renderFullScreen(appearance: Appearance) -> FullScreenRender? {
        let first = WorkspaceID(high: 0, low: 1)
        let right = WorkspaceID(high: 0, low: 2)
        let lower = WorkspaceID(high: 0, low: 3)
        let leftLower = WorkspaceID(high: 0, low: 4)
        var layout = SplitLayout(pane: first)
        guard let rightSplit = try? layout.split(
            first,
            direction: .right,
            newPane: right,
            splitID: WorkspaceID(high: 0, low: 101)
        ),
            (try? layout.split(
                rightSplit,
                direction: .down,
                newPane: lower,
                splitID: WorkspaceID(high: 0, low: 102)
            )) != nil
        else { return nil }
        try? layout.setRatio(WorkspaceID(high: 0, low: 101), ratio: 0.56)
        try? layout.setRatio(WorkspaceID(high: 0, low: 102), ratio: 0.5)
        try? layout.focus(first)

        // Full screen keeps the gap around the panes; only the system window
        // buttons move out of the first row.
        let size = NSRect(x: 0, y: 0, width: 1470, height: 956)
        let style = WorkspacePaneCardStyle.standard
        let workspace = SplitWorkspaceView(frame: size, splitLayout: layout)
        workspace.cardStyle = style
        workspace.paneBackgroundColor = DesignTokens.Surface.pane
        let headers: [WorkspaceID: WorkspacePaneHeader] = [
            first: WorkspacePaneHeader(title: "zsh", subtitle: "~"),
            right: WorkspacePaneHeader(title: "make", subtitle: "~/src"),
            lower: WorkspacePaneHeader(title: "nvim", subtitle: "README.md"),
        ]
        workspace.headerProvider = { headers[$0] ?? WorkspacePaneHeader(title: "zsh") }
        for pane in layout.paneIDs {
            // The real grid leaves the paper to the card, so the fixture body
            // does too; a second fill would hide the focused paper.
            let body = NSView()
            body.wantsLayer = true
            body.layer?.backgroundColor = NSColor.clear.cgColor
            workspace.setContentView(body, for: pane)
        }
        let container = backdrop(size, appearance: appearance)
        workspace.frame = container.bounds
        workspace.autoresizingMask = [.width, .height]
        container.addSubview(workspace)
        workspace.layoutSubtreeIfNeeded()
        workspace.setFullScreenForCheck(true)
        workspace.layoutSubtreeIfNeeded()
        guard let card = workspace.paneCard(first) else { return nil }
        return FullScreenRender(
            shot: snapshot(container, appearance: appearance),
            card: card,
            workspace: workspace
        )
    }

    private static func fullScreenProblems(_ render: FullScreenRender) -> [String] {
        var problems: [String] = []
        let inset = WorkspacePaneCardStyle.standard.outerInset
        let frame = render.card.convert(render.card.bounds, to: render.workspace)
        if abs(frame.minX - inset) > 0.5 || abs(frame.minY - inset) > 0.5 {
            problems.append("card starts at \(frame.minX), \(frame.minY), want \(inset)")
        }
        if abs(render.card.headerFrame.height - DesignTokens.Height.paneHeader) > 0.5 {
            problems.append("header is \(render.card.headerFrame.height) pt in full screen")
        }
        if render.card.isTitleBarRow {
            problems.append("a full-screen header still acts as the title bar")
        }
        if render.shot.width != Int(1470 * scale) || render.shot.height != Int(956 * scale) {
            problems.append("size is \(render.shot.width)×\(render.shot.height)")
        }
        return problems
    }

    /// The pane paper over a black and a white test backdrop, the closest
    /// offscreen stand-in for a window behind the glass. The fill must shift
    /// between them and the default text must keep 7:1 over both.
    static func glassBackdropChecks(
        appearance: Appearance
    ) -> (problems: [String], summary: String, shots: [Shot]) {
        let size = NSRect(x: 0, y: 0, width: 400, height: 300)
        var fills: [RGB] = []
        var shots: [Shot] = []
        // WindowServer owns the system material, so an offscreen render sees
        // its paper tint only. Composite that tint over the two backdrops:
        // this is the brightest case for the white backdrop and the widest
        // possible fill shift.
        let savedChrome = WorkspaceChrome.current
        WorkspaceChrome.current.makePaneSurface = { _, _, _ in
            WorkspacePaneSurface(view: NSView(), appliesTint: false, installsContent: false)
        }
        defer { WorkspaceChrome.current = savedChrome }
        for background in [NSColor.black, NSColor.white] {
            let container = NSView(frame: size)
            container.appearance = appearance.appearance
            container.wantsLayer = true
            var resolved = background
            appearance.appearance.performAsCurrentDrawingAppearance {
                resolved = background.usingColorSpace(.sRGB) ?? background
                container.layer?.backgroundColor = resolved.cgColor
            }
            let card = WorkspacePaneCardView(
                pane: WorkspaceID(high: 0, low: 90),
                style: WorkspacePaneCardStyle.standard
            )
            card.frame = size
            card.paneMaterial = .glass
            container.addSubview(card)
            card.apply(header: WorkspacePaneHeader(title: "zsh", subtitle: "~"), zoomed: false)
            card.setFocus(true, showsFocus: true, animated: false)
            card.layoutSubtreeIfNeeded()
            let shot = snapshot(container, appearance: appearance)
            fills.append(shot[Int(size.midX * scale), Int((size.height - 6) * scale)])
            shots.append(shot)
        }
        guard fills.count == 2 else { return (["the backdrop renders failed"], "", shots) }
        let palette = TerminalTheme.palette(for: appearance == .dark ? .dark : .light)
        func contrast(_ fill: RGB) -> Double {
            let under = RGBAColor(
                red: CGFloat(fill.r) / 255,
                green: CGFloat(fill.g) / 255,
                blue: CGFloat(fill.b) / 255
            )
            let fg = palette.foreground
            let text = RGBAColor(
                red: fg.red * fg.alpha + under.red * (1 - fg.alpha),
                green: fg.green * fg.alpha + under.green * (1 - fg.alpha),
                blue: fg.blue * fg.alpha + under.blue * (1 - fg.alpha)
            )
            return ThemeContrast.ratio(text, under)
        }
        let black = fills[0]
        let white = fills[1]
        let blackRatio = contrast(black)
        let whiteRatio = contrast(white)
        let shift = abs(black.luminance - white.luminance)
        var problems: [String] = []
        if shift < 12 {
            problems.append(
                String(format: "the pane fill barely shifts between the backdrops (%.1f levels)", shift)
            )
        }
        if blackRatio < 7 || whiteRatio < 7 {
            problems.append(
                String(format: "text contrast %.2f:1 over black, %.2f:1 over white", blackRatio, whiteRatio)
            )
        }
        let summary = String(
            format: "glass %@: fill %@ over black, %@ over white (shift %.1f levels); text %.2f:1 and %.2f:1",
            appearance.name, black.hex, white.hex, shift, blackRatio, whiteRatio
        )
        return (problems, summary, shots)
    }

    /// The installed fallback pane surface over a plain test ground: the card
    /// paints its paper at the token alpha and draws one plain separator
    /// hairline, the same tone on all four sides, with no gradient layer. This
    /// renders the same `GlassSurface.makePane` factory the app installs on
    /// releases below macOS 26.
    static func paneEdgeChecks(
        appearance: Appearance
    ) -> (problems: [String], summary: String) {
        let saved = WorkspaceChrome.current
        var chrome = saved
        chrome.makePaneSurface = { content, radius, tint in
            GlassSurface.makePane(content: content, cornerRadius: radius, tint: tint)
        }
        WorkspaceChrome.current = chrome
        defer { WorkspaceChrome.current = saved }

        let size = NSRect(x: 0, y: 0, width: 620, height: 420)
        let container = NSView(frame: size)
        container.appearance = appearance.appearance
        container.wantsLayer = true
        appearance.appearance.performAsCurrentDrawingAppearance {
            let window = DesignTokens.Surface.window.usingColorSpace(.sRGB)
                ?? DesignTokens.Surface.window
            container.layer?.backgroundColor = window.cgColor
        }
        let card = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 91),
            style: WorkspacePaneCardStyle.standard
        )
        card.frame = size.insetBy(dx: 10, dy: 10)
        card.paneMaterial = .glass
        container.addSubview(card)
        card.apply(header: WorkspacePaneHeader(title: "zsh", subtitle: "~"), zoomed: false)
        card.setFocus(true, showsFocus: true, animated: false)
        card.refreshForAccessibilityDisplay()
        card.layoutSubtreeIfNeeded()

        let shot = snapshot(container, appearance: appearance)
        func tone(_ x: CGFloat, _ y: CGFloat) -> RGB {
            // Floor, not round: the sample names the device pixel that
            // contains the point, so the first pixel inside an edge is the
            // edge the eye sees rather than the one after it.
            shot[
                min(max(Int((x * scale).rounded(.down)), 0), shot.width - 1),
                min(max(Int((y * scale).rounded(.down)), 0), shot.height - 1)
            ]
        }
        let frame = card.frame
        let ground = tone(4, 4)
        let body = tone(frame.midX, frame.midY)
        let paper = tone(frame.midX, frame.maxY - 8)
        var problems: [String] = []
        let inside = 0.5 / scale
        let samples = [
            ("left", tone(frame.minX + inside, frame.midY)),
            ("right", tone(frame.maxX - inside, frame.midY)),
            ("top", tone(frame.midX, frame.minY + inside)),
            ("bottom", tone(frame.midX, frame.maxY - inside)),
        ]
        if let first = samples.first,
           let bad = samples.first(where: { $0.1.distance(to: first.1) > 2 }) {
            problems.append("the \(bad.0) edge is \(bad.1.hex), not the \(first.0)'s \(first.1.hex)")
        }
        for (side, edge) in samples {
            if edge.distance(to: paper) < 6 {
                problems.append("the \(side) hairline \(edge.hex) matches paper \(paper.hex)")
            }
            if appearance == .dark, edge.distance(to: ground) < 6 {
                problems.append("the \(side) hairline \(edge.hex) matches the ground \(ground.hex)")
            }
        }
        if body.distance(to: ground) <= 2 {
            problems.append("the installed pane surface paints no tone of its own over the test ground")
        }
        let windowTone = appearance.resolve(DesignTokens.Surface.window)
        if appearance == .dark, body.luminance >= windowTone.luminance {
            problems.append(
                "the installed pane body \(body.hex) is not darker than the window base \(windowTone.hex)"
            )
        } else if appearance == .light, body.luminance <= windowTone.luminance {
            problems.append(
                "the installed pane body \(body.hex) is not lighter than the window base \(windowTone.hex)"
            )
        }
        if card.paneSurfaceViewForChecks == nil {
            problems.append("the card installs no pane surface")
        }
        if let layer = card.layer {
            if abs(layer.borderWidth - DesignTokens.Line.paneEdge) > 0.01 {
                problems.append("the edge is \(layer.borderWidth) pt, want \(DesignTokens.Line.paneEdge)")
            }
            if layer.cornerCurve != .continuous {
                problems.append("the edge corner is not continuous")
            }
            if drawsGradientLayer(layer) {
                problems.append("the card has a gradient layer")
            }
        } else {
            problems.append("the card has no layer")
        }
        let sides = samples.map { "\($0.0) \($0.1.hex)" }.joined(separator: ", ")
        let summary = "edge \(appearance.name): \(sides); paper \(paper.hex), body \(body.hex), ground \(ground.hex)"
        return (problems, summary)
    }

    struct PaneEdgeMeasurement {
        var problems: [String] = []
        var summary: String = ""
        var minimumPaperStep = Int.max
        var minimumBackdropStep = Int.max
        var maximumWidth = 0
    }

    /// Every comfortable pane card below macOS 26 and in Paper draws one
    /// plain `separatorColor` hairline at rest, and Increase Contrast widens
    /// and strengthens it. Each card's four straight edges are sampled at the
    /// first device pixel inside the frame and must differ from both the
    /// card's own paper and the window backdrop in the gap. The border lives
    /// on the clipped continuous-corner card layer, so it traces the rounded
    /// edge without a second shape.
    static func measurePaneEdges(
        appearance: Appearance,
        workspace: SplitWorkspaceView,
        shot: Shot,
        material: Workspace.PaneMaterial,
        increaseContrast: Bool
    ) -> PaneEdgeMeasurement {
        let minimumStep = 6
        let materialName = material == .paper ? "paper" : "glass"
        var result = PaneEdgeMeasurement()
        let cards = workspace.panePlacements().compactMap {
            placement -> (WorkspaceID, WorkspacePaneCardView, NSRect)? in
            guard let card = workspace.paneCard(placement.pane) else { return nil }
            return (placement.pane, card, card.convert(card.bounds, to: workspace))
        }
        guard !cards.isEmpty else {
            result.problems = ["no cards to measure"]
            return result
        }
        let backdrop = shot[1, 1]
        let expectedBorder = increaseContrast
            ? DesignTokens.Line.paneEdgeIncreaseContrast
            : DesignTokens.Line.paneEdge
        let currentScale = scale
        func firstPixel(_ value: CGFloat, limit: Int) -> Int {
            min(max(Int((value * currentScale).rounded(.down)), 0), limit - 1)
        }
        func lastPixel(_ value: CGFloat, limit: Int) -> Int {
            min(max(Int((value * currentScale).rounded(.up)) - 1, 0), limit - 1)
        }
        var edgeHex = ""
        var paperHex = ""
        for (pane, card, frame) in cards {
            let label = pane.shortPrefix
            if let layer = card.layer {
                if abs(layer.borderWidth - expectedBorder) > 0.01 {
                    result.problems.append(
                        "card \(label) edge is \(layer.borderWidth) pt, want \(expectedBorder)"
                    )
                }
                if layer.cornerCurve != .continuous {
                    result.problems.append("card \(label) edge corner is not continuous")
                }
                if drawsGradientLayer(layer) {
                    result.problems.append("card \(label) has a gradient layer")
                }
            } else {
                result.problems.append("card \(label) has no layer")
            }
            let midX = firstPixel(frame.midX, limit: shot.width)
            let midY = firstPixel(frame.midY, limit: shot.height)
            let left = firstPixel(frame.minX, limit: shot.width)
            let right = lastPixel(frame.maxX, limit: shot.width)
            let top = firstPixel(frame.minY, limit: shot.height)
            let bottom = lastPixel(frame.maxY, limit: shot.height)
            // The bottom padding is paper in every state; the header text and
            // control glyphs stay out of the sample.
            let paper = shot[midX, firstPixel(max(frame.minY, frame.maxY - 8), limit: shot.height)]
            let samples: [(String, Int, Int, Int, Int)] = [
                ("left", left, midY, 1, 0),
                ("right", right, midY, -1, 0),
                ("top", midX, top, 0, 1),
                ("bottom", midX, bottom, 0, -1),
            ]
            for (side, x, y, dx, dy) in samples {
                let edge = shot[x, y]
                if edgeHex.isEmpty {
                    edgeHex = edge.hex
                    paperHex = paper.hex
                }
                let paperStep = edge.distance(to: paper)
                let backdropStep = edge.distance(to: backdrop)
                result.minimumPaperStep = min(result.minimumPaperStep, paperStep)
                result.minimumBackdropStep = min(result.minimumBackdropStep, backdropStep)
                if paperStep < minimumStep {
                    result.problems.append(
                        "card \(label) \(side) edge \(edge.hex) is \(paperStep) from paper \(paper.hex)"
                    )
                }
                // Plain separatorColor sits within two levels of the light
                // window base; in light the hairline is read against the
                // paper, while dark and Increase Contrast must clear both.
                if increaseContrast || appearance == .dark {
                    if backdropStep < minimumStep {
                        result.problems.append(
                            "card \(label) \(side) edge \(edge.hex) is \(backdropStep) from backdrop \(backdrop.hex)"
                        )
                    }
                }
                var width = 0
                var sx = x
                var sy = y
                while sx >= 0, sy >= 0, sx < shot.width, sy < shot.height, width < 8,
                      shot[sx, sy].distance(to: paper) > 2 {
                    width += 1
                    sx += dx
                    sy += dy
                }
                result.maximumWidth = max(result.maximumWidth, width)
            }
        }
        result.summary = String(
            format: "edges %@ %@ %dx: %@ cards, edge %@ paper %@ backdrop %@, steps paper %d backdrop %d, width %d px",
            materialName, appearance.name, Int(currentScale), "\(cards.count)",
            edgeHex, paperHex, backdrop.hex,
            result.minimumPaperStep, result.minimumBackdropStep, result.maximumWidth
        )
        return result
    }

    /// Compact spacing leaves the one divider between flush panes to the
    /// split view, so a compact card draws no edge and no gradient layer at
    /// rest or with Increase Contrast.
    static func compactCardEdgeProblems(appearance: Appearance) -> [String] {
        var style = WorkspacePaneCardStyle.standard
        style.gap = DesignTokens.Line.compactDivider / 2
        style.outerInset = DesignTokens.Space.paneGapCompact
        style.topInset = DesignTokens.Space.paneGapCompact
        style.cornerRadius = 0
        let card = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 94),
            style: style
        )
        card.appearance = appearance.appearance
        var problems: [String] = []
        func edgeWidth() -> CGFloat {
            guard let layer = card.layer else { return -1 }
            return layer.borderWidth
        }
        func hasGradient() -> Bool {
            guard let layer = card.layer else { return true }
            return drawsGradientLayer(layer)
        }
        WorkspaceMotion.increaseContrastOverride = false
        card.refreshForAccessibilityDisplay()
        if edgeWidth() != 0 {
            problems.append("compact card draws a \(edgeWidth()) pt edge at rest")
        }
        if hasGradient() {
            problems.append("compact card shows a gradient layer at rest")
        }
        WorkspaceMotion.increaseContrastOverride = true
        card.refreshForAccessibilityDisplay()
        if edgeWidth() != 0 {
            problems.append(
                "compact card draws a \(edgeWidth()) pt edge with Increase Contrast"
            )
        }
        if hasGradient() {
            problems.append("compact card shows a gradient layer with Increase Contrast")
        }
        WorkspaceMotion.increaseContrastOverride = nil
        return problems
    }

    /// A comfortable card's surface by release and material. On macOS 26 and
    /// later Glass is AppKit's `NSGlassEffectView` with the content in
    /// `contentView`, the card radius, clear glass and the paper tint at
    /// `Glass.paneTintAlpha`; the card draws no edge or gradient of its own.
    /// Below macOS 26, in the forced fallback and in Paper the card keeps the
    /// active behind-window material with one plain `separatorColor` hairline;
    /// Increase Contrast forces Paper and widens the hairline. Compact cards
    /// stay on the fallback material with no edge.
    static func paneSurfaceChecks(
        appearance: Appearance
    ) -> (problems: [String], summary: String) {
        let savedChrome = WorkspaceChrome.current
        let savedFallback = GlassSurface.forcesFallback
        let savedIncreaseContrast = WorkspaceMotion.increaseContrastOverride
        let savedReduceTransparency = WorkspaceMotion.reduceTransparencyOverride
        var problems: [String] = []
        var notes: [String] = []
        defer {
            WorkspaceChrome.current = savedChrome
            GlassSurface.forcesFallback = savedFallback
            WorkspaceMotion.increaseContrastOverride = savedIncreaseContrast
            WorkspaceMotion.reduceTransparencyOverride = savedReduceTransparency
        }
        var chrome = savedChrome
        chrome.makePaneSurface = { content, radius, tint in
            GlassSurface.makePane(content: content, cornerRadius: radius, tint: tint)
        }
        WorkspaceChrome.current = chrome
        WorkspaceMotion.increaseContrastOverride = false
        WorkspaceMotion.reduceTransparencyOverride = false

        let size = NSRect(x: 0, y: 0, width: 400, height: 300)
        func card(id: Int, material: Workspace.PaneMaterial = .glass) -> WorkspacePaneCardView {
            let view = WorkspacePaneCardView(
                pane: WorkspaceID(high: 0, low: UInt64(id)),
                style: WorkspacePaneCardStyle.standard
            )
            view.appearance = appearance.appearance
            view.frame = size
            view.paneMaterial = material
            view.setFocus(true, showsFocus: true, animated: false)
            view.refreshForAccessibilityDisplay()
            view.layoutSubtreeIfNeeded()
            return view
        }
        #if compiler(>=6.2)
        @available(macOS 26.0, *)
        func resolvedTintAlpha(_ view: NSView) -> (alpha: CGFloat, color: NSColor?) {
            var alpha: CGFloat = -1
            var color: NSColor?
            view.effectiveAppearance.performAsCurrentDrawingAppearance {
                if let tint = (view as? NSGlassEffectView)?.tintColor,
                   let resolved = tint.usingColorSpace(.sRGB) {
                    alpha = resolved.alphaComponent
                    color = resolved
                }
            }
            return (alpha, color)
        }
        #endif
        func edgeWidth(_ view: NSView) -> CGFloat {
            let backing = view.layer
            return backing?.borderWidth ?? -1
        }
        func paperMatch(_ color: NSColor?, _ want: NSColor) -> Bool {
            guard let color else { return false }
            let opaque = color.withAlphaComponent(1)
            return colorsMatch(opaque, want, in: appearance.appearance)
        }

        GlassSurface.forcesFallback = false
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glassCard = card(id: 95)
            if let glass = glassCard.paneSurfaceViewForChecks as? NSGlassEffectView {
                if glass.style != .clear {
                    problems.append("the system glass style is not clear")
                }
                if abs(glass.cornerRadius - DesignTokens.Radius.pane) > 0.5 {
                    problems.append("the glass radius is \(glass.cornerRadius), want \(DesignTokens.Radius.pane)")
                }
                if glass.contentView == nil || glass.contentView?.superview !== glass {
                    problems.append("the pane content is not the glass contentView")
                }
                let tint = resolvedTintAlpha(glass)
                let focusedAlpha = min(
                    1,
                    max(0, DesignTokens.Glass.paneTintAlpha + DesignTokens.Glass.paneFocusTintAlphaStep)
                )
                if abs(tint.alpha - focusedAlpha) > 0.01 {
                    problems.append("the focused glass tint alpha is \(tint.alpha), want \(focusedAlpha)")
                }
                if !paperMatch(tint.color, DesignTokens.Surface.paneFocused) {
                    problems.append("the focused glass tint is not the focused paper")
                }
                if (edgeWidth(glassCard) ?? -1) != 0 {
                    problems.append("the system glass card draws a layer edge")
                }
                if let layer = glassCard.layer, drawsGradientLayer(layer) {
                    problems.append("the system glass card has a gradient layer")
                }
                notes.append("system glass clear, focused alpha \(String(format: "%.2f", tint.alpha))")
            } else {
                problems.append("a comfortable glass card on macOS 26+ is not NSGlassEffectView")
            }
            glassCard.setFocus(false, showsFocus: true, animated: false)
            glassCard.refreshForAccessibilityDisplay()
            if let glass = glassCard.paneSurfaceViewForChecks as? NSGlassEffectView {
                let tint = resolvedTintAlpha(glass)
                if abs(tint.alpha - DesignTokens.Glass.paneTintAlpha) > 0.01 {
                    problems.append("the unfocused glass tint alpha is \(tint.alpha), want \(DesignTokens.Glass.paneTintAlpha)")
                }
                if !paperMatch(tint.color, DesignTokens.Surface.pane) {
                    problems.append("the unfocused glass tint is not the pane paper")
                }
            }
            if glassCard.usesSystemGlassForChecks == false {
                problems.append("the comfortable glass card does not report system glass")
            }

            var compactStyle = WorkspacePaneCardStyle.standard
            compactStyle.gap = DesignTokens.Line.compactDivider / 2
            compactStyle.outerInset = DesignTokens.Space.paneGapCompact
            compactStyle.topInset = DesignTokens.Space.paneGapCompact
            compactStyle.cornerRadius = 0
            let compact = WorkspacePaneCardView(
                pane: WorkspaceID(high: 0, low: 96),
                style: compactStyle
            )
            compact.appearance = appearance.appearance
            compact.frame = size
            compact.paneMaterial = .glass
            compact.layoutSubtreeIfNeeded()
            if compact.paneSurfaceViewForChecks is NSGlassEffectView {
                problems.append("a compact card uses system glass and would draw an edge beside the divider")
            }
            if (edgeWidth(compact) ?? -1) != 0 {
                problems.append("a compact card draws an edge")
            }
        } else {
            let fallbackCard = card(id: 95)
            if fallbackCard.usesSystemGlassForChecks {
                problems.append("system glass is reported below macOS 26")
            }
            if (edgeWidth(fallbackCard) ?? -1) != DesignTokens.Line.paneEdge {
                problems.append("the below-26 glass card edge is not one plain hairline")
            }
        }
        #else
        let fallbackCard = card(id: 95)
        if fallbackCard.usesSystemGlassForChecks {
            problems.append("system glass is reported without the macOS 26 SDK")
        }
        if (edgeWidth(fallbackCard) ?? -1) != DesignTokens.Line.paneEdge {
            problems.append("the below-26 glass card edge is not one plain hairline")
        }
        #endif

        // Forced fallback: the behind-window material pinned active and one
        // plain separator hairline on the card.
        GlassSurface.forcesFallback = true
        let fallback = card(id: 97)
        if let effect = fallback.paneSurfaceViewForChecks as? NSVisualEffectView {
            if effect.material != DesignTokens.Glass.paneFallbackMaterial {
                problems.append("the fallback material is \(effect.material.rawValue), not the pane token")
            }
            if effect.blendingMode != .behindWindow {
                problems.append("the fallback material does not sample behind the window")
            }
            if effect.state != .active {
                problems.append("the fallback material state is \(effect.state.rawValue), not active")
            }
        } else {
            problems.append("the fallback glass card is not NSVisualEffectView")
        }
        if abs((edgeWidth(fallback) ?? -1) - DesignTokens.Line.paneEdge) > 0.01 {
            problems.append("the fallback card edge is \((edgeWidth(fallback) ?? -1)) pt, want \(DesignTokens.Line.paneEdge)")
        }
        if let layer = fallback.layer, let border = layer.borderColor {
            let colour = NSColor(cgColor: border)
            if !colorsMatch(colour ?? .clear, .separatorColor, in: appearance.appearance) {
                problems.append("the fallback hairline is not separatorColor")
            }
        } else {
            problems.append("the fallback card has no hairline colour")
        }
        notes.append("fallback material active with one separator hairline")

        // Paper: opaque paper with the same plain hairline; Increase Contrast
        // forces Paper and widens the hairline.
        GlassSurface.forcesFallback = false
        let paper = card(id: 98, material: .paper)
        if paper.paneSurfaceViewForChecks != nil {
            problems.append("a Paper card installs a material")
        }
        if abs((edgeWidth(paper) ?? -1) - DesignTokens.Line.paneEdge) > 0.01 {
            problems.append("the Paper card edge is \((edgeWidth(paper) ?? -1)) pt, want \(DesignTokens.Line.paneEdge)")
        }
        if abs(paper.paperAlpha - 1) > 0.01 || paper.effectivePaneMaterial != .paper {
            problems.append("a Paper card is not opaque")
        }
        WorkspaceMotion.increaseContrastOverride = true
        paper.refreshForAccessibilityDisplay()
        if paper.effectivePaneMaterial != .paper {
            problems.append("Increase Contrast did not force Paper")
        }
        if abs((edgeWidth(paper) ?? -1) - DesignTokens.Line.paneEdgeIncreaseContrast) > 0.01 {
            problems.append("the Increase Contrast hairline is \((edgeWidth(paper) ?? -1)) pt, want \(DesignTokens.Line.paneEdgeIncreaseContrast)")
        }
        if let layer = paper.layer, let border = layer.borderColor {
            let colour = NSColor(cgColor: border)
            if !colorsMatch(colour ?? .clear, DesignTokens.Line.paneEdgeIncreaseContrastColor, in: appearance.appearance) {
                problems.append("the Increase Contrast hairline is not the token blend")
            }
        } else {
            problems.append("the Increase Contrast card has no hairline colour")
        }
        WorkspaceMotion.increaseContrastOverride = false

        // Reduce Transparency forces Paper even when the material is Glass.
        WorkspaceMotion.reduceTransparencyOverride = true
        let reduced = card(id: 99, material: .glass)
        if reduced.effectivePaneMaterial != .paper || reduced.paneSurfaceViewForChecks != nil {
            problems.append("Reduce Transparency did not force an opaque Paper card")
        }
        if abs((edgeWidth(reduced) ?? -1) - DesignTokens.Line.paneEdge) > 0.01 {
            problems.append("the Reduce Transparency card edge is not one plain hairline")
        }
        WorkspaceMotion.reduceTransparencyOverride = false

        // The tint alpha keeps terminal text at 7:1 against the token window
        // base in both appearances.
        let paperToken = appearance.resolve(DesignTokens.Surface.pane)
        let windowToken = appearance.resolve(DesignTokens.Surface.window)
        let tintAlpha = DesignTokens.Glass.paneTintAlpha
        let composited = RGB(
            Int((Double(paperToken.r) * tintAlpha + Double(windowToken.r) * (1 - tintAlpha)).rounded()),
            Int((Double(paperToken.g) * tintAlpha + Double(windowToken.g) * (1 - tintAlpha)).rounded()),
            Int((Double(paperToken.b) * tintAlpha + Double(windowToken.b) * (1 - tintAlpha)).rounded())
        )
        let palette = TerminalTheme.palette(for: appearance == .dark ? .dark : .light)
        let fg = palette.foreground
        let under = RGBAColor(
            red: CGFloat(composited.r) / 255,
            green: CGFloat(composited.g) / 255,
            blue: CGFloat(composited.b) / 255
        )
        let text = RGBAColor(
            red: fg.red * fg.alpha + under.red * (1 - fg.alpha),
            green: fg.green * fg.alpha + under.green * (1 - fg.alpha),
            blue: fg.blue * fg.alpha + under.blue * (1 - fg.alpha)
        )
        let contrast = ThemeContrast.ratio(text, under)
        if contrast < 7 {
            problems.append(String(format: "the glass tint text contrast is %.2f:1, want 7:1", contrast))
        }
        notes.append(String(format: "glass tint %.2f keeps text at %.1f:1", tintAlpha, contrast))
        return (problems, "surface \(appearance.name): " + notes.joined(separator: "; "))
    }

    static func drawsGradientLayer(_ layer: CALayer) -> Bool {
        if layer is CAGradientLayer { return true }
        for sublayer in layer.sublayers ?? [] where drawsGradientLayer(sublayer) {
            return true
        }
        return false
    }

    static func renderPalette(appearance: Appearance) -> Shot? {
        let controller = FinderPanelController()
        guard controller.contentSize.height > 0 else { return nil }
        // WindowServer composites the panel's glass. The evidence shows the
        // content over an opaque overlay tone, as the quick-connect render
        // does, so the rows stay readable in dark and light.
        let content = controller.glassContent
        content.removeFromSuperview()
        content.translatesAutoresizingMaskIntoConstraints = true
        let size = NSRect(origin: .zero, size: controller.contentSize)
        let container = surface(size, appearance: appearance, fill: .windowBackgroundColor)
        content.frame = size
        container.addSubview(content)
        content.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    /// Find over a terminal: the dim over the whole viewport and one grey
    /// outline per match, the current one stronger. The capture is the
    /// light/dark evidence for the match outline and the dim.
    static func renderFindMatch(appearance: Appearance) -> Shot {
        let variant: TerminalThemeVariant = appearance == .dark ? .dark : .light
        let renderer = CoreTextTerminalRenderer(
            font: TerminalFont(family: "", size: DesignTokens.Font.monoSize),
            palette: TerminalTheme.palette(for: variant),
            displayScale: scale
        )
        let columns = 34
        let rows = 4
        let metrics = renderer.metrics
        let size = NSRect(
            x: 0,
            y: 0,
            width: CGFloat(columns) * metrics.cellWidth,
            height: CGFloat(rows) * metrics.cellHeight
        )
        let lines = [
            "the quick brown fox jumps over",
            "a lazy dog and the lazy cat sleep",
            "enough rows to show the dim",
        ]
        var screenRows: [TerminalRow] = lines.map { line in
            var cells = Array(repeating: TerminalCell(text: " "), count: columns)
            for (index, character) in line.prefix(columns).enumerated() {
                cells[index].text = String(character)
            }
            return TerminalRow(cells: cells)
        }
        while screenRows.count < rows {
            screenRows.append(.blank(columns: columns))
        }
        let frame = TerminalFrame(columns: columns, rows: rows, screenRows: screenRows)
        let source = DesignTerminalFrameSource(frame: frame)
        let view = TerminalView(frame: size, renderer: renderer)
        view.frameSource = source
        view.findStyle = TerminalFindStyle(
            dimAlpha: DesignTokens.Find.dimAlpha,
            matchAlpha: DesignTokens.Find.matchAlpha,
            currentMatchAlpha: DesignTokens.Find.currentMatchAlpha,
            cornerRadius: DesignTokens.Find.matchRadius,
            borderWidth: DesignTokens.Find.matchBorderWidth
        )
        view.findHighlights = [
            TerminalFindHighlight(row: 0, column: 16, length: 3, isCurrent: false),
            TerminalFindHighlight(row: 1, column: 12, length: 4, isCurrent: true),
        ]
        view.isFindActive = true
        return snapshot(view, appearance: appearance) { view in
            guard let terminal = view as? TerminalView else { return }
            terminal.isRenderVisible = true
            terminal.invalidateFrame()
            terminal.needsDisplay = true
            terminal.displayIfNeeded()
        }
    }

    static func renderFirstRun(appearance: Appearance) -> Shot {
        let size = NSRect(x: 0, y: 0, width: 520, height: 320)
        let container = surface(size, appearance: appearance, fill: .windowBackgroundColor)
        let view = FirstRunView()
        view.frame = container.bounds
        container.addSubview(view)
        view.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    static func renderFindBar(appearance: Appearance) -> Shot {
        let size = NSRect(x: 0, y: 0, width: 640, height: 160)
        let container = surface(size, appearance: appearance, fill: .textBackgroundColor)
        let source = DesignFindSource()
        let controller = FindBarController(host: container, source: source)
        controller.show()
        controller.setQuery("alpha")
        _ = controller.searchStep(budgetSeconds: 60)
        container.layoutSubtreeIfNeeded()

        // WindowServer composites the bar's glass, and the offscreen material
        // renders white in dark. Show the row's content at the bar's frame
        // over the paper, so the controls stay readable at 2×.
        let bar = controller.barView
        let content = controller.glassContent
        let frame = bar.frame
        bar.removeFromSuperview()
        content.removeFromSuperview()
        content.translatesAutoresizingMaskIntoConstraints = true
        content.frame = frame
        container.addSubview(content)
        content.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    static func renderRenameSheet(appearance: Appearance) -> Shot {
        let sheet = RenameSheetViewController(title: "Rename Session", initialName: "orion") { _ in nil }
        let size = NSRect(origin: .zero, size: sheet.preferredContentSizeForSheet)
        let container = surface(size, appearance: appearance, fill: .windowBackgroundColor)
        let view = sheet.view
        view.frame = container.bounds
        view.autoresizingMask = [.width, .height]
        container.addSubview(view)
        view.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    /// A small content fixture for the find-bar render, so its count and
    /// controls are captured in a real state instead of "No results".
    @MainActor
    private final class DesignFindSource: FindContentSource {
        let findContentVersion: UInt64 = 1

        func findContentLines() -> [FindLine] {
            [
                FindLine(id: LineID(1), text: "alpha beta"),
                FindLine(id: LineID(2), text: "gamma alpha"),
                FindLine(id: LineID(3), text: "alpha"),
            ]
        }
    }

    static func renderFailure(_ state: PaneFailureState, appearance: Appearance) -> Shot {
        let size = state.presentation == .banner
            ? NSRect(x: 0, y: 0, width: 640, height: 128)
            : NSRect(x: 0, y: 0, width: 640, height: 400)
        let container = surface(size, appearance: appearance, fill: .textBackgroundColor)
        let overlay = PaneFailureOverlay()
        container.addSubview(overlay)
        overlay.apply(state)
        overlay.frame = overlay.frameForSuperview(bounds: container.bounds)
        overlay.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    /// A failed connection toast over a pane, as the window composes it. The
    /// glass material belongs to WindowServer, so this render proves the
    /// content, capsule geometry and placement, not the measured blur.
    static func renderConnectionToast(appearance: Appearance) -> Shot {
        // The offscreen window has no backdrop for NSGlassEffectView, so the
        // evidence uses the semantic fallback material with the same content.
        let savedFallback = GlassSurface.forcesFallback
        GlassSurface.forcesFallback = true
        defer { GlassSurface.forcesFallback = savedFallback }
        let size = NSSize(width: 720, height: 420)
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.appearance = appearance.appearance
        container.wantsLayer = true
        appearance.appearance.performAsCurrentDrawingAppearance {
            container.layer?.backgroundColor = DesignTokens.Surface.window.cgColor
        }
        let card = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 9),
            style: WorkspacePaneCardStyle.standard
        )
        card.frame = container.bounds.insetBy(
            dx: DesignTokens.Space.paneInset,
            dy: DesignTokens.Space.paneInset
        )
        card.autoresizingMask = [.width, .height]
        container.addSubview(card)

        let window = NSWindow(
            contentRect: container.bounds,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance.appearance
        window.contentView = container
        let toast = ConnectionToast.showFailure(
            host: "build.example",
            reason: "The connection was refused on port 22.",
            in: window,
            retry: {}
        )
        _ = toast
        container.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        CATransaction.flush()
        let shot = snapshot(container, appearance: appearance)
        ConnectionToast.dismiss(host: "build.example", in: window)
        return shot
    }

    static func renderUndoToast(appearance: Appearance) -> Shot {
        let size = NSRect(x: 0, y: 0, width: 480, height: 120)
        let container = surface(size, appearance: appearance, fill: .textBackgroundColor)
        let toast = UndoToastView()
        toast.install(over: container)
        let item = ClosedItem(
            id: UUID(),
            scope: .pane,
            title: "build",
            sequence: 1,
            closedAt: 0
        )
        toast.apply(UndoToast(item: item, at: 8))
        toast.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    static func renderTerminalStatus(appearance: Appearance) -> Shot {
        let size = NSRect(x: 0, y: 0, width: 640, height: 400)
        let container = surface(size, appearance: appearance, fill: .textBackgroundColor)
        let overlay = TerminalStatusOverlay()
        overlay.frame = container.bounds
        overlay.autoresizingMask = [.width, .height]
        overlay.show(
            title: "daVinci is not running",
            detail: "The background daemon stopped, so this window cannot reach its sessions.",
            actionTitle: "Start daVinci"
        )
        container.addSubview(overlay)
        overlay.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    static func renderPanePlaceholder(appearance: Appearance) -> Shot {
        let size = NSRect(x: 0, y: 0, width: 480, height: 320)
        let container = surface(size, appearance: appearance, fill: .windowBackgroundColor)
        let placeholder = WorkspacePanePlaceholderView(
            pane: WorkspacePane(id: WorkspaceID(high: 0, low: 1))
        )
        placeholder.frame = container.bounds
        container.addSubview(placeholder)
        placeholder.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    static func renderBrowserChrome(appearance: Appearance) -> Shot {
        let size = NSRect(x: 0, y: 0, width: 780, height: 460)
        let container = surface(size, appearance: appearance, fill: .windowBackgroundColor)
        let view = BrowserPaneView()
        view.frame = container.bounds
        view.apply(BrowserPaneUIState(
            addressText: "example.com",
            canGoBack: true,
            canGoForward: true,
            isLoading: true,
            findVisible: true,
            hasAddress: true,
            limitsVisible: true,
            downloadsVisible: true,
            downloadsDestination: "~/Downloads",
            downloadsSummary: "notes.pdf"
        ))
        view.setFindStatus("2 of 14")
        container.addSubview(view)
        view.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    static func renderBrowserSecurity(appearance: Appearance) -> Shot {
        let size = NSRect(x: 0, y: 0, width: 140, height: 28)
        let container = surface(size, appearance: appearance, fill: .windowBackgroundColor)
        let indicator = BrowserSecurityIndicator()
        indicator.frame = container.bounds.insetBy(dx: 8, dy: 4)
        indicator.apply(.notSecure)
        container.addSubview(indicator)
        indicator.layoutSubtreeIfNeeded()
        return snapshot(container, appearance: appearance)
    }

    private static func surface(
        _ rect: NSRect,
        appearance: Appearance,
        fill: NSColor
    ) -> NSView {
        let view = NSView(frame: rect)
        view.appearance = appearance.appearance
        view.wantsLayer = true
        appearance.appearance.performAsCurrentDrawingAppearance {
            view.layer?.backgroundColor = fill.cgColor
        }
        return view
    }

    private static func backdrop(_ rect: NSRect, appearance: Appearance) -> NSView {
        let view = NSView(frame: rect)
        view.appearance = appearance.appearance
        view.wantsLayer = true
        appearance.appearance.performAsCurrentDrawingAppearance {
            let resolved = DesignTokens.Surface.window.usingColorSpace(.sRGB)
                ?? NSColor.windowBackgroundColor
            view.layer?.backgroundColor = resolved.withAlphaComponent(1).cgColor
        }
        return view
    }

    static func snapshot(
        _ view: NSView,
        appearance: Appearance,
        afterAttach: ((NSView) -> Void)? = nil
    ) -> Shot {
        // AppKit attaches subview layers only inside a window. The window is
        // never ordered on screen, so no Screen Recording is involved.
        let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = appearance.appearance
        window.contentView = view
        defer { window.contentView = nil }
        afterAttach?(view)
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        CATransaction.flush()
        let width = Int(view.bounds.width * scale)
        let height = Int(view.bounds.height * scale)
        var shot = Shot(width: width, height: height, appearance: appearance)
        guard let layer = view.layer else { return shot }
        prepare(layer)
        shot.pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            // Row 0 of the buffer is the top, matching the flipped views.
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: scale, y: -scale)
            if !view.isFlipped {
                context.translateBy(x: 0, y: view.bounds.height)
                context.scaleBy(x: 1, y: -1)
            }
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            appearance.appearance.performAsCurrentDrawingAppearance {
                layer.render(in: context)
            }
            NSGraphicsContext.current = previous
        }
        return shot
    }

    /// `cacheDisplay` draws the AppKit view tree, including the system
    /// spinner's animation frames, which `layer.render` does not.
    private static func snapshotCached(_ view: NSView, appearance: Appearance) -> Shot {
        let window = NSWindow(
            contentRect: view.bounds,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance.appearance
        window.contentView = view
        defer { window.contentView = nil }
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        if let spinner = firstSubview(of: NSProgressIndicator.self, in: view) {
            spinner.startAnimation(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            window.displayIfNeeded()
        }
        let width = Int(view.bounds.width * scale)
        let height = Int(view.bounds.height * scale)
        var shot = Shot(width: width, height: height, appearance: appearance)
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            return shot
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.bitmapData else { return shot }
        let rowBytes = rep.bytesPerRow
        let samples = rep.samplesPerPixel
        guard samples >= 4 else { return shot }
        for y in 0..<min(height, rep.pixelsHigh) {
            for x in 0..<min(width, rep.pixelsWide) {
                let source = y * rowBytes + x * samples
                let target = (y * width + x) * 4
                shot.pixels[target] = data[source]
                shot.pixels[target + 1] = data[source + 1]
                shot.pixels[target + 2] = data[source + 2]
                shot.pixels[target + 3] = data[source + 3]
            }
        }
        return shot
    }

    /// Without a window nothing has drawn yet; draw every layer at 2×.
    private static func prepare(_ layer: CALayer) {
        layer.contentsScale = scale
        layer.setNeedsDisplay()
        layer.displayIfNeeded()
        for sublayer in layer.sublayers ?? [] { prepare(sublayer) }
    }

    private static func save(_ rep: NSBitmapImageRep, _ name: String, in directory: URL) {
        let url = directory.appendingPathComponent("\(name).png")
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        do {
            try data.write(to: url)
            print("design: \(url.path)")
        } catch {
            print("design: cannot write \(url.path): \(error.localizedDescription)")
        }
    }

    static func save(_ shot: Shot, _ name: String, in directory: URL) {
        let url = directory.appendingPathComponent("\(name).png")
        guard let image = shot.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(shot.width) / scale, height: CGFloat(shot.height) / scale)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        do {
            try data.write(to: url)
            print("design: \(url.path)")
        } catch {
            print("design: cannot write \(url.path): \(error.localizedDescription)")
        }
    }

    // MARK: Terminal

    /// A terminal capture of the paint a program can ask for: two ANSI
    /// bands, a 256-colour band, a truecolour band, a reverse-video row and a
    /// default paper row. The rows share a fixed grid, so a missing fill reads
    /// as a gap in the band rather than as a font difference.
    static func renderTerminalBand(appearance: Appearance) -> (shot: Shot, problems: [String])? {
        let variant: TerminalThemeVariant = appearance == .dark ? .dark : .light
        let renderer = CoreTextTerminalRenderer(
            font: TerminalFont(family: "", size: DesignTokens.Font.monoSize),
            palette: TerminalTheme.palette(for: variant),
            displayScale: scale
        )
        let columns = 28
        let rows = 6
        let metrics = renderer.metrics
        let size = NSRect(
            x: 0,
            y: 0,
            width: CGFloat(columns) * metrics.cellWidth,
            height: CGFloat(rows) * metrics.cellHeight
        )
        // The source is weak on the view, so the fixture owns it.
        let source = DesignTerminalFrameSource(frame: terminalBandFrame(columns: columns))
        let view = TerminalView(frame: size, renderer: renderer)
        view.frameSource = source
        // A never-ordered window reads as not visible, which gates the render.
        // Once the view is in the window, reopen the gate and run one display
        // pass so the capture has the drawn content, not just the paper.
        let shot = snapshot(view, appearance: appearance) { view in
            guard let terminal = view as? TerminalView else { return }
            terminal.isRenderVisible = true
            terminal.invalidateFrame()
            terminal.needsDisplay = true
            terminal.displayIfNeeded()
        }

        guard let plan = view.lastPlan else {
            return (shot, ["the view planned no frame"])
        }
        let palette = renderer.palette
        let expected: [(row: Int, name: String, color: RGB)] = [
            (0, "ANSI green", rgb(palette.resolve(
                .indexed(10),
                frameForeground: .defaultForeground,
                frameBackground: .defaultBackground
            ))),
            (1, "ANSI red", rgb(palette.resolve(
                .indexed(9),
                frameForeground: .defaultForeground,
                frameBackground: .defaultBackground
            ))),
            (2, "256-colour", rgb(palette.resolve(
                .indexed(236),
                frameForeground: .defaultForeground,
                frameBackground: .defaultBackground
            ))),
            (3, "truecolour", rgb(palette.resolve(
                .rgb(r: 200, g: 60, b: 30),
                frameForeground: .defaultForeground,
                frameBackground: .defaultBackground
            ))),
            (4, "reverse-video", rgb(palette.foreground, over: palette.background)),
            (5, "default paper", rgb(palette.background)),
        ]

        var problems: [String] = []
        // The first glyph's top inside the cell, for the header-to-text
        // measurement in the PR.
        let background = expected[0].color
        var glyphRow = 0
        while glyphRow < Int(metrics.cellHeight * scale) {
            let row = (0..<shot.width).map { shot[$0, glyphRow] }
            if row.contains(where: { $0.distance(to: background) > 8 }) { break }
            glyphRow += 1
        }
        print(String(format: "terminal band: first glyph top %.1f pt into the cell", Double(glyphRow) / Double(scale)))
        if plan.backgrounds.count < 5 * columns {
            problems.append("the plan paints \(plan.backgrounds.count) fills, want \(5 * columns)")
        }
        // A headless CI window can report a 1x backing scale, so the view
        // re-measures after attach. Sample with the plan's actual metrics, not
        // the ones the fixture size was computed from before the window.
        let sampled = plan.metrics
        // The last two columns of every row are spaces, clear of the glyphs.
        let column = columns - 2
        for entry in expected {
            let x = Int((CGFloat(column) * sampled.cellWidth + sampled.cellWidth / 2) * scale)
            let y = Int((CGFloat(entry.row) * sampled.cellHeight + sampled.cellHeight / 2) * scale)
            let actual = shot[x, y]
            if actual.distance(to: entry.color) > 2 {
                problems.append("\(entry.name) row is \(actual.hex), want \(entry.color.hex)")
            }
        }
        return (shot, problems)
    }

    private static func terminalBandFrame(columns: Int) -> TerminalFrame {
        func band(_ background: TerminalColor, text: String) -> TerminalRow {
            var cells = Array(
                repeating: TerminalCell(text: " ", background: background),
                count: columns
            )
            for (index, character) in text.prefix(columns).enumerated() {
                cells[index].text = String(character)
            }
            return TerminalRow(cells: cells)
        }
        var reverse = Array(
            repeating: TerminalCell(text: " ", attributes: .inverse),
            count: columns
        )
        for (index, character) in "reverse video".prefix(columns).enumerated() {
            reverse[index].text = String(character)
        }
        return TerminalFrame(
            columns: columns,
            rows: 6,
            screenRows: [
                band(.indexed(10), text: "ANSI green"),
                band(.indexed(9), text: "ANSI red"),
                band(.indexed(236), text: "256-colour band"),
                band(.rgb(r: 200, g: 60, b: 30), text: "truecolour band"),
                TerminalRow(cells: reverse),
                TerminalRow.blank(columns: columns),
            ]
        )
    }

    private static func rgb(_ color: RGBAColor, over background: RGBAColor? = nil) -> RGB {
        func channel(_ value: CGFloat) -> Int {
            Int((min(max(value, 0), 1) * 255).rounded())
        }
        let under = background ?? RGBAColor(red: 0, green: 0, blue: 0)
        let alpha = min(max(color.alpha, 0), 1)
        return RGB(
            channel(color.red * alpha + under.red * (1 - alpha)),
            channel(color.green * alpha + under.green * (1 - alpha)),
            channel(color.blue * alpha + under.blue * (1 - alpha))
        )
    }

    /// The live frame is a C `davinci_cell` row. This is the only place the
    /// colour encoding crosses into the renderer, so the fixtures above cannot
    /// hide a loss here.
    static func terminalBridgeProblems() -> [String] {
        let columns = 4
        var cells = Array(repeating: davinci_cell(), count: columns)
        for index in 0..<columns {
            cells[index].text = 0x20
            cells[index].width = 1
            cells[index].fg = UInt32(DAVINCI_COLOR_DEFAULT)
            cells[index].bg = UInt32(DAVINCI_COLOR_DEFAULT)
        }
        cells[0].bg = UInt32(DAVINCI_COLOR_PALETTE) | 236
        cells[1].text = 0x41
        cells[1].bg = 0x0010_2030
        cells[2].text = 0x58
        cells[2].fg = UInt32(DAVINCI_COLOR_PALETTE) | 1
        cells[2].bg = UInt32(DAVINCI_COLOR_PALETTE) | 4
        cells[2].style = UInt16(DAVINCI_STYLE_INVERSE.rawValue)

        var frame = davinci_frame()
        frame.size = MemoryLayout<davinci_frame>.size
        frame.cols = UInt32(columns)
        frame.rows = 1
        frame.row_count = 1
        frame.default_fg = UInt32(DAVINCI_COLOR_DEFAULT)
        frame.default_bg = UInt32(DAVINCI_COLOR_DEFAULT)
        let converted: TerminalFrame = cells.withUnsafeBufferPointer { buffer in
            frame.cells = buffer.baseAddress
            return TerminalFrame.from(davinciFrame: &frame)
        }
        guard let row = converted.screenRows.first, row.cells.count == columns else {
            return ["the bridge produced no row"]
        }

        var problems: [String] = []
        if row.cells[0].background != .indexed(236) {
            problems.append("256-colour bg became \(row.cells[0].background)")
        }
        if row.cells[1].background != .rgb(r: 16, g: 32, b: 48) {
            problems.append("truecolour bg became \(row.cells[1].background)")
        }
        if row.cells[2].background != .indexed(4) {
            problems.append("inverse bg became \(row.cells[2].background)")
        }
        if !row.cells[2].attributes.contains(.inverse) {
            problems.append("inverse flag was dropped")
        }
        if row.cells[3].background != .defaultBackground {
            problems.append("default bg became \(row.cells[3].background)")
        }

        let renderer = CoreTextTerminalRenderer(
            font: TerminalFont(family: "", size: DesignTokens.Font.monoSize)
        )
        let bounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(columns) * renderer.metrics.cellWidth,
            height: renderer.metrics.cellHeight
        )
        let plan = renderer.plan(converted, in: bounds)
        if plan.backgrounds.count != 3 {
            problems.append("the bridge plan paints \(plan.backgrounds.count) fills, want 3")
        }
        return problems
    }

    // MARK: Assertions

    /// The header is 35 pt with a 13 pt medium title, a 13 pt regular path and
    /// no program icon. Controls are visible on the focused pane and hidden
    /// otherwise, and sit in one plain rounded capsule, never glass.
    static func headerProblems(
        _ card: WorkspacePaneCardView,
        active: Bool,
        controlsVisible: Bool,
        hovered: Bool = false,
        pressed: Bool = false
    ) -> [String] {
        var problems: [String] = []
        if abs(card.headerFrameHeight - DesignTokens.Height.paneHeader) > 1 {
            problems.append(
                "header is \(card.headerFrameHeight) pt, want \(DesignTokens.Height.paneHeader) ± 1"
            )
        }
        let title = headerLabel("pane.header.title", in: card)
        let path = headerLabel("pane.header.path", in: card)
        if let title {
            if abs((title.font?.pointSize ?? 0) - DesignTokens.Font.paneTitle.pointSize) > 0.5 {
                problems.append("title font is \(title.font?.pointSize ?? 0) pt, want 13")
            }
            if title.lineBreakMode != .byTruncatingTail {
                problems.append("title does not truncate at its tail")
            }
            let expected = active ? DesignTokens.Text.primary : DesignTokens.Text.secondary
            if title.textColor != expected {
                problems.append(
                    active
                        ? "the focused title is not in the primary text colour"
                        : "the unfocused title is not in the secondary text colour"
                )
            }
        } else {
            problems.append("no title label")
        }
        if let path {
            if abs((path.font?.pointSize ?? 0) - DesignTokens.Font.body.pointSize) > 0.5 {
                problems.append("path font is \(path.font?.pointSize ?? 0) pt, want 13")
            }
            if path.lineBreakMode != .byTruncatingMiddle {
                problems.append("path does not truncate in the middle")
            }
            if card.headerPathToolTip == nil {
                problems.append("the path has no tooltip")
            }
            if path.textColor != DesignTokens.Text.secondary {
                problems.append("the path is not in the secondary text colour")
            }
        } else {
            problems.append("no path label")
        }
        if abs(card.contentTop - (DesignTokens.Height.paneHeader + DesignTokens.Space.paneContentGap)) > 1 {
            problems.append(
                "content starts \(card.contentTop) pt down, want header plus \(DesignTokens.Space.paneContentGap)"
            )
        }
        if card.areControlsVisible != controlsVisible {
            problems.append(
                "controls visible is \(card.areControlsVisible), want \(controlsVisible)"
            )
        }
        let buttons = card.headerControlButtons
        if buttons.count != 4 {
            problems.append("header has \(buttons.count) controls, want 4")
        }
        for (index, button) in buttons.enumerated() {
            let lifted = hovered || (pressed && index == 0)
            let expected = lifted ? DesignTokens.Text.primary : DesignTokens.Text.secondary
            if button.contentTintColor != expected {
                problems.append(
                    lifted
                        ? "a lifted control is not in the primary text colour"
                        : "a control does not rest in the secondary text colour"
                )
            }
            let fraction: CGFloat?
            if pressed && index == 0 {
                fraction = WorkspaceMotion.increaseContrast
                    ? DesignTokens.Fill.headerControlPressedIncreaseContrast
                    : DesignTokens.Fill.headerControlPressed
            } else if hovered {
                fraction = WorkspaceMotion.increaseContrast
                    ? DesignTokens.Fill.headerControlHoverIncreaseContrast
                    : DesignTokens.Fill.headerControlHover
            } else {
                fraction = nil
            }
            if let fraction {
                if !fillMatches(button, controlFill(card, button: button, fraction: fraction)) {
                    problems.append("a header control is not on its pointer fill")
                }
            } else if !fillMatches(button, .clear) {
                problems.append("a resting control still draws a fill")
            }
            if abs((button.layer?.cornerRadius ?? 0) - button.bounds.height / 2) > 0.01 {
                problems.append("a header control's fill is not a circle")
            }
        }
        let size = DesignTokens.Height.paneControl
        for button in buttons
        where abs(button.frame.width - size) > 0.5 || abs(button.frame.height - size) > 0.5 {
            problems.append(
                "a control is \(button.frame.width)×\(button.frame.height), want \(size)×\(size)"
            )
        }
        for symbolSize in card.headerControlSymbolSizes
        where abs(symbolSize - DesignTokens.Icon.paneControl) > 0.01 {
            problems.append(
                "a control symbol is \(symbolSize) pt, want \(DesignTokens.Icon.paneControl)"
            )
        }
        if let stack = buttons.first?.superview as? NSStackView {
            if stack.arrangedSubviews.count != 4 {
                problems.append("the control row holds \(stack.arrangedSubviews.count) controls")
            }
            if let host = stack.superview, let fill = host.layer?.backgroundColor,
               NSColor(cgColor: fill)?.alphaComponent ?? 0 > 0.01 {
                problems.append("the control row sits on a filled capsule")
            }
        } else {
            problems.append("the controls are not a plain stack")
        }
        let mark = card.headerMarkFrame
        if !mark.isEmpty {
            if abs(mark.minX - card.bodyRect.minX) > 0.5 {
                problems.append(
                    "the leading slot starts at \(mark.minX), the grid at \(card.bodyRect.minX)"
                )
            }
        } else {
            if abs(card.headerTitleFrame.minX - card.bodyRect.minX) > 0.5 {
                problems.append(
                    "the title starts at \(card.headerTitleFrame.minX), the grid at \(card.bodyRect.minX)"
                )
            }
        }
        if allSubviews(card).contains(where: { $0.accessibilityIdentifier() == "pane.header.mark" }) {
            problems.append("the removed prompt mark is still in the header")
        }
        return problems
    }

    /// The circular fill the card's live paper should produce under a control.
    private static func controlFill(
        _ card: WorkspacePaneCardView,
        button: NSView,
        fraction: CGFloat
    ) -> NSColor {
        var fill = card.paperColor
        button.effectiveAppearance.performAsCurrentDrawingAppearance {
            let paper = card.paperColor.usingColorSpace(.sRGB) ?? card.paperColor
            let label = NSColor.labelColor.usingColorSpace(.sRGB) ?? .labelColor
            fill = paper.blended(withFraction: fraction, of: label) ?? paper
        }
        return fill
    }

    static func headerLabel(_ identifier: String, in card: WorkspacePaneCardView) -> NSTextField? {
        allSubviews(card).first { $0.accessibilityIdentifier() == identifier } as? NSTextField
    }

    static func activityIndicator(in card: WorkspacePaneCardView) -> NSProgressIndicator? {
        allSubviews(card).first {
            $0.accessibilityIdentifier() == "pane.header.activity"
        } as? NSProgressIndicator
    }

    static func progressIndicator(in card: WorkspacePaneCardView) -> NSView? {
        allSubviews(card).first {
            $0.accessibilityIdentifier() == "pane.header.progress"
        }
    }

    static func programIcon(in card: WorkspacePaneCardView) -> NSImageView? {
        allSubviews(card).first {
            $0.accessibilityIdentifier() == "pane.header.programIcon"
        } as? NSImageView
    }

    /// A real application bundle on every supported release, used only as the
    /// input to the icon rule. The header never keys on a program name.
    static let programIconExecutable =
        "/System/Applications/Calculator.app/Contents/MacOS/Calculator"

    /// A bundled program's real icon occupies the leading slot, with no
    /// attributed glyph standing in for it.
    static func programIconProblems(_ card: WorkspacePaneCardView) -> [String] {
        guard FileManager.default.fileExists(atPath: programIconExecutable) else {
            return ["the system app used for the icon check is missing"]
        }
        guard let icon = programIcon(in: card) else {
            return ["the header has no program icon view"]
        }
        var problems: [String] = []
        if icon.isHidden || icon.image == nil {
            problems.append("a bundled program did not show its own icon")
        }
        if card.headerMarkFrame.isEmpty {
            problems.append("the bundled program's icon has no leading slot")
        }
        if activityIndicator(in: card)?.isHidden == false {
            problems.append("a bundled idle program shows progress")
        }
        if progressIndicator(in: card)?.isHidden == false {
            problems.append("a bundled idle program shows a determinate ring")
        }
        return problems
    }

    /// The header's program slot draws what the daemon reports and nothing
    /// else: the program's bundle icon, an indeterminate spinner only while
    /// the program says the state is indeterminate, or no mark. Repeated
    /// answers that keep `executable` and `progress` never rebuild the slot.
    static func programMarkProblems() -> [String] {
        var problems: [String] = []
        let size = NSRect(x: 0, y: 0, width: 600, height: 400)

        func makeCard() -> WorkspacePaneCardView {
            let card = WorkspacePaneCardView(
                pane: WorkspaceID(high: 0, low: 21),
                style: WorkspacePaneCardStyle.standard
            )
            card.frame = size
            return card
        }
        func header(_ answer: [String: Any]) -> WorkspacePaneHeader {
            let info = PaneProgramInfo(result: answer)
            let title = PaneTitle(
                explicitName: nil,
                programTitle: info.title,
                programName: info.name,
                cwd: info.cwd,
                home: "/Users/example"
            )
            return WorkspacePaneHeader(
                title: title.title,
                subtitle: title.directory,
                fullPath: title.fullPath,
                executable: info.executable,
                progress: info.progress
            )
        }

        // A plain shell has no icon and no progress: the slot stays collapsed,
        // and repeating the same answer does not touch it.
        let shellCard = makeCard()
        let shellAnswer = header([
            "name": "zsh",
            "executable": "/bin/zsh",
            "cwd": "/Users/example/src",
            "title": "zsh",
        ])
        shellCard.apply(header: shellAnswer, zoomed: false)
        shellCard.layoutSubtreeIfNeeded()
        if !shellCard.headerMarkFrame.isEmpty {
            problems.append("a plain program drew a mark")
        }
        let shellAssignments = shellCard.programMarkAssignmentsForChecks
        for _ in 0..<3 {
            shellCard.apply(header: shellAnswer, zoomed: false)
            shellCard.layoutSubtreeIfNeeded()
        }
        if shellCard.programMarkAssignmentsForChecks != shellAssignments {
            problems.append("a repeated plain answer rebuilt the program mark")
        }
        if activityIndicator(in: shellCard)?.isHidden == false {
            problems.append("a plain program keeps the spinner")
        }
        if progressIndicator(in: shellCard)?.isHidden == false {
            problems.append("a plain program keeps the ring")
        }

        // The program says it is working without a value: the native spinner
        // runs once and keeps running across title-only answers.
        let spinnerCard = makeCard()
        var spinnerHeader = WorkspacePaneHeader(
            title: "Inspect repository purpose",
            progress: WorkspacePaneProgress(state: .indeterminate)
        )
        spinnerCard.apply(header: spinnerHeader, zoomed: false)
        spinnerCard.layoutSubtreeIfNeeded()
        let spinnerAssignments = spinnerCard.programMarkAssignmentsForChecks
        if spinnerCard.progressSpinnerStartsForChecks != 1
            || !spinnerCard.progressSpinnerIsRunningForChecks
        {
            problems.append("the indeterminate spinner did not start once")
        }
        if spinnerCard.headerMarkFrame.isEmpty {
            problems.append("the indeterminate spinner has no leading slot")
        }
        if let spinner = activityIndicator(in: spinnerCard) {
            if spinner.isHidden {
                problems.append("the indeterminate spinner is hidden")
            }
            let slot = spinnerCard.headerMarkFrame
            if spinner.frame.width > slot.width + 0.5 || spinner.frame.height > slot.height + 0.5 {
                problems.append(
                    "the spinner \(spinner.frame.size) overflows the \(slot.size) leading slot"
                )
            }
        }
        for tick in 0..<6 {
            spinnerHeader.title = "Inspect repository purpose \(tick)"
            spinnerCard.apply(header: spinnerHeader, zoomed: false)
            spinnerCard.layoutSubtreeIfNeeded()
        }
        if spinnerCard.programMarkAssignmentsForChecks != spinnerAssignments {
            problems.append(
                "a repeated indeterminate answer rebuilt the mark "
                    + "\(spinnerCard.programMarkAssignmentsForChecks - spinnerAssignments) times"
            )
        }
        if spinnerCard.progressSpinnerStartsForChecks != 1
            || spinnerCard.progressSpinnerStopsForChecks != 0
            || !spinnerCard.progressSpinnerIsRunningForChecks
        {
            problems.append("a repeated indeterminate answer restarted the spinner")
        }
        let spinnerLabel = activityIndicator(in: spinnerCard)?.accessibilityLabel() ?? "nil"
        if !spinnerLabel.contains("Inspect repository purpose 5") {
            problems.append("the spinner's spoken name did not follow the title: \(spinnerLabel)")
        }

        // A report without a percent is not a loading state. With no bundle
        // icon and no value, the slot stays empty instead of showing a spinner
        // that could be mistaken for progress.
        for state in [WorkspacePaneProgress.State.normal, .paused, .error] {
            let card = makeCard()
            card.apply(
                header: WorkspacePaneHeader(
                    title: "Inspect repository purpose",
                    progress: WorkspacePaneProgress(state: state)
                ),
                zoomed: false
            )
            card.layoutSubtreeIfNeeded()
            if !card.headerMarkFrame.isEmpty {
                problems.append("state \(state.rawValue) without a percent drew a mark")
            }
            if activityIndicator(in: card)?.isHidden == false {
                problems.append("state \(state.rawValue) without a percent drew a spinner")
            }
            if progressIndicator(in: card)?.isHidden == false {
                problems.append("state \(state.rawValue) without a percent drew a ring")
            }
        }

        // A bundled program's own icon is the only glyph; the same rule applies
        // to every executable, with no table of known names.
        let iconCard = makeCard()
        iconCard.apply(
            header: WorkspacePaneHeader(
                title: "Calculator",
                executable: programIconExecutable
            ),
            zoomed: false
        )
        if FileManager.default.fileExists(atPath: programIconExecutable) {
            let deadline = Date().addingTimeInterval(1)
            while Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                iconCard.layoutSubtreeIfNeeded()
                if let icon = programIcon(in: iconCard), !icon.isHidden, icon.image != nil {
                    break
                }
            }
            problems += programIconProblems(iconCard)
        }

        return problems
    }

    /// The mark's kind is one thing while the program works. A coding-agent
    /// CLI and a helper it spawns alternate the reported executable and
    /// progress on successive polls; the header counts `pane.info` answers,
    /// so one odd answer never changes the drawn kind. A new kind settles on
    /// the second consecutive answer, and a plain program never draws one.
    static func programMarkStabilityProblems() -> [String] {
        var problems: [String] = []
        let size = NSRect(x: 0, y: 0, width: 600, height: 400)
        let cli = "/usr/local/bin/assistant"
        let helper = "/usr/local/bin/helper"

        func makeCard(_ low: UInt64) -> WorkspacePaneCardView {
            let card = WorkspacePaneCardView(
                pane: WorkspaceID(high: 0, low: low),
                style: WorkspacePaneCardStyle.standard
            )
            card.frame = size
            return card
        }
        func apply(
            _ card: WorkspacePaneCardView,
            executable: String?,
            progress: WorkspacePaneProgress?,
            answer: UInt64
        ) {
            card.apply(
                header: WorkspacePaneHeader(
                    title: "Inspect repository purpose",
                    executable: executable,
                    progress: progress,
                    answerID: answer
                ),
                zoomed: false
            )
            card.layoutSubtreeIfNeeded()
        }

        // The CLI reports indeterminate progress and runs a helper in the
        // foreground; the daemon then reports the helper and no progress for
        // one poll before the CLI returns. Every answer is counted, so the
        // single helper poll is a candidate that is dropped by the next CLI
        // answer.
        let alternating = makeCard(41)
        var answer: UInt64 = 1
        apply(alternating, executable: cli, progress: .init(state: .indeterminate), answer: answer)
        answer += 1
        let alternatingStarts = alternating.progressSpinnerStartsForChecks
        let alternatingStops = alternating.progressSpinnerStopsForChecks
        let alternatingAssignments = alternating.programMarkAssignmentsForChecks
        let alternatingTransitions = alternating.programMarkTransitionsForChecks
        if alternating.programMarkKindForChecks != "spinner" {
            problems.append(
                "the first indeterminate answer drew \(alternating.programMarkKindForChecks ?? "nil")"
            )
        }
        for tick in 0..<24 {
            let isCLI = tick.isMultiple(of: 2)
            apply(
                alternating,
                executable: isCLI ? cli : helper,
                progress: isCLI ? .init(state: .indeterminate) : nil,
                answer: answer
            )
            answer += 1
            if alternating.programMarkKindForChecks != "spinner" {
                problems.append(
                    "alternating answer \(tick) changed the kind to "
                        + "\(alternating.programMarkKindForChecks ?? "nil")"
                )
            }
            if alternating.headerMarkFrame.isEmpty {
                problems.append("alternating answer \(tick) left no leading slot")
            }
            if let spinner = activityIndicator(in: alternating), spinner.isHidden {
                problems.append("alternating answer \(tick) hid the spinner")
            }
        }
        if alternating.progressSpinnerStartsForChecks != alternatingStarts {
            problems.append(
                "the alternating answers started the spinner "
                    + "\(alternating.progressSpinnerStartsForChecks - alternatingStarts) more times"
            )
        }
        if alternating.progressSpinnerStopsForChecks != alternatingStops {
            problems.append(
                "the alternating answers stopped the spinner "
                    + "\(alternating.progressSpinnerStopsForChecks - alternatingStops) times"
            )
        }
        if alternating.programMarkAssignmentsForChecks != alternatingAssignments {
            problems.append(
                "the alternating answers rebuilt the slot "
                    + "\(alternating.programMarkAssignmentsForChecks - alternatingAssignments) times"
            )
        }
        if alternating.programMarkTransitionsForChecks != alternatingTransitions {
            problems.append(
                "the alternating answers changed the mark kind "
                    + "\(alternating.programMarkTransitionsForChecks - alternatingTransitions) times"
            )
        }
        let alternatingKinds = alternating.recentProgramMarkKindsForChecks
        if alternatingKinds.last != "spinner"
            || alternatingKinds.dropFirst().contains(where: { $0 != "spinner" })
        {
            problems.append(
                "the kind ring drew "
                    + alternatingKinds.joined(separator: ",")
            )
        }

        // A program that alternates indeterminate progress with no report at
        // all is still one working run: the spinner keeps running and is
        // never hidden by the absent answer.
        let progressRun = makeCard(42)
        answer = 1
        apply(progressRun, executable: cli, progress: .init(state: .indeterminate), answer: answer)
        answer += 1
        let runStarts = progressRun.progressSpinnerStartsForChecks
        let runStops = progressRun.progressSpinnerStopsForChecks
        for tick in 0..<24 {
            let present = tick.isMultiple(of: 2)
            apply(
                progressRun,
                executable: cli,
                progress: present ? .init(state: .indeterminate) : nil,
                answer: answer
            )
            answer += 1
            if progressRun.programMarkKindForChecks != "spinner" {
                problems.append(
                    "progress answer \(tick) changed the kind to "
                        + "\(progressRun.programMarkKindForChecks ?? "nil")"
                )
            }
            if !progressRun.progressSpinnerIsRunningForChecks {
                problems.append("progress answer \(tick) stopped the spinner")
            }
            if let spinner = activityIndicator(in: progressRun), spinner.isHidden {
                problems.append("progress answer \(tick) hid the spinner")
            }
        }
        if progressRun.progressSpinnerStartsForChecks != runStarts {
            problems.append(
                "the progress run restarted the spinner "
                    + "\(progressRun.progressSpinnerStartsForChecks - runStarts) times"
            )
        }
        if progressRun.progressSpinnerStopsForChecks != runStops {
            problems.append(
                "the progress run stopped the spinner "
                    + "\(progressRun.progressSpinnerStopsForChecks - runStops) times"
            )
        }

        // A new kind settles on the second consecutive answer, never the
        // first; a third answer with the same facts touches nothing.
        let settling = makeCard(43)
        answer = 1
        apply(settling, executable: "/bin/zsh", progress: nil, answer: answer)
        answer += 1
        if settling.programMarkKindForChecks != "none" {
            problems.append("a plain program drew \(settling.programMarkKindForChecks ?? "nil")")
        }
        apply(settling, executable: cli, progress: .init(state: .indeterminate), answer: answer)
        answer += 1
        if settling.programMarkKindForChecks != "none" {
            problems.append(
                "one odd answer applied a new kind: "
                    + "\(settling.programMarkKindForChecks ?? "nil")"
            )
        }
        apply(settling, executable: cli, progress: .init(state: .indeterminate), answer: answer)
        answer += 1
        if settling.programMarkKindForChecks != "spinner" {
            problems.append(
                "the second matching answer did not settle the kind: "
                    + "\(settling.programMarkKindForChecks ?? "nil")"
            )
        }
        let settledTransitions = settling.programMarkTransitionsForChecks
        for _ in 0..<3 {
            apply(settling, executable: cli, progress: .init(state: .indeterminate), answer: answer)
            answer += 1
        }
        if settling.programMarkTransitionsForChecks != settledTransitions {
            problems.append("a stable answer changed the mark again")
        }
        if settling.progressSpinnerStartsForChecks != 1
            || settling.progressSpinnerStopsForChecks != 0
            || !settling.progressSpinnerIsRunningForChecks
        {
            problems.append("the settled spinner did not start exactly once")
        }

        // A plain shell reports no progress and no bundle icon: every answer
        // draws nothing and never invents a kind.
        let shell = makeCard(44)
        for index in 1...5 {
            apply(shell, executable: "/bin/zsh", progress: nil, answer: UInt64(index))
            if shell.programMarkKindForChecks != "none" {
                problems.append(
                    "plain answer \(index) drew \(shell.programMarkKindForChecks ?? "nil")"
                )
            }
            if !shell.headerMarkFrame.isEmpty {
                problems.append("plain answer \(index) drew a leading slot")
            }
        }
        if shell.programMarkTransitionsForChecks != 0 {
            problems.append(
                "a plain shell changed the mark \(shell.programMarkTransitionsForChecks) times"
            )
        }
        if activityIndicator(in: shell)?.isHidden == false {
            problems.append("a plain shell runs the spinner")
        }

        return problems
    }

    /// The header draws only the program's own report: an indeterminate
    /// spinner while the program says the state is indeterminate, a circular
    /// determinate ring when it supplied a percent, or nothing.
    static func progressProblems(
        _ card: WorkspacePaneCardView,
        progress: WorkspacePaneProgress?
    ) -> [String] {
        guard let spinner = activityIndicator(in: card),
              let ring = progressIndicator(in: card)
        else { return ["the header has no progress slot"] }
        var problems: [String] = []
        let spinnerWanted = progress?.state == .indeterminate
        let ringWanted = !spinnerWanted && progress?.percent != nil
        if !spinnerWanted && !ringWanted {
            if !spinner.isHidden || !ring.isHidden {
                problems.append("an idle header still draws progress")
            }
            if spinner.isAccessibilityElement() {
                problems.append("the idle spinner is exposed to VoiceOver")
            }
            if ring.isAccessibilityElement() && !ring.isAccessibilityHidden() {
                problems.append("the idle ring is exposed to VoiceOver")
            }
            return problems
        }
        if ringWanted {
            if !spinner.isHidden {
                problems.append("the determinate indicator keeps the spinner")
            }
            if ring.isHidden {
                problems.append("the determinate indicator is hidden")
            }
            if ring.accessibilityLabel()?.contains("percent") != true {
                problems.append("the ring label is \(ring.accessibilityLabel() ?? "nil")")
            }
        } else {
            if spinner.isHidden {
                problems.append("the indeterminate spinner is hidden")
            }
            if spinner.style != .spinning || spinner.controlSize != .small {
                problems.append("the spinner is not the system small spinner")
            }
            if spinner.isDisplayedWhenStopped {
                problems.append("the stopped spinner is still drawn")
            }
            if spinner.accessibilityLabel()?.contains("in progress") != true {
                problems.append("the spinner label is \(spinner.accessibilityLabel() ?? "nil")")
            }
            if !spinner.isAccessibilityElement() {
                problems.append("the running spinner is not an accessibility element")
            }
        }
        return problems
    }

    /// A program reports progress through `pane.info`. An answer that carries
    /// the same state and percent must not replace the SwiftUI ring's host,
    /// and a program whose title animates must not stop its spinner. The
    /// answers below are `pane.info` result dictionaries, so the check drives
    /// the same values the poll applies.
    static func progressPollProblems() -> [String] {
        var problems: [String] = []
        let size = NSRect(x: 0, y: 0, width: 600, height: 400)

        let ringCard = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 12),
            style: WorkspacePaneCardStyle.standard
        )
        ringCard.frame = size
        let firstAnswer = PaneProgramInfo(result: [
            "name": "codex",
            "executable": "/usr/local/bin/codex",
            "cwd": "/Users/example/src",
            "title": "codex",
            "progress": ["state": "normal", "percent": 40],
        ])
        var header = WorkspacePaneHeader(
            title: "codex",
            subtitle: "~/src",
            progress: firstAnswer.progress
        )
        ringCard.apply(header: header, zoomed: false)
        ringCard.layoutSubtreeIfNeeded()
        let firstAssignments = ringCard.progressRootViewAssignmentsForChecks
        if firstAssignments != 0 {
            problems.append("the first value replaced the ring host \(firstAssignments) times")
        }
        let firstUpdates = ringCard.progressRingUpdatesForChecks
        if firstUpdates != 1 || ringCard.progressRingPercentForChecks != 40 {
            problems.append(
                "the first value applied \(firstUpdates) updates and shows "
                    + "\(ringCard.progressRingPercentForChecks.map(String.init) ?? "nil") percent"
            )
        }
        // Consecutive answers that keep the percent; only the program's title
        // moves, as a program that animates its title does.
        for tick in 0..<8 {
            header.title = "codex \(tick)"
            ringCard.apply(header: header, zoomed: false)
            ringCard.layoutSubtreeIfNeeded()
        }
        let steadyAssignments = ringCard.progressRootViewAssignmentsForChecks
        if steadyAssignments != firstAssignments {
            problems.append(
                "\(steadyAssignments - firstAssignments) repaints for a value that did not change"
            )
        }
        if ringCard.progressRingUpdatesForChecks != firstUpdates
            || ringCard.progressRingPercentForChecks != 40
        {
            problems.append("an unchanged value touched the ring")
        }
        let ringLabel = progressIndicator(in: ringCard)?.accessibilityLabel() ?? "nil"
        if !ringLabel.contains("codex 7") {
            problems.append("the ring's spoken name did not follow the title: \(ringLabel)")
        }
        let nextAnswer = PaneProgramInfo(result: [
            "name": "codex",
            "executable": "/usr/local/bin/codex",
            "cwd": "/Users/example/src",
            "title": "codex 7",
            "progress": ["state": "normal", "percent": 55],
        ])
        header.progress = nextAnswer.progress
        ringCard.apply(header: header, zoomed: false)
        ringCard.layoutSubtreeIfNeeded()
        let changedAssignments = ringCard.progressRootViewAssignmentsForChecks
        if changedAssignments != firstAssignments {
            problems.append(
                "a new value rebuilt the ring \(changedAssignments - firstAssignments) times"
            )
        }
        if ringCard.progressRingUpdatesForChecks != firstUpdates + 1
            || ringCard.progressRingPercentForChecks != 55
        {
            problems.append(
                "a new value did not update the one ring in place: "
                    + "\(ringCard.progressRingPercentForChecks.map(String.init) ?? "nil") percent"
            )
        }

        let spinnerCard = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 13),
            style: WorkspacePaneCardStyle.standard
        )
        spinnerCard.frame = size
        var spinnerHeader = WorkspacePaneHeader(
            title: "codex",
            subtitle: "~/src",
            progress: WorkspacePaneProgress(state: .indeterminate)
        )
        spinnerCard.apply(header: spinnerHeader, zoomed: false)
        spinnerCard.layoutSubtreeIfNeeded()
        let firstStarts = spinnerCard.progressSpinnerStartsForChecks
        let firstStops = spinnerCard.progressSpinnerStopsForChecks
        if firstStarts != 1 || !spinnerCard.progressSpinnerIsRunningForChecks {
            problems.append("the indeterminate spinner did not start")
        }
        for tick in 0..<8 {
            spinnerHeader.title = "codex spinner \(tick)"
            spinnerCard.apply(header: spinnerHeader, zoomed: false)
            spinnerCard.layoutSubtreeIfNeeded()
        }
        let steadyStops = spinnerCard.progressSpinnerStopsForChecks
        if steadyStops != firstStops {
            problems.append(
                "\(steadyStops - firstStops) stops while the value was unchanged"
            )
        }
        if spinnerCard.progressSpinnerStartsForChecks != firstStarts
            || !spinnerCard.progressSpinnerIsRunningForChecks
        {
            problems.append("the indeterminate spinner restarted")
        }
        let spinnerLabel = activityIndicator(in: spinnerCard)?.accessibilityLabel() ?? "nil"
        if !spinnerLabel.contains("codex spinner 7") {
            problems.append("the spinner's spoken name did not follow the title: \(spinnerLabel)")
        }
        return problems
    }

    /// A program's progress run keeps one control alive. Twenty answers that
    /// keep the indeterminate state never start, stop or hide the spinner
    /// again, an alternating state never restarts it, and a changing percent
    /// updates one ring in place instead of rebuilding its host.
    static func markContinuityProblems() -> [String] {
        var problems: [String] = []
        let size = NSRect(x: 0, y: 0, width: 600, height: 400)

        func makeCard(_ low: UInt64) -> WorkspacePaneCardView {
            let card = WorkspacePaneCardView(
                pane: WorkspaceID(high: 0, low: low),
                style: WorkspacePaneCardStyle.standard
            )
            card.frame = size
            return card
        }
        func spinnerShows(_ card: WorkspacePaneCardView) -> Bool {
            guard let spinner = activityIndicator(in: card) else { return false }
            return !spinner.isHidden && spinner.alphaValue > 0
        }
        func markShows(_ card: WorkspacePaneCardView) -> Bool {
            spinnerShows(card) || progressIndicator(in: card)?.isHidden == false
        }

        // One indeterminate answer repeated 20 times: one start, no stop, and
        // the spinner stays visible in the leading slot.
        let steady = makeCard(31)
        var header = WorkspacePaneHeader(
            title: "Inspect repository purpose",
            executable: "/usr/local/bin/codex",
            progress: WorkspacePaneProgress(state: .indeterminate)
        )
        steady.apply(header: header, zoomed: false)
        steady.layoutSubtreeIfNeeded()
        if steady.progressSpinnerStartsForChecks != 1
            || steady.progressSpinnerStopsForChecks != 0
        {
            problems.append("the first indeterminate answer did not start one spinner")
        }
        for tick in 0..<20 {
            header.title = "Inspect repository purpose \(tick)"
            steady.apply(header: header, zoomed: false)
            steady.layoutSubtreeIfNeeded()
            if !spinnerShows(steady) {
                problems.append("the spinner was hidden on answer \(tick)")
            }
        }
        if steady.progressSpinnerStartsForChecks != 1
            || steady.progressSpinnerStopsForChecks != 0
        {
            problems.append(
                "twenty unchanged answers started the spinner "
                    + "\(steady.progressSpinnerStartsForChecks) times and stopped it "
                    + "\(steady.progressSpinnerStopsForChecks) times"
            )
        }

        // Alternating indeterminate and determinate answers in one run: the
        // kind stays the spinner that the run started with, so the spinner is
        // never hidden, stopped or restarted. The determinate value is one
        // odd answer and never becomes a second kind.
        let alternating = makeCard(32)
        var alternatingHeader = WorkspacePaneHeader(
            title: "Inspect repository purpose",
            executable: "/usr/local/bin/codex",
            progress: WorkspacePaneProgress(state: .indeterminate),
            answerID: 1
        )
        alternating.apply(header: alternatingHeader, zoomed: false)
        alternating.layoutSubtreeIfNeeded()
        for tick in 0..<20 {
            let determinate = tick.isMultiple(of: 2)
            alternatingHeader.progress = WorkspacePaneProgress(
                state: determinate ? .normal : .indeterminate,
                percent: determinate ? 10 + tick : nil
            )
            alternatingHeader.answerID = UInt64(tick + 2)
            alternating.apply(header: alternatingHeader, zoomed: false)
            alternating.layoutSubtreeIfNeeded()
            if !spinnerShows(alternating) {
                problems.append("the alternating run hid the spinner on answer \(tick)")
            }
            if alternating.programMarkKindForChecks != "spinner" {
                problems.append(
                    "the alternating run changed the kind to "
                        + "\(alternating.programMarkKindForChecks ?? "nil") on answer \(tick)"
                )
            }
        }
        if alternating.progressSpinnerStartsForChecks != 1 {
            problems.append(
                "the alternating run started the spinner "
                    + "\(alternating.progressSpinnerStartsForChecks) times"
            )
        }
        if alternating.progressSpinnerStopsForChecks != 0 {
            problems.append(
                "the alternating run stopped the spinner "
                    + "\(alternating.progressSpinnerStopsForChecks) times"
            )
        }
        // Two quiet answers end the run: the first is a candidate, the
        // second confirms that the program really stopped reporting.
        for tick in 0..<2 {
            alternatingHeader.progress = nil
            alternatingHeader.answerID = UInt64(22 + tick)
            alternating.apply(header: alternatingHeader, zoomed: false)
            alternating.layoutSubtreeIfNeeded()
        }
        if alternating.progressSpinnerStopsForChecks != 1 {
            problems.append(
                "the end of the run stopped the spinner "
                    + "\(alternating.progressSpinnerStopsForChecks) times, want 1"
            )
        }
        if markShows(alternating) {
            problems.append("the ended run kept a progress mark")
        }

        // Twenty distinct percents update one ring; none of them replaces the
        // SwiftUI host that carries the ring.
        let ring = makeCard(33)
        var ringHeader = WorkspacePaneHeader(
            title: "Inspect repository purpose",
            executable: "/usr/local/bin/codex",
            progress: WorkspacePaneProgress(state: .normal, percent: 1)
        )
        ring.apply(header: ringHeader, zoomed: false)
        ring.layoutSubtreeIfNeeded()
        let ringBuilds = ring.progressRootViewAssignmentsForChecks
        let ringUpdates = ring.progressRingUpdatesForChecks
        for percent in 2...21 {
            ringHeader.progress = WorkspacePaneProgress(state: .normal, percent: percent)
            ring.apply(header: ringHeader, zoomed: false)
            ring.layoutSubtreeIfNeeded()
            if progressIndicator(in: ring)?.isHidden != false {
                problems.append("the ring was hidden at percent \(percent)")
            }
            if ring.progressRingPercentForChecks != percent {
                problems.append(
                    "the ring shows "
                        + "\(ring.progressRingPercentForChecks.map(String.init) ?? "nil")"
                        + " at \(percent) percent"
                )
            }
        }
        let ringRebuilds = ring.progressRootViewAssignmentsForChecks - ringBuilds
        if ringRebuilds != 0 {
            problems.append("twenty new values rebuilt the ring \(ringRebuilds) times")
        }
        let ringValueUpdates = ring.progressRingUpdatesForChecks - ringUpdates
        if ringValueUpdates != 20 {
            problems.append("twenty new values applied \(ringValueUpdates) ring updates")
        }
        return problems
    }

    /// The leading slot sits above column 0 and ends before the title starts.
    static func progressReserveProblems(
        idle: WorkspacePaneCardView,
        progress: WorkspacePaneCardView
    ) -> [String] {
        var problems: [String] = []
        let idleTitle = idle.headerTitleFrame
        let progressTitle = progress.headerTitleFrame
        if progressTitle.minX <= idleTitle.minX {
            problems.append(
                "the title does not follow the slot: \(progressTitle.minX) with progress, \(idleTitle.minX) idle"
            )
        }
        let slot = progress.headerMarkFrame
        if abs(slot.minX - progress.bodyRect.minX) > 0.5 {
            problems.append("the leading slot is at \(slot.minX), not the grid's \(progress.bodyRect.minX)")
        }
        if slot.maxX > progressTitle.minX + 0.5 {
            problems.append("the leading slot \(slot) crosses the title at \(progressTitle.minX)")
        }
        return problems
    }

    static func allSubviews(_ root: NSView) -> [NSView] {
        var views: [NSView] = []
        var pending = root.subviews
        while let view = pending.popLast() {
            views.append(view)
            pending.append(contentsOf: view.subviews)
        }
        return views
    }

    static func fillMatches(_ view: NSView, _ color: NSColor) -> Bool {
        guard let background = view.layer?.backgroundColor else {
            return color == .clear
        }
        guard let actual = NSColor(cgColor: background)?.usingColorSpace(.sRGB) else {
            return false
        }
        var expected: NSColor?
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            expected = color.usingColorSpace(.sRGB)
        }
        guard let expected else { return false }
        return abs(actual.redComponent - expected.redComponent) < 0.01
            && abs(actual.greenComponent - expected.greenComponent) < 0.01
            && abs(actual.blueComponent - expected.blueComponent) < 0.01
            && abs(actual.alphaComponent - expected.alphaComponent) < 0.01
    }

    /// The focused card draws the focused paper; the unfocused card draws
    /// the pane paper. In dark the focused paper is shaded deeper; in light
    /// it is the clean paper and the unfocused veil makes the step.
    static func paperProblems(_ card: WorkspacePaneCardView, expectFocused: Bool) -> [String] {
        let want = expectFocused ? DesignTokens.Surface.paneFocused : DesignTokens.Surface.pane
        return colorsMatch(card.paperColor, want, in: card.effectiveAppearance)
            ? []
            : ["the card paper is not the \(expectFocused ? "focused" : "unfocused") paper"]
    }

    /// Focus must be visible in both appearances as a mirror: in dark the
    /// focused paper is shaded deeper than the unfocused paper, and in light
    /// it stays the clean paper that is never darker (the unfocused veil
    /// provides the greyer step).
    static func focusShadeProblems(
        focused: WorkspacePaneCardView,
        unfocused: WorkspacePaneCardView
    ) -> [String] {
        var problems: [String] = []
        var dark = true
        focused.effectiveAppearance.performAsCurrentDrawingAppearance {
            dark = focused.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        if dark {
            // The shade is small, under `colorsMatch`'s tolerance, so compare
            // the exact components: the focused paper must be strictly darker.
            if !isDarker(focused.paperColor, than: unfocused.paperColor, in: focused.effectiveAppearance) {
                problems.append("the focused paper is not darker than the unfocused paper in dark")
            }
        } else if isDarker(focused.paperColor, than: unfocused.paperColor, in: focused.effectiveAppearance) {
            problems.append("the focused paper is darker than the unfocused paper in light")
        }
        if !colorsMatch(focused.paperColor, DesignTokens.Surface.paneFocused, in: focused.effectiveAppearance) {
            problems.append("the focused paper is not the token paper")
        }
        if !colorsMatch(unfocused.paperColor, DesignTokens.Surface.pane, in: focused.effectiveAppearance) {
            problems.append("the unfocused paper is not the pane paper")
        }
        return problems
    }

    /// Every sRGB component of `lhs` is at or below `rhs`'s and at least one
    /// is strictly below, without rounding to whole levels.
    static func isDarker(_ lhs: NSColor, than rhs: NSColor, in appearance: NSAppearance) -> Bool {
        var left: NSColor?
        var right: NSColor?
        appearance.performAsCurrentDrawingAppearance {
            left = lhs.usingColorSpace(.sRGB)
            right = rhs.usingColorSpace(.sRGB)
        }
        guard let left, let right else { return false }
        let pairs = [
            (left.redComponent, right.redComponent),
            (left.greenComponent, right.greenComponent),
            (left.blueComponent, right.blueComponent),
        ]
        return pairs.allSatisfy { $0.0 <= $0.1 } && pairs.contains { $0.0 < $0.1 }
    }

    static func colorsMatch(_ lhs: NSColor, _ rhs: NSColor, in appearance: NSAppearance) -> Bool {
        var left: NSColor?
        var right: NSColor?
        appearance.performAsCurrentDrawingAppearance {
            left = lhs.usingColorSpace(.sRGB)
            right = rhs.usingColorSpace(.sRGB)
        }
        guard let left, let right else { return false }
        return abs(left.redComponent - right.redComponent) < 0.01
            && abs(left.greenComponent - right.greenComponent) < 0.01
            && abs(left.blueComponent - right.blueComponent) < 0.01
            && abs(left.alphaComponent - right.alphaComponent) < 0.01
    }

    /// One uniform plain hairline edge on all four sides: the `separatorColor`
    /// hairline at rest and the wider stronger one with Increase Contrast.
    static func edgeProblems(
        _ shot: Shot,
        card: WorkspacePaneCardView,
        expectsEdge: Bool,
        increaseContrast: Bool = false
    ) -> [String] {
        guard expectsEdge else { return [] }
        var problems: [String] = []
        let expectedWidth = increaseContrast
            ? DesignTokens.Line.paneEdgeIncreaseContrast
            : DesignTokens.Line.paneEdge
        if let layer = card.layer {
            if abs(layer.borderWidth - expectedWidth) > 0.01 {
                problems.append("pane edge is \(layer.borderWidth) pt, want \(expectedWidth)")
            }
            if layer.cornerCurve != .continuous {
                problems.append("pane edge corner is not continuous")
            }
            if drawsGradientLayer(layer) {
                problems.append("the pane card has a gradient layer")
            }
        } else {
            problems.append("the pane card has no layer")
        }
        // Straight runs of the outer device pixel on all four sides.
        let corner = Int((DesignTokens.Radius.pane + 2) * scale)
        var edge: [(Int, Int)] = []
        for y in corner..<(shot.height - corner) {
            edge.append((0, y))
            edge.append((shot.width - 1, y))
        }
        for x in corner..<(shot.width - corner) {
            edge.append((x, 0))
            edge.append((x, shot.height - 1))
        }
        guard let first = edge.first else { return problems + ["no edge pixels sampled"] }
        let want = shot[first.0, first.1]
        if let (x, y) = edge.first(where: { shot[$0.0, $0.1].distance(to: want) > 2 }) {
            problems.append("edge px (\(x), \(y)) is \(shot[x, y].hex), not the same as \(want.hex)")
        }
        // Sample the paper in the bottom padding, clear of the header text
        // and of the terminal body in a Glass card.
        let fill = shot[shot.width / 2, shot.height - Int(4 * scale)]
        if want.distance(to: fill) <= 2 {
            problems.append("no hairline: edge \(want.hex) matches the fill \(fill.hex)")
        }
        return problems
    }

    /// Focus tone is a small step in both appearances, mirrored: in dark the
    /// focused fill is 1–2 levels deeper than the unfocused one, and in light
    /// it is 3–4 levels brighter (the unfocused pane is greyer). In dark the
    /// focused title ink is also at least 10 levels brighter. The unfocused
    /// veil uses the window base, never black.
    static func focusToneProblems(
        focused: PaneRender,
        unfocused: PaneRender,
        appearance: Appearance
    ) -> [String] {
        var problems: [String] = []
        let focusedFill = fillLuminance(focused)
        let unfocusedFill = fillLuminance(unfocused)
        let lift = (unfocusedFill - focusedFill).rounded()
        if appearance == .dark {
            if !(1...2).contains(lift) {
                problems.append(
                    String(format: "fill focused %.1f, unfocused %.1f, step %.1f (want 1–2 deeper focused)", focusedFill, unfocusedFill, lift)
                )
            }
            let focusedInk = titleInkLuminance(focused)
            let unfocusedInk = titleInkLuminance(unfocused)
            if focusedInk - unfocusedInk < 10 {
                problems.append(
                    String(format: "title ink focused %.1f, unfocused %.1f", focusedInk, unfocusedInk)
                )
            }
        } else if !(-4 ... -3).contains(lift) {
            problems.append(
                String(format: "fill focused %.1f, unfocused %.1f, step %.1f (want 3–4 brighter focused)", focusedFill, unfocusedFill, -lift)
            )
        }
        return problems
    }

    /// Increase Contrast forces opaque Paper; the measured focus step must be
    /// at least as large as the resting glass step and keep the same direction.
    static func focusContrastProblems(
        focused: PaneRender,
        unfocused: PaneRender,
        highFocused: PaneRender,
        highUnfocused: PaneRender,
        appearance: Appearance
    ) -> [String] {
        let restStep = fillStep(unfocused: unfocused, focused: focused)
        let highStep = fillStep(unfocused: highUnfocused, focused: highFocused)
        var problems: [String] = []
        if highStep.magnitude + 0.01 < restStep.magnitude {
            problems.append(
                String(format: "contrast step %.1f is weaker than the resting %.1f", highStep, restStep)
            )
        }
        if (highStep > 0) != (appearance == .dark) {
            problems.append(
                String(format: "contrast step %.1f is not on the %@ side", highStep, appearance == .dark ? "deeper focused" : "brighter focused")
            )
        }
        return problems
    }

    /// Unfocused minus focused fill in levels; positive when the focused
    /// pane is deeper, negative when it is brighter.
    static func fillStep(unfocused: PaneRender, focused: PaneRender) -> Double {
        (fillLuminance(unfocused) - fillLuminance(focused)).rounded()
    }

    /// A card's paper away from the header text and the body.
    static func fillLuminance(_ render: PaneRender) -> Double {
        let point = NSPoint(x: render.card.bounds.midX, y: render.card.bounds.maxY - 6)
        return render.shot[Int(point.x * scale), Int(point.y * scale)].luminance
    }

    /// The brightest pixel inside the title's frame: the glyph ink.
    static func titleInkLuminance(_ render: PaneRender) -> Double {
        let rect = render.card.headerTitleFrame
        let minX = max(0, Int(rect.minX * scale))
        let maxX = min(render.shot.width, Int(rect.maxX * scale))
        let minY = max(0, Int(rect.minY * scale))
        let maxY = min(render.shot.height, Int(rect.maxY * scale))
        guard minX < maxX, minY < maxY else { return 0 }
        var high = 0.0
        for y in minY..<maxY {
            for x in minX..<maxX {
                high = max(high, render.shot[x, y].luminance)
            }
        }
        return high
    }

    /// In light appearances the white veil washes the text toward its
    /// background, so the unfocused title has less contrast.
    static func textContrastProblems(focused: PaneRender, unfocused: PaneRender) -> [String] {
        let focusedRatio = titleContrast(focused.shot, card: focused.card)
        let unfocusedRatio = titleContrast(unfocused.shot, card: unfocused.card)
        guard unfocusedRatio < focusedRatio else {
            return [
                String(format: "focused %.2f:1, unfocused %.2f:1", focusedRatio, unfocusedRatio),
            ]
        }
        return []
    }

    /// The brightest and darkest pixels inside the title's frame, as a
    /// relative luminance ratio.
    static func titleContrast(_ shot: Shot, card: WorkspacePaneCardView) -> Double {
        let rect = card.headerTitleFrame
        let minX = max(0, Int(rect.minX * scale))
        let maxX = min(shot.width, Int(rect.maxX * scale))
        let minY = max(0, Int(rect.minY * scale))
        let maxY = min(shot.height, Int(rect.maxY * scale))
        guard minX < maxX, minY < maxY else { return 1 }
        var low = 255.0
        var high = 0.0
        for y in minY..<maxY {
            for x in minX..<maxX {
                let luminance = shot[x, y].luminance
                low = min(low, luminance)
                high = max(high, luminance)
            }
        }
        return (high + 5) / (low + 5)
    }

    // MARK: Glass and translucency checks

    /// The overlay's hierarchy uses the system glass, or the semantic fallback
    /// when the system does not have it or a check forces it.
    @MainActor
    static func glassProblems(in root: NSView, content: NSView, radius: CGFloat) -> [String] {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !GlassSurface.forcesFallback {
            guard let glass = firstSubview(of: NSGlassEffectView.self, in: root) else {
                return ["no NSGlassEffectView"]
            }
            var problems: [String] = []
            if glass.contentView !== content {
                problems.append("the glass content view is not the overlay content")
            }
            if abs(glass.cornerRadius - radius) > 0.5 {
                problems.append("glass radius is \(glass.cornerRadius), want \(radius)")
            }
            return problems
        }
        #endif
        guard let effect = firstSubview(of: NSVisualEffectView.self, in: root) else {
            return ["no NSVisualEffectView fallback"]
        }
        var problems: [String] = []
        if effect.material != DesignTokens.Glass.fallbackMaterial {
            problems.append("fallback material is \(effect.material)")
        }
        if abs((effect.layer?.cornerRadius ?? -1) - radius) > 0.5 {
            problems.append("fallback radius is \(String(describing: effect.layer?.cornerRadius)), want \(radius)")
        }
        return problems
    }

    /// No overlay draws a hand-made edge.
    @MainActor
    static func borderProblems(in root: NSView) -> [String] {
        var problems: [String] = []
        func visit(_ view: NSView) {
            if let layer = view.layer, layer.borderWidth > 0 {
                problems.append("a view has a \(layer.borderWidth) pt border")
            }
            for subview in view.subviews { visit(subview) }
        }
        visit(root)
        return problems
    }

    @MainActor
    static func firstSubview<T: NSView>(of type: T.Type, in root: NSView) -> T? {
        if let match = root as? T { return match }
        for subview in root.subviews {
            if let match = firstSubview(of: type, in: subview) { return match }
        }
        return nil
    }

    /// Glass panes draw one paper over a system material: the card fills
    /// around the terminal and the terminal fills the body. Reduce
    /// Transparency turns both back to paper.
    @MainActor
    static func paneTranslucencyChecks(_ check: (String, Bool) -> Void) {
        let savedChrome = WorkspaceChrome.current
        defer {
            WorkspaceChrome.current = savedChrome
            WorkspaceMotion.reduceTransparencyOverride = nil
        }
        WorkspaceChrome.installDesignTokens()

        let pane = WorkspaceID(high: 0, low: 77)
        let workspace = SplitWorkspaceView(
            frame: NSRect(x: 0, y: 0, width: 320, height: 200),
            splitLayout: SplitLayout(pane: pane)
        )
        workspace.cardStyle = .standard
        let terminal = TerminalView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        workspace.setContentView(terminal, for: pane)
        workspace.translucentPanes = true
        workspace.layoutSubtreeIfNeeded()

        guard let card = workspace.paneCard(pane) else {
            check("translucency: a pane card exists", false)
            return
        }
        terminal.surfaceColor = card.paperColor
        terminal.backgroundAlpha = 0
        check(
            "translucency: panes start as glass",
            SplitWorkspaceView(frame: .zero, splitLayout: SplitLayout(pane: pane)).paneMaterial == .glass
        )
        check(
            "translucency: the card paper is translucent",
            card.paperAlpha == DesignTokens.Surface.paneGlassTint
                && card.paperLayerAlpha > 0.5
                && card.paperLayerAlpha < 0.99
        )
        let terminalAlpha = terminal.layer?.backgroundColor?.alpha ?? 1
        check(
            "translucency: the terminal leaves the card paper to show",
            terminalAlpha < 0.01
        )
        check(
            "translucency: glyphs stay opaque",
            terminal.renderer.palette.foreground.alpha == 1
        )

        WorkspaceMotion.reduceTransparencyOverride = true
        card.refreshForAccessibilityDisplay()
        terminal.reduceTransparencyOverride = true
        check(
            "translucency: Reduce Transparency makes the card opaque",
            card.paperAlpha == 1 && card.paperLayerAlpha > 0.99
        )
        check(
            "translucency: Reduce Transparency makes the terminal paper opaque",
            abs((terminal.layer?.backgroundColor?.alpha ?? 0) - 1) < 0.01
        )
    }

    /// The pane paper is the system paper in light and the same paper stepped
    /// 15 % toward black in dark. The window base keeps the measured gap tone
    /// with the same dark step and is lifted toward the paper in light, and
    /// focus moves the paper deeper in dark and brighter in light.
    static func toneProblems(_ appearance: Appearance) -> [String] {
        var problems: [String] = []
        func resolved(_ color: NSColor) -> RGB {
            var rgb = RGB(0, 0, 0)
            appearance.appearance.performAsCurrentDrawingAppearance {
                let c = color.usingColorSpace(.sRGB) ?? color
                rgb = RGB(
                    Int((c.redComponent * 255).rounded()),
                    Int((c.greenComponent * 255).rounded()),
                    Int((c.blueComponent * 255).rounded())
                )
            }
            return rgb
        }
        let window = resolved(DesignTokens.Surface.window)
        let pane = resolved(DesignTokens.Surface.pane)
        let focusedPaper = resolved(DesignTokens.Surface.paneFocused)
        print("tone \(appearance.name): gap \(window.hex) \(window.luminance), pane \(pane.hex) \(pane.luminance), focused \(focusedPaper.hex) \(focusedPaper.luminance)")
        if appearance == .dark {
            // The gap steps 12 % toward black from the system base, landing
            // near 35–36; the pane keeps its 15 % step near 25.
            if !(34...36).contains(window.luminance) {
                problems.append(String(format: "the gap is %.1f, want 34–36", window.luminance))
            }
            // The pane is the system text background stepped 15 % toward black.
            if !(23...27).contains(pane.luminance) {
                problems.append(String(format: "the pane is %.1f, want 23–27", pane.luminance))
            }
        } else {
            if !(241...245).contains(window.luminance) {
                problems.append(String(format: "the gap is %.1f, want 241–245", window.luminance))
            }
            if !(245...255).contains(pane.luminance) {
                problems.append(String(format: "the pane is %.1f, want 245–255", pane.luminance))
            }
        }
        if appearance == .dark, window.luminance <= pane.luminance {
            problems.append("the window base is not lighter than the pane in dark")
        }
        if appearance == .light, window.luminance >= pane.luminance {
            problems.append("the window base is not darker than the pane in light")
        }
        // Dark's focused paper is shaded deeper; light's stays the clean
        // paper and the unfocused veil carries the step.
        if appearance == .dark {
            if !isDarker(DesignTokens.Surface.paneFocused, than: DesignTokens.Surface.pane, in: appearance.appearance) {
                problems.append("the focused paper is not darker than the pane paper in dark")
            }
        } else if isDarker(DesignTokens.Surface.paneFocused, than: DesignTokens.Surface.pane, in: appearance.appearance) {
            problems.append("the focused paper is darker than the pane paper in light")
        }
        var veil: NSColor?
        var windowBase: NSColor?
        appearance.appearance.performAsCurrentDrawingAppearance {
            veil = DesignTokens.Focus.veil.usingColorSpace(.sRGB)
            windowBase = DesignTokens.Surface.window.usingColorSpace(.sRGB)
        }
        if let veil, let windowBase {
            let sameTone = abs(veil.redComponent - windowBase.redComponent) < 0.01
                && abs(veil.greenComponent - windowBase.greenComponent) < 0.01
                && abs(veil.blueComponent - windowBase.blueComponent) < 0.01
            if !sameTone {
                problems.append("the focus veil is not the window base tone")
            }
            let wantAlpha: CGFloat = appearance == .dark ? DesignTokens.Focus.veilDarkShare : 1
            if abs(veil.alphaComponent - wantAlpha) > 0.01 {
                problems.append(
                    String(format: "the focus veil alpha is %.2f, want %.2f", veil.alphaComponent, wantAlpha)
                )
            }
        } else {
            problems.append("the focus veil could not be resolved")
        }
        let variant: TerminalThemeVariant = appearance == .dark ? .dark : .light
        let palette = TerminalTheme.palette(for: variant)
        let terminalPaper = RGB(
            Int((palette.background.red * 255).rounded()),
            Int((palette.background.green * 255).rounded()),
            Int((palette.background.blue * 255).rounded())
        )
        if pane.distance(to: terminalPaper) > 1 {
            problems.append(
                "the terminal paper \(terminalPaper.hex) does not match the pane \(pane.hex)"
            )
        }
        if appearance == .dark {
            let text = ThemeContrast.ratio(palette.foreground, palette.background)
            if text < 7 {
                problems.append(String(format: "text contrast is %.2f:1, want 7:1", text))
            }
            for (index, color) in palette.ansi.enumerated()
            where ThemeContrast.ratio(color, palette.background) < Tone.minimumTextContrast {
                let ratio = ThemeContrast.ratio(color, palette.background)
                problems.append(
                    String(
                        format: "ANSI %d contrast is %.2f:1, want %.1f:1",
                        index, ratio, Tone.minimumTextContrast
                    )
                )
            }
        }
        return problems
    }

    /// Chrome is monochrome: no saturated pixel outside `allowed`, which is
    /// the selected program mark in points.
    static func accentProblems(_ shot: Shot, allowed: NSRect?) -> [String] {
        let exempt = allowed.map {
            NSRect(x: $0.minX * scale, y: $0.minY * scale, width: $0.width * scale, height: $0.height * scale)
        }
        var count = 0
        var first: (Int, Int)?
        for y in 0..<shot.height {
            for x in 0..<shot.width where shot[x, y].isSaturated {
                if let exempt, exempt.contains(NSPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)) { continue }
                count += 1
                if first == nil { first = (x, y) }
            }
        }
        guard let (x, y) = first else { return [] }
        return ["\(count) saturated pixels; first at px (\(x), \(y)) is \(shot[x, y].hex)"]
    }
}

// MARK: Pixels

/// A fixed frame for the design harness. The terminal view holds its source
/// weakly, so the fixture keeps this instance alive for the capture.
@MainActor
private final class DesignTerminalFrameSource: TerminalFrameSource {
    let frame: TerminalFrame?

    init(frame: TerminalFrame?) {
        self.frame = frame
    }

    func acquireFrame() -> TerminalFrame? { frame }
    func releaseFrame() {}
}

struct RGB: Equatable {
    var r: Int, g: Int, b: Int

    init(_ r: Int, _ g: Int, _ b: Int) {
        self.r = r
        self.g = g
        self.b = b
    }

    var hex: String { String(format: "#%02X%02X%02X", r, g, b) }
    var maxChannel: Int { max(r, g, b) }
    var luminance: Double { 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b) }

    func distance(to other: RGB) -> Int {
        max(abs(r - other.r), abs(g - other.g), abs(b - other.b))
    }

    /// An accent-like colour: clearly chromatic and not near black.
    var isSaturated: Bool {
        let high = maxChannel
        let low = min(r, g, b)
        guard high > 48 else { return false }
        return Double(high - low) / Double(high) > 0.35
    }
}

struct Shot {
    let width: Int
    let height: Int
    let appearance: DesignRenderChecks.Appearance
    var pixels: [UInt8]

    var meanLuminance: Double {
        guard width > 0, height > 0 else { return 0 }
        var total = 0.0
        for y in 0..<height {
            for x in 0..<width {
                total += self[x, y].luminance
            }
        }
        return total / Double(width * height)
    }

    init(width: Int, height: Int, appearance: DesignRenderChecks.Appearance) {
        self.width = width
        self.height = height
        self.appearance = appearance
        pixels = [UInt8](repeating: 0, count: max(0, width * height * 4))
    }

    /// Un-premultiplied sRGB at device pixel (x, y), top-left origin.
    subscript(x: Int, y: Int) -> RGB {
        guard x >= 0, y >= 0, x < width, y < height else { return RGB(0, 0, 0) }
        let i = (y * width + x) * 4
        let a = Int(pixels[i + 3])
        guard a > 0 else { return RGB(0, 0, 0) }
        func channel(_ v: UInt8) -> Int { min(255, (Int(v) * 255 + a / 2) / a) }
        return RGB(channel(pixels[i]), channel(pixels[i + 1]), channel(pixels[i + 2]))
    }

    var cgImage: CGImage? {
        guard width > 0, height > 0 else { return nil }
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

}
