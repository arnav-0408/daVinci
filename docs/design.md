# Design

The UI contract for the macOS app: surfaces, metrics, type, materials and
motion. A UI change that does not follow it is not ready. The values live in
[`DesignTokens.swift`](../macos/Sources/DaVinciKit/Design/DesignTokens.swift);
[`scripts/design-lint`](../scripts/design-lint) enforces the banned patterns.
The reasons are recorded in [decisions](decisions.md) D34–D38, D45, D47, D78–D82.

## 1. Rules

1. **Use the system control first.** `NSButton`, `NSTextField`, `NSSearchField`,
   `NSSegmentedControl`, `NSTableView`, `NSMenu`, `NSPanel`, `NSToolbarItem`,
   SwiftUI `Form`/`List`/`LabeledContent`/`Toggle`. Reach for a custom `NSView`
   only when AppKit has no public control for the job.
2. **Custom drawing is allowed only for surfaces AppKit does not provide:**
   the terminal grid. Splits are a real `NSSplitView` tree, not a custom
   layout. It must use system materials, semantic colours, the type scale
   below, and tokens for every number.
3. **No magic numbers.** Font size, spacing, radius, height, alpha and colour
   come from `DesignTokens.swift`. If a value is missing, add a token and a
   line here in the same PR.
4. **Comfortable pane cards are system Liquid Glass on macOS 26 and later.**
   The window base is a system material behind the content, so it takes the
   wallpaper tint, and the gap around the cards matches it. The material sits
   at `Surface.windowBaseAlpha` over the window's `Surface.window` base so the
   gap takes the measured token tone while keeping a little wallpaper tint. On
   macOS 26 and later each comfortable card's surface is the system
   `NSGlassEffectView` through `GlassSurface`: the header and body go in
   `contentView`, the card's corner radius in `cornerRadius`, the paper tint at
   `Glass.paneTintAlpha` in `tintColor`, and clear glass in both appearances so
   the tint carries the paper without a light-style halo over the gap. AppKit
   draws the glass, its edge, its highlight and the light; the card adds no
   layer, gradient, rim, highlight, shadow or border on top. The owner accepts
   the system's own non-key window appearance (D80).
   **Paper** is the opaque alternative. On releases below macOS 26, and in
   Paper, Reduce Transparency and Increase Contrast, the card uses paper over
   the behind-window `NSVisualEffectView` with `Glass.paneFallbackMaterial`,
   blending `.behindWindow`, pinned `.active`, and at most one plain
   `separatorColor` hairline (`Line.paneEdge`), wider and stronger under
   Increase Contrast. Compact cards are square, share the split view's one
   `Line.compactDivider` hairline and draw no edge or glass of their own. No
   hand-drawn glass, gradient, rim, highlight, shadow or second line.
5. **Concentric corners.** On macOS 27 and later a pane card asks AppKit for a
   container-concentric radius with `Radius.pane` as the minimum. Earlier
   systems use `Radius.pane`.
