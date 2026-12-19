import AppKit
import Combine
import SwiftUI

/// Colours and control metrics for pane chrome. The app installs the
/// values from its design tokens at launch; Workspace cannot import them
/// because the tokens live in a module that depends on this one. The
/// fallback keeps the standalone tests and previews close to the contract.
public struct WorkspaceChrome: @unchecked Sendable {
    public var headerFont: NSFont
    public var subtitleFont: NSFont
    /// Space between the title and the path.
    public var titleToPath: CGFloat
    /// Space between the text and the control cluster.
    public var textGap: CGFloat
    /// Space between the header's kind mark and the title.
    public var titleMark: CGFloat
    /// Space between two header controls.
    public var headerControls: CGFloat
    public var controlSize: CGFloat
    /// A header control's symbol size inside the control box.
    public var symbolPointSize: CGFloat
    /// The foreground program's icon size in the header's leading slot.
    public var programIconSize: CGFloat
    /// Gap between the standard window buttons and the first header's content.
    public var windowButtonGap: CGFloat
    public var paneInset: CGFloat
    public var paneGap: CGFloat
    public var paneRadius: CGFloat
    public var paneHeaderHeight: CGFloat
    public var panePadding: CGFloat
    public var paneContentGap: CGFloat
    /// Alpha of the dimming veil over an unfocused pane.
    public var focusDim: CGFloat
    public var focusDuration: TimeInterval
    public var structuralDuration: TimeInterval
    /// How far a closing card contracts toward its centre.
    public var cardCloseScale: CGFloat
    /// The unfocused-pane veil colour: the window base tone.
    public var focusVeil: NSColor
    /// The behind-window window-base material's alpha over `Surface.window`.
    public var windowBaseAlpha: CGFloat
    /// A pane's paper. The focused pane uses the same paper; focus is the
    /// veil over the others.
    public var panePaper: NSColor
    /// Kept for hosts that still set the pre-v3 name. The card reads
    /// `panePaper` for both focus states.
    public var focusedPaper: NSColor
    /// The paper alpha inside a Glass card's behind-window material below
    /// macOS 26 and in the pre-26 fallback.
    public var paneTintAlpha: CGFloat
    /// The paper tint alpha of the system glass card on macOS 26 and later.
    public var paneGlassTintAlpha: CGFloat
    /// How much the focused card's system glass tint alpha steps so the
    /// rendered focused card stays 1–2 levels darker than an unfocused one.
    public var paneGlassFocusTintStep: CGFloat
    /// The pane paper at `paneTintAlpha`, for the fallback glass tint.
    public var paneGlassTint: NSColor { panePaper.withAlphaComponent(paneTintAlpha) }
    /// The system pane surface. The app installs `GlassSurface.makePane`; the
    /// fallback keeps the standalone tests on the semantic material.
    public var makePaneSurface: @MainActor (NSView, CGFloat, NSColor) -> WorkspacePaneSurface
    /// How far the pane paper moves toward the label colour under one control
    /// while the pointer is over it, and while it is pressed. Fractions let
    /// the card blend its own live paper instead of a fixed token colour.
    public var headerControlHover: CGFloat
    public var headerControlPressed: CGFloat
    /// The stronger steps Increase Contrast asks for.
    public var headerControlHoverIncreaseContrast: CGFloat
    public var headerControlPressedIncreaseContrast: CGFloat
    /// Draws or clears the comfortable at-rest card edge, and strengthens it
    /// when the second argument is true for Increase Contrast.
    public var applyEdge: @MainActor (NSView, Bool, Bool) -> Void

    public init(
        headerFont: NSFont,
        subtitleFont: NSFont,
        titleToPath: CGFloat,
        textGap: CGFloat,
        titleMark: CGFloat,
        headerControls: CGFloat,
        controlSize: CGFloat,
        symbolPointSize: CGFloat,
        programIconSize: CGFloat,
        windowButtonGap: CGFloat,
        paneInset: CGFloat,
        paneGap: CGFloat,
        paneRadius: CGFloat,
        paneHeaderHeight: CGFloat,
        panePadding: CGFloat,
        paneContentGap: CGFloat,
        focusDim: CGFloat,
        focusDuration: TimeInterval,
        structuralDuration: TimeInterval,
        cardCloseScale: CGFloat,
        focusVeil: NSColor,
        windowBaseAlpha: CGFloat,
        panePaper: NSColor,
        focusedPaper: NSColor,
        paneTintAlpha: CGFloat,
        paneGlassTintAlpha: CGFloat,
        paneGlassFocusTintStep: CGFloat,
        makePaneSurface: @escaping @MainActor (NSView, CGFloat, NSColor) -> WorkspacePaneSurface,
        headerControlHover: CGFloat,
        headerControlPressed: CGFloat,
        headerControlHoverIncreaseContrast: CGFloat,
        headerControlPressedIncreaseContrast: CGFloat,
        applyEdge: @escaping @MainActor (NSView, Bool, Bool) -> Void
    ) {
        self.headerFont = headerFont
        self.subtitleFont = subtitleFont
        self.titleToPath = titleToPath
        self.textGap = textGap
        self.titleMark = titleMark
        self.headerControls = headerControls
        self.controlSize = controlSize
        self.symbolPointSize = symbolPointSize
        self.programIconSize = programIconSize
        self.windowButtonGap = windowButtonGap
        self.paneInset = paneInset
        self.paneGap = paneGap
        self.paneRadius = paneRadius
        self.paneHeaderHeight = paneHeaderHeight
        self.panePadding = panePadding
        self.paneContentGap = paneContentGap
        self.focusDim = focusDim
        self.focusDuration = focusDuration
        self.structuralDuration = structuralDuration
        self.cardCloseScale = cardCloseScale
        self.focusVeil = focusVeil
        self.windowBaseAlpha = windowBaseAlpha
        self.panePaper = panePaper
        self.focusedPaper = focusedPaper
        self.paneTintAlpha = paneTintAlpha
        self.paneGlassTintAlpha = paneGlassTintAlpha
        self.paneGlassFocusTintStep = paneGlassFocusTintStep
        self.makePaneSurface = makePaneSurface
        self.headerControlHover = headerControlHover
        self.headerControlPressed = headerControlPressed
        self.headerControlHoverIncreaseContrast = headerControlHoverIncreaseContrast
        self.headerControlPressedIncreaseContrast = headerControlPressedIncreaseContrast
        self.applyEdge = applyEdge
    }

    /// Semantic system colours and the contract metrics stand in for the
    /// tokens until the app installs them.
    public static let fallback = WorkspaceChrome(
        headerFont: NSFont.preferredFont(forTextStyle: .body),
        subtitleFont: NSFont.preferredFont(forTextStyle: .body),
        titleToPath: 6,
        textGap: 6,
        titleMark: 6,
        headerControls: 2,
        controlSize: 22,
        symbolPointSize: 11,
        programIconSize: 16,
        windowButtonGap: 12,
        paneInset: 6,
        paneGap: 6,
        paneRadius: 10,
        paneHeaderHeight: 40,
        panePadding: 12,
        paneContentGap: 2,
        focusDim: 0.2,
        focusDuration: 0.15,
        structuralDuration: 0.24,
        cardCloseScale: 0.94,
        focusVeil: fallbackWindowTone,
        windowBaseAlpha: 0.15,
        panePaper: fallbackPanePaper,
        focusedPaper: fallbackFocusedPaper,
        paneTintAlpha: 0.80,
        paneGlassTintAlpha: 0.45,
        paneGlassFocusTintStep: 0.04,
        makePaneSurface: { _, radius, _ in
            let fallback = NSVisualEffectView()
            fallback.material = .underWindowBackground
            fallback.blendingMode = .behindWindow
            // The pane content keeps its tone when the window resigns key;
            // only AppKit's own window chrome dims.
            fallback.state = .active
            fallback.wantsLayer = true
            fallback.layer?.cornerRadius = radius
            fallback.layer?.cornerCurve = .continuous
            fallback.layer?.masksToBounds = true
            return WorkspacePaneSurface(view: fallback, appliesTint: false, installsContent: false)
        },
        headerControlHover: 0.06,
        headerControlPressed: 0.10,
        headerControlHoverIncreaseContrast: 0.12,
        headerControlPressedIncreaseContrast: 0.18,
        // Workspace cannot import the token module, so the fallback mirrors
        // `DesignTokens.Line.paneEdge*`.
        applyEdge: { view, drawsEdge, increaseContrast in
            WorkspacePaneEdgeRenderer.apply(
                to: view,
                style: .fallback,
                showsEdge: drawsEdge,
                increaseContrast: increaseContrast
            )
        }
    )

    /// The window base tone, without importing the token module into the
    /// standalone Workspace build: the system's behind-window tone in dark and
    /// the darker window background in light.
    static var fallbackWindowTone: NSColor {
        NSColor(name: nil) { appearance in
            var result = NSColor.windowBackgroundColor
            appearance.performAsCurrentDrawingAppearance {
                let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                if dark {
                    result = .underPageBackgroundColor
                } else if let selected = NSColor(cgColor: NSColor.unemphasizedSelectedContentBackgroundColor.cgColor)?
                    .usingColorSpace(.sRGB),
                    let paper = NSColor(cgColor: NSColor.textBackgroundColor.cgColor)?
                        .usingColorSpace(.sRGB) {
                    result = selected.blended(withFraction: 0.22, of: paper) ?? selected
                }
            }
            return result
        }
    }

    /// The pane paper is the system text background. The pane no longer takes
    /// an extra dark step.
    static var fallbackPanePaper: NSColor {
        .textBackgroundColor
    }

    /// The focused paper is the pane paper shaded toward black by the token
    /// values. The standalone tests see the same step the app installs.
    static var fallbackFocusedPaper: NSColor {
        NSColor(name: nil) { appearance in
            var paper = NSColor.textBackgroundColor
            appearance.performAsCurrentDrawingAppearance {
                let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                paper = NSColor.textBackgroundColor.blended(
                    withFraction: dark ? 0.12 : 0.075,
                    of: .black
                ) ?? paper
            }
            return paper
        }
    }

    @MainActor public static var current = WorkspaceChrome.fallback
}

