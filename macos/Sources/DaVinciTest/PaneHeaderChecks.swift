import AppKit
import DaVinciKit
import Foundation
@testable import Workspace

/// The pane header contract: the program owns the leading slot and the title,
/// header controls respond to the real pointer, and a single pane keeps Close
/// visible but unavailable.
@MainActor
enum PaneHeaderChecks {
    static func run(_ check: (String, Bool) -> Void) {
        let saved = WorkspaceChrome.current
        defer {
            WorkspaceChrome.current = saved
            WorkspaceMotion.increaseContrastOverride = nil
            WorkspaceMotion.reduceMotionOverride = nil
        }
        WorkspaceChrome.current = .fallback

        fillChecks(check)
        hoverChecks(check)
        closeChecks(check)
        markChecks(check)
        progressChecks(check)
        iconChecks(check)
    }

    private static func makeCard(
        header: WorkspacePaneHeader,
        window: NSWindow
    ) -> WorkspacePaneCardView {
        let size = NSSize(width: 600, height: 300)
        let card = WorkspacePaneCardView(
            pane: WorkspaceID(high: 0, low: 77),
            style: .standard
        )
        card.frame = NSRect(origin: .zero, size: size)
        window.contentView = card
        card.apply(header: header, zoomed: false)
        card.setFocus(true, showsFocus: false, animated: false)
        card.layoutSubtreeIfNeeded()
        return card
    }

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        return window
    }

    /// The fill is the card's live paper blended toward the label by the token
    /// fractions, and it is a circle.
    private static func fillChecks(_ check: (String, Bool) -> Void) {
        let window = makeWindow()
        defer { window.close() }
        let card = makeCard(header: WorkspacePaneHeader(title: "zsh"), window: window)
        let controls = card.headerControlButtons

        card.setHeaderHoveredForCheck(true)
        check(
            "header: every hovered control is a circle",
            controls.allSatisfy { button in
                abs((button.layer?.cornerRadius ?? 0) - button.bounds.height / 2) < 0.01
            }
        )
        check(
            "header: hover blends the live paper by the 6% token",
            controls.allSatisfy {
                sameColor(
                    card.headerControlLayerFill(controls.firstIndex(of: $0) ?? 0),
                    expectedFill(card, button: $0, fraction: WorkspaceChrome.current.headerControlHover)
                )
            }
        )

        card.setHeaderHoveredForCheck(false)
        card.setHeaderPressedForCheck(true)
        check(
            "header: press blends the live paper by the 10% token",
            sameColor(
                card.headerControlLayerFill(0),
                expectedFill(
                    card,
                    button: controls[0],
                    fraction: WorkspaceChrome.current.headerControlPressed
                )
            )
        )
        card.setHeaderPressedForCheck(false)

        WorkspaceMotion.increaseContrastOverride = true
        card.setHeaderHoveredForCheck(true)
        check(
            "header: Increase Contrast uses the stronger token step",
            sameColor(
                card.headerControlLayerFill(0),
                expectedFill(
                    card,
                    button: controls[0],
                    fraction: WorkspaceChrome.current.headerControlHoverIncreaseContrast
                )
            )
        )
        card.setHeaderHoveredForCheck(false)
        WorkspaceMotion.increaseContrastOverride = nil
    }

    /// The fill follows the real pointer, not a stale enter/exit pair.
    private static func hoverChecks(_ check: (String, Bool) -> Void) {
        let window = makeWindow()
        defer { window.close() }
        let card = makeCard(header: WorkspacePaneHeader(title: "zsh"), window: window)
        var commands: [WorkspacePaneHeaderCommand] = []
        card.onCommand = { commands.append($0) }
        let button = card.headerControlButtons[0]

        card.setHeaderHoveredForCheck(true)
        check(
            "header: a code-level hover draws the pointer fill",
            !sameColor(card.headerControlLayerFill(0), .clear)
        )
        button.performClick(nil)
        check(
            "header: a split action clears a hover the pointer left",
            commands == [.splitRight]
                && sameColor(card.headerControlLayerFill(0), .clear)
                && button.contentTintColor == .secondaryLabelColor
        )

        card.setHeaderHoveredForCheck(true)
        NotificationCenter.default.post(
            name: NSWindow.didResignKeyNotification,
            object: window
        )
        check(
            "header: resigning key clears the hover fill",
            sameColor(card.headerControlLayerFill(0), .clear)
        )

        card.setHeaderHoveredForCheck(true)
        card.isHidden = true
        card.viewDidHide()
        check(
            "header: hiding the pane clears the hover fill",
            sameColor(card.headerControlLayerFill(0), .clear)
        )
    }

    private static func closeChecks(_ check: (String, Bool) -> Void) {
        let window = makeWindow()
        defer { window.close() }
        var commands: [WorkspacePaneHeaderCommand] = []
        let single = makeCard(
            header: WorkspacePaneHeader(title: "zsh", closeEnabled: false),
            window: window
        )
        single.onCommand = { commands.append($0) }
        let close = single.headerControlButtons[3]
        single.layoutSubtreeIfNeeded()
        check(
            "header: a single pane keeps Close visible but disabled",
            close.isHidden == false
                && close.isEnabled == false
                && close.contentTintColor == .quaternaryLabelColor
                && sameColor(single.headerControlLayerFill(3), .clear)
        )
        close.performClick(nil)
        check(
            "header: the disabled Close takes no action",
            !commands.contains(.close)
        )

        single.apply(header: WorkspacePaneHeader(title: "zsh", closeEnabled: true), zoomed: false)
        check(
            "header: a second pane enables Close again",
            close.isEnabled && close.contentTintColor != .quaternaryLabelColor
        )
    }

    private static func markChecks(_ check: (String, Bool) -> Void) {
        let window = makeWindow()
        defer { window.close() }
        let card = makeCard(header: WorkspacePaneHeader(title: "zsh"), window: window)
        check(
            "header: an unbundled program has no invented mark",
            card.headerMarkFrame == .zero
                && !allSubviews(card).contains {
                    $0.accessibilityIdentifier() == "pane.header.mark"
                }
        )
        check(
            "header: with no mark the title starts at the grid",
            abs(card.headerTitleFrame.minX - card.bodyRect.minX) < 0.5
        )

        check(
            "header: only an executable inside an app bundle has a bundle path",
            ProgramIconCache.bundlePath(forExecutable: "/Applications/Sample.app/Contents/MacOS/Sample")
                == "/Applications/Sample.app"
                && ProgramIconCache.bundlePath(forExecutable: "/bin/zsh") == nil
                && ProgramIconCache.bundlePath(forExecutable: nil) == nil
        )
    }

    private static func progressChecks(_ check: (String, Bool) -> Void) {
        let window = makeWindow()
        defer { window.close() }
        let card = makeCard(header: WorkspacePaneHeader(title: "zsh"), window: window)
        let spinner = allSubviews(card)
            .first { $0.accessibilityIdentifier() == "pane.header.activity" } as? NSProgressIndicator
        let ring = allSubviews(card)
            .first { $0.accessibilityIdentifier() == "pane.header.progress" }

        card.apply(
            header: WorkspacePaneHeader(
                title: "zsh",
                progress: WorkspacePaneProgress(state: .indeterminate)
            ),
            zoomed: false
        )
        card.layoutSubtreeIfNeeded()
        check(
            "header: indeterminate progress is the native spinning indicator",
            spinner?.isHidden == false
                && spinner?.style == .spinning
                && spinner?.isAccessibilityElement() == true
                && spinner?.accessibilityLabel() == "zsh, in progress"
                && ring?.isHidden == true
        )
        check(
            "header: progress sits before the title",
            card.headerMarkFrame.minX == card.bodyRect.minX
                && card.headerTitleFrame.minX > card.headerMarkFrame.maxX
        )

        card.apply(
            header: WorkspacePaneHeader(
                title: "zsh",
                progress: WorkspacePaneProgress(state: .normal, percent: 40)
            ),
            zoomed: false
        )
        card.layoutSubtreeIfNeeded()
        check(
            "header: a percent shows the circular determinate indicator",
            ring?.isHidden == false
                && spinner?.isHidden == true
                && ring?.accessibilityLabel() == "zsh, 40 percent"
                && ring?.accessibilityValue() as? String == "40 percent"
        )

        card.apply(
            header: WorkspacePaneHeader(
                title: "zsh",
                progress: WorkspacePaneProgress(state: .paused, percent: 40)
            ),
            zoomed: false
        )
        check(
            "header: paused progress keeps the determinate ring",
            ring?.isHidden == false && ring?.accessibilityLabel() == "zsh, 40 percent"
        )

        card.apply(
            header: WorkspacePaneHeader(
                title: "zsh",
                progress: WorkspacePaneProgress(state: .error, percent: 40)
            ),
            zoomed: false
        )
        check(
            "header: error progress describes the error for VoiceOver",
            ring?.isHidden == false
                && ring?.accessibilityLabel() == "zsh, 40 percent, error"
        )

        card.apply(header: WorkspacePaneHeader(title: "zsh"), zoomed: false)
        card.layoutSubtreeIfNeeded()
        check(
            "header: no program progress leaves the slot empty",
            spinner?.isHidden == true
                && ring?.isHidden == true
                && card.headerMarkFrame == .zero
                && abs(card.headerTitleFrame.minX - card.bodyRect.minX) < 0.5
        )
    }

    /// A real application bundle resolves to its own icon; a shell does not.
    private static func iconChecks(_ check: (String, Bool) -> Void) {
        let executable = "/System/Applications/Calculator.app/Contents/MacOS/Calculator"
        guard FileManager.default.fileExists(atPath: executable) else {
            check("header: a bundled program shows its own icon", false)
            return
        }
        let window = makeWindow()
        defer { window.close() }
        let card = makeCard(
            header: WorkspacePaneHeader(title: "Calculator", executable: executable),
            window: window
        )
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            card.layoutSubtreeIfNeeded()
            if let icon = allSubviews(card)
                .first(where: { $0.accessibilityIdentifier() == "pane.header.programIcon" })
                as? NSImageView, !icon.isHidden, icon.image != nil {
                break
            }
        }
        let icon = allSubviews(card)
            .first { $0.accessibilityIdentifier() == "pane.header.programIcon" } as? NSImageView
        check(
            "header: a bundled program shows its own icon",
            icon?.isHidden == false
                && icon?.image != nil
                && card.headerTitleFrame.minX > card.bodyRect.minX
        )
    }

    private static func expectedFill(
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

    private static func sameColor(_ lhs: NSColor?, _ rhs: NSColor?) -> Bool {
        guard let left = lhs?.usingColorSpace(.sRGB),
              let right = rhs?.usingColorSpace(.sRGB)
        else { return lhs == nil && rhs == nil }
        return abs(left.redComponent - right.redComponent) < 0.01
            && abs(left.greenComponent - right.greenComponent) < 0.01
            && abs(left.blueComponent - right.blueComponent) < 0.01
            && abs(left.alphaComponent - right.alphaComponent) < 0.01
    }

    private static func allSubviews(_ root: NSView) -> [NSView] {
        var views: [NSView] = []
        var pending = root.subviews
        while let view = pending.popLast() {
            views.append(view)
            pending.append(contentsOf: view.subviews)
        }
        return views
    }
}
