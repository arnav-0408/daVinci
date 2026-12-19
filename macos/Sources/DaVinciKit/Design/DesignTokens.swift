import AppKit
import TerminalView
import Workspace

/// The only source of UI constants. See `docs/design.md` section 2.
/// A missing value is added here and in the contract in the same change.
///
/// Chrome surfaces are semantic system colours. They follow light and dark,
/// Increase Contrast, the accent and key-window state without a token per
/// appearance; only genuinely app-specific metrics live here as numbers.
/// The dark appearance takes one documented step deeper through `Tone`.
public enum DesignTokens {
    // MARK: Surfaces

    /// Semantic system surfaces. The window, pane edges and overlays take
    /// their tone from AppKit, so a theme switch is one appearance change.
    /// The pane paper is the system text background; the window base is the
    /// system's behind-window tone, so the gap reads as its own, lighter
    /// surface in dark and darker one in light.
    public enum Surface {
        /// The window behind the pane cards and the gap between them. In dark
        /// the system's under-page background is stepped toward black by
        /// `Tone.darkGapBlend`, so the gap sits just above the unfocused paper;
        /// in light the selected-content grey is lifted toward the system paper
        /// by `windowLightLift`, so the gap sits clearly below the panes. Both
        /// are semantic colours, so Increase Contrast and the appearance apply
        /// without a fixed value.
        public static var window: NSColor {
            NSColor(name: nil) { appearance in
                var result = NSColor.windowBackgroundColor
                appearance.performAsCurrentDrawingAppearance {
                    let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    if dark {
                        let base = NSColor.underPageBackgroundColor
                        result = base.blended(withFraction: Tone.darkGapBlend, of: .black) ?? base
                    } else if let selected = NSColor(cgColor: NSColor.unemphasizedSelectedContentBackgroundColor.cgColor)?
                        .usingColorSpace(.sRGB),
                        let paper = NSColor(cgColor: NSColor.textBackgroundColor.cgColor)?
                            .usingColorSpace(.sRGB) {
                        // The raw system window background moves by 15 levels
                        // between macOS 26 and 27. The selected-content grey
                        // lifted toward the system paper lands in the measured
                        // 242–244 band on both.
                        result = selected.blended(withFraction: windowLightLift, of: paper) ?? selected
                    }
                }
                return result
            }
        }
        /// The share of the system paper mixed into the selected-content grey
        /// for the light gap: 66 % lands the gap at the measured 243 against
        /// the white pane paper.
        private static let windowLightLift: CGFloat = 0.66
        /// The alpha of the behind-window material over the window's
        /// `Surface.window` base, so the gap takes the token tone while a
        /// little of the system material's wallpaper tint stays visible.
        public static let windowBaseAlpha: CGFloat = 0.15
        /// A pane's paper when it is not focused, and the base of Paper. It is
        /// the system paper in light and `Tone.panePaper`, the system paper
        /// stepped toward black by `Tone.darkSurfaceBlend`, in dark, so the
        /// terminal paper and the card report one tone.
        public static var pane: NSColor { Tone.panePaper }
        /// The focused pane's paper: the pane paper shaded by `Focus.shadeDark`
        /// in dark, and the clean pane paper in light where the unfocused panes
        /// carry the veil instead. The focused pane is the deepest in dark and
        /// the brightest in light.
        public static var paneFocused: NSColor { Focus.shadedPaper }
        /// Panels and popovers.
        public static var overlay: NSColor { Tone.darkened(.windowBackgroundColor) }
        /// The pane paper's alpha inside the glass card. The behind-window
        /// material supplies the rim-free surface and the backdrop shift; this
        /// tint keeps the paper and text legible. 0.80 is 10 % more translucent
        /// than the previous 0.90 and still keeps the default text above 7:1
        /// over the darkest and the brightest test backdrop; the measurement
        /// is in `docs/design.md`.
        public static let paneGlassTint: CGFloat = 0.80
    }

    /// Glass is the functional layer. On macOS 26 and later a comfortable
    /// pane card is the system `NSGlassEffectView`; below macOS 26 the same
    /// surfaces use these semantic materials. Compact cards share the split
    /// view's one divider and draw no edge of their own.
    public enum Glass {
        /// Floating overlays that sit over the app's content.
        public static var fallbackMaterial: NSVisualEffectView.Material { .popover }
        /// The pane card's behind-window material below macOS 26 and in the
        /// pre-26 fallback. It samples the desktop behind the window like the
        /// window base does, so the card keeps a steady tone and shows the
        /// backdrop through its paper. On macOS 26 and later a comfortable
        /// card uses the system `NSGlassEffectView` instead, and the owner
        /// accepts the system's non-key behaviour (D80).
        public static var paneFallbackMaterial: NSVisualEffectView.Material { .underWindowBackground }
        /// Every sidebar column. It blends behind the window, so the desktop
        /// shows through as it does in the system's own sidebars, in light and
        /// dark.
        public static var sidebarMaterial: NSVisualEffectView.Material { .sidebar }

        /// The paper tint alpha of the system glass card on macOS 26 and
        /// later. Clear glass with this tint carries the paper in both
        /// appearances: the live dark composite measures 34 unfocused and 32
        /// focused against the 36 gap, and light measures 252 unfocused and
        /// 255 focused against the 244 gap. Measured in `docs/design.md` and
        /// D82.
        public static let paneTintAlpha: CGFloat = 0.49
        /// How much the focused card's system glass tint moves the alpha. Both
        /// styles darken as the tint alpha rises, so the focused step adds this
        /// to render the focused card 1–2 levels darker. Measured in
        /// `docs/design.md` and D80.
        public static let paneFocusTintAlphaStep: CGFloat = 0.03
    }

    /// The system fills for pointer states. They differ from the pane paper in
    /// both appearances, so hover and press stay visible where
    /// `controlBackgroundColor` matched the base.
    public enum Fill {
        public static var hover: NSColor { .quaternarySystemFill }
        public static var field: NSColor { .quaternarySystemFill }
        public static var pressed: NSColor { .tertiarySystemFill }
        /// The selected quick-connect row. Quiet grey in both appearances; the
        /// accent fill is never used here.
        public static var selected: NSColor { .tertiarySystemFill }
        /// How far the pane paper moves toward the label colour under one
        /// header control. The card blends its own live paper, so a theme or
        /// tone change needs no new colour here: light goes slightly darker,
        /// dark slightly lighter.
        public static let headerControlHover: CGFloat = 0.025
        /// The pressed header-control step, a little further than hover.
        public static let headerControlPressed: CGFloat = 0.05
        /// Increase Contrast strengthens both steps, so the pointer state
        /// stays visible when the system asks for more contrast.
        public static let headerControlHoverIncreaseContrast: CGFloat = 0.12
        public static let headerControlPressedIncreaseContrast: CGFloat = 0.18
    }