/// The system surface behind a card's content. `appliesTint` is true when the
/// backend applies the pane paper tint itself, as the system glass does; a
/// fallback material leaves the tint to the card. `isSystemGlass` is true when
/// the surface is AppKit's own `NSGlassEffectView`, which draws the glass and
/// its edge so the card adds no edge of its own.
@MainActor public struct WorkspacePaneSurface {
    public let view: NSView
    public let appliesTint: Bool
    /// True when the surface took the card's content as its `contentView`,
    /// as system glass requires. A fallback material leaves the content to
    /// the card so the paper tint can sit between them.
    public let installsContent: Bool
    public let isSystemGlass: Bool
    private let setTint: ((NSColor) -> Void)?
    private let setCornerRadius: ((CGFloat) -> Void)?
    private let setDarkGlassStyle: ((Bool) -> Void)?

    public init(
        view: NSView,
        appliesTint: Bool,
        installsContent: Bool,
        isSystemGlass: Bool = false,
        updateTint: (@MainActor (NSColor) -> Void)? = nil,
        updateCornerRadius: (@MainActor (CGFloat) -> Void)? = nil,
        updateDarkGlassStyle: (@MainActor (Bool) -> Void)? = nil
    ) {
        self.view = view
        self.appliesTint = appliesTint
        self.installsContent = installsContent
        self.isSystemGlass = isSystemGlass
        self.setTint = updateTint
        self.setCornerRadius = updateCornerRadius
        self.setDarkGlassStyle = updateDarkGlassStyle
    }

    /// Re-resolves the surface's tint for the appearance and focus state.
    public func updateTint(_ color: NSColor) {
        setTint?(color)
    }

    /// Follows the card's effective corner radius, including the macOS 27
    /// container-concentric radius.
    public func updateCornerRadius(_ radius: CGFloat) {
        setCornerRadius?(radius)
    }

    /// Keeps the system glass clear in both appearances; the paper tint and
    /// the focus veil carry the tone, and clear glass adds no halo over the
    /// gap or the rounded corners.
    public func updateDarkGlassStyle(_ isDark: Bool) {
        setDarkGlassStyle?(isDark)
    }
}

/// The comfortable pane card's one plain edge: `separatorColor` at
/// `Line.paneEdge`, and the wider, stronger separator blend Increase Contrast
/// asks for. Below macOS 26 and in Paper the card draws it on its clipped
/// continuous-corner layer; on macOS 26 and later system glass draws its own
/// edge and the card draws none.
public struct WorkspacePaneEdgeStyle: @unchecked Sendable {
    public var width: CGFloat
    public var color: NSColor
    public var increaseContrastWidth: CGFloat
    public var increaseContrastColor: NSColor

    public init(
        width: CGFloat,
        color: NSColor,
        increaseContrastWidth: CGFloat,
        increaseContrastColor: NSColor
    ) {
        self.width = width
        self.color = color
        self.increaseContrastWidth = increaseContrastWidth
        self.increaseContrastColor = increaseContrastColor
    }

    /// Mirrors `DesignTokens.Line.paneEdge*` for the standalone build.
    public static let fallback: WorkspacePaneEdgeStyle = {
        let strong = NSColor(name: nil) { appearance in
            var result = NSColor.separatorColor
            appearance.performAsCurrentDrawingAppearance {
                result = NSColor.separatorColor.blended(withFraction: 0.25, of: .labelColor)
                    ?? NSColor.separatorColor
            }
            return result
        }
        return WorkspacePaneEdgeStyle(
            width: 0.5,
            color: .separatorColor,
            increaseContrastWidth: 1,
            increaseContrastColor: strong
        )
    }()
}

/// Draws the comfortable card's one plain hairline edge on the card's clipped
/// layer. The token installer and the standalone fallback share this recipe.
@MainActor
public enum WorkspacePaneEdgeRenderer {
    public static func apply(
        to view: NSView,
        style: WorkspacePaneEdgeStyle,
        showsEdge: Bool,
        increaseContrast: Bool
    ) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        guard showsEdge else {
            layer.borderWidth = 0
            layer.borderColor = nil
            return
        }
        let colour = increaseContrast ? style.increaseContrastColor : style.color
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            let resolved = colour.usingColorSpace(.sRGB) ?? colour
            layer.borderColor = resolved.cgColor
        }
        layer.borderWidth = increaseContrast ? style.increaseContrastWidth : style.width
    }
}

/// The pane surface behind the terminal paper. Glass lets the system
/// material show through the paper; Paper paints it opaque. Reduce
/// Transparency always uses Paper.
public enum PaneMaterial: Equatable, Sendable {
    case glass
    case paper
}

/// Spacing and shape for panes drawn as cards. A workspace without a style
/// tiles its content edge to edge, which is what the geometry tests expect.
public struct WorkspacePaneCardStyle: Equatable, Sendable {
    /// Inset from the window edge to the first pane card on the sides and
    /// bottom. It is the same value as `gap`.
    public var outerInset: CGFloat
    /// Top inset from the window edge. It is the same value as `gap`, so the
    /// buttons AppKit places only shape the header row inside the card.
    public var topInset: CGFloat
    /// Space between two pane cards and from the window edge to a card.
    public var gap: CGFloat
    public var cornerRadius: CGFloat
    public var headerHeight: CGFloat
    /// Space between the card edge and the terminal grid at the sides and
    /// bottom, so text never touches the rounded edge.
    public var padding: CGFloat
    /// Space between the header and the grid.
    public var contentTopGap: CGFloat

    public init(
        outerInset: CGFloat,
        topInset: CGFloat,
        gap: CGFloat,
        cornerRadius: CGFloat,
        headerHeight: CGFloat,
        padding: CGFloat,
        contentTopGap: CGFloat
    ) {
        self.outerInset = outerInset
        self.topInset = topInset
        self.gap = gap
        self.cornerRadius = cornerRadius
        self.headerHeight = headerHeight
        self.padding = padding
        self.contentTopGap = contentTopGap
    }

    /// The content rectangle inside a card of `size`, in the card's flipped
    /// coordinates. The split host sizes programs from the same rectangle.
    public func bodyRect(in size: CGSize) -> CGRect {
        let top = headerHeight + contentTopGap
        return CGRect(
            x: padding,
            y: top,
            width: max(0, size.width - padding * 2),
            height: max(0, size.height - top - padding)
        )
    }

    /// The app's token values, installed alongside `WorkspaceChrome`. The
    /// standalone tests read the fallback through the same property.
    @MainActor public static var standard: WorkspacePaneCardStyle {
        let chrome = WorkspaceChrome.current
        return WorkspacePaneCardStyle(
            outerInset: chrome.paneGap,
            topInset: chrome.paneGap,
            gap: chrome.paneGap,
            cornerRadius: chrome.paneRadius,
            headerHeight: chrome.paneHeaderHeight,
            padding: chrome.panePadding,
            contentTopGap: chrome.paneContentGap
        )
    }
}

/// A program's progress report, from the pane's foreground program.
///
/// Only the program can say it is working: the header draws progress for these
/// values and never guesses from output.
public struct WorkspacePaneProgress: Equatable, Sendable {
    public enum State: String, Equatable, Sendable {
        case normal
        case error
        case indeterminate
        case paused
    }

    public var state: State
    /// The completed share, 0–100, when the program supplied one.
    public var percent: Int?

    public init(state: State, percent: Int? = nil) {
        self.state = state
        self.percent = percent.map { min(100, max(0, $0)) }
    }
}

/// What a pane header shows. The host owns the facts; the card only draws them.
public struct WorkspacePaneHeader: Equatable, Sendable {
    /// The program's title or display name. Empty until the pane answers.
    public var title: String
    /// The path as shown beside the title, with the home directory shortened.
    public var subtitle: String?
    /// The untruncated path for the path label's tooltip.
    public var fullPath: String?
    /// The foreground program's executable, when the daemon reports one. Only
    /// a program bundled as an app has an icon to show.
    public var executable: String?
    /// The program's own progress report, when it made one.
    public var progress: WorkspacePaneProgress?
    /// One `pane.info` answer's sequence number, when the host polls the
    /// pane. The header counts answers rather than only fact changes, so a
    /// new mark kind can be confirmed by the next poll. A host that draws a
    /// header without a sequence keeps the immediate behaviour.
    public var answerID: UInt64?
    /// Close is unavailable on the only pane of a window.
    public var closeEnabled: Bool
    /// The display form of a bound shortcut, per command. A command without
    /// an entry shows no chord.
    public var shortcuts: [WorkspacePaneHeaderCommand: String]

    public init(
        title: String,
        subtitle: String? = nil,
        fullPath: String? = nil,
        executable: String? = nil,
        progress: WorkspacePaneProgress? = nil,
        answerID: UInt64? = nil,
        closeEnabled: Bool = true,
        shortcuts: [WorkspacePaneHeaderCommand: String] = [:]
    ) {
        self.title = title
        self.subtitle = subtitle
        self.fullPath = fullPath
        self.executable = executable
        self.progress = progress
        self.answerID = answerID
        self.closeEnabled = closeEnabled
        self.shortcuts = shortcuts
    }
}

public enum WorkspacePaneHeaderCommand: Hashable, Sendable {
    case splitRight
    case splitDown
    case newWindow
    case toggleZoom
    case close
}

/// What a double-click on the title bar does, from System Settings › Desktop &
/// Dock › "Double-click a window's title bar to". The preference is a string
/// in the global domain; a missing value means the system default, Maximize.
public enum TitleBarDoubleClickAction: Equatable, Sendable {
    case zoom
    case minimize
    case none

    public init(preference: String?) {
        switch preference {
        case "Minimize":
            self = .minimize
        case "None":
            self = .none
        default:
            self = .zoom
        }
    }

    @MainActor
    public func perform(on window: NSWindow?) {
        switch self {
        case .zoom:
            window?.zoom(nil)
        case .minimize:
            window?.miniaturize(nil)
        case .none:
            break
        }
    }
}

/// Shared motion settings so every pane transition feels like one system.
@MainActor
enum WorkspaceMotion {
    /// Structural changes such as a card appearing or closing.
    static var duration: TimeInterval { WorkspaceChrome.current.structuralDuration }
    /// Focus moving from one pane to another.
    static var focusDuration: TimeInterval { WorkspaceChrome.current.focusDuration }
    /// The system spring used by a structural change. Zero bounce keeps the
    /// motion quiet; the duration token is its perceptual pace.
    static func springAnimation(bounce: CGFloat = 0) -> CASpringAnimation {
        let spring = CASpringAnimation(perceptualDuration: duration, bounce: bounce)
        spring.duration = spring.settlingDuration
        return spring
    }
    static var timingFunction: CAMediaTimingFunction {
        CAMediaTimingFunction(name: .easeInEaseOut)
    }

    /// Code-level overrides for the accessibility and appearance checks. They
    /// never touch the system setting.
    static var reduceMotionOverride: Bool?
    static var increaseContrastOverride: Bool?
    static var reduceTransparencyOverride: Bool?