6. **Semantic colours only.** `labelColor`, `secondaryLabelColor`,
   `tertiaryLabelColor`, `separatorColor` (never re-alpha'd),
   `controlAccentColor`, `selectedContentBackgroundColor`,
   `unemphasizedSelectedContentBackgroundColor`, `textBackgroundColor`. No
   `NSColor(white:alpha:)` in chrome. Settings never uses the blue accent for
   a selected row; in the light appearance the selected tile ring and switch
   ON state use `controlAccentColor`, and the sidebar category tints are only
   the tiles below.
7. **Dynamic colours stay dynamic.** Never take `.cgColor` of a dynamic
   `NSColor` outside `effectiveAppearance.performAsCurrentDrawingAppearance`.
8. **Liquid Glass is the functional layer.** Floating controls and overlays use
   `NSGlassEffectView` with its `contentView` set, through `GlassSurface`.
   Glass is never a sibling behind content. Comfortable pane cards are the one
   content-layer glass: on macOS 26 and later they use the same system
   `NSGlassEffectView` with their header and body as `contentView`, clear
   glass in both appearances and the paper tint in `tintColor` (rule 4, D80,
   D82), so AppKit draws the edge, the highlight and the light, and the
   measured tint keeps text at 7:1 (section 2). Never add layers on top of the glass. Floating overlays and the pane
   fallback below macOS 26 use `NSVisualEffectView` with a semantic material.
   The pane header controls are plain buttons on the pane paper, not glass and
   not a capsule.
9. **No decorative colour.** Colour comes from the accent, the Settings
   category tiles, connection status dots, program icons and terminal content.
   Chrome is otherwise monochrome.
10. **Motion is quiet.** 0.15–0.25 s perceived pace. Hover and pressed feedback
    uses `Motion.hover`; a structural split or close uses the system spring
    with zero bounce at `Motion.structural`. No scaling from 0.92 and no
    flashy springs. Reduce Motion keeps a plain cross-fade and drops every
    frame motion.
11. **Every UI PR attaches evidence:** `scripts/design-shot` renders in light
    and dark at 2× (before and after when chrome changed) and the
    `scripts/design-ax` results for the live window. Add a real window capture
    when Screen Recording is available.
12. **Do not copy another product's layout.** Apple's patterns are the
    reference. See [originality](../CONTRIBUTING.md#originality).
13. **AppKit owns its own views.** Customise AppKit parts through their public
    properties and layout guides, never their view hierarchy. Do not move,
    re-parent, hide or look up by class name the standard window buttons, the
    title-bar container or toolbar internals. No private API. The standard
    buttons stay where AppKit puts them; an empty unified toolbar places them
    and the panes adapt to their measured frame.
14. **Focus is always visible.** In dark the focused paper is
    `Surface.paneFocused`, the pane paper shaded deeper by `Focus.shadeDark`;
    in light it is the clean system paper (`Focus.shadeLight` 0). When two or
    more panes are visible, unfocused panes carry `Focus.veil` at
    `Focus.inactiveDim` (setting "Dim inactive panes", on by default; dark
    keeps `Focus.veilDarkShare` of it), so they read lighter in dark and greyer
    in light: the focused pane is the deepest in dark (1–2 levels) and the
    brightest in light (3–4 levels). Their cursor is a hollow block. A single pane and the focused pane
    never dim. When the window isn't key, every cursor is hollow.
15. **Menus and the catalogue own commands.** Every real command has a menu
    item and a shortcut-catalogue entry. Defaults are unique. A recorded
    binding wins and the menu shows the live chord; an unbound action shows
    None. Never add an action without a handler.
16. **Settings are real.** A control appears only when it reads and writes a
    config key the app uses and applies live. Appearance and theme import are
    one card, in Interface. Do not add placeholder panes, disabled features or
    a control for a feature the app does not have.

## 2. Tokens

### Surfaces

Chrome uses the system surface colours, so light and dark, Increase Contrast,
the accent and key-window state apply without a token per appearance.

| Token | Colour | Use |
|---|---|---|
| `Surface.window` | dark: `NSColor.underPageBackgroundColor` stepped 12% toward black by `Tone.darkGapBlend`; light: the selected-content grey lifted 66% toward the system paper | the window base and the gap between panes; it is the tone the behind-window material resolves to |
| `Surface.windowBaseAlpha` | 0.15 | the behind-window material's alpha over `Surface.window`, so the gap takes the token tone while keeping a little wallpaper tint |
| `Surface.pane` | light: `NSColor.textBackgroundColor`; dark: `Tone.panePaper` with its 15% step toward black | a pane card's paper and the terminal paper |
| `Surface.paneFocused` | dark: `Surface.pane` shaded toward black by `Focus.shadeDark`; light: the clean `NSColor.textBackgroundColor` | the focused pane's paper; the other panes keep the plain paper and, in light, the unfocused veil |
| `Surface.paneGlassTint` | 0.80 | Glass paper alpha over the behind-window pane material below macOS 26 and in the pre-26 fallback; glyphs stay opaque |
| `Surface.overlay` | `NSColor.windowBackgroundColor`, `Tone.darkened` | popover/panel base |

On macOS 26 and later, a comfortable Glass card's header and body sit inside
the system `NSGlassEffectView`, which applies the paper tint at
`Glass.paneTintAlpha` (0.49); the system draws the glass and its edge. Below
macOS 26 and in the pre-26 fallback, the card's header and body sit above one
paper layer at `Surface.paneGlassTint` (0.80), and the layer below it is the
behind-window material. In Paper, the paper is opaque. Reduce Transparency and
Increase Contrast use Paper. 0.80 is 10% more translucent than the previous
0.90 and still measured: the default text keeps 7:1 over the darkest and the
brightest test backdrop (section 7), and the material's backdrop shift stays
visible. The system glass tint at 0.49 keeps the default text at 12.2:1 dark
and 11.3:1 light against the token window base. The
terminal's own palette still supplies cell colours, but the paper follows the
focus rules in the Panes recipe; the card sets it through
`TerminalView.surfaceColor`.

### Tone

The pane paper is the system text background in light, and the same paper
stepped 15 % toward black in dark (`Tone.darkSurfaceBlend`). The dark gap has
its own smaller step, `Tone.darkGapBlend` (12 %), so it sits just above the
unfocused paper instead of reading greyish. In light the window base lifts 66 %
of the way from the selected-content grey toward the system paper, so the gap
sits clearly below the panes, while the paper, the accent and the system label
colours stay put. The terminal's own selection and ANSI palette keep one measured scale so
terminal content stays legible on the paper.

| Token | Value | Use |
|---|---|---|
| `Tone.panePaper` | light: `NSColor.textBackgroundColor`; dark: the same, 15% toward black | the one paper the chrome and the terminal share |
| `Tone.darkSurfaceBlend` | 0.15 | the dark appearance's step toward black for the pane paper and the terminal paper |
| `Tone.darkGapBlend` | 0.12 | the dark appearance's smaller step toward black for the gap and window base, so the gap sits 1–2 levels above the unfocused paper |
| `Tone.darkModeScale` | 0.9 | the fraction the dark selection and ANSI palette keep after the step toward black |
| `Tone.darkened` | dynamic | resolves a semantic colour at the scale in dark only, for overlays and the terminal hover preview |
| `Tone.minimumTextContrast` | 4.5 | the AA floor the dark ANSI palette keeps against the paper |
| `Tone.lightTextSoftening` | 0.08 | the share of `labelColor`'s ink the default light terminal text gives up (through its alpha), for a soft near-black; 0 under Increase Contrast |
| `Tone.darkTextSoftening` | 0 | the same step in dark; the glass pane over a white backdrop leaves full `labelColor` only just above 7:1, so it moves only with `Surface.paneGlassTint` |

`Tone` lives in `TerminalTheme.swift` because `TerminalView` cannot see the
chrome tokens and both sides use the same value.
`DesignTokens.Surface.pane` is `Tone.panePaper`; `TerminalTheme.palette(for:)`
uses the same property for its background, so a program's colour query and the
card report one paper. The dark palette still scales its selection and ANSI
entries and lifts only the entries that would fall under
`minimumTextContrast`. Never paint a black veil over text to deepen it; the
paper itself is the tone.

### Glass

Glass is the functional layer. On macOS 26 and later a comfortable pane card is
the system `NSGlassEffectView`; below macOS 26 the same surfaces use a semantic
material. Neither path uses a hand-drawn rim, glow, gradient or second line.

| Token | Value | Use |
|---|---|---|
| `Glass.fallbackMaterial` | `NSVisualEffectView.Material.popover` | the pre-26 material behind floating overlays |
| `Glass.paneFallbackMaterial` | `NSVisualEffectView.Material.underWindowBackground` | the comfortable card's behind-window material below macOS 26 and in the pre-26 fallback; it samples behind the window like the window base, pinned `.active` |
| `Glass.sidebarMaterial` | `NSVisualEffectView.Material.sidebar` | every sidebar column, blending `.behindWindow` so the desktop shows through in light and dark |
| `Glass.paneTintAlpha` | 0.49 | the paper tint alpha in the system glass card's `tintColor` on macOS 26 and later |
| `Glass.paneFocusTintAlphaStep` | 0.03 | how much the focused card's glass tint alpha rises, so the focused card's tint stays deeper than an unfocused card's |

The system glass style is `.clear` in both appearances. Regular glass in
light draws a bright frosted fill plus a soft halo beyond the card bounds; with
the 6 pt gap the halos of neighbouring cards cover the backdrop and only the
rounded corners show it as grey wedges, and the paper tint and veil wash out to
white. Clear glass adds no halo, so the paper tint carries the tone and the
gap stays the window base from corner to corner (D82). The focused tint alpha
rises by `Glass.paneFocusTintAlphaStep`, and the unfocused veil greys the
unfocused panes in light. The live key-window composite on macOS 27 measures:
dark unfocused 34, focused 32, gap 36, header control glyphs peaking at 155;
light unfocused 252, focused 255, gap 244, with every corner notch matching the
gap. The 0.49 tint keeps the default text at 12.2:1 dark and 11.3:1 light
against the token base.

Below macOS 26, and in Paper, Reduce Transparency and Increase Contrast, the
card uses the behind-window material (or opaque paper) and draws one plain
`Line.paneEdge` (0.5 pt) `separatorColor` hairline on its clipped
continuous-corner layer; Increase Contrast widens it to
`Line.paneEdgeIncreaseContrast` (1 pt) in
`Line.paneEdgeIncreaseContrastColor`. No gradient, glow or second line is
drawn. Compact cards draw no edge at all: the split view's one divider is
their separation.

Measured in the offscreen render (`davinci-app-test --design`) with three panes
in the fallback path: in dark the window base is `#232323` (35 levels), the
unfocused paper `#191919` (25) and the focused paper `#181818` (24); the
rendered Glass fills are 26 focused and 27 unfocused, a 1-level step. In light
the window base is `#F3F3F3` (243), the pane paper and focused paper
`#FFFFFF` (255); the rendered Glass fills are 253 focused and 250 unfocused, a
3-level step. The rendered card-to-gap step is 8–9 levels in dark and 7–10 in
light. The plain hairline measures `#303030` (48) in dark at rest against
`#1A1A1A` (26) paper and `#232323` (35) backdrop (22 and 13 levels), and
`#E4E4E4` (228) in light against `#FDFDFD` (253) and `#F3F3F3` (243) (25 and
15 levels); in light plain `separatorColor` sits within a few levels of the
window base, so the hairline reads against the paper. With Increase Contrast
the hairline is 1 pt (2 px at 2×) in `#5A5A5A` / `#B6B6B6`: 66 and 55 levels
from paper and backdrop in dark, 72 and 61 in light.

The paper tint over a black and a white test backdrop in the fallback path is
`#131313` and `#464646` in dark, with the default text at 13.4:1 and 7.3:1;
in light it is `#CCCCCC` and `#FFFFFF`, at 8.6:1 and 11.7:1. Both backdrops
keep 7:1 with the 0.80 tint. The first text line's glyph top is 3 pt into its
cell, so it sits about 45 pt below the pane top with the 40 pt header in the
live window and the offscreen fixture.

### Fills

The system fills for pointer states. They differ from the pane paper in both
appearances, so hover and press stay visible where `controlBackgroundColor`
matched the base. Header-control fills are fractions of the live pane paper
blended toward `labelColor`, not fixed colours.

| Token | Value | Use |
|---|---|---|
| `Fill.hover` | `NSColor.quaternarySystemFill` | pointer hover on chrome |
| `Fill.field` | `NSColor.quaternarySystemFill` | the quiet fill behind the quick-connect search field |
| `Fill.pressed` | `NSColor.tertiarySystemFill` | pointer press on chrome |
| `Fill.selected` | `NSColor.tertiarySystemFill` | the selected quick-connect row |
| `Fill.headerControlHover` | 0.06 | how far the card's live paper moves toward `labelColor` under a hovered pane header control |
| `Fill.headerControlPressed` | 0.10 | the same step while the control is pressed |
| `Fill.headerControlHoverIncreaseContrast` | 0.12 | the hover step with Increase Contrast |
| `Fill.headerControlPressedIncreaseContrast` | 0.18 | the pressed step with Increase Contrast |

### Settings colours

Sidebar tiles are the only tinted chrome. Each pane belongs to one colour
family drawn from a system category colour, so Increase Contrast and the
appearance apply automatically. A light window always draws the colour ramp
with a white glyph; a dark window follows the system icon style, where the
dark style draws every family as a near-black squircle with the family's
glyph, as macOS's own settings icons do.

| Token | Colour | Use |
|---|---|---|
| `Color.settingsSelection` | `NSColor.unemphasizedSelectedContentBackgroundColor` | the selected Settings row; quiet grey, never accent blue |
| `Color.settingsTileGreen` | `NSColor.systemGreen` | a Settings activity state |
| `Color.settingsTileOrange` | `NSColor.systemOrange` | a Settings activity state |
| `Color.settingsTileGrey` | `systemGray` blended 11 % toward black | the neutral General and Shortcuts family, deep enough for the measured tile ramp |
| `Color.settingsTileDark` | `NSColor(white: 0.13)` | the graphite Terminal family |
| `Color.settingsTileBlue` | `NSColor.systemBlue` | the Remote Hosts and Developer family |
| `Color.settingsTileRed` | `NSColor.systemRed` | the Notifications family |
| `Color.settingsTileIndigo` | `NSColor.systemIndigo` | the Interface family |
| `Color.settingsTileSymbol` | `NSColor.white` | the glyph on a colour tile |
| `Color.settingsStatusConnected` | `NSColor.systemGreen` | a Remote Hosts connected dot |
| `Color.settingsStatusConnecting` | `NSColor.systemOrange` | a Remote Hosts connecting dot |
| `Color.settingsStatusFailed` | `NSColor.systemRed` | a Remote Hosts failed dot |

The status dots are functional, not decorative: they report a connection
fact. An idle host keeps the tertiary text colour, so a saved host that is not
connected stays quiet.

### Text

| Token | Value |
|---|---|
| `textPrimary` | `NSColor.labelColor` |
| `textSecondary` | `NSColor.secondaryLabelColor` |
| `textTertiary` | `NSColor.tertiaryLabelColor` |
| `textQuaternary` | `NSColor.quaternaryLabelColor` |
| `textDisabled` | `NSColor.disabledControlTextColor` |
| `textLink` | `NSColor.linkColor` |

### Type

The macOS text styles differ from this scale in two places: `headline` is
semibold rather than the system's bold, and 11 pt regular is the system's
`subheadline`. `DesignTokens.Font` maps both. Use
`NSFont.preferredFont(forTextStyle:)` / SwiftUI text styles. Terminal is
the only exception.

| Token | Value | Use |
|---|---|---|
| `title1` | 22 semibold | empty-state title |
| `title3` | 15 semibold | overlay title |
| `headline` | 13 semibold | section header |
| `settingsSection` | 13 semibold, alias of `headline` | a Settings section title outside a card |
| `aboutTitle` | 36 regular (`aboutTitleSize`) | the app name in the About window; larger than the system large title, as in the standard macOS About layout |
| `paneTitle` | 13 medium | pane header program name |
| `body` | 13 regular | labels, rows, pane path, Settings row title |
| `caption1` | 11 regular | hints, Settings footnote |
| `findCount` | 11 regular, tabular digits | the find bar's match count |
| `mono` | `monospacedSystemFont(12)` | terminal, key glyphs |

### Spacing

`2, 4, 6, 8, 12, 16, 20, 24, 32`. Standard gap is **8**.
In `pane.spacing = comfortable`, the gap from the window edge to a pane card
is **6** on all four sides, and the gap between panes is the same **6**; the
split divider uses that one value. In `pane.spacing = compact`, the cards are
flush against the window edge and each other (`Space.paneGapCompact` is 0),
with square inner corners, and the split view draws one device-pixel
`Line.compactDivider` hairline in `separatorColor` between them; that line is
the only separation, with no backdrop gap and no double edge. Every edge of
every card is measured within one device pixel of the spacing token at rest,
after a window resize and at each step of a divider drag, at 1× and 2×. The
divider position snaps to the backing pixel, so the gap is a whole number of
device pixels. Pane inner padding is **12** at the sides and bottom and **2**
below the header. Full screen keeps the same spacing; only the window-button
logic switches off.

| Token | Value | Use |
|---|---|---|
| `Space.paneGap` | 6 | comfortable: the one gap from a window edge to a card and between two cards |
| `Space.paneGapCompact` | 0 | `pane.spacing = compact`: no inset or backdrop gap; the split view draws `Line.compactDivider` between the flush cards |
| `Space.paneInset` | `paneGap` | the same value, for callers that name the window edge |
| `Space.panePadding` | 12 | header and grid padding at the sides and bottom; the header mark aligns with column 0 |
| `Space.paneContentGap` | 2 | header to terminal grid |
| `Space.windowButtonClearance` | 12 | minimum gap from the standard window buttons to the first header's content |
| `Space.paneTitleMark` | 6 | between the header's leading slot and the title |
| `Space.headerControls` | 2 | between two pane header controls; the pitch is 24 |
| `Space.titleToPath` | 6 | pane title to path |
| `Space.settingsCard` | 16 | a Settings card's inner padding |

### Radii

| Token | Value |
|---|---|
| `control` | 6 |
| `pane` | 10 |
| `settingsCard` | 10, alias of `pane` |
| `overlay` | 12 |
| `capsule` | height / 2, pills only |

### Heights

| Token | Value |
|---|---|
| `paneHeader` | 40 |
| `paneControl` | 22 |
| `row` | 28 |
| `settingsRow` | 32 |
| `modalRow` | 30 |
| `modalField` | 32 |
| `paletteRow` | `modalRow` |
| `toast` | 32 |
| `paneMinimumHeight` | 160 |

`paneHeader` is the shared centre of AppKit's standard window buttons doubled.
The token is the value before a measurement; the measured frame replaces it.
Every header in every row uses the same height.

### Sizes

| Token | Value | Use |
|---|---|---|
| `settingsWindow` | 899 × 739 | Settings window content size, measured from the native frame at 2× |
| `settingsWindowMinimum` | 760 × 560 | the smallest Settings window; saved frames restore |
| `settingsSidebar` | 214 | Settings sidebar width, measured to the separator |
| `settingsTile` | 20 | a Settings sidebar row's colored symbol tile |
| `settingsStatusTile` | 28 | the Server status row's colored symbol tile |
| `settingsStatusDot` | 7 | the connection dot in a Remote Hosts row, measured at 2× |
| `paneMinimumWidth` | 280 | a pane's layout slot's minimum width |
| `windowDefault` | 1440 × 860 | the window's default content size |
| `windowMinimum` | 640 × 420 | the smallest a window may be dragged |

### Settings shell

These are measured from the native Settings frame at 2× (points = pixels ÷ 2).
The row, search and toolbar values are in `DesignTokens.Settings`.

| Token | Value | Use |
|---|---|---|
| `Settings.searchTop` | 64 | search field top from the window top |
| `Settings.searchWidth` × `searchFieldHeight` | 194 × 29 | search capsule frame; both the sidebar search and the Shortcuts filter share the one native large height |
| `Settings.searchInset` | 10 | search field inset from each sidebar edge |
| `Settings.searchToStatus` | 13.5 | search field to Server status row |
| `Settings.statusRowHeight` | 40 | Server status row, centred at 124 pt |
| `Settings.statusSelectionHeight` | 38 | the status row's fill: the 28 pt icon plus the equal 5 pt gap above, below and to the left, derived from `Size.settingsStatusTile + 2 × (statusLeading − selectionInset)` |
| `Settings.statusLeading` | 15 | app icon leading edge |
| `Settings.statusTextGap` | 8.5 | app icon to the status text at 51.5 pt |
| `Settings.statusToGroup` | 12 | Server row to the first group |
| `Settings.selectionInset` | 10 | row fill inset from each sidebar edge |
| `Settings.selectionHeight` | 31 | selected row fill height |
| `Settings.selectionRadius` | 8 | selected row continuous corner radius |
| `Settings.groupGap` | 13 | gap between two sidebar groups |
| `Settings.rowTextLeading` | 43.5 | row title leading edge from the sidebar edge |
| `Settings.rowTileGap` | 7.5 | tile to title |
| `Settings.tileRadius` × `tileSymbol` | 5 × 13 | tile shape and the base glyph size; `tileSymbolScale` gives each symbol a whole 0.5 pt size (Terminal's sets its 10 pt prompt) and `tileSymbolOffset` its measured 0.5 pt optical nudge |
| `Settings.tilePromptLeading` / `tilePromptTop` | 3 / 0 | the Terminal prompt's text-frame insets, so its visible ink sits equally one fifth of the tile in from the leading and top edges |
| `Settings.tileStroke` × `tileStrokeAlpha` | 0.5 × 0.18 | the colour tile's white inner hairline |
| `Settings.tileColourLift` / `tileColourShade` | 0.18 / 0.14 | the colour tile's ramp: the top lifts 18 % toward white and the bottom sinks 14 % toward black, so every family keeps a 25–45 level green step |
| `Settings.tileDarkTop` / `tileDarkBottom` | `NSColor(white: 0.126)` / `NSColor(white: 0.086)` | the dark icon style's fixed near-black ramp, measured from the system's own dark icons at 2× (#202022 → #151617) |
| `Settings.tileDarkRimTop` / `tileDarkRimBottom` | 0.22 / 0.06 | the dark tile's white rim alpha, top to bottom |
| `Settings.tileDarkGreyLift` / `tileDarkGraphiteAlpha` | 0.55 / 0.92 | the dark style's grey glyph lift toward white and the graphite glyph alpha |
| `Settings.chevronTarget` × `chevronGlyph` | 24 × 12 | the circular chevron button and its glyph |
| `Settings.chevronHover` / `chevronPressed` | `quaternarySystemFill` / `tertiarySystemFill` | the chevron's circular pointer states |
| `Settings.controlTint` | `NSColor.systemGray` | the Settings window's neutral control tint: segmented selection, sliders and focus are graphite, never accent blue |
| `Settings.switchTint(dark:)` | light: `controlAccentColor`; dark: `controlTint` | a switch's ON tint; OFF and the knob stay native |
| `Settings.pickerRing(dark:)` | light: `controlAccentColor`; dark: `secondaryLabelColor` | the selected Appearance or Pane style tile ring |
| `Settings.Segmented.rowCompensation` | 1.5 | half of the 3 pt by which the 28 pt large picker exceeds the 25 pt one-line row content; keeps the Pane spacing row at the measured 39 pt |
| `Settings.cardTop` | 64 | first card top |
| `Settings.cardLeading` / `cardTrailing` | 21 / 20 | card insets from the sidebar and the window |
| `Settings.cardRowInset` | 10 | row text inset inside a card |
| `Settings.rowInsetVertical` / `systemRowInsetVertical` | 7 / 10 | the measured one-line row's inset and the system grouped inset each kit row removes |
| `Settings.rowContentHeight` / `rowContentHeightTwoLine` | 25 / 31 | the measured label block the kit row raises its content to |
| `Settings.filterEdge` / `filterFocusRing` | 1 / 3 | the Shortcuts filter's edge and its graphite editing ring |
| `Settings.filterFocusRingAlpha` | 0.36 | the ring's graphite alpha, so it reads about #4A4A4A on the dark content |
| `Settings.filterEdgeColour` / `filterFill` | `separatorColor` / `controlBackgroundColor` | the filter's edge and its native field fill |
| `Settings.formTopCorrection` | 9 | grouped form inset removed to reach `cardTop` |
| `Settings.sectionHeaderGap` | 18 | section header to its card |
| `Settings.toolbarControl` | 36 | one trailing toolbar button |
| `Settings.helpSymbol` | 20 | the navigation row's icon column |
| `Settings.infoSymbol` | 16 | the one `info.circle` size every Settings info button uses |
| `Settings.helpPopoverWidth` | 240 | help popover text width |
| `Settings.copyButtonWidth` × `copyButtonHeight` | 36 × 24 | the bordered copy capsule |
| `Settings.pickerTileWidth` × `pickerTileHeight` | 100 × 70 | tile picker tile |
| `Settings.pickerTileGap` | 16 | between two tiles in one group |
| `Settings.pickerGroupGap` | 18 | the gutter either side of the group divider |
| `Settings.pickerLabelClearance` / `pickerCaptionClearance` | 8 / 8 | visible gap from the group label's ink, and from the caption's ink, to the selected ring's outer edge |
| `Settings.pickerLabelInkInset` / `pickerCaptionInkInset` | 3 / 3.5 | a 13 pt label's ink inset inside its frame, measured at 2× and subtracted from the gaps |
| `Settings.pickerLabelGap` / `pickerCaptionGap` | 11 / 10.5 | derived: ring width + gap + clearance, less the text ink inset |
| `Settings.pickerRingWidth` / `pickerRingGap` | 3 / 3 | selected tile ring and gap |
| `Settings.sidebarTintAlphaDark` / `Light` | 0.95 / 0.80 | sidebar tint over the behind-window material |
| `Settings.settingsDividerAlphaDark` / `Light` | 0.15 / 0.40 | the one 0.5 pt sidebar divider line, in `separatorColor`; dark matches the in-card tone, light keeps the same 11-level step on its darker sidebar |
| `Settings.selectionAlphaDark` / `Light` | 0.033 / 0.055 | selected row overlay |
| `Settings.selectionAlphaIncreaseContrast` | 0.10 | selected row with Increase Contrast |
| `Settings.hoverAlphaDark` / `Light` | 0.016 / 0.028 | hover overlay |

The shell tones derive from the effective terminal palette background
(`TerminalTheme.palette(for:)`): `darkContentBlacken` (0.50) makes the content
base, then `darkSidebarLift` (0.017), `darkCardLift` (0.030),
`darkSearchLift` (0.070), `darkFieldLift` (0.085) and `darkControlLift` (0.079)
lift the sidebar, card, search, field and controls. Light mirrors the system
grouped look from the light palette background with `lightContentBlacken`
(0.045), `lightSidebarBlacken` (0.085), `lightCardLift` (0.85),
`lightSearchBlacken` (0.060), `lightFieldBlacken` (0.030) and
`lightControlBlacken` (0.080). In dark this lands the content at `#0c0c0c`,
the sidebar at `#111111` and the card at `#141414`, one level below the
sampled native tones after the 15% dark step.
The card's native grouped fill composites over the derived base; the sampled
result stays within three levels of the card tone.

Every pane reaches the one form recipe through `SettingsForm` or
`SettingsStaticForm`, so the content base, the native grouped cards and the
content margins are identical on every page. A section header comes only from
`SettingsSection` (13 pt semibold `labelColor`, an optional semibold
`secondaryLabelColor` suffix and accessory, and an optional subtitle and
footer). A row's vertical rhythm comes from the kit: the native grouped row
insets its content 10 pt above and below, and every kit row removes 3 pt so a
one-line row measures 38 pt and a two-line row 45 pt from the same tokens.
The Server, Developer, Shortcuts and activity rows reuse the kit's
`SettingsPathRow`, `SettingsNavigationRow`, `SettingsFilterField` and toggle
rows instead of carrying their own. The appearance and pane-style tiles draw
their selected ring in `pickerRing`: the measured `secondaryLabelColor`
graphite (`#898989` on the dark frame) in dark, and `controlAccentColor` in
light. With
`window.tintWithTheme = false` the surface resolves to the neutral system
grouped tones (`windowBackgroundColor`, `controlBackgroundColor`) and the
sidebar keeps its material with no tint, so the chrome follows macOS without
the terminal palette.

The window is resizable, keeps the sidebar at a fixed 214 pt and never enters
full screen. The sidebar draws no hover fill and no focus effect: only the
selected row carries the continuous 8 pt fill, and the column's focus ring is
disabled for every focus state. The search is one native `NSSearchField` with
its rounded bezel at the large control size, so its magnifier measures about
15–16 pt; it owns its fill, centred placeholder and caret, and no shape or
glyph is drawn behind it. Every tile is a 20 pt continuous squircle with a
visible fill and a real vertical gradient: a white top highlight fades into a
black bottom shade over the system tint, with a faint hairline edge. The
glyphs are one monochrome SF Symbol per pane, sized per symbol to a whole
0.5 pt step and nudged by a measured 0.5 pt optical offset, so each glyph's
ink is centred on the tile and lands on whole pixels at 2×. The Interface tile
carries the window split, the Terminal tile the `apple.terminal` outline with
its light prompt on the dark screen, and the Developer tile the hammer in
blue. The grey General and Shortcuts tiles, the blue Remote Hosts tile, the
indigo Interface tile, the graphite Terminal tile, the red Notifications tile
and the blue Developer tile complete the set.

Every bordered button and every hover affordance in Settings is a capsule or
a circle, set once by the root's capsule border shape. A navigation row is
plain content; only its trailing 24 pt chevron is a button, and only that
circle takes the pointer fill. The window's controls use `controlTint`:
sliders, the segmented selection and keyboard focus are graphite, not the
accent blue. Switches use `switchTint`: graphite in dark and the native light
system accent in light, with the OFF track and knob staying the control's own.
The one segmented control (Pane spacing) is AppKit's own
`NSSegmentedControl` at the large size, where the system draws a 28 pt track;
on macOS 26 and later it also requests the capsule border shape, and on macOS
14 and 15 it uses the system's large control as is. Its selected segment sets
the bezel colour to the graphite `controlTint`, because a SwiftUI tint never
reaches a hosted AppKit control. Each segment's SF Symbol
is configured at the control's own 13 pt font size, regular weight and medium
scale, and drawn with `scaleNone` so the system uses that size instead of
shrinking it. The 28 pt picker is 3 pt taller than the 25 pt one-line row
content, so its row absorbs 1.5 pt at each edge and stays on the measured
39 pt rhythm. On this macOS the grouped form resolves the large track to a
7 pt rounded corner with a full-height selection instead of the target's
14 pt capsule and 2 pt inset thumb; D67 records those system values. Every
menu pop-up sizes to its content after the row's spacer and sits on the row's
trailing inset, so its chevron shares one x with the switches. On macOS 26 and later the detail view asks for the system soft
scroll edge effect above the unified toolbar, so scrolled cards stay legible
under the title and the Back/Forward capsule.

### Interface tiles

The Interface page's appearance tiles are drawn in SwiftUI from
`DesignTokens.SettingsInterface`; they are never an image asset. Each tile is
100 × 70 pt with a 12 pt continuous radius, 16 pt from its neighbour, and the
group divider sits in an 18 pt gutter either side. The group label clears the
6 pt selected ring by 10 pt and the caption follows the tile by 8 pt. Every
caption is present, including Dark, and is semibold only while selected. Each
tile carries the same deep diagonal wallpaper in the system blue-indigo family,
shaded toward navy. The colour scheme tiles centre one 42 × 32 mini window at
the same scale in all five tiles, with a 4 pt radius, an 8 pt title strip,
three 2.4 pt traffic-light dots and two 9 pt panes; System splits one window
corner to corner into the light and dark schemes. The pane style tiles centre a
38 pt disc: Paper is the near-black solid, Glass a translucent disc with a
1.5 pt highlight edge. A 1 pt divider in `separatorColor` separates the two
groups and spans the group. The tokens:

| Token | Value | Use |
|---|---|---|
| `SettingsInterface.miniWindowWidth` × `miniWindowHeight` | 42 × 32 | mini window in the scheme tiles |
| `SettingsInterface.miniWindowRadius` | 4 | mini window continuous corner |
| `SettingsInterface.miniTitleStrip` | 8 | title strip under the dots |
| `SettingsInterface.miniInset` | 4 | strip and block inset |
| `SettingsInterface.miniBlockGap` / `miniBlockHeight` | 3 / 9 | the two content panes |
| `SettingsInterface.miniDot` / `miniDotGap` | 2.4 / 1.6 | traffic-light dots |
| `SettingsInterface.wallpaperTop` / `Bottom` | system blue / system indigo | the diagonal wallpaper |
| `SettingsInterface.wallpaperRay` | white at 0.14 | the wallpaper's light rays |
| `SettingsInterface.wallpaperShade` | 0.30 | deepens the system pair toward navy |
| `SettingsInterface.miniLight` / `miniDark` | white / white 0.16 | the scheme's window fill |
| `SettingsInterface.miniLightStrip` / `miniDarkStrip` | white 0.88 / 0.24 | title strips |
| `SettingsInterface.miniBlockLight` / `miniBlockDark` | white 0.72 / 0.34 | content blocks |
| `SettingsInterface.miniEdge` | black at 0.28 | mini window hairline |
| `SettingsInterface.discSize` | 30 | Paper and Glass disc |
| `SettingsInterface.paperDisc` | white 0.13 | the opaque material |
| `SettingsInterface.glassDisc` / `glassEdge` | white 0.10 / 0.55 | the translucent material and its edge |
| `SettingsInterface.glassEdgeWidth` | 1.5 | glass disc highlight |
| `SettingsInterface.dimSliderWidth` | 220 | Dim amount slider |
| `SettingsInterface.dimValueWidth` | 44 | the slider's fixed trailing value label |

The tile art's colours are decorative: they picture a scheme and a material, so
they stay fixed in both appearances, like the near-black sidebar tile.

### Settings — Remote Hosts

The host rows follow the native grouped-form list: one card with a row per
saved host, a 10 pt text inset and a separator inset to the text. The 2x
capture measures a 52 pt two-line row (a 32 pt text block and 10 pt either
side); the drag handle, globe and dot share that leading edge.

| Token | Value | Use |
|---|---|---|
| `SettingsRemoteHosts.statusDot` | 7 | the connection dot at the globe's top-right (`Size.settingsStatusDot`) |
| `SettingsRemoteHosts.globeSymbol` / `globeFrame` | 20 / 20 | the globe glyph and its box |
| `SettingsRemoteHosts.dragSymbol` | 16 | the reorder handle's `line.3.horizontal` |
| `SettingsRemoteHosts.rowHeight` | 52 | one two-line host row, measured from the 2× frame |
| `SettingsRemoteHosts.pulsePeriod` / `pulseLowOpacity` | 0.9 / 0.35 | the connecting dot's pulse, off under Reduce Motion |
| `SettingsRemoteHosts.infoPopoverWidth` | 260 | the host info popover |
| `SettingsRemoteHosts.editSheetWidth` | 420 | the native edit sheet |

The Retry, Connect and Disconnect actions are the app's one regular bordered
capsule, so the system draws their bezel, hover and pressed state and nothing
is hand-drawn. The status dot is functional: connected is `systemGreen`,
connecting `systemOrange`, failed `systemRed`, and idle draws no dot.

### Settings — Terminal

The four typography columns are the macOS System Settings grouped-form
convention: a 13 pt secondary label above a native control, one shared centre
line and the system divider between columns. Font style, Font size, Weight and
Line height are each the borderless native pop-up on one filled 23 pt box with
no border at rest; its title sits 9 pt inside the box. Increase Contrast draws
the separator edge back on every box. The widths, insets and gaps are measured
from the 2× target at the default window size.

Nothing in the typography row is a list daVinci keeps; each menu is read from
the installed fonts. Font style lists the family's own fixed-pitch faces by
their style names and stores the chosen face's PostScript name, so two faces
that share a style name stay distinct. Weight lists the weights those faces
publish in the drawn face's slant, plus every hundred along a variable face's
weight axis, and shows the weight actually drawn. Choosing a weight that a face
publishes selects that face; any other weight draws the nearest variable face
at that weight. Choosing a style hands the weight back to the face. The
preview draws with the same regular, bold and italic faces a pane builds.

The Terminal font row is the same native menu picker as the cursor rows: its
menu lists "SF Mono" (the system monospaced face, the empty family) and every
installed fixed-pitch family, sorted by name, including the bundled JetBrains
Mono. A configured family that is not installed stays as one last item after a
divider. Choosing one writes `terminal.font.family`, clears
`terminal.font.style` and `terminal.font.weight`, and applies live.

| Token | Value | Use |
|---|---|---|
| `SettingsTerminal.columnGap` | 12 | between a column and its divider |
| `SettingsTerminal.columnLabelGap` | 8 | a column label to its control |
| `SettingsTerminal.styleWidth` | 180 | the bordered Font style pop-up's column |
| `SettingsTerminal.sizeWidth` | 100 | the Font size pop-up's column |
| `SettingsTerminal.weightWidth` | 80 | the Weight pop-up's column, equal to its box |
| `SettingsTerminal.lineHeightWidth` | 128 | the Line height pop-up's column |
| `SettingsTerminal.controlHeight` | 23 | every column box's height, measured at 46 px in the target |
| `SettingsTerminal.stylePopUpInset` | 5 | the pop-up leading padding that puts its title at 9 pt (9 − 4) |
| `SettingsTerminal.stylePopUpTrailingInset` | 1.5 | the trailing padding that puts the chevron ink 8 pt from the box |
| `SettingsTerminal.fieldBorderWidth` | 1 | a box's Increase Contrast edge; no border at rest |
| `SettingsTerminal.previewRadius` | 10 | the preview paper's grouped-card radius |
| `SettingsTerminal.previewBorder` | 1 | the preview's edge |
| `SettingsTerminal.previewBorderAlpha` | 0.45 | the quiet edge, `separatorColor` at 45% |
| `SettingsTerminal.previewInset` | 10 | the preview's inset inside the card |
| `SettingsTerminal.previewPadding` | 10 | text inset inside the preview paper |
| `SettingsTerminal.previewDarkStep` | 0.012 | the dark preview paper's step below the content base, 3 levels at the measured card tone |
| `SettingsTerminal.previewLineHeightShare` | 0.2 | extra leading per 100% of line height, as a share of the font size |
| `SettingsTerminal.cursorPreviewPadding` | 12 | the cursor preview's inner inset |

The preview sample is our own three lines in one monochrome palette tone: a
prompt with a path and a branch, a build warning, and a bold "Build complete"
with an italic duration. No ANSI colour is used in chrome. Its text takes the
theme palette the pane uses, so a theme change repaints it.

The cursor preview is a prompt sample drawn on the terminal's own cell grid, at
the configured face, size and line height, with the cursor in cell sixteen.
The shape and size come from the renderer's shared `TerminalCursorGeometry`:
the block is the whole square cell behind the text, and the bar and underline
take the renderer's thickness. The palette is the theme
`TerminalThemeSelection` resolves for the current appearance; Cursor colour
Text fills the cursor with the theme foreground and Accent with the theme
cursor, exactly as the pane does. It blinks with
`TerminalCursorBlinkSpeed.periods` and stays steady under Reduce Motion, and a
theme, appearance or cursor setting change redraws it live without relaying the
row.

### Pane header

| Token | Value | Use |
|---|---|---|
| `Space.panePadding` | 12 | leading and trailing inset, and the mark's grid alignment |
| `Space.paneTitleMark` | 6 | leading slot to title |
| `Space.titleToPath` | 6 | title to path |
| `Space.s` | 6 | text to the control cluster |
| `Space.headerControls` | 2 | between the header controls; pitch 24 |
| `Space.windowButtonClearance` | 12 | standard buttons to the first header's content |
| `Height.paneControl` | 22 | the square control box |
| `Height.paneHeader` | 40 | the one header row, before a measurement |
| `Icon.paneControl` | 11 | a header control's symbol |

### Pane header text and polling

| Token | Value | Use |
|---|---|---|
| `Limit.paneTitle` | 128 | the longest program-set title, in characters, after cleaning |
| `Poll.paneInfoLocal` | 1.5 s | how often a local pane is asked for its program facts |
| `Poll.paneInfoRemote` | 10 s | the same question over SSH |
| `Poll.paneProgress` | 0.5 s | how often a pane that reports progress is asked while it does |

### Lines and alpha

| Token | Value | Use |
|---|---|---|
| `Line.paneEdge` | 0.5 | the plain `separatorColor` hairline of a comfortable pane card below macOS 26 and in Paper; also the Settings mini-window preview and tile hairline |
| `Line.compactDivider` | 1 | the one device-pixel `separatorColor` divider between compact panes |
| `Line.paneEdgeIncreaseContrast` | 1 | Increase Contrast's wider plain separator pane edge |
| `Line.paneEdgeIncreaseContrastLabelBlend` | 0.25 | how far Increase Contrast blends the edge from `separatorColor` toward `labelColor` |
| `Line.paneEdgeIncreaseContrastColor` | dynamic: `separatorColor` blended by `paneEdgeIncreaseContrastLabelBlend` toward `labelColor` | the Increase Contrast pane edge |

There is no separate focus-edge token. Focus comes from the focused card's
shaded paper and the glass tint alpha step; the edge never uses the accent.

On macOS 26 and later comfortable cards draw no edge of their own: AppKit's
system glass draws the edge, highlight and light. Below macOS 26 and in Paper
the card draws one `Line.paneEdge` `separatorColor` hairline; Increase Contrast
forces Paper and widens it to `Line.paneEdgeIncreaseContrast` (1 pt, 2 pixels
at 2×) in `#5D5D5D` in dark (65 levels from the paper and 55 from the
backdrop) and `#B5B5B5` in light (72 and 46), measured in the same 3-pane
render.

### Focus

| Token | Value | Use |
|---|---|---|
| `Focus.inactiveDim` | 0.30 | veil alpha over an unfocused pane; the default `pane.dimAmount` |
| `Focus.veilDarkShare` | 0.20 | the share of the veil alpha dark keeps, so the unfocused paper stays just above the focused shade |
| `Focus.shadeDark` | 0.02 | how far the focused paper moves toward black in dark; with the glass tint step the live focused pane is 1–2 levels deeper than the unfocused one |
| `Focus.shadeLight` | 0 | the light focused paper is the clean system paper; the unfocused veil makes the 3–4 level step instead |
| `Focus.veil` | `Surface.window` (dark: at `Focus.veilDarkShare` alpha; light: opaque) | the dimming layer over unfocused content and header; the window base tone, matching the gap |

### Icons

| Token | Value | Use |
|---|---|---|
| `Icon.sidebar` | 16 | sidebar symbol, including the Server status tile |
| `Icon.settingsTile` | 12 | a Settings sidebar row's symbol inside its 20 pt tile |
| `Icon.paneControl` | 11 | pane header control symbol |
| `Icon.paneProgram` | 16 | the foreground program's own icon in the header's leading slot |
| `Icon.paneProgress` | 16 | the program progress indicator in the same leading slot |
| `Icon.appIcon` | 40 | a large app icon where a card needs one; Settings status cards use `SettingsGeneral.appIcon` |
| `Icon.emptyState` | 28 | empty-state symbol |
| `Icon.toast` | 20 | the warning or spinner at a toast's leading edge; the triangle is about as tall as the title plus half the detail line |
| `About.icon` | 136 | the app icon in the About window's left column |

### Settings general and Server

| Token | Value | Use |
|---|---|---|
| `SettingsGeneral.appIcon` | 32 | the app icon in the General and Server status cards |
| `SettingsGeneral.badge` | 18 | the state badge on the status icon |
| `SettingsGeneral.badgeFont` | 18 semibold symbol | the badge glyph |
| `SettingsGeneral.statusGlyph` | 16 | the compatibility row's check or warning |

The app icon and its badge are measured from the native status card at 2×
(the icon is 64 px and the badge 36 px). Every info button is the kit's one
`SettingsInfoButton`: `info.circle` at `Settings.infoSymbol` (16) in
`.secondary` with a `.borderless` hit area, whether it opens help or live
facts. It sits at the row's trailing edge, vertically centred, with the row's
standard `Settings.helpPopoverWidth`. The Server status row puts it before the
Start Server button or progress indicator; the Installed row's follows the
version; a Remote Hosts row's follows Connect. A footnote glyph is not a
button. `SettingsGeneral.statusGlyph` is the 16 pt check in the
compatibility row. A path row puts its title on one line and the path beneath
it in the caption size, middle truncated, with the 36 × 24 copy capsule
centred on the row. A capsule action in a row is a regular bordered button, so
AppKit draws its bezel, hover and pressed state.

### Settings — Notifications

The page's one custom control is measured from the target at 2×; its fills are
the system fill tones and the derived Settings surfaces. It is a mini window:
three muted traffic lights and two rows of three toast-shaped capsules, with
the selected capsule in the solid label colour and an inverse checkmark. The
state rows use the native Settings list squircle: a 24 pt continuous tile with
a vertical system-colour gradient and a white SF Symbol.

| Token | Value | Use |
|---|---|---|
| `SettingsNotifications.positionWidth` × `positionHeight` | 96 × 52 (derived) | the toast-position mini window: sides = 2·inset + 3·slot + 2·slotGap; height = topInset + 2·slot + rowGap + inset |
| `SettingsNotifications.positionRadius` | 8.5 | the mini window's continuous corner |
| `SettingsNotifications.positionBorderWidth` | 1 | its hairline, `separatorColor` at rest and the graphite `Settings.controlTint` while keyboard-focused |
| `SettingsNotifications.positionInset` | 7 | slot inset from the window's edges |
| `SettingsNotifications.positionTopInset` | 15 | room below the traffic lights |
| `SettingsNotifications.positionDot` / `positionDotGap` | 2.5 / 1.5 | the three traffic lights |
| `SettingsNotifications.positionDotInset` / `positionDotOpacity` | 6 / 0.72 | the lights' inset and mute |
| `SettingsNotifications.positionSelectionResponse` / `Damping` | 0.28 / 0.72 | the selection spring, off under Reduce Motion |
| `SettingsNotifications.positionSlotWidth` × `positionSlotHeight` | 24 × 10 | one toast capsule |
| `SettingsNotifications.positionSlotGap` | 5 | between two capsules in a row |
| `SettingsNotifications.positionRowGap` | 10 | between the top and bottom rows |
| `SettingsNotifications.positionCheckSymbol` | 8 | the selected capsule's checkmark |
| `SettingsNotifications.stateGlyph` | 24 | an activity state's squircle |
| `SettingsNotifications.stateGlyphRadius` | 6 | its continuous corner |
| `SettingsNotifications.stateSymbol` | 14 | the white symbol inside it, about 60% |
| `SettingsNotifications.stateGlyphLift` | 0.18 | how far each gradient end moves from the system tone |
| `SettingsNotifications.volumeMarks` | 10 | tick marks on the native volume slider |
| `SettingsNotifications.volumeSliderWidth` × `volumeSliderHeight` | 150 × 24 | the volume slider's frame |

### Shortcuts

| Token | Value | Use |
|---|---|---|
| `SettingsShortcuts.recorderWidth` | 160 | the recorder's width on a shortcut row |
| `SettingsShortcuts.recorderHeight` | 24 | the recorder's height |
| `SettingsShortcuts.recorderRadius` | 6 | the recorder's continuous corner; a rounded rectangle, not a capsule |
| `SettingsShortcuts.recorderFill` | `secondarySystemFill` | a bound chord's fill, one step above the card |
| `SettingsShortcuts.recorderUnboundFill` | `tertiarySystemFill` | an unbound row's quieter fill |
| `SettingsShortcuts.recorderRecordingFill` | `quaternarySystemFill` | the recording field, one step below an unbound row |
| `SettingsShortcuts.recorderRing` / `recorderRingInner` | 1.5 / 0.5 | the graphite two-tone ring while recording; never the accent |
| `SettingsShortcuts.recorderRingInnerColor` | `quaternaryLabelColor` | the inner hairline of the graphite ring |
| `SettingsShortcuts.recorderClearHit` | 18 | the clear button's circular hit area inside the field |
| `SettingsShortcuts.recorderFont` | 13 pt medium | the chord glyphs; one fixed size, matching the 13 pt row title |

The recorder is the page's only measured control. The grouped form supplies
every other size, fill and separator, so the page follows the native card
metrics above. A bound chord reads in the label colour; an unbound one reads
"Record Shortcut" in the tertiary colour. While recording, the field shows
the held modifiers at its leading edge in menu order (`⇧⌘`), the clear button
at its trailing edge, and the graphite ring. The fixed 160 × 24 frame wraps
the whole field, so recording cannot widen it. Escape cancels and Delete
clears.
An invalid chord adds one inline `exclamationmark.triangle.fill` sentence
under the action title in the same card row. A chord already bound elsewhere
opens a window-modal `NSAlert` that names the other action and where it came
from; accepting moves the chord and unbinds the other action, Cancel keeps
both. The filter field is a native `NSSearchField` with its rounded bezel
sitting on the content background outside any card, spanning the card width
at 29 pt. The page has no custom-shortcut section; old files that still
contain `[[custom]]` rows load, and their rows are ignored.

### About

| Token | Value | Use |
|---|---|---|
| `About.width` | 528 | the About window's content width; its height follows the content |
| `About.top` | 20 (`Space.xxl`) | space above the name, from the window's top edge |
| `About.leading` | 32 (`Space.huge`) | margin before the icon |
| `About.columnGap` | 32 (`Space.huge`) | gap between the icon and the right column |
| `About.trailing` | 20 (`Space.xxl`) | margin after the button row |
| `About.bottom` | 20 (`Space.xxl`) | margin below the button row |
| `About.versionToText` | 40 | the large gap between the version lines and the paragraph |
| `About.textToButtons` | 24 (`Space.xxxl`) | gap between the paragraph and the button row |
| `About.textWidth` | 268 | the paragraph's wrapping width; it wraps to exactly `About.textLines` (3) lines |

### Glass modal

Quick connect, the command palette, the session rename panel and the rename
prompt sheet are one modal (`GlassModal`). The outer radius is derived, not a
token: the field's half-height plus the content inset (16 + 8 = 24), so the
panel, the field capsule and the selected row stay concentric.

| Token | Value | Use |
|---|---|---|
| `Modal.width` | 476 | the list modal's width on the 4 pt grid; the quick-connect hint, a typical destination and a command with its shortcut fit on one line |
| `Modal.promptWidth` | 340 | the rename prompt sheet: narrower than the list modal |
| `Modal.renameWidth` | `Modal.width × 0.75` (357) | the session rename panel: a quarter narrower than the host panel at the same origin |
| `Modal.topOffset` | 60 | gap below the key window's titlebar for an anchored modal |
| `Height.modalRow` | 30 | a single-line result row, about 8% taller than `Height.row` |
| `Height.modalField` | 32 | the field row; its fill spans the whole row |

### Command palette

| Token | Value | Use |
|---|---|---|
| `Palette.width` | `Modal.width` | panel width |
| `Palette.visibleRows` | 8 | the most result rows shown at once; the rest scroll |
| `Palette.topOffset` | `Modal.topOffset` | gap below the key window's titlebar |

### Quick connect

| Token | Value | Use |
|---|---|---|
| `QuickConnect.width` | `Modal.width` | panel width |
| `QuickConnect.topOffset` | `Modal.topOffset` | gap below the key window's titlebar |
| `Height.quickConnectRow` | `modalRow` | a result row |
| `Height.quickConnectField` | `modalField` | the search field row |

### Find

| Token | Value | Use |
|---|---|---|
| `Find.barWidth` | 380 | the find bar's widest allowed width |
| `Find.fieldMinWidth` | 180 | the search field's minimum width before the bar grows |
| `Find.barHeight` | 32 | the bar's height; the capsule's radius is half of it |
| `Find.dimAlpha` | 0.35 | the paper laid over the whole grid while find is open |
| `Find.matchAlpha` | 0.25 | a match outline's opacity, in the pane controls' rest grey |
| `Find.currentMatchAlpha` | 0.4 | the current match outline's opacity, in the same grey |
| `Find.matchRadius` | 5 | a match highlight's corner radius, clamped to half its height |
| `Find.matchBorderWidth` | 0.5 | a match outline's thickness |

### First run

| Token | Value | Use |
|---|---|---|
| `FirstRun.icon` | 72 | the app icon above the welcome title |
| `FirstRun.textWidth` | 340 | the explanation's preferred width |
| `FirstRun.iconToTitle` | 14 | icon to title |
| `FirstRun.detailToButton` | 20 | explanation to the button |
| `FirstRun.buttonToHint` | 10 | button to the key hint |
| `FirstRun.centerOffset` | 16 | the stack's optical centre above the middle |
| `FirstRun.horizontalMargin` | 48 | minimum side margin in a narrow window |

### Toast

| Token | Value | Use |
|---|---|---|
| `Toast.minWidth` | 320 | the narrowest a toast may be; a short message still reads as one surface |
| `Toast.maxWidth` | 480 | the widest a toast may grow; its title and detail truncate at their tails |
| `Toast.connectingDelay` | 1 s | how long a start may take before its progress toast appears |

### Motion

| Token | Value |
|---|---|
| `hover` | 0.12 s ease-out |
| `focus` | 0.15 s ease-in-out |
| `overlay` | 0.20 s ease-in-out |
| `structural` | 0.24 s perceptual pace, a zero-bounce system spring |
| `cardCloseScale` | 0.94 |

A structural change animates the card layers, not the view layout. The
terminal body takes its final size before the first frame, pinned to the card's
top-left and clipped by the card; the PTY gets one final resize. A split card
springs from its old frame while the new card grows from a zero-width or
zero-height rect on the shared edge and fades in. A closing card contracts to
`cardCloseScale` toward its centre and fades out while its siblings expand.
The spring's `CASpringAnimation(perceptualDuration:bounce:)` has bounce 0 and
settles in about 0.4 s; the token is the pace people perceive.


## 3. Recipes

### Window

- `.titled`, `.closable`, `.miniaturizable`, `.resizable`,
  `.fullSizeContentView`; transparent title bar, hidden title,
  `titlebarSeparatorStyle = .none`. Content runs under the title bar.
- The standard window buttons stay in AppKit's title bar, where AppKit lays
  them out, tracks hover, and hides and reveals them in full screen. Nothing
  moves, hides, re-parents or frame-nudges them.
- An empty `NSToolbar` with `toolbarStyle = .unified` gives AppKit a toolbar
  row in the title bar. It carries no items and draws no toolbar content, so
  the buttons sit inside the first pane's paper. Measured in the isolated app,
  `.unified` places the close button 13 pt inside the pane's leading edge;
  `.unifiedCompact` places it 6 pt, so `.unified` is the style.
- A window never shows a bare pane. Until the first workspace is built the
  window shows only its base, so the first pane frame on screen is already
  inside its card with the configured gap, header and insets.
- The top row of every card keeps `Space.paneGap` from the window edge. The
  cards also derive their header row from `WindowChrome.buttonsFrame(in:)`
  (`B`), never from constants:
  - the top-row card top is `Space.paneGap`, applied to every top-row card;
  - the header centre is `c = B.midY − Space.paneGap`, applied to every pane
    in every row; the header height is `2 × c`;
  - the first card's title starts at `B.maxX − card.minX +
    Space.windowButtonClearance`; every other title starts at
    `Space.panePadding`.
  With no buttons (full screen or before the first measurement), the last
  measured `c` stays; the top gap is always `Space.paneGap`. Recompute on
  resize, full screen, screen and backing changes, and button frame changes,
  as recorded in D36, D38 and D45.
- Only top-row headers act as the title bar. Dragging their empty area moves
  the window. On macOS 27.2, where the system drag can end without beginning
  for a custom title row, the header moves the window with the pointer, without
  system snapping or Space switching; other releases use the system drag. Double-clicking it does what System Settings ›
  Desktop & Dock › "Double-click a window's title bar to" says
  (`AppleActionOnDoubleClick`: Maximize → zoom, Minimize → miniaturize, Do
  Nothing → nothing). Pane zoom lives on the header's Zoom control, its
  context menu and View › Zoom Pane.
- Window base: an `NSVisualEffectView` with material `.windowBackground`,
  blending `.behindWindow` and state `.active` fills the content behind the
  split tree. Its measured tone is `Surface.window`. The window has
  `isOpaque = false` and `backgroundColor = .clear`. Reduce Transparency is
  handled by the system.
- Pane materials and the window base are pinned `.active`, so terminal content
  keeps the same tone when the window resigns key. Only AppKit's own window
  buttons and title treatment dim. Card body tone stays within 2 levels active
  or inactive, dark and light; the gap stays within 8.
- Full screen is the system full screen. The cards keep the pane inset, so the
  gap remains part of the look; only the window-button logic switches off. The
  window's empty toolbar is hidden while the window is full screen, which turns
  on AppKit's own auto-hiding title bar: the standard buttons are gone at rest,
  fade in when the pointer reaches the top edge, and fade out when it leaves.
  The app never moves, hides or re-parents a button. Windowed sessions are
  unchanged and get the toolbar back with its layout intact.
- Default 1440 × 860, minimum 640 × 420. One window shows one session. The
  title is hidden but set to the session name, never the app name or version.

### Sessions

- A session is one daemon tab: a split tree of panes with a stable,
  single-word name (`andromeda`, `orion`, `lyra`, …).
- Sessions live in the File menu: New Session, New Window, Add Remote Host…,
  Go to Directory…, Sessions ▸, Rename Session…, Close Session. Add Remote
  Host… opens the quick-connect panel in the Remote recipe.
- The Sessions submenu is rebuilt in `menuNeedsUpdate`; no polling. It has one
  section per machine, the current machine first: each section lists that
  machine's sessions with a checkmark on the current one, every remote section
  carries its state row and Connect or Disconnect, then comes Saved Hosts and
  Add Remote Host…. The first nine session rows keep the ⌘1–⌘9 number keys.
- Names are lowercase letters only, one word, unique, and stored against the
  daemon tab id. Rename validates before it writes.
- When the last session in a window ends, the window closes as a document
  window does. The app keeps running with no window, and a Dock click opens a
  new one. There is no empty-session page.
- There is no tab strip, tab bar or tab menu item anywhere.

### Panes

- A comfortable card is one tinted surface. On macOS 26 and later, in Glass,
  the surface is the system `NSGlassEffectView` through `GlassSurface`: the
  header and body are its `contentView`, its `cornerRadius` is `Radius.pane`,
  its `style` is `.clear` in both appearances, and its `tintColor` is the
  card's paper at `Glass.paneTintAlpha` (0.49), so AppKit draws the glass, the
  edge, the highlight and the light without a light-style halo covering the
  gap. The card adds no layer, gradient, rim, highlight,
  shadow or border on top. The system's own non-key window appearance is
  accepted by owner decision (D80). On releases below macOS 26, and in Paper,
  Reduce Transparency and Increase Contrast, the header and body sit above one
  paper layer at `Surface.pane` × `Surface.paneGlassTint` over an
  `NSVisualEffectView` with `Glass.paneFallbackMaterial`
  (`.underWindowBackground`), blending `.behindWindow` and state `.active`;
  the card draws at most one plain `separatorColor` hairline. In Paper the
  card paints `Surface.pane` opaque. Compact cards keep the behind-window
  material with no edge of their own, so the split view's one divider is never
  doubled. No hand-drawn glass, gradient, rim, highlight, shadow or second
  line exists.
- The focused card paints `Surface.paneFocused` and its system glass tint
  alpha rises by `Glass.paneFocusTintAlphaStep`; the unfocused cards paint
  `Surface.pane` and carry `Focus.veil` (the window base tone, at
  `Focus.veilDarkShare` alpha in dark) at `Focus.inactiveDim` when two or more
  panes are visible and Dim inactive panes is on. In dark the focused paper is
  shaded deeper by `Focus.shadeDark` and the focused glass tint rises by
  `Glass.paneFocusTintAlphaStep`, so the rendered body is 1–2 levels deeper
  than the unfocused one; in light the focused paper is the clean system paper
  and the unfocused veil greys it by 3–4 levels, so the focused pane is the
  deepest in dark and the brightest in light, and its text a little brighter.
  The live composite keeps the gap 1–2 levels above the unfocused paper in
  dark and 7–9 levels below it in light. A single pane and the focused pane
  never dim.
- Comfortable outer gap `Space.paneGap` (6) on all four sides; the gap
  between cards is the same value. Compact (`pane.spacing = compact`) sets
  `Space.paneGapCompact` (0): there is no outer inset or backdrop gap, and
  adjacent cards meet the split view's one `Line.compactDivider`
  device-pixel `separatorColor` hairline. Full screen keeps the same spacing.
- On macOS 26 and later in Glass a comfortable card draws no edge of its own,
  dark or light at 1× and 2×: AppKit's `NSGlassEffectView` draws the edge, the
  highlight and the light, and the card's layer border stays 0. Below macOS 26
  and in Paper, in both focus states, dark and light at 1× and 2×, the
  comfortable card draws one `Line.paneEdge` (0.5 pt) `separatorColor` hairline
  on its clipped continuous-corner layer. With Increase Contrast the card
  falls back to opaque Paper and the hairline is `Line.paneEdgeIncreaseContrast`
  (1 pt) in the stronger `Line.paneEdgeIncreaseContrastColor`. Compact cards
  draw no edge of their own, including with Increase Contrast, so the split
  view's one divider line is never doubled. There is no accent focus edge and
  no gradient layer on any card.
- Corners follow rule 5, with continuous curve. Compact cards are square
  (radius 0) so the inner corners meet the line edge to edge, and the
  window's own corner clips the square outer corners concentrically.
- Header `Height.paneHeader` (40) in every pane in every row, the same paper
  as the pane, no separator.
  - Leading, in this order: one leading slot, `Space.paneTitleMark`, the
    title, then the folder in `secondaryLabelColor`. Nothing else.
  - The leading slot shows, in order of preference, the program's own
    progress, the program's icon, a browser's `globe`, or nothing. It is
    `Icon.paneProgram` (16) wide and hidden from VoiceOver. When it is empty
    the slot collapses and the title starts where it would have been.
  - An icon appears only when the foreground executable lives inside an
    application bundle; `NSWorkspace` supplies the bundle's own icon. A shell
    or other bare executable gets no invented glyph. A program that wants a
    glyph puts it in its own title.
  - In every card except the top-left one the slot's leading edge is
    `Space.panePadding` (12), the same as the terminal grid's leading edge, so
    it sits above column 0 of the text. In the top-left card it starts after
    the standard window buttons by `Space.windowButtonClearance` (12).
  - The title is the program name in the body text style, medium weight. It
    is `labelColor` when the pane is focused and `secondaryLabelColor` when it
    is not, truncated at its tail.
  - The path follows `Space.titleToPath` later, in the body style and
    `secondaryLabelColor`, truncated in the middle. Its tooltip shows the
    full path.
  - Output is never a progress signal. A program reports progress itself with
    OSC 9;4; the header shows `indeterminate` as a small native spinner
    (`NSProgressIndicator`, `.spinning`, `.small`,
    `isDisplayedWhenStopped = false`), `normal` with a percent as a small
    circular determinate indicator, `paused` as the same indicator dimmed with
    `secondaryLabelColor`, and `error` with an accessible "error" description
    and no separate colour. A report that carries neither a percent nor the
    `indeterminate` state draws no progress mark; the slot falls through to
    the program's icon or stays empty, so a bare state never reads as
    loading. Its VoiceOver label is "<program>, <percent>
    percent" or "<program>, in progress". The slot is reserved while the
    indicator is present. While a program works, the slot keeps one kind: a
    kind that differs must hold for two consecutive `pane.info` answers before
    it is drawn, and a poll that keeps the kind touches no control. A pane
    that reports progress is polled at `Poll.paneProgress` until it stops.
  - Title, path and the control cluster use Auto Layout inside the header,
    so the text truncates before it can touch the controls. The header view
    itself stays frame-placed by the card.
- Controls, leading to trailing: Split Right (`rectangle.split.2x1`), Split
  Down (`rectangle.split.1x2`), Zoom and Close (`xmark`). There is no capsule
  and no More button. Each is a plain `NSButton` of `Height.paneControl` (22),
  `Icon.paneControl` (11) and `Space.headerControls` (2) apart:
  - At rest the glyph is `secondaryLabelColor` and there is no fill. On hover
    or press the glyph is `labelColor` over a circular fill of
    `Radius.capsule(height:)` (height / 2). The fill is the card's live
    `paperColor` blended toward `labelColor` by
    `Fill.headerControlHover` (6%) or `Fill.headerControlPressed` (10%), so
    light goes slightly darker and dark slightly lighter, and a theme or tone
    change flows through without a new colour. Increase Contrast uses the
    stronger token steps. The pointer is re-read after layout, a key-window
    change and an action, so a moved or hidden control never keeps a fill.
  - When the window has one pane the Close control stays visible but
    `isEnabled = false`: its glyph is `textQuaternary`, it takes no hover or
    press fill and no action, and VoiceOver reads it as dimmed. A second pane
    enables it again. The menu and ⌘W still close the window.
  - Zoom uses `arrow.up.left.and.arrow.down.right`; while the pane is zoomed
    it uses `arrow.down.right.and.arrow.up.left` and its tooltip and
    accessibility label become "Restore Pane".
  - Right-clicking the header opens the pointer menu with Zoom Pane (checked
    when zoomed) and New Window, the same two commands the View and File menus
    carry.
  - Each control carries an accessibility label and a tooltip with its
    bound shortcut from the shortcut registry.
  - Visible on the focused pane and on hover.
- "Pane material" (Glass by default, Paper the alternative) is one real
  setting. Reduce Transparency and Increase Contrast force Paper. The old
  `pane.translucent` boolean is read as Glass while existing files migrate.
- A pane's layout slot keeps `Size.paneMinimumWidth` (280) and
  `Height.paneMinimumHeight` (160). The two axes are separate: a left/right
  split clamps width and a stacked split clamps height. The width fits the
  four 22 pt controls (94 with spacing and padding) and about 30 terminal
  columns; the height fits the header, the content gap, padding and about six
  rows. When a split is too small for two minimums, the divider keeps the
  model's 0.05–0.95 range so it still moves. The clamped placements are the
  sizes the daemon receives; no pane is committed below the minimum.
- The pane token metrics live in `DesignTokens.Space`, `Radius.pane`,
  `Height.paneHeader` and `Size.paneMinimumWidth`; the app installs them into
  the workspace at launch.

### Pane title

- The program owns the header. The title resolves in this order:
  1. an explicit session rename;
  2. the title the foreground program set with OSC 0 or 2;
  3. the program's display name, with the working directory as the subtitle;
  4. the working directory's last path component;
  5. an empty title before the first answer.
- A program-set title is cleaned before display: C0/C1 controls and bidi
  overrides are dropped, whitespace runs collapse, surrounding space is
  trimmed, and the result is capped by `Limit.paneTitle`. An empty result
  counts as absent. It replaces the name and directory, so it has no subtitle.
- Never `Starting…`, never `Terminal`; never a hardcoded shell, program or
  host name. A real `zsh` appears because the daemon reports it, not because
  the code assumes it.
- Never go backwards. After a name or title is known, a failed or empty
  `pane.info` answer (a timeout, a set-user-ID process on an older daemon, a
  leader that is exiting) keeps the last known values. Only a real new answer
  replaces them; when a program exits, the shell's own name and title take
  over.
- The subtitle is the working directory when it differs from the title. Its
  tooltip shows the full path.
- The window title stays the session name; the pane title is never the window
  title.

### Pane focus veil

- `PaneFocusVeil` is a layer-backed `NSView` placed above the pane's header
  and content. Its fill is `Focus.veil`.
- The focused card's paper is `Surface.paneFocused`: in dark the pane paper
  shaded by `Focus.shadeDark`, in light the clean system paper
  (`Focus.shadeLight` 0), resolved inside the appearance so Increase Contrast
  never makes the step smaller.
- The veil draws at `Focus.inactiveDim` only when Dim inactive panes is on,
  two or more panes are visible and this pane is not the focused one; its
  colour is `Focus.veil`, the window base tone at `Focus.veilDarkShare` alpha
  in dark and opaque in light. A focused, a single and a zoomed pane have no
  veil.
- It animates with `Motion.focus`; Reduce Motion sets it immediately.
- `hitTest(_:)` returns nil, so the terminal keeps every click, drag and the
  I-beam pointer. It is never an accessibility element.

### Splits

- One `NSSplitView` per split in the daemon's tree. In comfortable its
  divider is the `Space.paneGap` between cards and nothing is drawn in it,
  at rest or on hover. In compact its divider is one device pixel
  (`Line.compactDivider`) drawn by the split view's own thin divider in the
  dynamic `separatorColor`, re-resolved on an appearance change: the cards
  abut the line with no backdrop gap and no double edge.
  In comfortable its thickness is the only source of an internal gap; the
  card fills its slot, so the card edges stay one gap apart at every divider
  position. The divider position snaps to the backing pixel, so the gap or
  the compact hairline renders as a whole number of device pixels at 1× and
  2×, including after a drag or a window resize. AppKit's thin divider
  proposes a 5 pt effective drag area around the drawn frame; it is kept,
  never narrowed, and no extra effective rect is added.
- AppKit owns the drag frames. The dragged split is not repositioned from the
  model inside the split view's resize callback; the model follows the pointer.
  Cards follow every frame, the gap stays equal, and the PTY sizes still go
  through the coalescing path.
- A split or close is one spring: the focused card moves to its new frame, a
  new card grows out of the shared edge and fades in, and a closing card
  contracts and fades while its sibling expands. The animation retargets from
  the presentation frame when another change interrupts it. Reduce Motion
  cross-fades with no frame motion.
- Every split owns one ratio. A nested split never borrows its parent's or a
  sibling's ratio, so dragging one column's row divider leaves the other
  column's row divider where it was. A parent resize scales the nested divider
  with the parent's size but does not change the nested ratio.
- AppKit owns the drag, the resize cursor and the splitter's accessibility.
  The model ratio follows the divider and is reported to the daemon through
  the same coalescing path as the pane sizes.
- Collapsing a subview by double-clicking a divider is disabled; panes close
  through the header or the menu.
- A zoomed pane is moved into a full-size host above the split tree, so its
  card keeps one frame and the other panes stay laid out underneath.

### Terminal

- Menlo 12, stored as `terminal.font.family = "Menlo"` and
  `terminal.font.size = 12`, at Menlo's own normal face. The font picker lists
  the system monospaced face as "SF Mono" at the top (the empty family,
  `terminal.font.family = ""`), then every installed fixed-pitch family, each
  drawn in its own face. A family the user chose wins. Cell width is the `0`
  advance rounded to a whole backing pixel, so glyphs keep the face's
  tracking.
- Faces come from the family's fonts, never from a list (D75).
  `terminal.font.style` is a face's PostScript or style name;
  `terminal.font.weight` is a CSS weight from 1 to 1000, empty to keep the
  face's own. With neither set the family's normal face (CSS weight 400)
  draws. A named face is drawn at the weight when its variable axis covers
  it; a weight alone picks a face by CSS font matching. Bold is the family's
  face at the CSS "bolder" weight, italic its italic nearest the regular
  weight, and CoreText's own trait only when the family has no such face.
- The installed font set is followed live. `TerminalFontSet` observes
  CoreText's registered-fonts change, which any process's install or removal
  posts. It drops the cached per-cluster fallback answers, then posts one
  `didChange` per main-queue turn. The app rebuilds every pane's faces from
  the config, and Settings › Terminal refreshes its family list. A visit to
  that pane also rereads the family names, so a change while it was closed is
  never missed.
- Line height is the font's own ascent + descent + leading plus
  `terminal.font.lineHeight`, a percentage from −20 through 100 (default 0),
  rounded to the nearest backing pixel. Glyphs stay centred in the taller cell,
  the PTY receives the new row count through the one size path, and rows and
  columns share an edge with no gap or seam. Baselines snap to the backing
  grid, so a glyph is rasterized at phase 0 and sampled 1:1 from the atlas.
- A pane's grid is `floor(drawable width / cell width)` by
  `floor(drawable height / cell height)`, from those snapped cell metrics and
  the surface's drawable bounds; the leftover is less than one cell and stays
  in the padding. One pane size authority feeds one coalesced writer, so a
  settled size is declared once and a drag never ping-pongs between two grids.
- 256-colour, truecolour, reverse-video and default-background cells paint the
  full cell box behind the text; an erase that carries a background colour
  keeps its fill, and a default-background cell leaves the paper. The text is
  never dimmed by the paper.
- The terminal paper is `Surface.pane` in both focus states, drawn at
  `Surface.paneGlassTint` over the behind-window pane material in Glass and
  opaque in Paper. Focus changes the veil above it, never the paper. The
  header and the grid read as one surface. A card sets the paper through
  `TerminalView.surfaceColor`: nil keeps the theme, the colour's alpha lets
  the material show, and text, ANSI, cursor and selection colours never
  change.
- Default text is `labelColor` with the appearance's `Tone` softening taken
  off its alpha: a soft near-black in light, and the full label in dark
  while the 7:1 glass floor allows nothing more. Increase Contrast keeps the
  full `labelColor`. Each cell colour resolves for the current appearance. The
  dark paper, selection and ANSI palette take the one `Tone` step and keep
  `Tone.minimumTextContrast`; the light ANSI palette is unchanged.
- `terminal.colors.minimum-contrast` lifts any cell foreground that fails
  `Tone.minimumTextContrast` against its own background toward legibility in
  a fixed eight steps, so the per-cell cost stays bounded. A colour that
  already passes is unchanged.
- `terminal.colors.display-p3` tags theme and program colours with the
  Display P3 space instead of sRGB, so a wide-gamut display shows the wider
  gamut. The renderer converts every draw colour with the same space; it is
  off by default and changes no palette value.
- Glyphs rasterize with antialiasing and font smoothing off, so strokes are
  never thickened; bold uses the family's real Bold face, never a synthetic
  stroke.
- 12 pt horizontal padding, 2 pt below the header, no card inset.
- Selection is drawn **behind** the glyphs, with
  `selectedTextBackgroundColor` when the window is key and
  `unemphasizedSelectedTextBackgroundColor` when it isn't. Find highlights
  are drawn above the text; see Find bar for the dimming and match shapes.
- Cursor: a block in the text colour with the glyph under it in the
  background colour. `terminal.cursor.style` chooses block (default), bar or
  underline; `terminal.cursor.force-style` keeps that shape even when a
  program asks for another one, drawing only, so the request is still parsed
  and a mirror never replies. `terminal.cursor.color = "accent"` uses the
  accent instead. A hollow block when the pane isn't focused or the window
  isn't key, and an unfocused cursor never blinks. Blink is
  `terminal.cursor.blink`: off, slow, normal (default) or fast, with the old
  true/false spelling still read as normal/off. A program's blink or steady
  choice wins unless Force style is on, and Reduce Motion stops the blink.
  The blink repaints only the cursor cell.
- Pointer: an I-beam over the grid; an arrow while the program has mouse
  reporting on; a pointing hand over ⌘-hovered links; hidden while typing
  until the mouse moves (`terminal.mouse.hideWhileTyping`, default on).
- Scrolling: the trackpad and mouse wheel move the scrollback through the
  pane's scroll model, and typing returns to the live bottom. The grid draws
  no scrollbar, thumb or overlay indicator. A program that turns mouse
  reporting on receives the wheel instead.

### Remote

- File › Add Remote Host… opens a compact quick-connect panel anchored to the
  key window or the focused pane's top. It is not a form sheet and not a
  multi-step wizard.
- The panel is `QuickConnect.width` (476) wide with `Space.m` padding on every
  side. Its outer corner radius is concentric with the field: the field row's
  height divided by two, plus the padding. It uses the system overlay
  material through `GlassSurface`: `NSGlassEffectView` on macOS 26 and later,
  and `Glass.fallbackMaterial` (`.popover`) below. It has continuous corners
  and no custom background colour or alpha, so it is neither more transparent
  nor darker than the system material.
- One `BorderlessSearchField`, an `NSSearchField` with no bezel of its own,
  `controlSize = .large` and `focusRingType = .none`, with the placeholder
  `user@host or a saved host`. It keeps the native magnifier and text inset,
  and sits on the quiet `Fill.field` fill, so the near-black system bezel does
  not return. The fill is the field's one visible shape: a half-height capsule
  `Height.quickConnectField` (32) tall across the panel's content width at the
  `Space.m` inset. A borderless search field fits only its text line, so the
  field is centred on the fill rather than sizing it; the magnifier and the
  placeholder sit on the fill's centre line. The cell's search
  text rect also places the field editor, so the placeholder and the typed
  text start after the magnifier and stop before the clear button, which takes
  the arrow. It accepts `user@host`, `user@host:port`,
  `ssh://user@host` (with an optional port) and a saved host name. The field is
  the first responder and the only text control.
- Below the field one row slot of `Height.quickConnectRow` (30) is always
  reserved. With nothing typed the slot holds one centred line in
  `Font.callout` and `secondaryLabelColor` that says
  `Type an SSH destination, like user@host:22`. Results replace the hint, one
  per row. The panel height is field + `max(1, rows) × Height.quickConnectRow`
  + `Space.m` insets, so the empty and one-result states have the same height.
- For a valid destination the first row is `SSH to “<destination>”`. Below it
  come the saved hosts whose name or destination contains the typed text,
  case-insensitively, at most five. A saved row shows its name and, in
  secondary text on the same line, `saved`. When the text does not parse, one
  quiet line replaces every row: `Not an SSH destination. Use user@host or
  ssh://user@host:port`.
- Rows are one line, `Height.quickConnectRow` (30), with `Space.l` text inset.
  A row spans the same `Space.m` inset from the panel edge as the field, so the
  row fill's left and right edges line up with the field fill's. The row fill
  is concentric with the panel's corner: the outer radius minus the `Space.m`
  inset, with continuous corners, capped at the row's half-height (15) because
  a 30 pt row cannot hold the 16 pt concentric corner. The selected row shows the `return` symbol in `secondaryLabelColor`
  at the row font's size. It fills with `Fill.selected`; the accent colour is
  never used. Each row has a tracking area, and hovering moves the selection
  under the pointer as a macOS menu does. Click activates; Up and Down move;
  Return connects; Escape and clicking away dismiss.
- The menu bar's File › Sessions submenu replaces the title-bar device control.
  It lists every machine and its sessions, offers Connect or Disconnect, then
  Saved Hosts and Add Remote Host…. The panel orders out on connect, the host
  is saved in `machines.toml` and the window appears only once SSH connects.
- A failed connection shows the failure toast in the window it was started
  from; no window opens. A changed host key or a rejected login stops there.
- There is no listener, account, relay, pairing, Tailscale or web client.

### Session rename

- File › Rename Session… opens the glass modal at the quick-connect panel's
  top-centre origin, `Modal.topOffset` below the key window's titlebar. It is
  not a sheet and is not centred on the window. It is `Modal.renameWidth`
  wide with the shared `Space.m` inset, so its field and row edges line up
  with the host panel's and its width reads as a quarter narrower.
- The field row is the quick-connect field: one `BorderlessSearchField` on the
  `Fill.field` capsule, filled with the current session name and selected,
  with focus in the field on open. A pencil SF Symbol takes the leading slot
  where the host panel shows its magnifier; the native text inset, clear
  button and I-beam stay. The placeholder is `Rename the session`.
- Below the field one `Height.modalRow` slot is always reserved, so typing and
  clearing never move the field. An empty field shows one centred line in
  `Font.callout` and `secondaryLabelColor`: `Type a name, then press Return`.
  When the field holds a different non-empty name the slot shows one selected
  row, `Rename to <name>`, in `Font.body` with the shared `Fill.selected`
  capsule and the `return` affordance. An unchanged name leaves the slot
  empty. A name the session model refuses replaces the row with the model's
  reason and selects the field text again.
- Clicking the row, or Return, renames the session and closes the panel when
  the name is valid. Escape, clicking away and an empty or unchanged name
  leave the session as it is. The panel height is the field row, one row and
  the `Space.m` insets, and never grows.

### Find bar

- Edit › Find… opens one compact bar in the top-trailing corner of the pane
  area, over the content and below the pane header. It is one capsule: a
  `GlassSurface` `Find.barHeight` (32) tall with
  `Radius.capsule(height: Find.barHeight)`. It is not a sheet or a panel.
- One horizontal row, leading to trailing, every control centred on the
  bar's centre line:
  - one native `NSSearchField` with the placeholder `Find`, in `Font.body`.
    It has no bezel, fill, focus ring, magnifier or clear button, so nothing
    sits behind the typed text and the capsule is its one visible shape.
    `Find.fieldMinWidth` (180) is its minimum width and `Find.barWidth` (380)
    the bar's widest allowed width;
  - the match count in `Font.findCount` (11 pt tabular digits) and
    `secondaryLabelColor`: `1 of 12`, `Searching…` while a scan is running,
    or `No results` when it finishes empty;
  - Previous (`chevron.up`), Next (`chevron.down`) and Close (`xmark`) as
    `NSButton` symbol buttons at `Icon.findBarControl` (11), in the
    accessory-bar style with `showsBorderOnlyWhileMouseInside`, so AppKit
    draws the hover and press bezel and the rest state has no fill. They are
    `Space.xxs` apart. There is no Done button.
  The bar's leading inset is `Space.l` and its trailing inset `Space.s`; the
  gaps are `Space.m` after the field and after the count.
- While the bar is open the terminal dims: the grid draws its own paper at
  `Find.dimAlpha` over the whole viewport, matches included, so the content
  recedes and no cell stays at full contrast. Every match is an outline: a
  rounded rectangle over its cells at `Find.matchRadius`, stroked at
  `Find.matchBorderWidth` in `tertiaryLabelColor`, the rest grey of the pane
  header controls, at `Find.matchAlpha`; the current match uses
  `Find.currentMatchAlpha` in the same grey. The outline is the one thing
  left undimmed, so a match reads as a quiet border rather than a bright
  patch. This is client drawing only: the mirror and the daemon never see it.
- Return is Next and Shift-Return is Previous, handled before the field editor
  so the terminal never receives the key. Escape closes the bar. A pointer
  click on Previous or Next returns focus to the field, so typing continues.
  The bar takes no terminal input and never writes to the pane.
- The search scans retained rows in short main-run-loop slices, so a large
  history never blocks a frame.

### Overlays (find, pane failure, undo, status)

- `GlassSurface`, which uses `NSGlassEffectView` on macOS 26+ and
  `NSVisualEffectView(.popover)` below.
- Radius `Radius.overlay`. No hand-made shadow, rim or border.
- Undo toast: 32 pt tall, 13 pt message, 11 pt countdown.
- A window-level failure or connection state is never a page or a full-window
  overlay. `PaneFailureOverlay` stays inside one pane when a single pane's
  program ends; the window shows a toast in the recipe below.
- **Pointer.** Chrome takes the arrow; only editable text and the terminal
  grid take the I-beam. AppKit does not clip a view's cursor rects to the
  views drawn above it, so a terminal cuts two things out of its I-beam: every
  `TerminalCursorCover` in its window and every visible subview of its own
  (the find bar). The first-run welcome, `PaneFailureOverlay` and
  `UndoToastView` derive from `TerminalCursorCoverView`, which draws nothing:
  it installs the arrow over its frame and asks the terminals to rebuild
  their cursor rects when it appears, moves, resizes or goes. Chrome prose is
  never selectable.

### Toasts

Every window-level progress or failure state is one toast in the configured
corner of the window content: the bottom trailing corner until the user picks
another one in Settings › Notifications. The pane area always shows the panes,
or the empty pane paper while the first frame arrives.

- **Cases.**
  - A start that takes longer than `Toast.connectingDelay` shows a native
    small spinner and a `Connecting…` title in our own words. It dismisses
    itself on success; a fast start shows nothing.
  - The local background service disconnecting or not answering shows the
    warning glyph, `The background service is unreachable`, the reason on
    one line, a Reconnect button and a close button. Reconnect runs the
    same start path and starts the daemon when it is not running. The last
    frames stay visible underneath.
  - A version mismatch or other `TerminalFailure` uses its title, detail and
    action title.
  - A control failure shows its title and detail with a close button and no
    action. It stays until closed or until the next control command succeeds.
  - A remote host failure keeps `Can't reach <host>`, the reason and Retry.
- **One per cause.** A repeat updates the existing toast; it never stacks a
  duplicate. Up to three stack upward with `Space.m` gaps, the oldest
  dismissed first.
- Composed from system views: `GlassSurface` + `NSStackView` +
  `NSImageView` + `NSTextField` + `NSButton`. The stack's only subclassing is
  the pointer rule below; it draws nothing of its own.
- **Width.** The capsule grows with its text from `Toast.minWidth` (320) to
  `Toast.maxWidth` (480). The text block takes the width the visible controls
  leave, so the labels never overlap a control. The full title and detail stay
  in the tooltip and the accessibility value.
- **Layout.** Leading glyph: the system `exclamationmark.triangle.fill` at
  `Icon.toast` (20) with palette rendering: the triangle in `labelColor` and
  the mark in `Surface.overlay`, so the mark reads as cut out of a solid sign
  in light and dark. It sits at the symbol's own size, centred vertically on
  the two lines. Title in `Font.headline` over
  detail in `Font.callout` and `secondaryLabelColor`, each on one line. The
  capsule is the title and one detail line at their measured heights; a
  longer detail truncates at its tail and stays whole in the tooltip and the
  accessibility value.
  The action is a bordered `NSButton` (`bezelStyle = .push`,
  `controlSize = .regular`, `borderShape = .capsule`
  on macOS 26 and later). The close button is a borderless circle with
  `xmark`, which fills with `Fill.hover` under the pointer. Padding is
  `Space.l` (12) horizontally and `Space.m` (8) vertically. The capsule
  radius is half the reserved height.
- **Pointer.** The whole capsule, controls included, takes the system arrow
  through its own cursor rect, and owns clicks over its rect. The toast is a
  `TerminalCursorCover`: terminals underneath cut its frame out of their
  I-beam cursor rects, because AppKit does not clip a view's cursor rects to
  the views drawn above it.
- **Placement.** Inside the content safe area, inset `Space.l` from the
  edges the configured corner names: bottom trailing by default, or any of
  the six corners set in Settings › Notifications (`notifications.position`).
  A bottom toast stacks upward, a top toast stacks downward, and it fades and
  slides in from its own edge. Full screen keeps the inset. It is never on the
  rim.
- Retry and Reconnect run in place and the warning glyph becomes a spinner.
  While focus is inside the toast, Return runs its action and Escape closes
  it. The toast is an accessibility group labelled with the title, its buttons
  are labelled, and a failure posts an announcement with the title and the
  reason.
- It fades and slides in with `Motion.focus`; Reduce Motion fades only.

### Glass modal

- One borderless `NSPanel` (`GlassModal.makePanel`): `isOpaque = false`,
  `backgroundColor = .clear`, `hasShadow = true`, `level = .floating`,
  `hidesOnDeactivate = true`. It can take key status for its field. Escape
  and clicking away dismiss it.
- Content is one `GlassSurface` panel with the derived concentric radius and
  `GlassModal.contentInset` (`Space.m`) padding; field and rows share it.
- The field row is `Height.modalField` tall: a borderless field with no bezel,
  no text background and no focus ring, centred on an `NSBox` capsule of
  `Fill.field` that spans the row.
- Rows are `Height.modalRow`, body text, `Space.l` side insets. The selected
  row is a concentric `Fill.selected` capsule painted by the row; the table
  draws no selection of its own. Pointer hover selects a row.

### Command palette

- The glass modal, anchored to the window's top centre, `Palette.topOffset`
  below the titlebar. The commands take the place of the quick-connect rows.
- Search: `BorderlessSearchField`, large control size, on the modal's field
  capsule.
- The result list is a native `NSScrollView` with a vertical system scroller
  and no custom scrollbar. The panel's height is the field row and
  `Palette.visibleRows` (8) rows; it never grows with the result count. More
  results scroll, and the list keeps the selection visible when the arrow keys
  move it.
- Rows: the title with matched runs in the headline weight, the glyph
  shortcut right-aligned, `›` for submenus. No category column, no subtitles,
  no footer hints.
- Menu name: "Command Palette…" (not "Finder").

### Settings

- `SettingsWindowController` (AppKit) owns the window.
  - Style mask `[.titled, .closable, .fullSizeContentView]`. There is no
    minimise or zoom, so AppKit dims them, as HIG settings.md requires.
  - `toolbarStyle = .unified`, frame autosave, centred on first open.
  - The window buttons, the navigation controls and the pane title share one
    toolbar row. The title is shown once, in the toolbar, and follows the pane.
  - Content size `Size.settingsWindow` (899 × 739, measured from the native
    frame at 2×); the minimum is `Size.settingsWindowMinimum` (760 × 560). A
    saved frame still restores.
  - Content is `NSHostingController(rootView: SettingsView)` with
    `sceneBridgingOptions` for toolbars and title.
  - There is no SwiftUI `Settings` scene.
- The toolbar's navigation item is one `ControlGroup` with Back and Forward,
  `.controlGroupStyle(.navigation)` and ⌘[ / ⌘]. macOS 26 draws the pair in one
  glass capsule; earlier systems draw the same native group. Back and Forward
  keep the pane history.
- `NavigationSplitView` with the sidebar column over the behind-window
  `NSVisualEffectView` (pinned `.active`, no opaque list fill),
  `.toolbar(removing: .sidebarToggle)` and `Size.settingsSidebar` (214) as the
  fixed width. The column overlays the derived sidebar tint at
  `Settings.sidebarTintAlphaDark` / `Light` and draws exactly one vertical
  `Divider()` at its trailing edge — the same system separator source a row
  divider inside a card uses, so the line is dimmer than the old hand-filled
  rectangle and never doubles the split view's line. A custom
  `separatorColor` fill is not used here.
- Search is an `NSSearchField` in a capsule of `Settings.searchField`, inside
  the sidebar frame the native window measures: `Settings.searchWidth` (194)
  by `Settings.searchFieldHeight` (29), `Settings.searchInset` (10) from each
  edge and `Settings.searchTop` (64) from the window top, with the placeholder
  "Search Settings". The large control size is set on the SwiftUI side and on
  the AppKit field, because SwiftUI's environment size overrides the field's
  own. The field keeps its native text field, delegate and accessibility
  role; ⌘F focuses it. It filters the sidebar rows and the pane controls as
  the user types. The Shortcuts filter uses the same field and height, spans
  the card width, draws a 1 pt `separatorColor` edge and a
  `Settings.controlTint` editing ring at `filterFocusRingAlpha` with no gap;
  the ring is a deliberate graphite exception to the system accent focus ring,
  like the recorder's ring.
- The first sidebar row is the Server status row on
  `Settings.statusRowHeight` (40), centred at 124 pt: daVinci's own
  `NSApp.applicationIconImage` at `Size.settingsStatusTile` (28) with its
  leading edge at 15 pt, "Server" in `Font.body`, the live daemon state in
  `Font.caption1` and `textSecondary` at a 51.5 pt text leading edge. Its
  selection fill is `Settings.statusSelectionHeight` (38): the icon plus the
  same 5 pt gap above, below and to the left, so the fill is defined by the
  icon rather than by the group row. It observes the same `DaemonStatusModel`
  the Server pane shows, never a fixed string. Selecting it opens the Server
  pane, so Server is not repeated in the groups below.
- Rows carry a `Size.settingsTile` (20) tile. A light window always draws the
  colour style: the tile ramps one system category colour (`tileColourLift` /
  `tileColourShade`) and draws the SF Symbol in white at `Settings.tileSymbol`
  (13) scaled to a whole 0.5 pt size. In a dark window the tile follows the
  system's Icon & widget style; in the dark style it is the fixed near-black
  `tileDarkTop` → `tileDarkBottom` squircle with a `tileDarkRimTop` /
  `tileDarkRimBottom` rim and the family colour's dark-appearance glyph. The
  seven families and their glyphs:

  | Pane | Glyph | Family |
  |---|---|---|
  | General | `gear` | grey |
  | Remote Hosts | `network` | blue |
  | Interface | `rectangle.split.2x1.fill` | indigo |
  | Terminal | `>_` prompt | graphite |
  | Shortcuts | `command` | grey |
  | Notifications | `bell.badge.fill` | red |
  | Developer | `hammer.fill` | blue |

  Every symbol glyph is monochrome, centred by its ink on the tile centre in
  both styles and appearances, and never touches the tile edge: its longer
  side is 0.60–0.70 of the tile, Interface's about 0.60 and Shortcuts' about
  0.65. A per-symbol whole 0.5 pt point size and `tileSymbolOffset` keep the
  edges on whole pixels at 2×. Terminal is the one documented exception: it
  has no SF Symbol. Its tile is the near-black screen in both icon styles,
  with the dark style's rim, and it draws a light `>_` prompt at its upper
  left in the system monospaced face at semibold, the way the macOS Terminal
  icon places one. The prompt's ink is about 0.53 of the tile wide, and
  `Settings.tilePromptLeading` / `Settings.tilePromptTop` (3 / 0) place
  its text frame so the visible ink insets are equal at about a fifth of the
  tile. A tile starts at 16 pt and the title at 43.5 pt
  (`Settings.rowTextLeading`), in `Font.body`, semibold when selected, on a
  `Height.settingsRow` (32) row. Groups are {General, Remote Hosts},
  {Interface}, {Terminal, Shortcuts, Notifications} and {Developer},
  separated by `Settings.groupGap` (13) and with no headings.
- The selected row is one rounded fill at `Settings.selectionInset` (10) from
  each edge, `Settings.selectionHeight` (31) tall and
  `Settings.selectionRadius` (8) continuous, a white (dark) or black (light)
  overlay at `Settings.selectionAlpha*` over the derived sidebar, never the
  accent blue, with no border, focus ring or second highlight. Hover uses the
  quieter `Settings.hoverAlpha*` overlay. Arrow keys move the selection.
- There is no detail header. Content is native grouped cards on the derived
  content base: `Settings.cardLeading` (21) after the sidebar,
  `Settings.cardTrailing` (20) before the window edge, `Settings.cardTop` (64)
  for the first card through `Settings.formTopCorrection` (8), the native
  grouped card radius (`Radius.settingsCard`), row text inset by
  `Settings.cardRowInset` (10), a `Font.headline` section title in `labelColor`
  outside the card, and a footnote under it in `Font.caption1` and
  `textSecondary`. A section heading never repeats its pane's title.
- Every pane builds from the kit in `SettingsKit.swift`: `SettingsSection`
  (13 pt semibold header, optional subtitle, trailing accessory, footer),
  `SettingsFooterNote(icon:)`, `SettingsRowLabel`, `SettingsHelpButton`
  (16 pt `info.circle`, 12 pt inline, opening a popover), `SettingsNavigationRow` (pushes a
  sub-page in the detail column; Back/Forward and the toolbar title include
  it), `SettingsTilePicker` (100 × 70 pt tiles, 12 pt radius, 3 pt ring, 3 pt gap
  and 3 pt ring gap, `pickerRing` accent in light and graphite in dark,
  semibold selected caption, centred art),
  `SettingsIconSegmented` (native
  `Picker(.segmented)` with `Label(title, systemImage:)`),
  `SettingsCopyButton` (36 pt circular bordered `doc.on.doc`) and
  `SettingsStatusHeaderRow` (32 pt icon, optional badge, semibold title,
  secondary subtitle, trailing capsule button).
- A pane adds one trailing toolbar item with the native SwiftUI `.toolbar` and
  `ToolbarItem(placement: .primaryAction)`; no shell API is needed.
- Panes, in order: Server/status, General, Remote Hosts, Interface, Terminal,
  Shortcuts, Notifications, Developer. Server leads because it describes the
  machine that runs every other section.
  - General: the live update card and the launch card. The update card is a
    `SettingsGeneral.appIcon` (32) app icon with a state badge (green check when
    up to date, blue download arrow when a release is available, an orange
    warning on failure), the live title from the update controller, a
    `Font.caption1` last-checked line from the persisted check date, and one
    trailing Check Now or Install Update… capsule. The launch card holds Show
    window on launch and Open at login through `SMAppService.mainApp`; its
    description is the live system state, and a login item that needs approval
    adds an Open Login Items Settings… button. There is no App Icon section and
    no client label because the app has no such setting. No update channel:
    this build has one signed feed and no beta feed.
  - Interface: one Appearance card with two tile groups, Color scheme (System,
    Light, Dark) and Pane style (Paper, Glass), separated by the measured
    divider; Color scheme writes `appearance` and Pane style writes
    `pane.material`. Reduce Transparency forces Paper and disables the pane
    style group with a footnote. The card also carries Tint with theme
    (`window.tintWithTheme`): on, the chrome derives from the terminal palette;
    off, the neutral system grouped tones and the untinted sidebar material.
    Under it, the Panes card has Pane spacing (Comfortable, Compact;
    `pane.spacing`, one gap value), Pane header controls (`pane.headerControls`)
    and Dim inactive panes (`pane.dimInactive`), then a Customize panes
    sub-page with the Dim amount slider (`pane.dimAmount`, 0 through 0.6).
    The Window card has Restore window size and position
    (`window.restoreFrames`). The Appearance card ends with Tint with theme;
    there is no theme import row. `theme.light` and `theme.dark` still choose
    the terminal palettes; they are edited in the file, not in Settings.
    Appearance is not duplicated in the View menu or anywhere else.
  - Terminal: a Typography card with the native Terminal font menu picker; one
    row of four pop-up columns (Font style, Font size, Weight, Line height)
    with labels above and one 23 pt box height,
    split by hairline dividers; and a three-line preview inset in the same
    card, three levels below the card tone in dark, in the effective palette,
    face, size and line height, updating live. Colors carries Improve text
    contrast, Use Display P3 colour space and Cursor colour. Cursor shows a
    live prompt preview, Cursor style, Blink speed and Force style. Behaviour
    keeps Hide pointer while typing, Copy on selection and Save terminal
    history.
  - Shortcuts: a full-width "Filter Shortcuts…" field, a footnote, then one
    card per section in this order: Global, Window, App, Sessions, Panes,
    Terminal, Find, Settings, Custom. Global lists Show or Hide daVinci, New
    Window and Command Palette; they work from any app while daVinci is in the
    background and are unbound until recorded. Each catalogue row is the
    command title and description with a 160 x 24 recorder pill at the
    trailing edge: a bound chord shows its key glyphs, an unbound row reads
    "Record Shortcut", and a recording row keeps the same 160 × 24 field,
    draws the graphite two-tone ring and shows the held modifiers at its
    leading edge. Escape cancels, Delete clears, hover shows a clear control
    and the context menu offers Reset to Default and Clear. The filter
    matches the action name, its description and a typed key (`cmd+k`, `⌘K` and
    `ctrl shift d` all match). A key already used by another action shows
    "Used by <action>. Replace?" with Replace and Cancel; the system's own
    chords (⌘Q, ⌘⇥, ⌘Space) are refused with a reason. Custom holds the user's
    shortcuts and a trailing "Add Custom Shortcut…" capsule that opens a
    native sheet (Name, Action, Text/Command/URL/Path, Open In, recorder,
    Cancel/Save). The toolbar's "…" menu offers Restore Default Shortcuts…,
    Import Shortcuts…, Export Shortcuts… and Open Shortcuts File. The pane has
    no fake controls: every row reads and writes `config.toml` or the
    shortcuts file.
  - Notifications: the in-app toast position, the master activity channels
    and one row per state daVinci can detect. The position control is a
    96 × 52 pt mini screen with two rows of three 24 × 10 pt capsules, the
    selected one filled a step lighter with an 8 pt inverse checkmark; clicking
    chooses a corner and the arrow keys move it. Program activity carries the
    real master switches, a native `NSSlider` volume control with ten ticks and
    speaker glyphs, and the live system-notification authorisation with a link
    to System Settings when it is off. Each state row is a 24 pt system-colour
    gradient circle with a white 12 pt SF Symbol, the state's name and a
    `ListFormatter` summary of its channels, and it pushes a sub-page with the
    state's own switches and its system-sound pop-up. The states are Working,
    Failed and Done, all from a program's OSC 9;4 progress report; a bell or
    attention request is not reported by the daemon, so there is no state for
    it.
  - Remote Hosts: a globe empty state with one caption and Add Remote Host…,
    then saved SSH host rows with a status dot, host, user, key path and
    connect/remove, and an SSH agent section that says the system agent and
    key files are used. Adding opens the quick-connect panel.
  - Developer: developer mode, the config file location and, while the mode is
    on, the open and reload actions, the config's loaded state and the local
    socket. The mode also installs a Developer menu with the same real reload,
    open, reveal and copy actions, and removes it when turned off. This build
    has no experimental flags, so the pane says so.
  - Server/status: the local daemon's running state, version, socket, start
    time, copy-socket and open-log actions. It offers Start Server when the
    daemon is stopped and no stop or restart: stopping the daemon ends the
    owner's sessions.

- Do not add Integrations, iOS/iPadOS, Tailscale, device pairing or a web
  client. Every control reads and writes `config.toml` or opens a system
  panel, and a change applies live.
- Empty states: SF Symbol 28 pt, headline, one caption, one capsule button.

### Sheets

- `NSViewController` in a sheet; standard `NSGridView` form; no colon labels;
  `Cancel` left of the default button, right-aligned; Enter default, Escape
  cancel.
- One rename prompt serves tab rename and the other rename prompts. It is the
  glass modal, `Modal.promptWidth` (340) wide and centred on its window: a
  centred `Font.headline` title (for example `Rename Tab`), the modal's field
  capsule holding a borderless `NSTextField` filled with the current name and
  selected (the field label is its placeholder and accessibility label), then
  the native push buttons. It uses `Space.xl` (16) content insets and
  `Space.l` between rows.
- Rename is the default button (Return). Cancel and Escape close it, as does
  clicking away. An empty or whitespace-only name is refused: the prompt stays
  open, shows a short reason in `Font.caption1` and `secondaryLabelColor`
  under the field, and selects the field text again. A validator's refusal
  does the same. It closes only after the name is accepted.

### About

- A wide titled and closable `NSWindow`, non-resizable, with an empty title,
  no toolbar and only the close button enabled. It uses the standard macOS
  About layout: `.fullSizeContentView`, `titlebarAppearsTransparent`, hidden
  title visibility and `titlebarSeparatorStyle = .none`, so the window
  background runs under the window buttons and there is no separate title
  band. It is one instance, centred the first time; Command-W and Escape
  close it.
- Content is two columns with `About.width` (528) content width; the metrics
  are measured from the standard macOS About layout at 2×. The left column is
  the bundle's generic app icon (`NSApp.applicationIconImage`) at
  `About.icon` (136), `About.leading` from the edge and vertically centred on
  the whole content. The right column starts `About.columnGap` after the icon
  and `About.top` below the window's top edge. It is left-aligned: the name in
  `Font.aboutTitle` (36 pt regular); directly under it, with no extra
  spacing, `Version <short version> (alpha)` in `Font.body` and
  `secondaryLabelColor`; the local daemon's version as `Server <version>` in
  the same style, only when the running daemon reports one. After the large
  `About.versionToText` gap comes one small paragraph in one wrapping text
  field, `Font.caption1` (11 pt) and `secondaryLabelColor` at normal line
  spacing: `An open-source terminal multiplexer for macOS, written in Zig.
  Copyright © <year> daVinci. All rights reserved.` It wraps at
  `About.textWidth` to exactly three lines; if a font change breaks that, the
  width changes, not the text. The year is read from the current calendar,
  and the release stage comes from `AboutPanel.releaseStage`, the one place
  it is written. `About.textToButtons` below the paragraph, two standard push
  buttons sit on one row, `Space.m` apart, right-aligned with the column's
  trailing edge at `About.trailing` and `About.bottom` from the window edges:
  `Contributing Guide` and `Star on GitHub`.
- `Contributing Guide` opens `CONTRIBUTING.md` on the repository's main branch
  and `Star on GitHub` opens the repository page, both in the default browser
  through `NSWorkspace`. Both use AppKit's normal push-button focus, keyboard
  and pointer behaviour.
- The repository URL comes from `AppLinks.repository`; the contributing-guide
  URL is derived from it, so no second copy of it exists.
- There is no `What's new` row, copy-version or copy-link action,
  acknowledgements or licence line.
- The window sizes to its content and keeps its centre when the optional
  daemon line appears.

### Menus and shortcuts

- The app runs on the AppKit lifecycle. `MainMenuBuilder` sets
  `NSApp.mainMenu` once, in `applicationWillFinishLaunching`, and sets
  `servicesMenu`, `windowsMenu` and `helpMenu`. There is no SwiftUI `App` or
  scene.
- Order: app menu, File, Edit, View, Window, Help.
  - App menu: About daVinci, Check for Updates…, Settings… ⌘,, then Services,
    Hide ⌘H, Hide Others ⌥⌘H, Show All and Quit ⌘Q. Settings is one plain item
    that opens the Settings window; the per-pane commands stay in the
    shortcut catalogue so a recorded binding still opens its pane.
  - File: New Session ⌘N, New Window ⇧⌘N, Add Remote Host…, Go to Directory…
    ⇧⌘O, the Sessions list (Session 1–9 on ⌘1–⌘9), Next Session ⌃⇥,
    Previous Session ⌃⇧⇥, First Session, Last Session, Rename Session…,
    Close Session ⇧⌘W, Close Pane ⌥⌘W, Close Window ⌘W and Reopen Closed
    Pane ⇧⌘T.
  - Edit: Undo ⌘Z and Redo ⇧⌘Z; Cut, Copy ⌘C, Paste ⌘V and Select All ⌘A; a
    Find submenu with Find… ⌘F, Find Next ⌘G, Find Previous ⇧⌘G and Use
    Selection for Find ⌘E.
  - View: Command Palette… ⌘K, Split Right ⌘D, Split Down ⇧⌘D, Split Left,
    Split Up, Zoom Pane ⇧⏎, Equalize Panes ⌃⌘=, a Panes submenu of focus and
    divider commands, Bigger ⌘=, Smaller ⌘−, Actual Size ⌘0, Scroll to Top
    ⌘↑, Scroll to Bottom ⌘↓, Scroll Page Up ⌥⇞, Scroll Page Down ⌥⇟, Dim
    Inactive Panes, Use Glass Panes, Always Show Pane Header Controls and
    Enter Full Screen ⌃⌘F. **No Appearance submenu.**
  - Window: Minimize ⌘M, Zoom, Show Main Window, Next Window ⌘`, Previous
    Window ⇧⌘`, Minimize All, the Hidden Windows submenu and Bring All to
    Front. AppKit appends the window list.
  - Help: daVinci Help ⇧⌘/, Keyboard Shortcuts and Diagnostics.
- The shortcut catalogue covers every real command: at least **80 actions**
  in the groups Window, App, Sessions, Panes, Terminal, Find and Settings.
  Every action has a menu item in the menu where it belongs, or a Settings
  section it opens, and a catalogue row. Defaults are unique across the
  catalogue.
- The Shortcuts page adds two groups the menu cannot express. Global chords
  live in `shortcuts.toml` under `[global]` and are registered with Carbon's
  `RegisterEventHotKey`, so they work with daVinci in the background; they are
  unbound until recorded and are unregistered on change and at quit. The
  user's own shortcuts live under `[[custom]]` with a name, key, kind and
  text: Send Text uses the paste path to the focused pane, Run Command opens
  the chosen session or split and types the command through the login shell,
  and Open URL / Open File hand a validated URL or existing path to the
  system. Both tables are parsed defensively; a malformed line is reported and
  skipped, and the standard `shortcut.<action>` lines stay in `config.toml`.
- One namespace covers catalogue, global and custom chords. Recording a used
  chord offers Replace or Cancel, and Replace clears the other owner before
  the new binding applies. ⌘Q, ⌘⇥ and ⌘Space are refused with the system
  reason.
- Every command item carries its action's raw value as its identifier, so
  `MainMenuBuilder.applyShortcuts` can set its key equivalent from
  `ShortcutRegistry` at install and after every config reload. A recorded
  binding wins. An unbound action shows "None" in the catalogue and no chord
  in its menu item, and returns the key to the program. Do not create an
  action with no handler.
- `shortcut.go-to-directory` defaults to ⇧⌘O because ⇧⌘G is Find Previous.
  `shortcut.new-tab` and the `shortcut.find-*` actions follow the standard
  shortcuts in HIG keyboards. An explicit `config.toml` value always wins.
- On macOS 26 and later, the app's own command items carry SF Symbols; the
  standard items keep the system's icons.


## 4. Banned patterns

These are banned. `scripts/design-lint` catches the mechanical ones; the rest
are review blockers. Violations that predate the lint are listed in
`scripts/design-lint.baseline`; a change that fixes one removes its line with
`scripts/design-lint --update-baseline`, and no change adds a baseline line
without review. When the baseline is empty, delete it.

- `NSColor.separatorColor.withAlphaComponent(...)` in chrome.
- `NSColor(white:` / `NSColor(srgbRed:` in chrome outside `DesignTokens`.
- `systemFont(ofSize:` / `monospacedSystemFont(ofSize:` outside
  `DesignTokens` and `TerminalTheme`.
- `layer?.borderWidth` outside `DesignTokens`.
- `NSBezierPath` / `NSGradient` / `NSShadow` outside the terminal renderer.
- `NSPanel(styleMask: [.titled` for a palette/popover.
- `TextField` for a shortcut.
- A new `NSView` subclass without a recipe in this file and a baseline line
  added in the same change. Prefer composing system views.
- Moving, re-parenting, hiding, removing or frame-nudging an AppKit-owned view
  (standard window buttons, title-bar container, toolbar internals).
- Looking up a view by class name (`className`, `NSStringFromClass`) or
  reading private keys (`value(forKey: "_…")`).
- Hand-drawn glass, gradients, rims, highlights or shadows on a pane or card.
  Liquid Glass on the header controls or behind terminal text without the
  measured 7:1 paper tint. Comfortable pane cards are the only content-layer
  glass and use the system `NSGlassEffectView` (D80); below macOS 26 and in
  Paper the card draws at most one plain `separatorColor` hairline.
- A Settings selected row in the accent blue; a flat or fixed sidebar tile
  (tiles use one system colour's gradient); a settings control that does not
  read and write a real config key.
- A command without a handler, or a command missing from the shortcut
  catalogue.
- A hardcoded `Terminal`, shell name or host name in chrome.


## 5. Accessibility and appearance matrix

Every UI change is checked in:

- Light and dark.
- Increase Contrast.
- Reduce Motion.
- Reduce Transparency, including the Glass → Paper fallback.
- 1× and 2×.
- VoiceOver: role, label, value, focus order.
- Full screen and split screen.


## 6. Verification

- `scripts/design-lint` — banned patterns and token usage. `scripts/check`
  runs it.
- `scripts/design-shot` — builds the test binary, runs the offscreen design
  mode and sorts the PNGs for a UI PR into
  `.context/design-shots/<branch>/light`, `/dark` and `/fullscreen`.
- `davinci-app-test --design` — renders the window, the focused and unfocused
  pane card (with its header), the find bar, the palette, the rename sheet,
  the session rename panel beside the quick-connect panel and the Settings
  shell offscreen at 2× and asserts:
  - the gap and the pane differ by at least 6 luminance levels in light and
    dark, with the gap lighter in dark and darker in light;
  - the focused card draws `Surface.paneFocused` and the unfocused card draws
    `Surface.pane`; in dark the rendered focused fill is 1–2 levels deeper and
    its title ink at least 10 levels brighter, and in light the focused fill is
    3–4 levels brighter with the unfocused title at less contrast; Increase
    Contrast keeps the step at least as strong;
  - every comfortable card below macOS 26 and in Paper draws one plain
    `separatorColor` hairline at rest, dark and light, at 1× and 2×, uniform on
    all four sides and distinct from the paper, with no gradient layer;
    Increase Contrast forces Paper and widens and strengthens the hairline,
    compact spacing draws no edge, and the hairline follows the continuous
    corner;
  - every header is 40 pt with a 13 pt medium title and a 13 pt regular path;
    the leading slot starts above column 0 and sits in no capsule;
  - the four controls are 22 pt with 11 pt symbols, visible on the focused pane
    and on hover, have a circular fill only on hover or press, and Close is
    disabled and faded on a single pane;
  - a program's reported progress draws the native spinner or the circular
    determinate indicator in the leading slot, and output alone draws nothing;
  - the window buttons sit inside the first pane, their row centre matches
    every header, and the first title starts after them;
  - every card edge keeps one gap at rest and at each tested divider position
    on each axis, and the bitmap measures every window edge and both divider
    directions at rest for the 1-, 2- and 4-pane windows in light and dark at
    1× and 2×, failing an edge that differs from `Space.paneGap` by more than
    0.5 pt;
  - an installed pane card over a plain ground in the fallback path draws the
    one plain separator hairline, uniform on all four sides and distinct from
    the paper, paints a body tone of its own in light and dark, and installs no
    gradient layer, so a surface that a WindowServer edge or an inactive wash
    replaces is caught;
  - over a black and a white test backdrop the rendered Glass body shifts by
    at least 12 luminance levels while the default text stays at or above 7:1
    on both;
  - on macOS 26 and later a comfortable Glass card installs the system
    `NSGlassEffectView` with the content in `contentView`, the card radius,
    clear style in both appearances, and the paper tint at `Glass.paneTintAlpha`
    with the focused step, and draws no border or gradient layer; the fallback
    below macOS 26
    is the behind-window material in the `.active` state with one plain
    `separatorColor` hairline; Paper and Reduce Transparency install no
    material; compact keeps the fallback material with no edge;
  - Settings uses the 220 pt sidebar, 32 pt rows, 20 pt tiles, the unified
    toolbar's Back/Forward group, the live Server status row, and the grey
    `Color.settingsSelection` with no accent hue.
  - the live-composite check captures the real WindowServer-composited
    workspace window in light and dark through a temporary bundled helper (a
    clear own window needs key status, which an unbundled command-line process
    cannot hold). It writes `live-composite-light.png` and
    `live-composite-dark.png` and fails when the gap equals the unfocused
    paper, the focus step is 0, or a corner pixel between cards differs from
    the gap by more than 2 levels. On macOS 27 it measures dark 34 unfocused,
    32 focused, 36 gap and 140–160 control glyphs, and light 255 focused, 252
    unfocused, 244 gap with every corner matching the gap. Where no window
    server or active GUI session exists it prints a skip with the reason.
- `scripts/design-ax` — launches the dev bundle and checks the live window
  through the Accessibility tree: the standard window and its buttons, their
  owner and hit areas, the first pane's button band and the header row centre,
  the menu bar and its File, Edit, View and Settings items, minimise
  and full screen, and with `--click` the split control, a header drag and the
  title-bar double-click preference. It also opens File › Add Remote Host…,
  confirms the quick-connect field has focus, types a host, checks the SSH row
  appears and that Escape dismisses the panel. Offscreen renders cannot show
  glass, title bars or window buttons because WindowServer composites them,
  which is why this check exists. It needs Accessibility permission, so it is
  not part of `scripts/check`.

A PR that changes chrome without these artefacts is not ready.