    /// Settings sidebar tints. They are the only decorative chrome colour and
    /// the system category tints adapt to light, dark and Increase Contrast.
    public enum Color {
        /// The system fill the Settings selection used before D48. Kept for
        /// callers outside the shell; the sidebar selection now derives from
        /// the terminal palette.
        public static var settingsSelection: NSColor { .unemphasizedSelectedContentBackgroundColor }
        /// A neutral tile: the system grey lifted 11 % toward black, which
        /// puts General's colour ramp on the measured #A3A3A8 → #76767B range
        /// instead of the brighter stock system grey.
        public static var settingsTileGrey: NSColor {
            NSColor(name: nil) { appearance in
                var blended: NSColor?
                appearance.performAsCurrentDrawingAppearance {
                    blended = NSColor.systemGray.blended(withFraction: 0.11, of: .black)
                }
                return blended ?? .systemGray
            }
        }
        public static var settingsTileBlue: NSColor { .systemBlue }
        /// A symbol tint on the near-black tile, as the native Settings uses
        /// for its terminal section.
        public static var settingsTileGreen: NSColor { .systemGreen }
        public static var settingsTileOrange: NSColor { .systemOrange }
        public static var settingsTileRed: NSColor { .systemRed }
        public static var settingsTileIndigo: NSColor { .systemIndigo }
        /// The near-black tile and its symbol, as the native Settings uses for
        /// appearance and terminal sections. The value is fixed in both
        /// appearances because it is a tile, not a surface.
        public static var settingsTileDark: NSColor { NSColor(white: 0.13, alpha: 1) }
        public static var settingsTileSymbol: NSColor { .white }
        /// Remote-host status. A dot reports a connection fact, not decoration:
        /// green is connected, orange is working, red needs attention.
        public static var settingsStatusConnected: NSColor { .systemGreen }
        public static var settingsStatusConnecting: NSColor { .systemOrange }
        public static var settingsStatusFailed: NSColor { .systemRed }
    }

    // MARK: Text colour

    public enum Text {
        public static var primary: NSColor { .labelColor }
        public static var secondary: NSColor { .secondaryLabelColor }
        public static var tertiary: NSColor { .tertiaryLabelColor }
        /// The dimmed glyph of a control that is visible but not available,
        /// such as Close on the only pane.
        public static var quaternary: NSColor { .quaternaryLabelColor }
        public static var disabled: NSColor { .disabledControlTextColor }
        /// A link that opens outside the app.
        public static var link: NSColor { .linkColor }
    }

    // MARK: Type

    /// Text styles track the system so Dynamic Type and future SDK metrics
    /// apply. Two contract styles have no exact macOS style: `headline` is
    /// semibold, not the system's bold, and `caption1` is 11 pt, which macOS
    /// names `subheadline`.
    public enum Font {
        public static var title1: NSFont { NSFont.preferredFont(forTextStyle: .title1) }
        public static var title3: NSFont { NSFont.preferredFont(forTextStyle: .title3) }
        public static var headline: NSFont { weighted(NSFont.preferredFont(forTextStyle: .body), .semibold) }
        /// A Settings section title outside a card. The same 13 pt semibold
        /// style as `headline`.
        public static var settingsSection: NSFont { headline }
        /// The Settings detail header title: 17 pt semibold, from the system
        /// `title2` style.
        public static var settingsTitle: NSFont {
            weighted(NSFont.preferredFont(forTextStyle: .title2), .semibold)
        }
        /// The About window's app name: larger than the system large title,
        /// at regular weight, as in the standard macOS About layout.
        public static let aboutTitleSize: CGFloat = 36
        public static var aboutTitle: NSFont {
            NSFont.systemFont(ofSize: aboutTitleSize, weight: .regular)
        }
        /// A pane header's program name: body size, medium weight.
        public static var paneTitle: NSFont { weighted(NSFont.preferredFont(forTextStyle: .body), .medium) }
        public static var body: NSFont { NSFont.preferredFont(forTextStyle: .body) }
        public static var callout: NSFont { NSFont.preferredFont(forTextStyle: .callout) }
        public static var caption1: NSFont { NSFont.preferredFont(forTextStyle: .subheadline) }
        /// The find bar's match count: caption size with tabular digits so the
        /// label does not shift as the number changes.
        public static var findCount: NSFont {
            NSFont.monospacedDigitSystemFont(ofSize: caption1.pointSize, weight: .regular)
        }
        /// The terminal and key glyphs are the only fixed-size text. It
        /// matches the terminal's default face size.
        public static let monoSize: CGFloat = 12
        public static var mono: NSFont { NSFont.monospacedSystemFont(ofSize: monoSize, weight: .regular) }

        private static func weighted(_ font: NSFont, _ weight: NSFont.Weight) -> NSFont {
            let descriptor = font.fontDescriptor.addingAttributes([
                .traits: [NSFontDescriptor.TraitKey.weight: weight],
            ])
            return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
        }
    }

    // MARK: Spacing

    public enum Space {
        public static let xxs: CGFloat = 2
        public static let xs: CGFloat = 4
        public static let s: CGFloat = 6
        public static let m: CGFloat = 8
        public static let l: CGFloat = 12
        public static let xl: CGFloat = 16
        public static let xxl: CGFloat = 20
        public static let xxxl: CGFloat = 24
        public static let huge: CGFloat = 32

        public static let gap: CGFloat = m
        /// The one gap between a pane card and the window edge, and between
        /// two cards. Every side of every card and the split divider use it.
        public static let paneGap: CGFloat = s
        /// `pane.spacing = compact`: no backdrop gap. Cards meet the window
        /// edge and each other, split by `Line.compactDivider`.
        public static let paneGapCompact: CGFloat = 0
        /// Inset from the window edge to the first pane card. It is the same
        /// token as `paneGap`, so the four window edges and the dividers keep
        /// one rhythm.
        public static let paneInset: CGFloat = paneGap
        /// Header leading, trailing and bottom inset. It also aligns the
        /// header mark above column 0 of the terminal text.
        public static let panePadding: CGFloat = l
        /// Space between the pane header and its terminal grid.
        public static let paneContentGap: CGFloat = xxs
        /// Minimum gap between the standard window buttons and the top-row
        /// header's content.
        public static let windowButtonClearance: CGFloat = l
        /// Space between the header's kind mark and the title.
        public static let paneTitleMark: CGFloat = s
        /// Space between two pane header controls. The pitch is
        /// `Height.paneControl + headerControls`.
        public static let headerControls: CGFloat = xxs
        /// Space between a pane header's program name and its path.
        public static let titleToPath: CGFloat = s
        /// A Settings card's inner padding.
        public static let settingsCard: CGFloat = xl
    }

    // MARK: Radii

    public enum Radius {
        public static let control: CGFloat = 6
        public static let window: CGFloat = 16
        /// Pane corner, concentric with the window at the pane inset.
        public static let pane: CGFloat = 10
        /// A grouped Settings card. The same radius as a pane.
        public static let settingsCard: CGFloat = pane
        /// A floating overlay: find bar, toast, failure and status.
        public static let overlay: CGFloat = 12
        /// Pills only.
        public static func capsule(height: CGFloat) -> CGFloat { height / 2 }
    }

    // MARK: Heights