    static var reduceMotion: Bool {
        reduceMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static var increaseContrast: Bool {
        increaseContrastOverride ?? NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    static var reduceTransparency: Bool {
        reduceTransparencyOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    static func animate(
        _ duration: TimeInterval = WorkspaceMotion.duration,
        _ changes: () -> Void,
        completion: (@MainActor @Sendable () -> Void)? = nil
    ) {
        let handler: (@Sendable () -> Void)?
        if let completion {
            handler = { @Sendable in
                MainActor.assumeIsolated { completion() }
            }
        } else {
            handler = nil
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = reduceMotion ? 0 : duration
            context.timingFunction = timingFunction
            context.allowsImplicitAnimation = true
            changes()
        }, completionHandler: handler)
    }
}

/// Lets a pane's content follow the workspace focus, so an unfocused pane
/// can stop blinking its cursor.
@MainActor
public protocol WorkspacePaneFocusable: AnyObject {
    func workspacePaneFocusChanged(_ focused: Bool)
    /// The card's paper and the alpha the content paints on top of it. The
    /// card fills the whole card, so the alpha is 0 and the grid shows the
    /// one paper; Reduce Transparency can raise it when the terminal must
    /// paint the paper itself.
    func workspacePanePaperChanged(_ paper: NSColor, bodyAlpha: CGFloat)
}

/// One pane drawn as a continuous-corner card: the terminal paper, a title
/// line and the content. A hairline edge follows the card's continuous corner
/// at rest in comfortable spacing. An unfocused pane carries a translucent
/// veil so the focused pane is unmistakable.
@MainActor
final class WorkspacePaneCardView: NSView {
    let pane: WorkspaceID
    let kind: WorkspacePaneKind
    var style: WorkspacePaneCardStyle {
        didSet {
            let cornerChanged = style.cornerRadius != oldValue.cornerRadius
            if cornerChanged {
                #if compiler(>=6.4)
                if #available(macOS 27.0, *) {
                    invalidateCornerConfiguration()
                }
                #endif
            }
            applyStyle(rebuildSurface: cornerChanged)
        }
    }
    var onCommand: ((WorkspacePaneHeaderCommand) -> Void)?
    var onActivate: (() -> Void)?
    /// The terminal palette's paper, kept for hosts that still report it. The
    /// card draws the installed pane tokens instead, so the header and the
    /// grid stay one surface in light, dark and Increase Contrast.
    var paneBackgroundColor: NSColor = .textBackgroundColor {
        didSet { needsDisplay = true }
    }
    /// `pane.dimInactive`: dim this card when it is not the focused pane.
    var dimsInactivePanes = true {
        didSet { updateFocusVeil(animated: false) }
    }
    /// `pane.dimAmount`: the veil alpha. Nil follows the installed token.
    var dimAmount: CGFloat? {
        didSet {
            guard dimAmount != oldValue else { return }
            updateFocusVeil(animated: false)
        }
    }
    /// The pane surface. Glass lets the system material show through the
    /// paper; Paper paints it opaque. Reduce Transparency and Increase
    /// Contrast force Paper.
    var paneMaterial: PaneMaterial = .glass {
        didSet {
            guard paneMaterial != oldValue else { return }
            configureSurface()
            updateBodyPaper()
            updateEdge()
            needsLayout = true
        }
    }
    /// `pane.headerControls = always`: keep the controls visible on every
    /// pane, not only the focused one and the pointer's pane.
    var headerControlsAlways = false {
        didSet { header.showsControlsAlways = headerControlsAlways }
    }
    /// True while a closing card is playing its fade-out over the workspace.
    /// It must not take clicks anywhere it overlaps its siblings.
    var ignoresHitTesting = false

    /// The pre-v2 name for `paneMaterial == .glass`.
    var translucent: Bool {
        get { paneMaterial == .glass }
        set { paneMaterial = newValue ? .glass : .paper }
    }

    /// The material this card is drawing after the accessibility fallbacks.
    var effectivePaneMaterial: PaneMaterial {
        WorkspaceMotion.reduceTransparency || WorkspaceMotion.increaseContrast
            ? .paper
            : paneMaterial
    }

    /// The paper alpha this card draws: 1 in Paper, the glass tint over the
    /// material in Glass.
    var paperAlpha: CGFloat {
        effectivePaneMaterial == .glass ? WorkspaceChrome.current.paneTintAlpha : 1
    }

    /// The card's paper. Both focus states use the same paper; focus is the
    /// veil over the other panes.
    var paperColor: NSColor {
        isActive ? WorkspaceChrome.current.focusedPaper : WorkspaceChrome.current.panePaper
    }

    private(set) var body: NSView?
    private let header = WorkspacePaneHeaderView()
    private let veil = PaneFocusVeil()
    /// The header and the body share one content view, so the system glass
    /// takes it as its `contentView` and the paper is painted once.
    private let contentHost = NSView()
    /// The paper for Paper and the pre-26 fallback tint.
    private let paperHost = NSView()
    /// The system pane surface while the material is Glass.
    private var surface: WorkspacePaneSurface?
    private var configuredMaterial: PaneMaterial?
    private var isFocused = false
    private var showsFocus = false
    private var tracking: NSTrackingArea?

    private var isActive: Bool { isFocused || !showsFocus }

    init(pane: WorkspaceID, kind: WorkspacePaneKind = .terminal, style: WorkspacePaneCardStyle) {
        self.pane = pane
        self.kind = kind
        self.style = style
        self.titleLeading = style.padding
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerCurve = .continuous
        contentHost.wantsLayer = true
        contentHost.autoresizingMask = [.width, .height]
        paperHost.wantsLayer = true
        paperHost.autoresizingMask = [.width, .height]
        header.kind = kind
        contentHost.addSubview(header)
        addSubview(veil)
        header.onCommand = { [weak self] command in
            self?.onCommand?(command)
        }
        header.onActivate = { [weak self] in
            self?.onActivate?()
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityIdentifier("pane.card")
        header.padding = style.padding
        header.paperColor = paperColor
        configureSurface(force: true)
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        ignoresHitTesting ? nil : super.hitTest(point)
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        updatePaperLayer()
        updateEdge()
    }

    /// Build the material, then paint the paper once. The system glass applies
    /// the tint itself; the pre-26 material leaves it to the card.
    private func configureSurface(force: Bool = false) {
        let material = effectivePaneMaterial
        guard force || material != configuredMaterial else {
            applyCornerRadius()
            updatePaperLayer()
            return
        }
        configuredMaterial = material
        if contentHost.superview !== self {
            contentHost.removeFromSuperview()
        }
        surface?.view.removeFromSuperview()
        surface = nil
        for child in [paperHost, contentHost, veil] where child.superview === self {
            child.removeFromSuperview()
        }

        switch material {
        case .paper:
            contentHost.translatesAutoresizingMaskIntoConstraints = true
            addSubview(paperHost)
            addSubview(contentHost)
            addSubview(veil)
        case .glass:
            let built = WorkspaceChrome.current.makePaneSurface(
                contentHost,
                style.cornerRadius,
                resolvedGlassTint()
            )
            surface = built
            built.updateDarkGlassStyle(isDarkAppearance())
            if built.installsContent {
                addSubview(built.view)
            } else {
                // The fallback material cannot take the content through a
                // `contentView`, so the paper tint and the content sit above
                // it as siblings and the material stays behind both.
                contentHost.translatesAutoresizingMaskIntoConstraints = true
                addSubview(built.view)
                addSubview(paperHost)
                addSubview(contentHost)
            }
            addSubview(veil)
        }
        layoutChildren()
        applyCornerRadius()
        needsLayout = true
        updatePaperLayer()
    }

    /// The tint has to be resolved for the appearance and focus state before
    /// it reaches a layer or the glass; the card re-resolves it when either
    /// changes.
    private func isDarkAppearance() -> Bool {
        var dark = false
        effectiveAppearance.performAsCurrentDrawingAppearance {
            dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        return dark
    }

    private func resolvedGlassTint() -> NSColor {
        let chrome = WorkspaceChrome.current
        // Both styles darken as the tint alpha rises, so the focused card's
        // step is added in dark and light.
        let step = isActive ? chrome.paneGlassFocusTintStep : 0
        let alpha = min(1, max(0, chrome.paneGlassTintAlpha + step))
        var tint = paperColor.withAlphaComponent(alpha)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            tint = paperColor.withAlphaComponent(alpha).usingColorSpace(.sRGB) ?? tint
        }
        return tint
    }

    /// One paper for the header, the padding and the grid. In Paper it is
    /// opaque; in Glass the system material owns it and the content stays
    /// clear. The terminal stays transparent in Glass so nothing is painted
    /// twice.
    private func updatePaperLayer() {
        // The controls blend their fill from the card's live paper, so a tone
        // or focus change reaches them without a second colour source.
        if header.paperColor != paperColor {
            header.paperColor = paperColor
        }
        let material = effectivePaneMaterial
        if material == .glass, surface?.appliesTint == true {
            surface?.updateTint(resolvedGlassTint())
        }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.clear.cgColor
            if material == .paper {
                paperHost.layer?.backgroundColor = paperColor.cgColor
                contentHost.layer?.backgroundColor = NSColor.clear.cgColor
            } else if surface?.appliesTint == true {
                paperHost.layer?.backgroundColor = NSColor.clear.cgColor
                contentHost.layer?.backgroundColor = NSColor.clear.cgColor
            } else {
                paperHost.layer?.backgroundColor =
                    paperColor.withAlphaComponent(paperAlpha).cgColor
                contentHost.layer?.backgroundColor = NSColor.clear.cgColor
            }
        }
    }

    func setBody(_ view: NSView) {
        guard body !== view else { return }
        if let body, body.superview === contentHost {
            body.removeFromSuperview()
        }
        body = view
        contentHost.addSubview(view, positioned: .below, relativeTo: header)
        (view as? WorkspacePaneFocusable)?.workspacePaneFocusChanged(isActive)
        updateBodyPaper()
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    /// The card paints the paper for the whole card. In Paper the terminal
    /// paints it too, so its Metal layer can stay opaque; in Glass the
    /// terminal is clear and the material shows through the tint.
    private func updateBodyPaper() {
        guard let body else { return }
        let bodyAlpha = effectivePaneMaterial == .paper ? paperAlpha : 0
        if let focusable = body as? WorkspacePaneFocusable {
            focusable.workspacePanePaperChanged(paperColor, bodyAlpha: bodyAlpha)
        } else if let placeholder = body as? WorkspacePanePlaceholderView {
            placeholder.setPaper(paperColor, alpha: bodyAlpha)
        }
    }

    func removeBody(_ view: NSView) {
        guard body === view else { return }
        if view.superview === contentHost {
            view.removeFromSuperview()
        }
        body = nil
    }

    /// Space, in points from the card's leading edge, where the header's text
    /// starts. The first card reserves the standard window buttons; every
    /// other card starts at the padding.
    var titleLeading: CGFloat = 0 {
        didSet {
            guard titleLeading != oldValue else { return }
            needsLayout = true
        }
    }

    /// Only the top row's headers act as the title bar: they drag the window
    /// and follow the double-click preference.
    var isTitleBarRow = false {
        didSet { header.isTitleBarRow = isTitleBarRow }
    }

    /// The content area in the card's own coordinates.
    var bodyRect: NSRect {
        style.bodyRect(in: bounds.size)
    }

    override func layout() {
        super.layout()
        layoutChildren()
        applyCornerRadius()
        updatePaperLayer()
        updateEdge()
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        // Keep children in step inside an animation group, where `layout`
        // runs only after the frame has already landed.
        layoutChildren()
        updateEdge()
    }

    private func layoutChildren() {
        surface?.view.frame = bounds
        paperHost.frame = bounds
        contentHost.frame = bounds
        let headerSize = NSSize(
            width: max(0, contentHost.bounds.width),
            height: min(style.headerHeight, contentHost.bounds.height)
        )
        place(NSRect(origin: .zero, size: headerSize), in: contentHost, view: header)
        header.padding = style.padding
        header.titleLeading = titleLeading
        if let body {
            place(bodyRect, in: contentHost, view: body)
        }
        veil.frame = bounds
    }

    /// The card is flipped; the content host and the system glass content
    /// view are not. Place a top-left rectangle in the host's coordinates.
    private func place(_ rect: NSRect, in host: NSView, view: NSView) {
        guard !host.isFlipped else {
            view.frame = rect
            return
        }
        view.frame = NSRect(
            x: rect.minX,
            y: host.bounds.height - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// The header's height, for render checks.
    var headerFrameHeight: CGFloat { header.frame.height }
    /// The header's title frame in the card's coordinates, for checks.
    var headerTitleFrame: NSRect { convert(header.titleFrame, from: header) }
    /// The header's kind mark in the card's coordinates, for checks.
    var headerMarkFrame: NSRect { convert(header.markFrame, from: header) }
    /// The header's frame in the card's coordinates, for checks.
    var headerFrame: NSRect { header.frame }
    /// The pane's content inset, so a check can confirm the grid clears the
    /// header.
    var contentTop: CGFloat { style.headerHeight + style.contentTopGap }
    /// The focus veil's current alpha, for checks.
    var veilAlphaValue: CGFloat { veil.alphaValue }
    /// The tint layer's alpha, for checks. The system glass applies its own.
    var paperLayerAlpha: CGFloat {
        switch effectivePaneMaterial {
        case .paper:
            return paperHost.layer?.backgroundColor?.alpha ?? 1
        case .glass:
            if surface?.appliesTint == true { return WorkspaceChrome.current.paneTintAlpha }
            return paperHost.layer?.backgroundColor?.alpha
                ?? WorkspaceChrome.current.paneTintAlpha
        }
    }
    /// True when the card's paper covers the whole card, for checks.
    var paperCoversCard: Bool {
        switch effectivePaneMaterial {
        case .paper:
            return paperHost.frame == bounds
        case .glass:
            return surface?.appliesTint == true
                ? contentHost.frame == bounds
                : paperHost.frame == bounds
        }
    }
    /// The surface the card installed for Glass, for the tone checks.
    var paneSurfaceViewForChecks: NSView? { surface?.view }
    /// True when the card's glass is AppKit's own and draws its edge.
    var usesSystemGlassForChecks: Bool { surface?.isSystemGlass == true }
    /// The veil's own hit test, for checks that the mouse passes through.
    func veilHitTest(_ point: NSPoint) -> NSView? { veil.hitTest(point) }
    /// True for the focused pane and a lone pane, for checks.
    var isPaneActiveForChecks: Bool { isActive }

    func apply(header model: WorkspacePaneHeader, zoomed: Bool) {
        header.apply(model, zoomed: zoomed)
        setAccessibilityLabel(model.subtitle.map { "\(model.title), \($0)" } ?? model.title)
    }

    /// `showsFocus` is false for a lone pane, which is always the active one.
    func setFocus(_ focused: Bool, showsFocus: Bool, animated: Bool) {
        let changed = focused != isFocused || showsFocus != self.showsFocus
        isFocused = focused
        self.showsFocus = showsFocus
        if changed {
            header.setActive(isActive, animated: animated)
            (body as? WorkspacePaneFocusable)?.workspacePaneFocusChanged(isActive)
            updatePaperLayer()
            updateBodyPaper()
        }
        updateFocusVeil(animated: animated && changed)
    }

    /// Dims an unfocused pane only while two or more panes are visible. The
    /// caller passes `showsFocus` false for a single or zoomed pane.
    private func updateFocusVeil(animated: Bool) {
        let dimmed = dimsInactivePanes && showsFocus && !isFocused
        let alpha = dimmed ? (dimAmount ?? WorkspaceChrome.current.focusDim) : 0
        guard alpha != veil.alphaValue else { return }
        if animated, window?.isVisible == true, !WorkspaceMotion.reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = WorkspaceMotion.focusDuration
                context.timingFunction = WorkspaceMotion.timingFunction
                veil.animator().alphaValue = alpha
            }
        } else {
            veil.alphaValue = alpha
        }
    }

    // Controls appear while the pointer is anywhere over the pane.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { header.setHovering(true) }
    override func mouseExited(with event: NSEvent) { header.setHovering(false) }

    var areControlsVisible: Bool { header.controlsVisible }
    /// The header's controls, for checks.
    var headerControlButtons: [NSButton] { header.controlButtons }
    /// The controls' frames in the card's coordinates, for checks.
    var headerControlFrames: [NSRect] {
        header.controlFrames.map { convert($0, from: header) }
    }
    /// The controls' configured symbol sizes, for checks.
    var headerControlSymbolSizes: [CGFloat] { header.controlSymbolPointSizes }
    /// How many times a poll has replaced the determinate ring, for checks.
    var progressRootViewAssignmentsForChecks: Int {
        header.progressRootViewAssignmentsForChecks
    }
    /// How often a poll applied a new value to the one ring, for checks.
    var progressRingUpdatesForChecks: Int {
        header.progressRingUpdatesForChecks
    }
    /// The value the determinate ring is showing, for checks.
    var progressRingPercentForChecks: Int? {
        header.progressRingPercentForChecks
    }
    /// The indeterminate spinner's start and stop counts, for checks.
    var progressSpinnerStartsForChecks: Int {
        header.progressSpinnerStartsForChecks
    }
    var progressSpinnerStopsForChecks: Int {
        header.progressSpinnerStopsForChecks
    }
    /// True while the program's indeterminate spinner runs, for checks.
    var progressSpinnerIsRunningForChecks: Bool {
        header.activityRunningForChecks
    }
    /// The kind the header's one leading slot draws, for checks.
    var programMarkKindForChecks: String? {
        header.programMarkKindForChecks
    }
    /// How often the drawn mark changed kind, for checks and live evidence.
    var programMarkTransitionsForChecks: Int {
        header.programMarkTransitionsForChecks
    }
    /// The last kinds the mark drew, oldest first, for checks.
    var recentProgramMarkKindsForChecks: [String] {
        header.recentProgramMarkKindsForChecks
    }
    /// How often the poll rebuilt the program slot, for checks.
    var programMarkAssignmentsForChecks: Int {
        header.programMarkAssignmentsForChecks
    }
    /// The header's right-click menu, for checks.
    var headerContextMenu: NSMenu { header.contextMenuForTesting }
    /// The path label's tooltip, for checks.
    var headerPathToolTip: String? { header.pathToolTip }
    /// The path label's frame in the card's coordinates, for checks.
    var headerPathFrame: NSRect { convert(header.pathFrame, from: header) }
    /// The rounded hover fill under one control, for checks.
    func headerControlLayerFill(_ index: Int) -> NSColor? {
        header.controlLayerFill(at: index)
    }
    /// Code-level hover for the offscreen evidence renders.
    func setHeaderHoveredForCheck(_ hovered: Bool) {
        header.setHoverPreviewForCheck(hovered)
    }
    /// Code-level press for the offscreen evidence renders.
    func setHeaderPressedForCheck(_ pressed: Bool) {
        header.setPressedPreviewForCheck(pressed)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NSWorkspace.shared.notificationCenter
        center.removeObserver(
            self,
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil
        )
        guard window != nil else { return }
        center.addObserver(
            self,
            selector: #selector(accessibilityDisplayOptionsChanged(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil
        )
    }

    @objc private func accessibilityDisplayOptionsChanged(_ note: Notification) {
        applyStyle()
        updateFocusVeil(animated: false)
    }

    /// Re-reads the accessibility display options. The render checks call this
    /// with their override instead of changing the system setting.
    func refreshForAccessibilityDisplay() {
        accessibilityDisplayOptionsChanged(Notification(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        // The resolved glass tint and the fallback paper tint follow the
        // appearance, so build the surface again with the new values.
        configureSurface(force: true)
        applyStyle()
    }

    #if compiler(>=6.4)
    /// Ask AppKit for a radius concentric with the container, never below the
    /// pane token. Compact panes are square so the window clips their outer
    /// corners with its own corner and the divider runs edge to edge.
    @available(macOS 27.0, *)
    override var cornerConfiguration: NSViewCornerConfiguration? {
        guard style.cornerRadius > 0 else {
            return .uniformCorners(radius: .fixed(0))
        }
        return .uniformCorners(radius: .containerConcentric(style.cornerRadius))
    }

    @available(macOS 27.0, *)
    override func viewDidChangeEffectiveCornerRadii() {
        super.viewDidChangeEffectiveCornerRadii()
        applyCornerRadius()
        updateEdge()
    }
    #endif

    private func applyCornerRadius() {
        var radius = max(0, style.cornerRadius)
        #if compiler(>=6.4)
        if radius > 0, #available(macOS 27.0, *), let radii = effectiveCornerRadii {
            // Uniform corners resolve to one radius; take the largest so no
            // corner is clipped short.
            radius = max(
                max(radii.topLeft, radii.topRight),
                max(radii.bottomLeft, radii.bottomRight)
            )
        }
        #endif
        // System glass draws its own rounded surface and an edge light just
        // outside its frame; clipping the card layer would cut that edge off.
        let clips = radius > 0 && surface?.isSystemGlass != true
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = clips || radius == 0
        // The veil sits above the glass, so it follows the same rounded shape
        // when the card layer does not clip.
        veil.layer?.cornerRadius = radius
        veil.layer?.cornerCurve = .continuous
        veil.layer?.masksToBounds = radius > 0
        surface?.updateCornerRadius(radius)
    }

    private func applyStyle(rebuildSurface: Bool = false) {
        header.padding = style.padding
        configureSurface(force: rebuildSurface)
        applyCornerRadius()
        updateEdge()
        updatePaperLayer()
        updateBodyPaper()
        needsDisplay = true
        needsLayout = true
    }

    /// A comfortable card below macOS 26 or in Paper draws one plain
    /// `separatorColor` hairline, wider with Increase Contrast. System glass
    /// draws its own edge on macOS 26 and later, and compact cards are square
    /// and share the split view's one divider, so neither draws a layer edge.
    private func updateEdge() {
        WorkspaceChrome.current.applyEdge(
            self,
            style.cornerRadius > 0 && surface?.isSystemGlass != true,
            WorkspaceMotion.increaseContrast
        )
    }
}

/// The dimming layer over an unfocused pane. It covers the content and the
/// header, but it never takes the mouse: the terminal below keeps its clicks,
/// drags and the I-beam pointer.
@MainActor
final class PaneFocusVeil: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        alphaValue = 0
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer else { return }
        let veil = WorkspaceChrome.current.focusVeil
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer.backgroundColor = veil.cgColor
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}


/// A pane header control acts on the first click in an inactive window, as a
/// title-bar control does, instead of only activating the window. Its circular
/// layer fill and glyph step up from the quiet rest state while the pointer is
/// inside, and step further while it is pressed. The pointer is re-read after
/// layout and actions, because AppKit can move or unhide the button without a
/// matching `mouseExited`.
@MainActor
private final class HeaderButton: NSButton {
    private var hoverTracking: NSTrackingArea?
    private var windowObservers: [NSObjectProtocol] = []
    private var hoverPreview: Bool?
    private var isHovering = false
    private var isPressed = false
    /// The paper behind the control, updated by the card at draw time.
    var paperColor: NSColor = .textBackgroundColor
    /// The configured symbol size, for the header checks.
    var symbolPointSize: CGFloat = 0

    /// A header control's clickable box is exactly the token square. The
    /// default alignment insets would stretch it past the row.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking { removeTrackingArea(hoverTracking) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        hoverTracking = area
        refreshHoverFromPointer()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for observer in windowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowObservers.removeAll(keepingCapacity: true)
        guard let window else {
            refreshHoverFromPointer()
            return
        }
        let center = NotificationCenter.default
        windowObservers.append(center.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.hoverPreview = nil
                self?.setHovering(false)
                self?.setPressed(false)
            }
        })
        windowObservers.append(center.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshHoverFromPointer() }
        })
        refreshHoverFromPointer()
    }

    override func viewDidHide() {
        super.viewDidHide()
        hoverPreview = nil
        setHovering(false)
        setPressed(false)
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        refreshHoverFromPointer()
    }

    override func layout() {
        super.layout()
        refreshHoverFromPointer()
        updateFill()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        refreshHoverFromPointer()
    }

    override func mouseEntered(with event: NSEvent) {
        setHovering(true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovering(false)
    }

    override func mouseDown(with event: NSEvent) {
        setPressed(true)
        super.mouseDown(with: event)
        setPressed(false)
        refreshHoverFromPointer()
    }

    override func sendAction(_ action: Selector?, to target: Any?) -> Bool {
        hoverPreview = nil
        let handled = super.sendAction(action, to: target)
        // A click can split the pane and move this button; the pointer's real
        // place decides the fill, not the stale tracking state.
        refreshHoverFromPointer()
        return handled
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill()
    }

    /// Re-read the pointer from the window, not from enter/exit events. A
    /// relayout, a key-window change or a split can otherwise leave a hover
    /// fill on with the pointer somewhere else.
    func refreshHoverFromPointer() {
        if let hoverPreview {
            setHovering(hoverPreview)
            return
        }
        guard isEnabled, let window, window.isKeyWindow, !isHiddenOrHasHiddenAncestor else {
            setHovering(false)
            return
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        setHovering(bounds.contains(point))
    }

    /// A code-level pointer state for the offscreen evidence renders. It wins
    /// over the real pointer until the render clears it.
    func setHoverPreview(_ hovered: Bool) {
        hoverPreview = hovered
        setHovering(hovered)
    }

    /// The only path that changes a header control's availability, so the
    /// fill and the pointer state always match `isEnabled`.
    func setHeaderEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        if !enabled {
            isPressed = false
            isHovering = false
        }
        updateFill()
        refreshHoverFromPointer()
    }

    func setHovering(_ hovering: Bool) {
        guard isEnabled else {
            if isHovering {
                isHovering = false
                updateFill()
            }
            return
        }
        guard isHovering != hovering else { return }
        isHovering = hovering
        updateFill()
    }

    func setPressed(_ pressed: Bool) {
        let pressed = pressed && isEnabled
        guard isPressed != pressed else { return }
        isPressed = pressed
        updateFill()
    }

    /// At rest the control is a dim glyph with no fill. Hover and press lift
    /// the glyph and add a circular blend of the card's own paper toward the
    /// label, so light goes slightly darker and dark slightly lighter.
    func updateFill() {
        let chrome = WorkspaceChrome.current
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = (bounds.height > 0 ? bounds.height : chrome.controlSize) / 2
        guard isEnabled else {
            contentTintColor = .quaternaryLabelColor
            applyFill(.clear)
            return
        }
        contentTintColor = isHovering || isPressed ? .labelColor : .secondaryLabelColor
        let fraction: CGFloat
        if isPressed {
            fraction = WorkspaceMotion.increaseContrast
                ? chrome.headerControlPressedIncreaseContrast
                : chrome.headerControlPressed
        } else if isHovering {
            fraction = WorkspaceMotion.increaseContrast
                ? chrome.headerControlHoverIncreaseContrast
                : chrome.headerControlHover
        } else {
            applyFill(.clear)
            return
        }
        var fill = paperColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let paper = paperColor.usingColorSpace(.sRGB) ?? paperColor
            let label = NSColor.labelColor.usingColorSpace(.sRGB) ?? .labelColor
            fill = paper.blended(withFraction: fraction, of: label) ?? paper
        }
        applyFill(fill)
    }

    private func applyFill(_ fill: NSColor) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = fill.cgColor
        }
    }
}