    public enum Height {
        /// The pane header row. All panes share it: the measured window
        /// buttons set the row centre, and the header is twice that centre
        /// until AppKit reports a different frame.
        public static let paneHeader: CGFloat = 40
        /// A pane header control's square box. The four controls plus their
        /// spacing fit the minimum pane width.
        public static let paneControl: CGFloat = 22
        public static let row: CGFloat = 28
        /// A Settings sidebar row.
        public static let settingsRow: CGFloat = 32
        /// A glass modal's result row (quick connect and the palette): one
        /// line of title text. About 8% taller than a standard row, rounded to
        /// whole points.
        public static let modalRow: CGFloat = 30
        /// A glass modal's field row. Its fill spans the whole row; the
        /// borderless field's own fitting height is only its text.
        public static let modalField: CGFloat = 32
        public static let paletteRow: CGFloat = modalRow
        public static let quickConnectRow: CGFloat = modalRow
        public static let quickConnectField: CGFloat = modalField
        public static let toast: CGFloat = 32
        /// A pane's layout slot must keep this height: header, content gap,
        /// padding and about six terminal rows. The width minimum lives in
        /// `Size`, and both clamp a divider.
        public static let paneMinimumHeight: CGFloat = 160
    }

    // MARK: Sizes

    /// Fixed sizes that are neither a height nor a spacing.
    public enum Size {
        /// The Settings window's content size in points, measured from the
        /// native Settings frame at 2×.
        public static let settingsWindow = NSSize(width: 899, height: 739)
        /// The smallest Settings window. A saved frame may restore this size.
        public static let settingsWindowMinimum = NSSize(width: 760, height: 560)
        /// The Settings sidebar's fixed width, measured from the separator.
        public static let settingsSidebar: CGFloat = 214
        /// A Settings sidebar row's colored symbol tile.
        public static let settingsTile: CGFloat = 20
        /// The Server status row's colored symbol tile.
        public static let settingsStatusTile: CGFloat = 28
        /// The connection dot in a Remote Hosts row.
        public static let settingsStatusDot: CGFloat = 7
        /// A pane's layout slot must keep this width: the four 26 pt header
        /// controls need 136 pt, and about 30 terminal columns stay readable.
        public static let paneMinimumWidth: CGFloat = 280
        /// The default window content size and the smallest it can be dragged.
        public static let windowDefault = NSSize(width: 1440, height: 860)
        public static let windowMinimum = NSSize(width: 640, height: 420)
    }

    /// The first-run empty state. Its empty-state recipe is larger than the
    /// generic one because it carries the app icon and one explanation.
    public enum FirstRun {
        public static let icon: CGFloat = 72
        public static let textWidth: CGFloat = 340
        public static let iconToTitle: CGFloat = 14
        public static let detailToButton: CGFloat = 20
        public static let buttonToHint: CGFloat = 10
        public static let centerOffset: CGFloat = 16
        public static let horizontalMargin: CGFloat = 48
    }

    /// Text bounds that are part of the contract rather than a protocol
    /// constant. They count characters after cleaning.
    public enum Limit {
        /// The longest program title a pane header shows.
        public static let paneTitle = 128
    }

    /// Background polling cadences. The program owns its title and progress,
    /// so a pane that reports progress is asked more often than an idle one.
    public enum Poll {
        public static let paneInfoLocal: TimeInterval = 1.5
        public static let paneInfoRemote: TimeInterval = 10
        public static let paneProgress: TimeInterval = 0.5
    }

    // MARK: Lines and alpha

    public enum Line {
        /// The 0.5 pt `separatorColor` hairline a comfortable pane card draws
        /// below macOS 26 and in Paper; the Settings mini-window previews and
        /// tile art use the same width.
        public static let paneEdge: CGFloat = 0.5
        /// The compact pane divider: one device pixel in `separatorColor`,
        /// AppKit's thin split-view divider look. The split view draws it
        /// between flush panes with no backdrop gap.
        public static let compactDivider: CGFloat = 1
        /// Increase Contrast widens the plain separator edge to this width and
        /// forces Paper, so no card uses glass.
        public static let paneEdgeIncreaseContrast: CGFloat = 1
        /// How far Increase Contrast blends the edge from `separatorColor`
        /// toward `labelColor`, stronger than the rest hairline in both
        /// appearances.
        public static let paneEdgeIncreaseContrastLabelBlend: CGFloat = 0.25
        /// The Increase Contrast pane hairline.
        public static var paneEdgeIncreaseContrastColor: NSColor {
            NSColor(name: nil) { appearance in
                var result = NSColor.separatorColor
                appearance.performAsCurrentDrawingAppearance {
                    result = NSColor.separatorColor.blended(
                        withFraction: paneEdgeIncreaseContrastLabelBlend,
                        of: .labelColor
                    ) ?? .separatorColor
                }
                return result
            }
        }
        /// The Settings sidebar separator, one device pixel at 2×. The native
        /// frame measures a single sampled separator-coloured line.
        public static let settingsSeparator: CGFloat = 0.5
    }

    // MARK: Focus

    public enum Focus {
        /// The veil over an unfocused pane. In light it lands the unfocused
        /// paper 3–4 levels below the white focused paper; in dark the veil
        /// keeps `veilDarkShare` of it so the unfocused paper stays just
        /// above the focused shade and the dim amount still moves it.
        public static let inactiveDim: CGFloat = 0.30
        /// The share of the dim veil dark keeps. The focused paper's own
        /// shade marks focus in dark, so the veil there is only the quiet
        /// lift toward the window base.
        public static let veilDarkShare: CGFloat = 0.20
        /// How far the focused paper moves toward black in dark. 2 % keeps the
        /// focused paper strictly deeper than the pane paper; with the glass
        /// tint step the live composite lands 1–2 levels deeper than the
        /// unfocused paper.
        public static let shadeDark: CGFloat = 0.02
        /// Light focus is carried by the veil over the unfocused panes; the
        /// focused pane stays the clean, bright paper, so it is never shaded.
        /// Kept as a zero token so the two appearances read side by side.
        public static let shadeLight: CGFloat = 0
        /// The focused paper: the pane paper shaded toward black in dark and
        /// left the clean system paper in light. It resolves inside the
        /// appearance so light and dark both keep the measured step, and
        /// Increase Contrast keeps it at least as strong.
        public static var shadedPaper: NSColor {
            NSColor(name: nil) { appearance in
                var result = NSColor.textBackgroundColor
                appearance.performAsCurrentDrawingAppearance {
                    let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    let fraction = dark ? shadeDark : shadeLight
                    if fraction > 0 {
                        result = Surface.pane.blended(withFraction: fraction, of: .black)
                            ?? NSColor.textBackgroundColor
                    } else {
                        result = NSColor.textBackgroundColor
                    }
                }
                return result
            }
        }
        /// The veil is the window base tone, the same dynamic colour as the
        /// gap. In light it makes an unfocused pane greyer; in dark it keeps
        /// only `veilDarkShare` of that tone so the focused shade still sets
        /// the step. The focused pane is the deepest in dark and the brightest
        /// in light.
        public static var veil: NSColor {
            NSColor(name: nil) { appearance in
                var result = NSColor.windowBackgroundColor
                appearance.performAsCurrentDrawingAppearance {
                    let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    let base = NSColor(cgColor: Surface.window.cgColor) ?? Surface.window
                    result = dark ? base.withAlphaComponent(veilDarkShare) : base
                }
                return result
            }
        }
    }

    // MARK: Icons

    public enum Icon {
        /// Monochrome sidebar symbol in Settings.
        public static let sidebar: CGFloat = 16
        /// A Settings sidebar row's symbol, inside the 20 pt tile.
        public static let settingsTile: CGFloat = 12
        /// A pane header control's symbol. Small and quiet next to the title.
        public static let paneControl: CGFloat = 11
        /// The foreground program's own icon at the leading edge of the pane
        /// header. It occupies the same one slot as the progress indicator.
        public static let paneProgram: CGFloat = 16
        /// The leading progress indicator: a small native spinner or a small
        /// circular determinate ring.
        public static let paneProgress: CGFloat = 16
        /// The app icon in the Settings version row.
        public static let appIcon: CGFloat = 40
        /// Symbol above an empty-state title.
        public static let emptyState: CGFloat = 28
        /// The warning or spinner at the leading edge of a connection toast.
        /// The warning triangle is about as tall as the title plus half the
        /// detail line.
        public static let toast: CGFloat = 20
        /// A symbol button in the find bar.
        public static let findBarControl: CGFloat = 11
    }

    // MARK: Shortcuts

    /// The Shortcuts page's recorder and sheet. The recorder is the one
    /// measured control on the page: the target's grouped form draws it 160 x
    /// 24 points at a 6 point radius. The key glyphs are a fixed 13 point
    /// medium, so the chord reads as one block and lines up with the native
    /// 13 point row title.
    public enum SettingsShortcuts {
        public static let recorderWidth: CGFloat = 160
        public static let recorderHeight: CGFloat = 24
        /// The recorder's continuous corner. Measured from the target at 2×:
        /// 12 px, and a rounded rectangle, not the capsule a bordered button
        /// takes elsewhere in Settings.
        public static let recorderRadius: CGFloat = 6
        /// A bound chord on the grouped card.
        public static var recorderFill: NSColor { .secondarySystemFill }
        /// An unbound row stays one step quieter than a bound one.
        public static var recorderUnboundFill: NSColor { .tertiarySystemFill }
        /// The field tone while recording, one step below an unbound row.
        public static var recorderRecordingFill: NSColor { .quaternarySystemFill }
        /// The graphite focus ring while a chord is being recorded. The
        /// outer ring is the separator tone and the inner hairline the quiet
        /// label tone, so the ring reads as two tones without using blue.
        public static let recorderRing: CGFloat = 1.5
        public static let recorderRingInner: CGFloat = 0.5
        public static var recorderRingInnerColor: NSColor { .quaternaryLabelColor }
        /// The clear control's hit area inside the recording field.
        public static let recorderClearHit: CGFloat = 18
        public static var recorderFont: NSFont {
            NSFont.systemFont(ofSize: 13, weight: .medium)
        }
    }

    // MARK: Settings general and server

    /// The General and Server status cards. The values are measured from the
    /// native card: the app icon is 32 pt and its state badge is 18 pt.
    public enum SettingsGeneral {
        public static let appIcon: CGFloat = 32
        public static let badge: CGFloat = 18
        public static var badgeFont: NSFont {
            NSFont.systemFont(ofSize: badge, weight: .semibold)
        }
        /// The compatibility row's check or warning glyph, body sized.
        public static let statusGlyph: CGFloat = 16
    }

    // MARK: Interface

    /// The Interface page's appearance tiles and the pane sub-page. The art is
    /// drawn in SwiftUI from these values; the mini window is centred on the
    /// 100 x 70 pt tile the kit draws.
    public enum SettingsInterface {
        public static let miniWindowWidth: CGFloat = 42
        public static let miniWindowHeight: CGFloat = 32
        public static let miniWindowRadius: CGFloat = 4
        public static let miniTitleStrip: CGFloat = 8
        public static let miniInset: CGFloat = 4
        public static let miniBlockGap: CGFloat = 3
        public static let miniBlockHeight: CGFloat = 9
        public static let miniBlockRadius: CGFloat = 1.5
        public static let miniDot: CGFloat = 2.4
        public static let miniDotGap: CGFloat = 1.6
        /// The wallpaper's blue family: a soft diagonal behind every tile, as
        /// the native appearance picker draws one picture per choice.
        public static var wallpaperTop: NSColor { .systemBlue }
        public static var wallpaperBottom: NSColor { .systemIndigo }
        public static var wallpaperRay: NSColor { .white.withAlphaComponent(0.14) }
        /// Deepens the system blue-indigo pair toward the target's navy while
        /// keeping both tones semantic; the rays sit above the shade.
        public static let wallpaperShade: CGFloat = 0.30
        public static var miniLight: NSColor { .white }
        public static var miniLightStrip: NSColor { NSColor(white: 0.88, alpha: 1) }
        public static var miniDark: NSColor { NSColor(white: 0.16, alpha: 1) }
        public static var miniDarkStrip: NSColor { NSColor(white: 0.24, alpha: 1) }
        public static var miniBlockLight: NSColor { NSColor(white: 0.72, alpha: 1) }
        public static var miniBlockDark: NSColor { NSColor(white: 0.34, alpha: 1) }
        public static var miniEdge: NSColor { .black.withAlphaComponent(0.28) }
        /// The Paper and Glass discs at the centre of their tiles.
        public static let discSize: CGFloat = 38
        public static var paperDisc: NSColor { NSColor(white: 0.13, alpha: 1) }
        public static var glassDisc: NSColor { .white.withAlphaComponent(0.10) }
        public static var glassEdge: NSColor { .white.withAlphaComponent(0.55) }
        public static let glassEdgeWidth: CGFloat = 1.5
        /// The dim-amount slider's fixed width, so its value label never
        /// moves, and the fixed width of that monospaced value label.
        public static let dimSliderWidth: CGFloat = 220
        public static let dimValueWidth: CGFloat = 44
    }

    // MARK: About

    /// The About window's fixed metrics, measured from the standard macOS
    /// About layout at 2x. Its height follows its content.
    public enum About {
        /// The app icon in the left column, vertically centred on the content.
        public static let icon: CGFloat = 136
        /// The window's content width.
        public static let width: CGFloat = 528
        /// The space above the name; the content runs under the transparent
        /// title bar, so this is measured from the window's top edge.
        public static let top: CGFloat = Space.xxl
        /// The leading margin before the icon and the gap between the icon
        /// and the right column.
        public static let leading: CGFloat = Space.huge
        public static let columnGap: CGFloat = Space.huge
        /// The trailing and bottom margins around the button row.
        public static let trailing: CGFloat = Space.xxl
        public static let bottom: CGFloat = Space.xxl
        /// The large gap between the version lines and the paragraph.
        public static let versionToText: CGFloat = 40
        /// The gap between the paragraph and the button row.
        public static let textToButtons: CGFloat = Space.xxxl
        /// The paragraph's wrapping width. It wraps the description and the
        /// copyright to exactly three lines.
        public static let textWidth: CGFloat = 268
        /// The paragraph's line count at `textWidth`.
        public static let textLines = 3
    }

    // MARK: Glass modal

    /// The floating glass modal shared by quick connect, the command palette
    /// and the rename prompt.
    public enum Modal {
        /// The list modal's width, on the 4 pt grid. The quick-connect hint,
        /// a typical destination and a command with its shortcut fit on one
        /// line.
        public static let width: CGFloat = 476
        /// A text prompt is narrower than the list modal: a title, one field
        /// and two buttons.
        public static let promptWidth: CGFloat = 340
        /// The session rename panel is the list modal's narrower sibling at
        /// the same anchored origin. Three quarters of its width leaves the
        /// field and one recommendation row on one line with room to breathe.
        public static let renameWidth: CGFloat = width * 0.75
        /// Gap between the key window's titlebar and an anchored list modal.
        public static let topOffset: CGFloat = 60
    }