/// Resolves and caches a foreground program's bundle icon. The lookup runs
/// off the main thread once per bundle; the header redraws when it lands.
@MainActor
enum ProgramIconCache {
    static let limit = 32
    private struct Box: @unchecked Sendable {
        let image: NSImage?
    }
    private static var cache: [String: Box] = [:]
    private static var loading: Set<String> = []

    /// The bundle path for an executable inside an application bundle, or nil
    /// for every other program. Only an app's own icon is shown; a bare
    /// executable gets no invented glyph.
    static func bundlePath(forExecutable path: String?) -> String? {
        guard let path, path.hasPrefix("/"),
              let marker = path.range(of: ".app/Contents/")
        else { return nil }
        return String(path[..<marker.lowerBound]) + ".app"
    }

    static func icon(
        forExecutable path: String?,
        loaded: @escaping @MainActor () -> Void
    ) -> NSImage? {
        guard let bundlePath = bundlePath(forExecutable: path) else { return nil }
        if let cached = cache[bundlePath] {
            return cached.image
        }
        guard loading.insert(bundlePath).inserted else { return nil }
        Task.detached(priority: .utility) {
            let box = Box(image: NSWorkspace.shared.icon(forFile: bundlePath))
            await MainActor.run {
                if cache.count >= limit { cache.removeAll(keepingCapacity: true) }
                cache[bundlePath] = box
                loading.remove(bundlePath)
                loaded()
            }
        }
        return nil
    }

    static func iconIfCached(forExecutable path: String?) -> NSImage? {
        guard let bundlePath = bundlePath(forExecutable: path) else { return nil }
        return cache[bundlePath]?.image
    }
}

/// What a program's progress report becomes in the header. A percent turns
/// into the small circular indicator; only the `indeterminate` state is a
/// spinner. A report without either value is not a loading mark.
private struct ProgressPresentation: Equatable {
    var indeterminate = false
    var percent: Int?
    var paused = false
    var error = false

    init(_ progress: WorkspacePaneProgress) {
        error = progress.state == .error
        paused = progress.state == .paused
        switch progress.state {
        case .indeterminate:
            indeterminate = true
        case .normal, .error, .paused:
            percent = progress.percent
        }
    }

    /// True when the header has a value to draw.
    var showsMark: Bool { indeterminate || percent != nil }
}

/// The control the header's one leading slot draws. The progress value is
/// kept apart from the control, so a new percent updates the visible
/// indicator instead of rebuilding it. The icon kind is the program's
/// executable, whether or not its bundle image has loaded yet: the image
/// arrives in place, so a cache load is never a reason to change kind.
private enum ProgramMark: Equatable {
    case none
    case spinner
    case ring
    case browser
    case icon(String)

    var checkName: String {
        switch self {
        case .none: return "none"
        case .spinner: return "spinner"
        case .ring: return "ring"
        case .browser: return "browser"
        case .icon: return "icon"
        }
    }
}

/// The determinate ring's live value. The hosting view is built once with
/// the header, so SwiftUI reads a new percentage in place instead of
/// replacing the view and restarting its animation.
private final class ProgressRingModel: ObservableObject {
    @Published var percent = 0
    @Published var paused = false
}

private struct ProgressRingView: View {
    @ObservedObject var model: ProgressRingModel

    var body: some View {
        ProgressView(value: Double(model.percent), total: 100)
            .progressViewStyle(.circular)
            .controlSize(.small)
            .tint(Color(nsColor: model.paused ? .secondaryLabelColor : .controlAccentColor))
    }
}