    // MARK: Command palette

    public enum Palette {
        public static let width: CGFloat = Modal.width
        /// The most result rows the panel shows at once. The list scrolls
        /// with the system scroller after this; the panel height follows this
        /// count and the search row.
        public static let visibleRows = 8
        public static let topOffset: CGFloat = Modal.topOffset
    }

    // MARK: Quick connect

    public enum QuickConnect {
        public static let width: CGFloat = Modal.width
        public static let topOffset: CGFloat = Modal.topOffset
    }

    // MARK: Find

    public enum Find {
        /// The find bar's widest allowed width.
        public static let barWidth: CGFloat = 304
        /// The search field's minimum width before the bar grows.
        public static let fieldMinWidth: CGFloat = 180
        /// The bar's height. The bar is one capsule, so its corner radius is
        /// half of this.
        public static let barHeight: CGFloat = 32
        /// The count's fixed width, so a change from 0/0 to 12/48 never moves
        /// the bar.
        public static let countWidth: CGFloat = 44
        /// One symbol button's square, which keeps its circular hover round.
        public static let controlSize: CGFloat = 22
        /// Opacity of the paper laid over the whole terminal while find is
        /// open.
        public static let dimAlpha: CGFloat = 0.35
        /// Opacity of a match's outline in the pane controls' rest grey.
        public static let matchAlpha: CGFloat = 0.25
        /// Opacity of the current match's outline in the same grey.
        public static let currentMatchAlpha: CGFloat = 0.4
        /// Corner radius of a match's highlight.
        public static let matchRadius: CGFloat = 5
        /// The match outline's thickness: half a point, so it stays a hairline
        /// next to the 11 pt controls it matches.
        public static let matchBorderWidth: CGFloat = 0.5
    }

    // MARK: Toast

    public enum Toast {
        /// The narrowest a toast may be, so a short message still reads as one
        /// system surface.
        public static let minWidth: CGFloat = 320
        /// The widest a toast may grow; its title and subtitle truncate at
        /// their tails and keep the full text in the tooltip.
        public static let maxWidth: CGFloat = 480
        /// How long an ordinary connection may take before its progress toast
        /// appears. A fast start shows nothing.
        public static let connectingDelay: TimeInterval = 1
    }

    // MARK: Motion

    public struct Motion: Sendable {
        public let duration: TimeInterval
        public let timing: CAMediaTimingFunctionName

        public var timingFunction: CAMediaTimingFunction { CAMediaTimingFunction(name: timing) }

        public static let hover = Motion(duration: 0.12, timing: .easeOut)
        public static let overlay = Motion(duration: 0.20, timing: .easeInEaseOut)
        /// Structural changes such as a split appearing or closing. The
        /// duration is the spring's perceptual pace; it settles a little
        /// longer, with no bounce.
        public static let structural = Motion(duration: 0.24, timing: .easeInEaseOut)
        /// Focus moving between panes.
        public static let focus = Motion(duration: 0.15, timing: .easeInEaseOut)
        /// How far a closing card contracts toward its centre before it
        /// finishes fading. Small: the siblings carry the motion.
        public static let cardCloseScale: CGFloat = 0.94

        /// Zero when Reduce Motion is on, so callers never branch.
        @MainActor public var effectiveDuration: TimeInterval {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : duration
        }
    }

    // MARK: Settings shell

    /// The Settings window's measured shell and its tone derivation. Every
    /// metric is from the native Settings frame at 2×; the tones derive from
    /// the effective terminal palette background so the chrome follows the
    /// theme, the appearance and the system accessibility settings.
    public enum Settings {
        /// The search field's frame: top edge from the window, width and
        /// height, and the inset from each sidebar edge. `searchFieldHeight`
        /// is the native large search field's own height, shared by the
        /// sidebar search and the Shortcuts filter so both render equal.
        public static let searchTop: CGFloat = 64
        public static let searchWidth: CGFloat = 194
        public static let searchFieldHeight: CGFloat = 29
        public static let searchInset: CGFloat = 10
        /// The gap from the search field to the Server status row, the status
        /// row's height, and the gap on to the first group.
        public static let searchToStatus: CGFloat = 13.5
        public static let statusRowHeight: CGFloat = 40
        public static let statusToGroup: CGFloat = 12
        /// The status row's icon leading inset, icon side and text gap.
        public static let statusLeading: CGFloat = 15
        public static let statusTextGap: CGFloat = 8.5
        /// A row's text leading edge from the sidebar edge and the gap after
        /// its tile. Both are measured from the row fill's leading edge at 10.
        public static let rowTextLeading: CGFloat = 43.5
        public static let rowTileGap: CGFloat = 7.5
        /// The selection fill's inset from the sidebar edge and its height.
        public static let selectionInset: CGFloat = 10
        public static let selectionHeight: CGFloat = 31
        /// The status row's fill is as tall as its 28 pt icon plus the same
        /// 5 pt gap above, below and to the left, as the owner's rule asks.
        public static let statusSelectionHeight: CGFloat =
            Size.settingsStatusTile + 2 * (statusLeading - selectionInset)
        public static let selectionRadius: CGFloat = 8
        /// The gap between two sidebar groups.
        public static let groupGap: CGFloat = 13
        /// The tile's corner radius and symbol size. The glyph starts at 13 pt
        /// and `tileSymbolScale` puts each symbol at a measured whole 0.5 pt
        /// size, so its frame lands on whole pixels at 2×.
        public static let tileRadius: CGFloat = 5
        public static let tileSymbol: CGFloat = 13
        /// The Terminal prompt's text-frame insets inside the tile. The ink
        /// sits one fifth of the tile in from the leading and top edges, as
        /// the macOS Terminal icon places it; the top value subtracts the
        /// monospaced line box's lead above the glyph, so the two visible
        /// insets come out equal at whole pixels.
        public static let tilePromptLeading: CGFloat = 3
        public static let tilePromptTop: CGFloat = 0
        /// A tile's hairline inner stroke, so the tile separates from the
        /// sidebar, and its white alpha.
        public static let tileStroke: CGFloat = 0.5
        public static let tileStrokeAlpha: CGFloat = 0.18
        /// The colour tile's vertical ramp: the top lifts 18 % toward white
        /// and the bottom sinks 14 % toward black, so every family keeps a
        /// 25–45 level green step and the tile reads as one smooth Apple tile
        /// rather than a wash.
        public static let tileColourLift: CGFloat = 0.18
        public static let tileColourShade: CGFloat = 0.14
        /// The dark icon style's near-black tile, measured from the system's
        /// own dark icon style at 2×: #202022 at the top to #151617 at the
        /// bottom. A tile is a fixed object, so these do not follow the
        /// window appearance.
        public static var tileDarkTop: NSColor { NSColor(white: 0.126, alpha: 1) }
        public static var tileDarkBottom: NSColor { NSColor(white: 0.086, alpha: 1) }
        /// The dark tile's rim: white 22 % at the top, fading to 6 % at the
        /// bottom, as the system's dark icon style draws it.
        public static let tileDarkRimTop: CGFloat = 0.22
        public static let tileDarkRimBottom: CGFloat = 0.06
        /// The dark icon style's glyphs: the family colour's dark-appearance
        /// value, because the tile is near-black in both window appearances.
        /// The grey family lifts 55 % toward white and the graphite family
        /// uses white at 92 %.
        public static let tileDarkGreyLift: CGFloat = 0.55
        public static let tileDarkGraphiteAlpha: CGFloat = 0.92
        /// The colour tile's top and bottom stops, resolved for the window
        /// appearance so a light and a dark window each get their own ramp.
        public static func tileTop(_ colour: NSColor) -> NSColor {
            resolvedTileColour(colour) {
                $0.blended(withFraction: tileColourLift, of: .white) ?? $0
            }
        }

        public static func tileBottom(_ colour: NSColor) -> NSColor {
            resolvedTileColour(colour) {
                $0.blended(withFraction: tileColourShade, of: .black) ?? $0
            }
        }

        /// The dark-appearance value of a family colour, for a glyph on a
        /// near-black tile that is dark in both window appearances.
        public static func tileDarkGlyph(_ colour: NSColor) -> NSColor {
            var resolved: NSColor?
            NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
                resolved = colour.usingColorSpace(.sRGB)
            }
            return resolved ?? colour
        }

        public static var tileDarkGreyGlyph: NSColor {
            tileDarkGlyph(.systemGray).blended(
                withFraction: tileDarkGreyLift,
                of: .white
            ) ?? .white
        }

        public static var tileDarkGraphiteGlyph: NSColor {
            NSColor(white: 1, alpha: tileDarkGraphiteAlpha)
        }

        private static func resolvedTileColour(
            _ colour: NSColor,
            _ transform: @escaping (NSColor) -> NSColor
        ) -> NSColor {
            NSColor(name: nil) { appearance in
                var transformed: NSColor?
                appearance.performAsCurrentDrawingAppearance {
                    transformed = transform(colour)
                }
                return transformed ?? colour
            }
        }
        /// The one interactive part of a navigation row: a 24 pt circular
        /// chevron button with a circular hover and press fill.
        public static let chevronTarget: CGFloat = 24
        public static let chevronGlyph: CGFloat = 12
        public static var chevronHover: NSColor { .quaternarySystemFill }
        public static var chevronPressed: NSColor { .tertiarySystemFill }
        /// The sidebar divider's separator alpha. In dark the in-card row
        /// separators resolve to about #1E1E1E, and one 0.5 pt line at the
        /// dark alpha lands on the same value. In light the sidebar sits about
        /// 16 levels below the card, so the light alpha keeps the same 11-level
        /// step below its own surface instead of a value that is not visible.
        public static let settingsDividerAlphaDark: CGFloat = 0.15
        public static let settingsDividerAlphaLight: CGFloat = 0.40
        /// The Settings window's neutral control tint. Segmented selections,
        /// sliders and keyboard focus are graphite, not the accent blue, as
        /// the measured window shows.
        public static var controlTint: NSColor { .systemGray }
        /// A switch's ON tint: the system accent in the light appearance,
        /// which respects the user's accent and Increase Contrast, and the
        /// graphite `controlTint` in dark. The OFF track and knob stay the
        /// native control's.
        public static func switchTint(dark: Bool) -> NSColor {
            dark ? controlTint : .controlAccentColor
        }
        /// The Pane spacing picker. AppKit's large segmented control is 28 pt
        /// tall, and the one-line row's content is 25 pt, so without help the
        /// row would grow to 42 pt and break the measured 39 pt rhythm around
        /// it. The picker's row absorbs the 3 pt overflow, 1.5 pt at each edge,
        /// out of the row's own padding.
        public enum Segmented {
            public static let rowCompensation: CGFloat = 1.5
        }
        /// The trailing toolbar control's square, and the pane title's offset
        /// from the sidebar edge.
        public static let toolbarControl: CGFloat = 36
        public static let toolbarTitleLeading: CGFloat = 95
        /// The content's first card top and its insets from the sidebar and the
        /// window's trailing edge.
        public static let cardTop: CGFloat = 64
        /// The grouped form's own top inset is measured at 20 pt; the form
        /// content starts 12 pt below the toolbar, so the form removes 8 pt to
        /// put the first card top at `cardTop`.
        public static let formTopCorrection: CGFloat = 9
        public static let cardLeading: CGFloat = 21
        public static let cardTrailing: CGFloat = 20
        /// A row's text inset inside a card.
        public static let cardRowInset: CGFloat = 10
        /// A row's vertical inset inside a card. The measured one-line row is
        /// 38 pt and the two-line row 45 pt: the system's 16 pt title-plus-body
        /// block plus this inset either side, and a 24 pt control plus the same.
        public static let rowInsetVertical: CGFloat = 7
        /// The system grouped form row inset. The measured row is three points
        /// shorter, so each kit row removes the difference from its content.
        public static let systemRowInsetVertical: CGFloat = 10
        /// The measured label block inside a row: one line and two lines.
        public static let rowContentHeight: CGFloat = 25
        public static let rowContentHeightTwoLine: CGFloat = 31
        /// The Shortcuts filter field's edge, focus ring and fill. The field
        /// spans the card width, draws one 1 pt edge in the separator tone,
        /// and shows a graphite ring while editing instead of the accent
        /// focus ring. The ring is 3 pt and hugs the edge with no gap.
        public static let filterEdge: CGFloat = 1
        public static let filterFocusRing: CGFloat = 3
        public static let filterFocusRingAlpha: CGFloat = 0.36
        public static var filterEdgeColour: NSColor { .separatorColor }
        public static var filterFill: NSColor { .controlBackgroundColor }
        /// The distance from a section header's baseline to its card.
        public static let sectionHeaderGap: CGFloat = 18
        /// The navigation row's icon column keeps its measured 20 pt frame.
        public static let helpSymbol: CGFloat = 20
        /// The info button uses the body glyph size. Every Settings info
        /// button is the same control, size and tone. Its popover and the
        /// copy capsule follow the measured target.
        public static let infoSymbol: CGFloat = 16
        public static let helpPopoverWidth: CGFloat = 240
        public static let copyButtonWidth: CGFloat = 36
        public static let copyButtonHeight: CGFloat = 24
        /// How long the copy button shows its checkmark.
        public static let copyFeedback: TimeInterval = 1.2
        /// The status header row's icon and badge.
        public static let statusHeaderIcon: CGFloat = 32
        public static let statusHeaderBadge: CGFloat = 12
        /// The tile picker's tile and its caption. The target's scheme tiles
        /// are 100 x 70 pt with a 16 pt gap and an 18 pt gutter either side
        /// of the divider between groups. The selected ring adds 6 pt outside
        /// the tile, and the group label and the caption each clear the
        /// ring's outer edge by 8 pt, measured in the 2x render. Both gaps
        /// subtract the text's own ink inset, so the clearance is the visible
        /// distance rather than the frame distance.
        public static let pickerTileWidth: CGFloat = 100
        public static let pickerTileHeight: CGFloat = 70
        public static let pickerTileGap: CGFloat = 16
        public static let pickerGroupGap: CGFloat = 18
        public static let pickerTileRadius: CGFloat = 12
        public static let pickerRingWidth: CGFloat = 3
        public static let pickerRingGap: CGFloat = 3
        /// The selected tile ring: the system accent in the light appearance,
        /// which respects the user's accent and Increase Contrast, and the
        /// measured `secondaryLabelColor` graphite in dark.
        public static func pickerRing(dark: Bool) -> NSColor {
            dark ? .secondaryLabelColor : .controlAccentColor
        }
        public static let pickerLabelClearance: CGFloat = 8
        public static let pickerCaptionClearance: CGFloat = 8
        /// A 13 pt label's ink sits 3 pt above its text frame's bottom and a
        /// caption's ink 3.5 pt below its frame's top; measured at 2x from a
        /// label without descenders and a caption whose tops sit on the cap
        /// height.
        public static let pickerLabelInkInset: CGFloat = 3
        public static let pickerCaptionInkInset: CGFloat = 3.5
        /// Group label frame to tile top: ring width + gap + clearance, less
        /// the label's ink inset.
        public static var pickerLabelGap: CGFloat {
            pickerRingWidth + pickerRingGap + pickerLabelClearance - pickerLabelInkInset
        }
        /// Tile frame bottom to caption frame top: the same derivation below
        /// the tile.
        public static var pickerCaptionGap: CGFloat {
            pickerRingWidth + pickerRingGap + pickerCaptionClearance - pickerCaptionInkInset
        }
        /// The tile gradient's lift toward white at its top edge.
        public static let tileGradientLift: CGFloat = 0.16
        /// The near-black tile's white value, the same in both appearances.
        public static let tileDark: CGFloat = 0.13
        /// The alpha of the sidebar tint over the behind-window material. Over
        /// a dark desktop it settles the measured tone; both appearances step
        /// 0.10 more opaque than before so the desktop shows through less.
        public static let sidebarTintAlphaDark: CGFloat = 0.95
        public static let sidebarTintAlphaLight: CGFloat = 0.80
        /// The selected and hovered row overlays. White in dark, black in
        /// light; Increase Contrast strengthens the selection.
        public static let selectionAlphaDark: CGFloat = 0.033
        public static let selectionAlphaLight: CGFloat = 0.055
        public static let selectionAlphaIncreaseContrast: CGFloat = 0.10
        public static let hoverAlphaDark: CGFloat = 0.016
        public static let hoverAlphaLight: CGFloat = 0.028
        /// The shell tones as fractions of the palette background. Dark darkens
        /// the background for the content base and lifts each surface from it;
        /// light mirrors the system light grouped look.
        public static let darkContentBlacken: CGFloat = 0.50
        public static let darkSidebarLift: CGFloat = 0.017
        public static let darkCardLift: CGFloat = 0.030
        public static let darkSearchLift: CGFloat = 0.070
        public static let darkFieldLift: CGFloat = 0.085
        public static let darkControlLift: CGFloat = 0.079
        public static let lightContentBlacken: CGFloat = 0.045
        public static let lightSidebarBlacken: CGFloat = 0.085
        public static let lightCardLift: CGFloat = 0.85
        public static let lightSearchBlacken: CGFloat = 0.060
        public static let lightFieldBlacken: CGFloat = 0.030
        public static let lightControlBlacken: CGFloat = 0.080