/// The title line: the program's progress or icon, its title, the folder,
/// then the control cluster. The leading slot and the title share a horizontal
/// stack; the cluster sits at the trailing edge. Auto Layout decides how much
/// text fits, so the controls never overlap it, and the header view itself
/// stays frame-placed by the card.
///
/// Controls show on the active pane and while the pointer is over the pane.
@MainActor
private final class WorkspacePaneHeaderView: NSView {
    var onCommand: ((WorkspacePaneHeaderCommand) -> Void)?
    var onActivate: (() -> Void)?
    var padding: CGFloat = 12 {
        didSet {
            guard padding != oldValue else { return }
            updateControlAnchors(force: true)
            needsUpdateConstraints = true
        }
    }
    /// Space from the header's leading edge to the kind mark. The first card
    /// sets it past AppKit's window buttons; every other card uses `padding`.
    var titleLeading: CGFloat = 12 {
        didSet {
            guard titleLeading != oldValue else { return }
            updateControlAnchors(force: true)
            needsUpdateConstraints = true
        }
    }
    /// Only the top row's headers act as the title bar.
    var isTitleBarRow = false
    /// The pane kind decides the mark: the prompt glyph for a terminal, a
    /// globe for a browser.
    var kind: WorkspacePaneKind = .terminal {
        didSet {
            guard kind != oldValue else { return }
            updateMark()
        }
    }

    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let textStack = NSStackView()
    private let markHost = NSView()
    private let browserMarkImage = NSImageView()
    private let programIcon = NSImageView()
    private let activity = NSProgressIndicator()
    private let ringModel = ProgressRingModel()
    private lazy var progressHost = NSHostingView(
        rootView: AnyView(ProgressRingView(model: ringModel))
    )
    private let controlStack: NSStackView
    private let buttons: [NSButton]
    private var zoomButton: NSButton { buttons[2] }
    private var closeButton: NSButton { buttons[3] }
    private var isHovering = false
    private var isActive = true
    private var zoomed = false
    private var executablePath: String?
    private var progress: WorkspacePaneProgress?
    /// The `pane.info` answer the drawn mark was built from. A transient
    /// answer must not move the spinner, the ring value or the icon.
    private var appliedProgress: WorkspacePaneProgress?
    /// The `pane.info` answer sequence last seen, so a repeated identical
    /// answer still counts toward the two-answer rule.
    private var lastAnswerID: UInt64?
    /// True once an indeterminate answer was seen in the current run of
    /// program progress. The spinner is stopped only when that run ends, so
    /// an alternating state never restarts it.
    private var spinnerRunActive = false
    private var activityRunning = false
    /// The value the determinate ring is showing. A poll that carries the
    /// same value must not touch it.
    private var ringPresentation: ProgressPresentation?
    /// The control the leading slot currently draws, the candidate that is
    /// waiting for one more answer, and how many answers it has. A new kind
    /// is applied only after two consecutive answers agree, so one odd poll
    /// cannot flip the slot.
    private var appliedMark: ProgramMark?
    private var pendingMark: ProgramMark?
    private var pendingMarkAnswers = 0
    /// How often a poll replaced the determinate ring's SwiftUI host, for the
    /// progress checks. The host is built once, so in-place updates leave it
    /// at zero.
    private(set) var progressRootViewAssignmentsForChecks = 0
    /// How often a poll applied a new value to the one ring, for checks.
    private(set) var progressRingUpdatesForChecks = 0
    /// The indeterminate spinner's start and stop counts, for checks.
    private(set) var progressSpinnerStartsForChecks = 0
    private(set) var progressSpinnerStopsForChecks = 0
    /// How often the drawn mark changed kind, and the last kinds in order,
    /// for the checks and the live evidence.
    private(set) var programMarkTransitionsForChecks = 0
    private(set) var recentProgramMarkKindsForChecks: [String] = []
    static let markKindRingLimit = 32
    /// How often the header rebuilt the leading slot, for the program checks.
    private(set) var programMarkAssignmentsForChecks = 0
    /// The spinner's real animation state, for checks.
    var activityRunningForChecks: Bool { activityRunning }
    /// The kind the leading slot draws, for checks.
    var programMarkKindForChecks: String? { appliedMark?.checkName }
    /// The value the determinate ring is showing, for checks.
    var progressRingPercentForChecks: Int? {
        ringPresentation == nil ? nil : ringModel.percent
    }
    /// The card's live paper, so a control's fill follows a tone change.
    var paperColor: NSColor = .textBackgroundColor {
        didSet {
            for button in buttons {
                guard let button = button as? HeaderButton else { continue }
                button.paperColor = paperColor
                button.updateFill()
            }
        }
    }
    private let clusterWidth: CGFloat
    private var markSlotWidth: CGFloat = 0
    private var usesTrailingAnchor = true
    private var reservesMark = true
    private var markLeading: NSLayoutConstraint?
    private var markWidth: NSLayoutConstraint?
    private var textLeading: NSLayoutConstraint?
    private var textAfterMark: NSLayoutConstraint?
    private var controlsLeading: NSLayoutConstraint?
    private var controlsTrailing: NSLayoutConstraint?

    private lazy var contextMenu: NSMenu = makeContextMenu()
    private var zoomMenuItem: NSMenuItem? { contextMenu.item(at: 0) }

    init() {
        let chrome = WorkspaceChrome.current
        let splitRight = Self.makeButton(
            symbol: "rectangle.split.2x1",
            label: "Split Right",
            identifier: "pane.header.splitRight"
        )
        let splitDown = Self.makeButton(
            symbol: "rectangle.split.1x2",
            label: "Split Down",
            identifier: "pane.header.splitDown"
        )
        let zoom = Self.makeButton(
            symbol: "arrow.up.left.and.arrow.down.right",
            label: "Zoom Pane",
            identifier: "pane.header.zoom"
        )
        let close = Self.makeButton(
            symbol: "xmark",
            label: "Close",
            identifier: "pane.header.close"
        )
        let allButtons = [splitRight, splitDown, zoom, close]
        buttons = allButtons
        clusterWidth = CGFloat(allButtons.count) * chrome.controlSize
            + CGFloat(allButtons.count - 1) * chrome.headerControls

        controlStack = NSStackView(views: allButtons)
        controlStack.orientation = .horizontal
        controlStack.alignment = .centerY
        controlStack.spacing = chrome.headerControls
        controlStack.detachesHiddenViews = true
        controlStack.translatesAutoresizingMaskIntoConstraints = false
        controlStack.setContentHuggingPriority(.required, for: .horizontal)
        controlStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        controlStack.setAccessibilityElement(false)

        super.init(frame: .zero)

        // A title row is one group for the live-window checks and VoiceOver.
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityIdentifier("pane.header")

        titleLabel.font = chrome.headerFont
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setAccessibilityIdentifier("pane.header.title")
        titleLabel.setContentCompressionResistancePriority(
            NSLayoutConstraint.Priority(rawValue: 251),
            for: .horizontal
        )
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        subtitleLabel.font = chrome.subtitleFont
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingMiddle
        subtitleLabel.maximumNumberOfLines = 1
        subtitleLabel.setAccessibilityIdentifier("pane.header.path")
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subtitleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        textStack.orientation = .horizontal
        textStack.alignment = .centerY
        textStack.spacing = chrome.titleToPath
        textStack.detachesHiddenViews = true
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)

        // One leading slot: the program's progress, then its bundle icon,
        // then the browser's globe, otherwise nothing. The title starts at
        // the slot when it exists and at the padding when it does not.
        browserMarkImage.contentTintColor = .secondaryLabelColor
        browserMarkImage.imageScaling = .scaleProportionallyDown
        browserMarkImage.setAccessibilityElement(false)
        browserMarkImage.setAccessibilityIdentifier("pane.header.markImage")
        programIcon.imageScaling = .scaleProportionallyUpOrDown
        programIcon.setAccessibilityElement(false)
        programIcon.setAccessibilityIdentifier("pane.header.programIcon")