        /// The shell surfaces. They resolve from the terminal palette's
        /// background for the appearance, so a theme or appearance change is
        /// one redraw and Increase Contrast keeps the text legible. The
        /// content base is darkened once; every other tone is lifted from that
        /// base, which is how the native frame reads: sidebar, card, search and
        /// fields are steps above the content.
        public enum Surface {
            public enum Tone: Sendable {
                case content
                case sidebar
                case card
                case selection
                case hover
                case searchField
                case field
                case control
            }

            /// The palette background resolved for the appearance. The palette
            /// itself is the same one the terminal and its preview use.
            public static func paletteBackground(dark: Bool) -> NSColor {
                let variant: TerminalThemeVariant = dark ? .dark : .light
                let background = TerminalTheme.palette(for: variant).background
                return NSColor(
                    srgbRed: CGFloat(background.red),
                    green: CGFloat(background.green),
                    blue: CGFloat(background.blue),
                    alpha: 1
                )
            }

            /// A resolved tone. Selection and hover are overlays and carry
            /// their own alpha. `tinted` false follows `window.tintWithTheme =
            /// false`: the neutral system grouped surfaces replace the
            /// palette-derived tones.
            public static func resolve(_ tone: Tone, dark: Bool, tinted: Bool = true) -> NSColor {
                guard tinted else { return neutral(tone) }
                let base = contentBase(dark: dark)
                let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
                switch tone {
                case .content:
                    return base
                case .sidebar:
                    return dark
                        ? blended(base, darkSidebarLift, .white)
                        : blended(base, lightSidebarBlacken, .black)
                case .card:
                    return blended(base, dark ? darkCardLift : lightCardLift, .white)
                case .searchField:
                    return dark
                        ? blended(base, darkSearchLift, .white)
                        : blended(base, lightSearchBlacken, .black)
                case .field:
                    return dark
                        ? blended(base, darkFieldLift, .white)
                        : blended(base, lightFieldBlacken, .black)
                case .control:
                    return dark
                        ? blended(base, darkControlLift, .white)
                        : blended(base, lightControlBlacken, .black)
                case .selection:
                    let alpha = increaseContrast
                        ? selectionAlphaIncreaseContrast
                        : (dark ? selectionAlphaDark : selectionAlphaLight)
                    return (dark ? NSColor.white : NSColor.black).withAlphaComponent(alpha)
                case .hover:
                    return (dark ? NSColor.white : NSColor.black)
                        .withAlphaComponent(dark ? hoverAlphaDark : hoverAlphaLight)
                }
            }

            /// The system grouped look, used when theme tinting is off.
            private static func neutral(_ tone: Tone) -> NSColor {
                switch tone {
                case .content: .windowBackgroundColor
                case .sidebar: .underPageBackgroundColor
                case .card: .controlBackgroundColor
                case .selection: .unemphasizedSelectedContentBackgroundColor
                case .hover: .quaternarySystemFill
                case .searchField: .controlBackgroundColor
                case .field: .textBackgroundColor
                case .control: .controlBackgroundColor
                }
            }

            private static func contentBase(dark: Bool) -> NSColor {
                blended(
                    paletteBackground(dark: dark),
                    dark ? darkContentBlacken : lightContentBlacken,
                    .black
                )
            }

            /// Interpolates the sRGB components by hand. AppKit's
            /// `blended(withFraction:of:)` moves through a different space and
            /// does not give the measured step, as the tone checks show.
            private static func blended(
                _ base: NSColor,
                _ fraction: CGFloat,
                _ target: NSColor
            ) -> NSColor {
                guard let resolved = base.usingColorSpace(.sRGB),
                      let other = target.usingColorSpace(.sRGB)
                else { return base }
                let f = min(max(fraction, 0), 1)
                return NSColor(
                    srgbRed: resolved.redComponent * (1 - f) + other.redComponent * f,
                    green: resolved.greenComponent * (1 - f) + other.greenComponent * f,
                    blue: resolved.blueComponent * (1 - f) + other.blueComponent * f,
                    alpha: 1
                )
            }
        }
    }

    // MARK: Settings — Terminal

    /// The Terminal pane's measured layout. The four typography columns are
    /// the macOS System Settings grouped-form convention: a label above a
    /// native control, each column separated by the system divider. The widths
    /// are measured from the 2× target at the default window size.
    public enum SettingsTerminal {
        /// The space either side of a column divider, and between the label
        /// and its control.
        public static let columnGap: CGFloat = 12
        public static let columnLabelGap: CGFloat = 8
        public static let styleWidth: CGFloat = 180
        public static let sizeWidth: CGFloat = 100
        /// The Weight pop-up's column is its box; the target leaves no dead
        /// space between the box and the following divider.
        public static let weightWidth: CGFloat = 80
        public static let lineHeightWidth: CGFloat = 128
        /// Every column's control is 23 pt tall, measured from the target's
        /// 2× crop (46 px), so the four controls share one bottom baseline.
        public static let controlHeight: CGFloat = 23
        /// The borderless Font style pop-up draws its title about 4 pt from
        /// its own frame, so 5 pt of leading padding yields the measured 9 pt
        /// title inset (9 − 4).
        public static let stylePopUpInset: CGFloat = 5
        /// AppKit insets the pop-up's chevron about 6.5 pt from its own
        /// trailing edge; 1.5 pt of padding puts its ink 8 pt from the box,
        /// as measured in the target.
        public static let stylePopUpTrailingInset: CGFloat = 1.5
        /// The field's edge, drawn only under Increase Contrast; the at-rest
        /// fill has no border.
        public static let fieldBorderWidth: CGFloat = 1
        /// The preview paper inside the typography card: the native grouped
        /// card radius, a quiet edge and the card's own inset.
        public static let previewRadius: CGFloat = 10
        public static let previewBorder: CGFloat = 1
        public static let previewBorderAlpha: CGFloat = 0.45
        public static let previewInset: CGFloat = 10
        public static let previewPadding: CGFloat = 10
        /// The preview paper is the Settings content base, stepped darker in
        /// the dark appearance: the target's preview measures three levels
        /// below its card (#131313 against #161616). It follows the derived
        /// surface, so a theme, appearance or Increase Contrast change moves
        /// it with the rest of the window. The sample text still uses the
        /// effective terminal palette.
        public static let previewDarkStep: Double = 0.012
        /// The extra leading a positive line-height setting adds between the
        /// preview's three lines, as a share of the font size.
        public static let previewLineHeightShare: CGFloat = 0.2
        /// The cursor preview's one line, and its drawing inset. The cursor's
        /// shape, size and colour come from the terminal's own geometry and
        /// palette, so no preview-only drawing sizes live here.
        public static let cursorPreviewPadding: CGFloat = 12
        /// How long the preview's cursor holds one phase, in seconds. The
        /// speeds match `TerminalCursorBlinkTiming`; the preview is chrome, so
        /// it reads the terminal's own tokens instead of inventing new ones.
        public static func blinkPeriod(_ speed: TerminalCursorBlinkSpeed) -> TimeInterval {
            speed.periods.on
        }
    }

    // MARK: Settings — Remote Hosts

    /// The Remote Hosts pane's measured rows and its live status mark. The
    /// capture's two-line row is 52 pt: a 32 pt text block and 10 pt either
    /// side, with the card's own 10 pt text inset.
    public enum SettingsRemoteHosts {
        /// The connection dot at the globe's top-right.
        public static let statusDot: CGFloat = Size.settingsStatusDot
        /// The globe glyph, and the box it occupies before its dot.
        public static let globeSymbol: CGFloat = 20
        public static let globeFrame: CGFloat = 20
        /// The drag handle's glyph.
        public static let dragSymbol: CGFloat = 16
        /// The two-line row, measured from the 2× frame. The grouped form's
        /// own 10 pt insets make a 32 pt text block this height.
        public static let rowHeight: CGFloat = 52
        /// The connecting dot's pulse.
        public static let pulsePeriod: TimeInterval = 0.9
        public static let pulseLowOpacity: CGFloat = 0.35
        /// The info popover's content width.
        public static let infoPopoverWidth: CGFloat = 260
        /// The native edit sheet's width.
        public static let editSheetWidth: CGFloat = 420
    }

    // MARK: Settings — Notifications

    /// The Notifications page's measured controls. The position picker is the
    /// one custom control: a 96 × 52 pt mini window with a hairline edge,
    /// three traffic-light dots and two rows of three toast-shaped capsules.
    /// Its fills are the system fill tones and the derived Settings surfaces,
    /// so a theme or appearance change moves it with the rest of the window.
    /// The state rows use a 24 pt continuous squircle with a vertical system
    /// gradient and a 14 pt white SF Symbol, the native Settings list glyph.
    public enum SettingsNotifications {
        public static let positionRadius: CGFloat = 8.5
        public static let positionBorderWidth: CGFloat = 1
        public static let positionInset: CGFloat = 7
        public static let positionSlotWidth: CGFloat = 24
        public static let positionSlotHeight: CGFloat = 10
        public static let positionSlotGap: CGFloat = 5
        public static let positionRowGap: CGFloat = 10
        public static let positionTopInset: CGFloat = 15
        public static let positionCheckSymbol: CGFloat = 8
        public static let positionDot: CGFloat = 2.5
        public static let positionDotGap: CGFloat = 1.5
        public static let positionDotInset: CGFloat = 6
        public static let positionDotOpacity: CGFloat = 0.72
        /// The frame derives from the parts, so the window can never disagree
        /// with its slots: three slots and two gaps inside side insets, and
        /// two rows plus their gap between the top inset and the bottom inset.
        public static var positionWidth: CGFloat {
            positionInset * 2 + positionSlotWidth * 3 + positionSlotGap * 2
        }
        public static var positionHeight: CGFloat {
            positionTopInset + positionSlotHeight * 2 + positionRowGap + positionInset
        }
        /// The selected capsule's standard spring, held still under Reduce
        /// Motion.
        public static let positionSelectionResponse: TimeInterval = 0.28
        public static let positionSelectionDamping: CGFloat = 0.72
        public static let stateGlyph: CGFloat = 24
        public static let stateGlyphRadius: CGFloat = 6
        public static let stateSymbol: CGFloat = 14
        public static let stateGlyphLift: CGFloat = 0.18
        /// How many ticks the native volume slider draws, and its track's
        /// measured width and height.
        public static let volumeMarks: Int = 10
        public static let volumeSliderWidth: CGFloat = 150
        public static let volumeSliderHeight: CGFloat = 24
    }

    // MARK: Helpers

    /// One plain `separatorColor` hairline around a comfortable pane card,
    /// wider and stronger with Increase Contrast. Pass `showsEdge` false in
    /// compact spacing, where the split view draws the one divider between
    /// flush panes, and on macOS 26 and later where system glass draws its own
    /// edge.
    @MainActor
    public static func applyPaneEdge(
        to view: NSView,
        showsEdge: Bool = true,
        increaseContrast: Bool = false
    ) {
        WorkspacePaneEdgeRenderer.apply(
            to: view,
            style: edgeStyle,
            showsEdge: showsEdge,
            increaseContrast: increaseContrast
        )
    }

    private static var edgeStyle: WorkspacePaneEdgeStyle {
        WorkspacePaneEdgeStyle(
            width: Line.paneEdge,
            color: .separatorColor,
            increaseContrastWidth: Line.paneEdgeIncreaseContrast,
            increaseContrastColor: Line.paneEdgeIncreaseContrastColor
        )
    }
}