        markHost.translatesAutoresizingMaskIntoConstraints = false
        markHost.setAccessibilityElement(false)
        markHost.addSubview(browserMarkImage)
        markHost.addSubview(programIcon)
        for icon in [browserMarkImage, programIcon] {
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.leadingAnchor.constraint(equalTo: markHost.leadingAnchor),
                icon.centerYAnchor.constraint(equalTo: markHost.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: chrome.programIconSize),
                icon.heightAnchor.constraint(equalToConstant: chrome.programIconSize),
            ])
        }

        // A native spinner for program-reported indeterminate progress.
        activity.style = .spinning
        activity.controlSize = .small
        activity.isDisplayedWhenStopped = false
        activity.translatesAutoresizingMaskIntoConstraints = false
        activity.setAccessibilityIdentifier("pane.header.activity")
        activity.setAccessibilityElement(false)
        markHost.addSubview(activity)
        NSLayoutConstraint.activate([
            activity.leadingAnchor.constraint(equalTo: markHost.leadingAnchor),
            activity.centerYAnchor.constraint(equalTo: markHost.centerYAnchor),
            activity.widthAnchor.constraint(equalToConstant: chrome.programIconSize),
            activity.heightAnchor.constraint(equalToConstant: chrome.programIconSize),
        ])

        // A small circular determinate indicator, from the system control.
        // One hosting view serves the header's lifetime; each poll updates
        // its model, so the ring is never rebuilt.
        progressHost.translatesAutoresizingMaskIntoConstraints = false
        progressHost.setAccessibilityElement(false)
        progressHost.setAccessibilityHidden(true)
        progressHost.setAccessibilityIdentifier("pane.header.progress")
        markHost.addSubview(progressHost)
        NSLayoutConstraint.activate([
            progressHost.leadingAnchor.constraint(equalTo: markHost.leadingAnchor),
            progressHost.centerYAnchor.constraint(equalTo: markHost.centerYAnchor),
            progressHost.widthAnchor.constraint(equalToConstant: chrome.programIconSize),
            progressHost.heightAnchor.constraint(equalToConstant: chrome.programIconSize),
        ])

        addSubview(markHost)
        addSubview(textStack)
        addSubview(controlStack)

        for (button, action) in [
            (splitRight, #selector(splitRightPressed(_:))),
            (splitDown, #selector(splitDownPressed(_:))),
            (zoom, #selector(zoomPressed(_:))),
            (close, #selector(closePressed(_:))),
        ] {
            button.target = self
            button.action = action
        }

        markLeading = markHost.leadingAnchor.constraint(
            equalTo: leadingAnchor,
            constant: titleLeading
        )
        markWidth = markHost.widthAnchor.constraint(equalToConstant: markSlotWidth)
        textLeading = textStack.leadingAnchor.constraint(
            equalTo: leadingAnchor,
            constant: titleLeading
        )
        textAfterMark = textStack.leadingAnchor.constraint(
            equalTo: markHost.trailingAnchor,
            constant: chrome.titleMark
        )
        controlsLeading = controlStack.leadingAnchor.constraint(
            equalTo: leadingAnchor,
            constant: padding
        )
        controlsTrailing = controlStack.trailingAnchor.constraint(
            equalTo: trailingAnchor,
            constant: -padding
        )
        markLeading?.isActive = true
        markWidth?.isActive = true
        controlsTrailing?.isActive = true

        // The text yields to the cluster, so the two never overlap. The
        // cluster keeps its button count, control size and spacing exactly.
        let textTrailing = textStack.trailingAnchor.constraint(
            lessThanOrEqualTo: controlStack.leadingAnchor,
            constant: -chrome.textGap
        )
        textTrailing.priority = NSLayoutConstraint.Priority(rawValue: 999)
        textTrailing.isActive = true

        controlStack.widthAnchor.constraint(equalToConstant: clusterWidth).isActive = true
        controlStack.heightAnchor.constraint(equalToConstant: chrome.controlSize).isActive = true

        NSLayoutConstraint.activate([
            markHost.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            controlStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        updateMark()
        updateControlAnchors(force: true)
        updateControls(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private static func makeButton(symbol: String, label: String, identifier: String) -> HeaderButton {
        let chrome = WorkspaceChrome.current
        let fallback = NSImage(size: NSSize(width: chrome.controlSize, height: chrome.controlSize))
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? fallback
        let button = HeaderButton(image: image, target: nil, action: nil)
        button.isBordered = false
        button.symbolConfiguration = .init(
            pointSize: chrome.symbolPointSize,
            weight: .regular
        )
        button.symbolPointSize = chrome.symbolPointSize
        button.imagePosition = .imageOnly
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.setAccessibilityIdentifier(identifier)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: chrome.controlSize).isActive = true
        button.heightAnchor.constraint(equalToConstant: chrome.controlSize).isActive = true
        button.updateFill()
        return button
    }

    private static func tooltip(_ label: String, _ shortcut: String?) -> String {
        guard let shortcut, !shortcut.isEmpty else { return label }
        return "\(label) (\(shortcut))"
    }

    /// The pane's own commands. The View and File menus still hold the same
    /// two commands; this menu is the pointer shortcut on the header.
    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let zoom = NSMenuItem(
            title: "Zoom Pane",
            action: #selector(toggleZoomFromMenu(_:)),
            keyEquivalent: ""
        )
        zoom.target = self
        let newWindow = NSMenuItem(
            title: "New Window",
            action: #selector(newWindowFromMenu(_:)),
            keyEquivalent: ""
        )
        newWindow.target = self
        menu.addItem(zoom)
        menu.addItem(newWindow)
        return menu
    }

    override var isFlipped: Bool { true }

    override func updateConstraints() {
        markLeading?.constant = titleLeading
        textLeading?.constant = titleLeading
        controlsLeading?.constant = padding
        controlsTrailing?.constant = -padding
        super.updateConstraints()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateControlAnchors()
        needsUpdateConstraints = true
    }

    /// The cluster follows the trailing edge while it fits beside the padding.
    /// Below that it starts at the leading edge and clips at the card, so it
    /// never spills over the neighbouring pane. The mark is dropped before
    /// the cluster.
    private func updateControlAnchors(force: Bool = false) {
        let fits = bounds.width >= padding * 2 + clusterWidth
        let markWidthValue = markSlotWidth
        // Keep a readable title slot beside the cluster; below that, drop the
        // leading slot so the title can use the leading padding. With no
        // progress, program icon or browser globe, the slot is already gone.
        let titleMinimum = WorkspaceChrome.current.controlSize
        let reserves = markWidthValue > 0 && fits
            && bounds.width >= titleLeading + markWidthValue
                + WorkspaceChrome.current.titleMark + clusterWidth
                + WorkspaceChrome.current.textGap + titleMinimum
        guard force || fits != usesTrailingAnchor || reserves != reservesMark else { return }
        usesTrailingAnchor = fits
        reservesMark = reserves
        controlsTrailing?.isActive = fits
        controlsLeading?.isActive = !fits
        markLeading?.isActive = reserves
        markWidth?.constant = markWidthValue
        markHost.isHidden = !reserves
        textAfterMark?.isActive = reserves
        textLeading?.isActive = !reserves
        syncActivityAnimation()
    }

    /// One leading slot, in the order the program owns it: its progress, its
    /// own bundle icon, a browser's globe, or nothing. The slot is counted in
    /// `pane.info` answers: a kind that differs from the drawn one must hold
    /// for two consecutive answers before it is applied, so one odd poll
    /// cannot flip it. A poll that keeps the kind touches no control.
    private func updateMark(stabilizes: Bool = true) {
        let mark = currentMark()
        if appliedMark == nil || !stabilizes {
            applyMark(mark)
            return
        }
        guard let appliedMark else { return }
        if mark == appliedMark {
            pendingMark = nil
            pendingMarkAnswers = 0
            if appliedProgress != progress {
                appliedProgress = progress
                updateProgressPresentation()
            }
            refreshProgramIconIfLoaded()
            syncActivityAnimation()
            return
        }
        if pendingMark == mark {
            pendingMarkAnswers += 1
        } else {
            pendingMark = mark
            pendingMarkAnswers = 1
        }
        guard pendingMarkAnswers >= 2 else { return }
        applyMark(mark)
    }

    /// Draws the kind the answers have settled on. The spinner's animation is
    /// owned by the progress run, not by its visibility, so hiding it behind
    /// the ring and showing it again later does not restart it.
    private func applyMark(_ mark: ProgramMark) {
        let previous = appliedMark
        let changed = mark != previous
        appliedMark = mark
        pendingMark = nil
        pendingMarkAnswers = 0
        appliedProgress = progress
        if changed {
            programMarkAssignmentsForChecks += 1
            if previous != nil {
                programMarkTransitionsForChecks += 1
            }
            recordMarkKind(mark)
            traceMarkChange(from: previous, to: mark)
        }
        switch mark {
        case .spinner:
            spinnerRunActive = true
        case .ring:
            break
        default:
            spinnerRunActive = false
        }
        applyMarkContent(mark)
        updateProgressPresentation()
        syncActivityAnimation()
    }

    private func recordMarkKind(_ mark: ProgramMark) {
        recentProgramMarkKindsForChecks.append(mark.checkName)
        if recentProgramMarkKindsForChecks.count > Self.markKindRingLimit {
            recentProgramMarkKindsForChecks.removeFirst(
                recentProgramMarkKindsForChecks.count - Self.markKindRingLimit
            )
        }
    }

    /// A development aid for measuring a live run. It prints only the mark
    /// kind and a monotonic time, never terminal contents. A run launched by
    /// the window server has no usable standard error, so the caller may name
    /// a file instead.
    private func traceMarkChange(from previous: ProgramMark?, to mark: ProgramMark) {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["DAVINCI_MARK_TRACE"] == "1" else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - Self.markTraceEpoch
        let old = previous?.checkName ?? "start"
        let line = String(format: "daVinci mark t=%.3f %@->%@\n", elapsed, old, mark.checkName)
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["DAVINCI_MARK_TRACE_FILE"], !path.isEmpty {
            let url = URL(fileURLWithPath: path)
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
            } else {
                try? line.write(to: url, atomically: true, encoding: .utf8)
            }
            return
        }
        FileHandle.standardError.write(Data(line.utf8))
        #endif
    }

    #if DEBUG
    private static let markTraceEpoch = ProcessInfo.processInfo.systemUptime
    #endif

    /// Shows the one control the new mark needs.
    private func applyMarkContent(_ mark: ProgramMark) {
        let chrome = WorkspaceChrome.current

        activity.isHidden = mark != .spinner
        activity.setAccessibilityElement(mark == .spinner)

        programIcon.isHidden = true
        programIcon.image = nil
        browserMarkImage.isHidden = true
        progressHost.isHidden = true
        progressHost.setAccessibilityElement(false)
        progressHost.setAccessibilityHidden(true)
        if mark != .ring {
            ringPresentation = nil
        }

        switch mark {
        case .spinner:
            updateSlotWidth(chrome.programIconSize)
        case .ring:
            progressHost.isHidden = false
            progressHost.setAccessibilityElement(true)
            progressHost.setAccessibilityHidden(false)
            progressHost.setAccessibilityRole(.progressIndicator)
            updateSlotWidth(chrome.programIconSize)
        case .browser:
            browserMarkImage.image = NSImage(
                systemSymbolName: "globe",
                accessibilityDescription: nil
            )
            browserMarkImage.symbolConfiguration = .init(
                pointSize: chrome.symbolPointSize,
                weight: .regular
            )
            browserMarkImage.isHidden = false
            updateSlotWidth(chrome.programIconSize)
        case .icon(let executable):
            // The slot is reserved while the bundle icon loads, so the title
            // does not move when it arrives. The image is filled in place.
            _ = ProgramIconCache.icon(forExecutable: executable) { [weak self] in
                self?.refreshProgramIconIfLoaded()
            }
            refreshProgramIconIfLoaded()
            updateSlotWidth(chrome.programIconSize)
        case .none:
            updateSlotWidth(0)
        }
    }

    /// Fills the reserved icon slot when the bundle image has loaded. This is
    /// a local cache completion, not a `pane.info` answer, so it never
    /// advances the two-answer rule or changes the mark kind.
    private func refreshProgramIconIfLoaded() {
        guard case let .icon(executable) = appliedMark,
              programIcon.isHidden,
              let icon = ProgramIconCache.iconIfCached(forExecutable: executable)
        else { return }
        programIcon.image = icon
        programIcon.isHidden = false
    }

    /// The slot's current control, from the program's facts only. A progress
    /// report without a drawable value falls through to the program's own
    /// icon, so a bare state is never mistaken for loading.
    private func currentMark() -> ProgramMark {
        if let progress {
            let presentation = ProgressPresentation(progress)
            if presentation.showsMark {
                return presentation.indeterminate ? .spinner : .ring
            }
        }
        if kind == .browser { return .browser }
        guard let executablePath,
              ProgramIconCache.bundlePath(forExecutable: executablePath) != nil
        else { return .none }
        return .icon(executablePath)
    }

    /// Applies the current progress value to the control already in the slot.
    /// The spinner keeps running across a state change and the ring's model
    /// is updated in place, so neither is rebuilt by a poll.
    private func updateProgressPresentation() {
        guard let progress = appliedProgress else { return }
        let presentation = ProgressPresentation(progress)
        guard presentation.showsMark else { return }
        let label = progressAccessibilityLabel(presentation)
        if presentation.indeterminate {
            activity.setAccessibilityLabel(label)
            return
        }
        let percent = presentation.percent ?? 0
        if ringPresentation != presentation {
            ringModel.percent = percent
            ringModel.paused = presentation.paused
            ringPresentation = presentation
            progressRingUpdatesForChecks += 1
        }
        progressHost.setAccessibilityLabel(label)
        progressHost.setAccessibilityValue("\(percent) percent")
    }

    /// A program can animate its title. The title is live state, so the
    /// spoken name follows it, but the progress host and the spinner stay
    /// untouched.
    private func updateProgressAccessibilityLabel() {
        updateProgressPresentation()
    }

    private func progressAccessibilityLabel(_ presentation: ProgressPresentation) -> String {
        let program = titleLabel.stringValue
        var parts: [String] = []
        if !program.isEmpty { parts.append(program) }
        if let percent = presentation.percent, !presentation.indeterminate {
            parts.append("\(percent) percent")
        } else {
            parts.append("in progress")
        }
        if presentation.error { parts.append("error") }
        return parts.joined(separator: ", ")
    }

    private func updateSlotWidth(_ width: CGFloat) {
        let value = max(0, width)
        guard abs(value - markSlotWidth) > 0.01 else { return }
        markSlotWidth = value
        updateControlAnchors(force: true)
    }

    private func syncActivityAnimation() {
        let running = spinnerRunActive && reservesMark && !markHost.isHidden
        guard running != activityRunning else { return }
        activityRunning = running
        if running {
            activity.startAnimation(nil)
            progressSpinnerStartsForChecks += 1
        } else {
            stopActivityAnimation()
        }
    }

    private func stopActivityAnimation() {
        activity.stopAnimation(nil)
        progressSpinnerStopsForChecks += 1
    }

    func apply(_ model: WorkspacePaneHeader, zoomed: Bool) {
        let previousTitle = titleLabel.stringValue
        titleLabel.stringValue = model.title
        subtitleLabel.stringValue = model.subtitle ?? ""
        subtitleLabel.isHidden = model.subtitle?.isEmpty ?? true
        subtitleLabel.toolTip = model.fullPath ?? model.subtitle
        let factsChanged = executablePath != model.executable || progress != model.progress
        let firstAnswer = lastAnswerID == nil
        let answerArrived = model.answerID != lastAnswerID
        if factsChanged || answerArrived {
            executablePath = model.executable
            progress = model.progress
            lastAnswerID = model.answerID
            // The first answer of a pane is drawn at once. Later answers use
            // the two-answer rule; a caller that supplies no answer sequence
            // keeps the immediate behaviour.
            updateMark(stabilizes: model.answerID != nil && !firstAnswer)
        } else if previousTitle != model.title, progress != nil {
            updateProgressAccessibilityLabel()
        }
        (closeButton as? HeaderButton)?.setHeaderEnabled(model.closeEnabled)
        self.zoomed = zoomed
        zoomMenuItem?.state = zoomed ? .on : .off
        let zoomTitle = zoomed ? "Restore Pane" : "Zoom Pane"
        zoomMenuItem?.title = zoomTitle
        zoomButton.toolTip = Self.tooltip(zoomTitle, model.shortcuts[.toggleZoom])
        zoomButton.setAccessibilityLabel(zoomTitle)
        zoomButton.image = NSImage(
            systemSymbolName: zoomed
                ? "arrow.down.right.and.arrow.up.left"
                : "arrow.up.left.and.arrow.down.right",
            accessibilityDescription: zoomTitle
        )
        for (button, command, label) in [
            (buttons[0], WorkspacePaneHeaderCommand.splitRight, "Split Right"),
            (buttons[1], .splitDown, "Split Down"),
            (buttons[3], .close, "Close"),
        ] {
            button.toolTip = Self.tooltip(label, model.shortcuts[command])
        }
        needsLayout = true
    }

    /// Text and the mark follow the pane's focus: the focused pane's title is
    /// the primary colour, an unfocused one is secondary. The controls hide.
    func setActive(_ active: Bool, animated: Bool) {
        isActive = active
        titleLabel.textColor = active ? .labelColor : .secondaryLabelColor
        updateControls(animated: animated)
    }

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        updateControls(animated: true)
    }

    /// Code-level hover for the offscreen evidence renders. The mouse-owned
    /// tracking areas call the same tint change.
    func setHoverPreviewForCheck(_ hovered: Bool) {
        setHovering(hovered)
        for button in buttons {
            (button as? HeaderButton)?.setHoverPreview(hovered)
        }
    }

    /// `pane.headerControls = always` keeps the cluster visible everywhere.
    var showsControlsAlways = false {
        didSet {
            guard showsControlsAlways != oldValue else { return }
            updateControls(animated: false)
        }
    }

    /// Code-level press for the offscreen evidence renders. It marks the first
    /// control so the render shows the pressed fill next to the resting ones.
    func setPressedPreviewForCheck(_ pressed: Bool) {
        (buttons.first as? HeaderButton)?.setPressed(pressed)
    }

    /// The right-click menu on the header, for checks.
    var contextMenuForTesting: NSMenu { contextMenu }

    /// One control's rounded-layer fill, for checks.
    func controlLayerFill(at index: Int) -> NSColor? {
        guard buttons.indices.contains(index), let fill = buttons[index].layer?.backgroundColor else {
            return nil
        }
        return NSColor(cgColor: fill)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        for button in buttons {
            (button as? HeaderButton)?.updateFill()
        }
    }

    var controlsVisible: Bool { showsControlsAlways || isActive || isHovering }

    /// The title label's visible frame, for checks. A label's cell insets its
    /// drawing two points inside the view, so the alignment rect is the text.
    var titleFrame: NSRect {
        let rect = titleLabel.alignmentRect(forFrame: titleLabel.bounds)
        return convert(rect, from: titleLabel)
    }
    /// The visible leading slot's frame, for checks: progress, then the
    /// program's icon, then the browser globe. Zero when the slot collapses.
    var markFrame: NSRect {
        guard reservesMark else { return .zero }
        let visible: NSView? = if !activity.isHidden {
            activity
        } else if !progressHost.isHidden {
            progressHost
        } else if !browserMarkImage.isHidden {
            browserMarkImage
        } else if !programIcon.isHidden {
            programIcon
        } else {
            nil
        }
        guard let visible else { return .zero }
        let rect = visible.alignmentRect(forFrame: visible.bounds)
        return convert(rect, from: visible)
    }
    /// The path label's frame, for checks.
    var pathFrame: NSRect { convert(subtitleLabel.bounds, from: subtitleLabel) }
    /// The path label's tooltip, for checks.
    var pathToolTip: String? { subtitleLabel.toolTip }
    /// The four controls, for checks.
    var controlButtons: [NSButton] { buttons }
    /// The configured symbol size of each control, for checks.
    var controlSymbolPointSizes: [CGFloat] {
        buttons.map { ($0 as? HeaderButton)?.symbolPointSize ?? 0 }
    }
    /// The controls' frames in the header's coordinates, for checks.
    var controlFrames: [NSRect] {
        buttons.map { convert($0.bounds, from: $0) }
    }

    private func updateControls(animated: Bool) {
        let alpha: CGFloat = controlsVisible ? 1 : 0
        if animated && window?.isVisible == true && !WorkspaceMotion.reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = WorkspaceChrome.current.focusDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                controlStack.animator().alphaValue = alpha
            }
        } else {
            controlStack.alphaValue = alpha
        }
        needsLayout = true
    }

    /// The pointer's place when a fallback window drag began. macOS 27.2's
    /// server-side drag can end without beginning for a custom title row, so
    /// the header moves the frame itself on that release.
    private var manualDragOrigin: NSPoint?
    private var manualDragPointer: NSPoint?

    /// The server drag ends without beginning on macOS 27.2. Later systems get
    /// the system drag back; earlier ones never had the regression.
    private static var movesWithPointer: Bool {
        if #available(macOS 28.0, *) { return false }
        if #available(macOS 27.2, *) { return true }
        return false
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
        guard isTitleBarRow else { return }
        if event.clickCount == 2 {
            doubleClickAction.perform(on: window)
            return
        }
        if Self.movesWithPointer {
            manualDragOrigin = window?.frame.origin
            manualDragPointer = NSEvent.mouseLocation
        } else {
            // The top row stands in for the title bar: dragging its empty area
            // moves the window, exactly as the system title bar would.
            window?.performDrag(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let origin = manualDragOrigin, let start = manualDragPointer else {
            super.mouseDragged(with: event)
            return
        }
        let now = NSEvent.mouseLocation
        window.setFrameOrigin(NSPoint(
            x: origin.x + now.x - start.x,
            y: origin.y + now.y - start.y
        ))
    }

    override func mouseUp(with event: NSEvent) {
        manualDragOrigin = nil
        manualDragPointer = nil
        super.mouseUp(with: event)
    }

    /// The group covers its controls, so the default hit test would answer
    /// with the header itself. Answer with the control under the point in
    /// screen coordinates; the rest of the empty row stays the header for
    /// drags.
    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        if let button = buttons.first(where: { $0.accessibilityFrame().contains(point) }) {
            return button
        }
        return super.accessibilityHitTest(point)
    }

    /// Right-clicking the header offers the same two commands the View and
    /// File menus carry.
    override func menu(for event: NSEvent) -> NSMenu? {
        zoomMenuItem?.state = zoomed ? .on : .off
        return contextMenu
    }

    private var doubleClickAction: TitleBarDoubleClickAction {
        TitleBarDoubleClickAction(
            preference: UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
        )
    }

    // Hidden controls stay reachable for VoiceOver and keyboard users; only
    // the pointer reveal depends on hover. The labels and the empty header
    // belong to the header itself so a drag there moves the window.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        guard controlsVisible else { return self }
        if buttons.contains(where: { hit === $0 || hit.isDescendant(of: $0) }) {
            return hit
        }
        return self
    }

    @objc private func splitRightPressed(_ sender: Any?) { onCommand?(.splitRight) }
    @objc private func splitDownPressed(_ sender: Any?) { onCommand?(.splitDown) }
    @objc private func zoomPressed(_ sender: Any?) { onCommand?(.toggleZoom) }
    @objc private func closePressed(_ sender: Any?) { onCommand?(.close) }
    @objc private func toggleZoomFromMenu(_ sender: Any?) { onCommand?(.toggleZoom) }
    @objc private func newWindowFromMenu(_ sender: Any?) { onCommand?(.newWindow) }
}
