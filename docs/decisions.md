# Decisions

Append; do not rewrite accepted history. Use: status, decision, reason, consequence, revisit condition.

## D1 — Mirroring client/server

**Accepted.** The daemon and each client use a terminal engine; clients receive snapshot plus ordered events. This gives persistence and native scroll/search without a terminal nested in a terminal. It costs duplicate terminal state and strict ordering. Revisit only if differential tests cannot be made reliable.

## D2 — Public libghostty-vt C API, pinned to 1.0.2

**Accepted.** It supplies tested terminal behavior and snapshots under MIT. One wrapper owns all calls. We own fonts and rendering. Updates require differential, snapshot and performance tests. Do not depend on application internals.

To update the pin, verify the publisher signature on `SHA256SUMS` and the archive SHA-256, use `zig fetch` on the verified XCFramework to get the content hash for `build.zig.zon`, then refresh the licenses and notices from the matching source release.

## D3 — Zig core, Swift/AppKit app, CoreText/Metal renderer

**Accepted.** Zig suits the PTY/daemon core and C ABI; native Swift APIs suit macOS UI. We avoid maintaining Objective-C bridges for the entire app. See D11 for tooling.

## D4 — One per-user daemon, one state-owning thread

**Accepted for v1.** It simplifies ordering and the trust boundary. Measured parsing leaves headroom, but one crash affects all sessions. Keep third-party extension code out. Revisit one process per window if fault injection or profiles justify its complexity.

## D5 — launchd through SMAppService

**Accepted for v1, narrowed by P0.7.** The app should not parent user work, so a release app registers its bundled daemon as a per-user agent in the `Aqua` session. The agent runs with `ProcessType=Interactive`, starts at login, and restarts only after a failed exit with a throttle. The plist is packaging input: the app validates it before registering and re-registers when the app moves or the daemon file changes. Environment comes from P1.5, never from an agent plist. Until P14.3 ships a stable Developer ID identity, an update may leave launchd's recorded code requirement stale; an update must boot the job out and re-register rather than assume `unregister()` repairs it. Revisit if signing, privacy identity or environment tests fail.

## D6 — Explicit resync instead of unlimited buffering

**Accepted.** A slow client must not slow a program or exhaust memory. Snapshot bandwidth is the cost.

## D7 — No network listener in v1

**Accepted.** Local peer checks and SSH are smaller security surfaces than inventing authentication. Extended by D18.

## D8 — MIT and original implementation

**Accepted.** Keep the existing MIT license. Third-party use is API-level with notices. Contributions follow the originality rules.

## D9 — Equal engine builds for terminal attachment

**Accepted.** The snapshot format has no cross-version ABI promise. Control operations remain version-negotiated, and plain-text read remains available during mismatch.

## D10 — General multiplexer with browser panes

**Accepted.** V1 focuses on normal sessions, tabs and splits. It does not include an attention inbox, notes or research captures. Browser is a second pane type using the system's WebKit in the app. This avoids bundling a browser engine, but web pages do not survive app exit and engine compatibility is limited. Revisit only if required sites fail in WebKit.

## D11 — SwiftPM and Command Line Tools; Xcode optional

**Accepted.** The app builds with SwiftPM and a script assembles the bundle, so there is no Xcode project to maintain. Metal shaders compile at run time, the icon is a plain `.icns`, and Swift tests use a small runner until a tested alternative exists. Xcode is needed only for tools it alone provides. Revisit if startup shader cost or a required SDK demands a full Xcode build.

## D12 — Windows, tabs and panes only

**Accepted.** Users see no workspace, session or ownership concept. Supersedes the workspace level in earlier documents. The active view sets size. Revisit only if daily use shows a real gap.

## D13 — Daemon encodes input

**Accepted.** Encoding needs authoritative terminal modes; client mirrors can lag. Costs a wider input protocol and makes CLI key input identical to the app's.

## D14 — Undo instead of confirmation

**Accepted.** Closing hides a live program for 30 seconds before terminating it. Costs a short-lived process and a closing state. Only Stop Everything and irreversible data loss confirm.

## D15 — Size, snapshot, subscribe

**Accepted.** Attach applies size before snapshot in one loop turn, because a resize during history restore lost history in every probe. Later resizes during restore trigger a new snapshot.

## D16 — CLI attach draws from its mirror

**Accepted.** Passing program bytes to an outer terminal would produce duplicate query replies. Costs a small screen-diff renderer.

## D17 — History restores as text into a fresh terminal

**Accepted.** Saved engine snapshots carry modes and have no cross-version promise. Costs exact visual state after a reboot, not after an app restart.

## D18 — Remote Macs over SSH, in the first public release

**Accepted.** Use system SSH and a byte bridge to a per-user daemon on the other Mac; no listener, account or relay. Users arrange reachability. The protocol is transport-neutral and windowed from the start. A remote daemon is untrusted. Costs P0.8, flow control and a version bridge. Revisit only for non-Mac hosts.

## D19 — One machine per window

**Accepted.** One daemon owns a whole layout, so reconnect and persistence stay simple and it is always clear where a command runs. Revisit if daily use needs mixed splits.

## D20 — PR labels from file paths

**Accepted.** Use GitHub's [PR Labeler](https://github.com/actions/labeler/tree/v7.0.0) to route reviews by changed paths. Pin the action by commit. It reads configuration from the base branch and can apply existing labels to fork PRs without executing their code. Labels aid triage and carry no merge requirements. Revisit if the labels stop helping maintainers find relevant PRs.

The hosted action uses the [MIT license](https://github.com/actions/labeler/blob/v7.0.0/LICENSE). It runs on GitHub Actions and is neither vendored nor distributed with daVinci.

## D21 — Acquire the controlling terminal in the spawned process

**Accepted.** Darwin requires the session leader to call `TIOCSCTTY`. The daemon uses `posix_spawn` to start its own executable in a fresh session with the slave on fd 0–2. Its internal launcher acquires the controlling terminal and calls `execve` in the same PID.

The launcher starts with an empty environment. A private socketpair passes the target environment and reports setup and exec failures. The launcher endpoint closes on exec. The daemon bounds the exchange to two seconds and reaps the child on failure. This costs one extra image load per pane and keeps the target's environment out of the launcher’s startup.

## D22 — Bounded negotiated control JSON

**Accepted for v0.** The [control contract](protocol.md#control-json) uses the negotiated version, typed request and response objects, stable errors and revision guards for destructive operations. Both peers can validate the same grammar before dispatch or use. Window listings page over shallow summaries so the model's split depth and escaped titles fit the control limits. Request IDs correlate replies within a connection. Recovery after interrupted mutations needs a fresh state read. Revisit the schema at version negotiation if independent endpoints cannot preserve the bounds or require an incompatible result shape.

## D23 — Opt-in output credit per subscription

**Accepted for v0.** The [flow-control contract](protocol.md#flow-control) grants bounded credit to each opted-in subscription and returns it through cumulative acknowledgments. An explicit attach response field lets older peers keep their existing behavior. Consecutive IDs separated by parity let a receiver recognize acknowledgments in flight after resynchronization without keeping ended subscriptions. A screen-only snapshot uses the same attach sequence; a later full attach establishes a new boundary for history.

## D24 — Bound handshake and frame receive time

**Accepted for v0.** Use a version-independent, two-frame bootstrap. A common
control version permits connection-level requests even when the engine IDs
differ. Only a matching engine can open a terminal stream. Endpoints use
absolute monotonic deadlines for the whole handshake and for each partial
incoming frame so silence and incremental progress cannot hold a connection
indefinitely. No extra protocol response is required to close a failed
handshake. Revisit timing with remote latency evidence, and engine compatibility
only with independently tested snapshot restore across builds.

## D25 — Versioned, atomic saved layout

**Accepted for v1.** Use a [bounded JSON file](persistence.md) with explicit
layout fields, a serialized disk worker and same-directory atomic replacement.
The layout is cheap to inspect and can evolve by forward migration. An
interrupted save preserves one complete layout. Keep unknown versions on
disk so older binaries do not discard newer state. Revisit if measured
layout size or save time makes full replacement impractical.

## D26 — Saved history is bounded styled text

**Accepted for v1.** Save each terminal pane's active screen and scrollback as
styled VT text with no extras, at most 2 MiB of text per pane, in a private
`history/` directory beside `state.json`. A short version header lets a later
binary reject an incompatible file instead of feeding it to a shell. Saves use
the same-directory atomic replacement as the layout and repeat at most
every 30 seconds after output changes and on a clean stop. A private window and
a disabled global or per-window switch never write history and remove an
older file. Restore writes the text into a fresh terminal before the new shell
starts, so saved modes and cursor state can never reach a new program. This
costs styled history after a restart but not exact visual state or process
resumption. Revisit the encoding if measured history size or replay time makes
text files impractical.

## D27 — Daemon replacement waits for zero sessions

**Accepted.** App updates ship a matching daemon, but replacing the running one
must not end a session by itself. The app compares the bundled daemon with the
running image and keeps the old daemon while any session remains. When the last
session ends, the bundled daemon may start because no work is left to lose. The
same rule applies when the running daemon is newer than the app, so neither an
upgrade nor a downgrade ends a session silently. Ending sessions early is a
separate, named, destructive choice. Launch-agent repair uses the same gate,
because `unregister()` stops the running job. The daemon protocol still carries
no release version; the app derives it from the shipping release and the
on-disk image identity. Revisit if P14.6 live handoff makes an in-place upgrade
safe.
## D28 — Bounded, non-adopting handoff journal

**Accepted for the P14.6 experiment.** An in-place `exec` may replace the
daemon image without ending sessions, but only through a bounded journal. The
writer serializes generation, PID, each pane identity, inherited master
descriptor, size, sequence, partial input and an opaque snapshot payload to a
same-directory temporary file, syncs it, decodes it back, then atomically
renames it and syncs the directory. The new image validates the same record
and the descriptor identity before adoption, restores close-on-exec, and
removes the journal. Any missing, truncated, oversized, corrupt or
unknown-version record is not adopted; the caller continues without the
inherited panes instead of guessing. The journal is private to one `exec`, is
not the saved-layout format, and does not add a protocol message. This costs
one file write and fsync per handoff. Revisit when the public terminal API can
restore an authoritative pane from a snapshot and the P14.5 update gate wires
the handoff into `davincid`.

## D29 — Signed, user-initiated app updates without an updater dependency

**Accepted for v1.** Use a small in-repo updater instead of adding Sparkle or another update framework. The feed is a bounded JSON envelope whose Ed25519 signature covers the exact payload bytes; the payload names the bundle, version, build, HTTPS artifact URL, SHA-256 and size. The app verifies the feed key before reading any field, downloads only after the user chooses an available release, checks the archive size and digest, extracts with the system `ditto`, validates the extracted bundle's identity and code signature with the Security framework, and atomically replaces only the app bundle. Packaging supplies the feed URL and public key, so a development build without them has updates disabled and does no network work.

An app update has no daemon, PTY or session interface and never signals or restarts a daemon, so a build in a pane keeps running while the app bundle is replaced; the new app image is used at the next launch. Daemon replacement follows D27/P14.5. This costs a small amount of security-sensitive parsing and installation code to maintain. Revisit if maintaining the verifier becomes riskier than adopting a framework with an auditable, pinned release.

## D30 — Keep the working name daVinci with a release rename gate

**Accepted for pre-release.** Keep `daVinci` and adopt the original split-pane
V icon and the static site recorded in [brand](brand.md). The 2026-12-04 search
found live software-class word marks for `DA VINCI` and `DAVINCI`, including
Blackmagic Design's Class 9 film/video family, Vector Informatik's Classes
9/35/42 software-development marks, Ping Identity's Class 42 SaaS mark, Da Vinci
Media's Class 9 streaming mark, and others. The historical name itself is in the
public domain, but the spellings are identical and the classes overlap. The
project therefore uses a distinct one-word spelling and its own copy, icon and
site; it never uses `Resolve`, film/video language, a Leonardo likeness or
another owner's visual identity, and it claims no trademark rights. That is
enough for a pre-release repository, not for a public product, so the first
public release (P16.4) is gated on a written clearance opinion or a rename. A
rename must update the product name and prose, `com.davinci.app`,
`davincid`/`davinci`, `DAVINCI_` and every state path, the icon and the site.
Revisit on a credible objection (rename immediately), before P16.4, or when a
registrable name is chosen.


## D31 — Adaptive windows and gzip snapshot transfers for slow links

**Accepted for v0.** A windowed subscription starts at the 64 KiB minimum and grows only toward the bandwidth-delay product measured from cumulative acknowledgments, stopping at the granted 4 MiB ceiling. A local round trip or a stalled sample takes the fast path: local links use the full grant, and a stall returns to the minimum instead of waiting for an overflow. The daemon continues to enforce the existing byte accounting; adaptation only lowers the effective window, so overflow, RESYNC and screen-only catch-up are unchanged.

Snapshot transfers may gzip their chunks when the attach subscription asks for compression. Bit 1 of `SNAPSHOT_BEGIN` marks a compressed transfer and the declared length remains the decompressed size; a transfer that does not shrink is sent plain with the bit clear. The codec is Zig's standard-library flate implementation, so there is no new library dependency and the daemon's link set is unchanged. Clients bound decompression by the declared snapshot ceiling and reject corrupt or oversized output. History is fetched by a later full attach, never by appending to a READY-only boundary. Revisit the codec only with measured compression and CPU data on a real slow link.

## D32 — Keep the previous mirror engine bundled in isolation

**Accepted for v0.** Attachment still requires an equal engine build identifier, because the snapshot format has no cross-version ABI promise. Instead of proving cross-version snapshot decoding, the app ships the current mirror engine and retains the previous supported engine as a separate library image with its own isolation key. After `WELCOME`, an exact match to either build opens a terminal stream; a match to the previous build loads that image in isolation. The host validates the loaded handle's build and isolation key before use, so a snapshot is never decoded by another engine.

A daemon that matches neither bundled build is not disconnected. Connection-level control and plain-text `pane.read` remain available, and the window offers two named choices: keep plain text, which changes nothing on that machine, or install this app's matching daemon, which may restart that daemon and end its sessions. A version mismatch never ends a session by itself. A recorded snapshot fixture pins the decoder across future engine updates; if a new engine cannot restore it, the previous engine stays bundled. This costs one extra library image and its tests. Revisit only with independently tested cross-version snapshot restore.

## D33 — Pane program names come from daemon process facts, derived in the client

**Accepted for v0.** Pane title lines show the running program's display name, not a full path. The daemon already samples the foreground process group leader for fallback metadata; `pane.info` exposes that sample (name, executable path, cwd) and the latest program-set title on request. It does no file reads beyond the process lookup and keeps no new state per pane except the last title. The client derives a display name: for a local machine it walks up from the executable to an app bundle (its display name) or a package manifest (its display name or name), and otherwise shows the process name unchanged, so shells read as `zsh`. A program-set title is used only when the name is unknown. Nothing is hardcoded per program, and a remote machine's paths are never read locally. Polling is the client's choice and is bounded to focus changes and a slow timer; revisit if a pushed event is needed.

## D34 — Build the app with Xcode 26 or later and its macOS SDK

**Accepted.** The target look is the system's current design, which macOS applies only to binaries that declare a linked SDK of 26 or later. The app therefore builds with Xcode 26 or later — currently Xcode 27.2 and SDK 27.2 — which supersedes the "Xcode optional" part of D11; SwiftPM and the bundle script stay.

SwiftPM 6.4 records the deployment target in `LC_BUILD_VERSION` instead of the SDK, so `scripts/bundle` rewrites that field with `vtool` to the SDK that actually compiled the app, before signing. Without it the app declares SDK 14 and macOS keeps the legacy design even though the code was built against 27. `macos/Sources/CDavinci/target.c` gives the headers-only C target the object SwiftPM now expects.

`NSGlassEffectView` sits behind an availability check, so macOS 14–15 still runs the app with `NSVisualEffectView`. Revisit the minimum OS when the fallback cost outweighs the reach.

## D35 — Design tokens are the only source of UI constants

**Accepted.** Every font size, spacing, radius, height, alpha, colour and duration in app chrome comes from `DesignTokens.swift` and is documented in [design](design.md). Custom drawing is limited to surfaces AppKit does not provide: the tab strip's geometry, the daemon-owned split geometry and the terminal grid. Everything else uses system controls and materials. `scripts/design-lint` enforces the banned patterns against a shrinking baseline. This costs some freedom in one-off views. Revisit if a required surface cannot be built from system controls.

## D36 — AppKit owns the window frame; chrome follows the system

**Accepted.**
- The app runs on the AppKit lifecycle and `MainMenuBuilder` owns the whole menu bar. Settings is an `NSWindowController` that hosts SwiftUI, because the SwiftUI `Settings` scene replaced the menu bar and forced the preference toolbar.
- The standard window buttons stay in AppKit's title bar and the first pane header lines up with them, instead of moving the buttons into the header. Moving them broke clicks, full screen and accessibility, and depended on a private class name. Method: keep the standard title bar and no toolbar. The top row stays at the window's top edge and its header content row follows the buttons' measured centre line; the leading header starts `Space.afterWindowButtons` after the zoom button. A unified toolbar was spiked first and rejected because clicks on the top row's controls under the toolbar band did not reliably reach the controls. The measured values are in design.md section 3.
- The window base is a system material, panes are the terminal paper, separation comes from that contrast rather than hairlines, and hover uses the system fills.
- Focus is always visible: inactive panes dim (on by default, 20 %) and unfocused cursors are hollow. The cursor uses the text colour by default.
- Liquid Glass is the functional layer only, with `NSVisualEffectView` below macOS 26. Translucent panes are an option, off by default.
- There is one appearance control, in Settings.
- New SDK API sits behind `#if compiler` and `#available` guards, so the deployment target stays macOS 14.

This gives up exact pixel control of the buttons. The header follows AppKit's measured geometry, which can shift by a point between releases. Dimming lowers text contrast in inactive panes, so it is a setting. Revisit if AppKit adds public button placement, or if users want undimmed panes by default. This supersedes D35's mention of the tab strip.

## D37 — Native chrome contract v2

**Accepted.** [Design](design.md) is the contract for the native chrome:

- **Pane material.** Panes are paper over the window material. Glass is the
  default: the terminal paper is drawn at `Surface.paneGlassAlpha` (0.82) over
  a system material, and text stays opaque. Paper is the opaque alternative.
  Reduce Transparency falls back to paper. No hand-drawn gradient, rim,
  highlight or shadow.
- **Tone.** The dark appearance sits one step deeper than the system surfaces:
  `Tone.darkModeScale` (0.9) darkens the window and pane paper, the terminal
  paper, its selection and its ANSI palette. Light, the accent and the system
  label colours do not move, and the dark ANSI palette keeps the 4.5:1 AA
  floor. The scale lives in `TerminalTheme.swift` because the terminal module
  cannot see the chrome tokens.
- **Focus.** The focused pane has its own paper, `Surface.paneFocused`, built
  from `textBackgroundColor` and `labelColor`, so it reads as a raised sheet.
  Inactive panes draw `Focus.veil` at `Focus.inactiveDim` (0.2) when two or
  more are visible and Dim inactive panes is on. A single pane and the focused
  pane never dim. Focus stays visible in light, dark and Increase Contrast.
- **Header controls.** Split Right, Split Down, Close and More, each
  `Height.paneControl` (26), in one rounded capsule with `Fill.headerControl`,
  `Fill.headerControlHover` and `Fill.headerControlPressed`. The capsule is a
  normal control surface, not glass. Symbols use `Icon.paneControl` (13),
  `textSecondary` at rest and `textPrimary` on hover. The cluster is visible on
  the focused pane and on hover.
- **Window inset.** The top, side and bottom pane insets are equal:
  `Space.paneInset` and `Space.windowTopInset` (8). The standard window buttons
  stay AppKit's own views. The first pane header lays its content around their
  measured frames with `Space.windowButtonClearance` (10), using public API
  only. If a public method cannot put the buttons inside the pane header while
  keeping them clickable, a thin standard title band above the panes is the
  fallback and is recorded in the implementing PR. The buttons are never
  moved, hidden or re-parented.
- **Settings shell.** The window is at least `Size.settingsWindow` (900 × 620),
  with a `Size.settingsSidebar` (240) sidebar, a search field at the top, and
  back and forward in the detail header. Rows carry a `Size.settingsTile` (28)
  colored symbol tile; the selected row is `Color.settingsSelection`
  (`unemphasizedSelectedContentBackgroundColor`), never accent blue. Content
  is grouped cards with `Radius.settingsCard` (10), `Height.settingsRow` (38),
  `Space.settingsCard` (16), section titles outside the card and a footnote
  under it. It reads as a native macOS settings window, not a web form.
- **Settings content.** Panes are General, Interface, Themes, Terminal,
  Shortcuts, Notifications, Remote Hosts, Developer and the local Server/status
  pane. There is no Integrations, iOS/iPadOS, Tailscale, device pairing or web
  client. A control appears only when it reads and writes a real config key;
  appearance is one control, in Themes.
- **Remote.** Add Remote Host is a compact quick-connect popover with one
  search field (`user@host`, `ssh://user@host` or a saved host), a Connect row,
  Return to connect and Escape to dismiss; no form sheet. A native titlebar
  device control shows the current device and its sessions, with connect and
  disconnect. It is a public trailing `NSTitlebarAccessoryViewController`
  holding a pull-down button; its menu is rebuilt when it opens, marks the
  current session and never polls. It never moves the standard window buttons.
- **Terminal.** The default face is SF Mono (`terminal.font.family = ""`); an
  installed fixed-pitch family the user chose wins. 256-colour, truecolour,
  reverse-video and default-background cells paint the full cell box behind the
  text. The terminal paper follows the pane focus rules.
- **Pane title.** The title resolves in order: explicit rename, the daemon's
  program name, the working directory name, then a neutral starting state.
  Never `Terminal`; never a hardcoded shell name. The subtitle is the working
  directory when it is not the title.
- **Shortcuts.** Every real command has a menu item and a catalogue entry, with
  at least 80 actions across App, Window, Sessions, Panes, View, Terminal,
  Settings, Remote and Help. Defaults are unique. A recorded binding wins and
  the menu shows the live chord; an unbound action shows None. No action is
  created without a handler.
- **Motion and materials.** D34–D36 stay. New hover and pressed states use
  system fills and `Motion.hover`; Reduce Motion disables them. Liquid Glass
  remains only `GlassSurface` / `NSGlassEffectView`; the header capsule is not
  glass.

Focus needs a raised paper because one flat fill left every pane looking
alike. Controls should read as AppKit chrome, so the header capsule uses the
standard control fills rather than glass. Settings follows the native
grouped-card shell so it does not read as a web form; its colored sidebar tiles
use semantic system tints, not fixed values. The window buttons stay AppKit's
because moving them broke clicks, full screen and accessibility (D36).

This gives up exact pixel control of the first header around the buttons, and
lands some tokens before their implementing tasks. Revisit if Glass panes hurt
legibility, if the Settings shell cannot be built from system views, or if
AppKit adds public window-button placement.

## D38 — Inset glass panes with the window buttons in the first pane

**Accepted.** The owner asked for the five-pane window to read as inset glass
cards, with AppKit's standard window buttons inside the first card rather than
above it. Apple HIG reasons: Liquid Glass is the platform's functional-surface
material, concentric shapes make the inset cards sit inside the window, and a
unified toolbar is where macOS places window controls.

- **Frame.** One gap token, `Space.paneInset` (6), on the sides and bottom, and
  `Space.paneGap` equal to it between cards and at dividers. The top inset is
  derived from the measured window buttons instead of a second constant. Full
  screen keeps the gap; only the button logic switches off.
- **Glass.** A pane card is `NSGlassEffectView` on macOS 26 and later, with its
  header and body as the `contentView` and the pane paper as
  `tintColor` at `Surface.paneGlassTint` (0.84). Below macOS 26 it is an
  `NSVisualEffectView` with `.underWindowBackground`, blending
  `.behindWindow`, and the same tint. The tint is measured: the default text
  stays at 7:1 over the darkest and brightest test backdrops. Reduce
  Transparency and Increase Contrast use opaque Paper. Glass panes are the one
  content-layer exception; floating chrome still follows D37.
- **Window buttons.** An empty `NSToolbar` with `toolbarStyle = .unified` lets
  AppKit place its standard buttons inside the first pane. The measured
  `.unified` frame gives a 13 pt inset in the current 6 pt pane; `.unifiedCompact`
  gives 6 pt, so `.unified` is used. The top-row top, every header centre and
  the first title offset are derived from `WindowChrome.buttonsFrame(in:)`;
  no button is moved, hidden or re-parented.
- **One header row.** Every pane header has the same height: the kind mark
  (`>_` for a terminal, `globe` for a browser), the title, the folder, then
  Split Right, Split Down, Zoom and Close. There is no capsule and no More
  button; Zoom and New Window live in the View and File menus and the header's
  context menu.
- **Focus.** Both focus states draw `Surface.pane`. Unfocused panes carry the
  window base tone at `Focus.inactiveDim` (0.2), so they read slightly lighter
  and greyer in dark and greyer in light, and the focused pane is the subtly
  darker, crisper one. Never black.

This gives up the raised focused paper and the header capsule from D37. It
costs one extra system material per pane and a toolbar row in the title bar.
Revisit if glass panes hurt legibility, if an OS release stops placing the
buttons this way while keeping them clickable, or if AppKit adds a public
window-button layout guide.

## D39 — No custom app icon

**Accepted.** The app ships the system's generic application icon. The owner
asked for the generic icon, so `scripts/bundle` writes no `CFBundleIconName` or
`CFBundleIconFile` and copies no `Assets.car` or `.icns`, and `brand/` carries
no icon artwork. In-app uses of `NSApp.applicationIconImage` therefore show the
generic icon. This supersedes the icon part of D34 and the icon statements in
D30 and [brand](brand.md). A release that needs a store icon makes a new
decision. Revisit only if the system's generic icon is not acceptable for a
signed distribution.
)

## D40 — Panes start from an allowlisted environment

**Accepted.** A pane's environment is built from an allowlist, not copied from
the daemon and filtered. The daemon may be started from a terminal, an agent's
shell or the app, and its environment can hold another tool's configuration
JSON, session ids, provider keys, a stale `PATH`, `NODE_OPTIONS`, `DYLD_*` or
nested-terminal markers (`TMUX`, `INSIDE_EMACS`, `VSCODE_*`). Copying that into
every pane made a coding-agent CLI reject its own configuration and gave every
program secrets it never asked for (AGENTS.md rules 8–9).

- daVinci sets `TERM`, `COLORTERM`, `TERM_PROGRAM`, `DAVINCI_PANE` and
  `DAVINCI_SOCKET`.
- `HOME`, `USER`, `LOGNAME` and `SHELL` come from the account record, never
  from the environment.
- `PATH` is launchd's default user path. `/etc/zprofile` and the user's rc
  files build the rest, as in any login shell.
- `LANG`, `LC_ALL`, every `LC_*`, `TZ`, and absolute `TMPDIR` and
  `SSH_AUTH_SOCK` pass through when present and well-formed.
- `LANG=en_US.UTF-8` is the fallback when none of `LANG`, `LC_ALL` or
  `LC_CTYPE` arrived, because a UTF-8 locale keeps character width and input
  correct.

The CLI auto-start and the app start the daemon with the same allowlist plus
`DAVINCI_SOCKET`, so the daemon's own environment is clean before panes copy
from it. A user who needs a variable sets it in their shell rc files: every
pane runs the login shell, so the variable arrives the same way it would in
Terminal. A configurable `terminal.environment` table is a separate change: it
needs a protocol change to carry the table to the daemon, so it is not part of
this decision.

## D41 — One pane size authority; Menlo 12 default

**Accepted.** The owner asked for full-width programs and Menlo 12 as the
default.

- **One size authority.** A pane's grid is derived in the pane view from the
  renderer's exact, device-pixel-snapped cell advance and line height and the
  surface's drawable bounds:
  `cols = floor(drawableWidth / cellWidth)`,
  `rows = floor(drawableHeight / cellHeight)`, with the existing clamps. The
  workspace no longer rounds the cell up to a whole point and divides by that
  larger number, which dropped about a tenth of the columns. The split host
  still coalesces layout changes, and the session is the single writer of
  `pane.attach`; it drops an unchanged size and sends at most one per settled
  value. A resize that arrives while an attach is in flight waits for the
  reply and then applies the newest size, so a drag cannot build a queue of
  subscriptions or ping-pong between two grids.
- **Font.** `terminal.font.family` defaults to `"Menlo"` at
  `terminal.font.size = 12` and `terminal.font.weight = "regular"`. This
  supersedes batch14's SF Mono default. The system monospaced face stays
  selectable as "SF Mono" (the empty family). "Line height 0%" means the
  cell height is the face's own ascent + descent + leading, rounded to the
  nearest device pixel, with nothing added; the old cap on leading is removed.
  There is no line-spacing setting in this batch.

This gives up the workspace's independent grid arithmetic. The cost is that
the session must compare sizes it already has; the benefit is that the program
always sees the columns the renderer draws.

## D42 — Lighter glass panes, one gap, inactive parity

**Accepted.** The owner asked for panes that read as lightly tinted glass, a
window that keeps their tone in the background, a focused pane only a hair
darker, and one even gap at every edge and during divider drags.

- **Tone.** The pane paper and the terminal paper are the system text
  background in both appearances. The dark step on the paper from D37/D38 is
  removed; it superseded the owner's reading of the dark surfaces as about a
  tenth too deep. The focused paper is the same paper shaded toward black by
  `Focus.shadeDark` (0.12) or `Focus.shadeLight` (0.075), resolved inside the
  appearance. The rendered body is 4–6 levels darker than the unfocused body
  in dark and 8–13 in light. The terminal's own selection and ANSI palette
  keep `Tone.darkModeScale`, so program colours and their AA floor are
  unchanged; only the paper moves. `Tone.panePaper` is the one source the
  chrome, the terminal and the `theme.set` reply read.
- **Window base.** The gap is the system's behind-window tone: the under-page
  background in dark (`#282828`, lum 40), and in light the selected-content
  grey lifted 22% toward the system paper (`#E4E4E4`, lum 228 here and 232 on
  macOS 26). The raw window background is 251 on macOS 26 and 236 on 27, so it
  cannot keep one band; the lifted grey does. Cards measure within 1 level of
  the contract and at least 6 levels from the gap in both appearances.
- **Glass.** The pane tint drops from 0.84 to 0.80. Measured over a black and
  a white backdrop, the default text keeps 13.2:1 and 7.1:1 in dark and 9.2:1
  and 13.8:1 in light, so the system rim and backdrop shift stay visible
  without hand-drawing them.
- **Inactive parity.** Pane surfaces and the window base are `.active`, not
  `.followsWindowActiveState`, so the content keeps one tone when the window
  resigns key. AppKit's own window buttons and title treatment still dim.
  `NSGlassEffectView` has no state property; its paper tint carries the tone.
- **Gaps.** One `Space.paneGap` on every edge: the outer inset, the split
  divider and the space between cards. Each card frame is checked at rest and
  at three divider positions on both axes, within one device pixel at 1× and
  2×. During a drag AppKit owns the frames; the split is not repositioned from
  the model inside the resize callback, which removes the inconsistent-state
  warnings and the gap jitter.

This gives up the extra-dark paper from D37/D38 and the 5% white lift on the
dark gap. It costs one more system material state per pane and a tint alpha
that is measured rather than chosen. Revisit if the system glass changes how
much its inactive state shifts the paper, or if a future SDK exposes a glass
state property.

- **Motion.** A split or close is one structural spring:
  `CASpringAnimation(perceptualDuration: Motion.structural.duration, bounce: 0)`
  moves each card layer from its presented frame to the new one; the new card
  grows from a zero-width or zero-height rect on the shared edge and fades in;
  the closing card contracts to `Motion.cardCloseScale` and fades while its
  sibling expands. Cards keep their final layout from the first frame, so the
  terminal never reflows and the PTY gets one resize. Reduce Motion is a cross
  fade with no frame motion. This supersedes rule 10's ban on springs for
  structural changes; the HIG asks for restrained, purposeful motion, and a
  zero-bounce spring at 0.24 s is the system's own smooth feel.

## D43 — The program owns the pane header

**Accepted.** The pane header reports the foreground program instead of a
daVinci mark or an output heuristic.

- **No mark.** The leading slot shows the program's own progress, then its
  application-bundle icon from `NSWorkspace`, then a browser's globe, then
  nothing. A bare executable gets no invented glyph; a program that wants one
  puts it in its title. The `>_` mark and its font are gone.
- **Title.** A user rename wins, then the current foreground program's OSC 0/2
  title (cleaned and bounded), then its display name with the working
  directory as the subtitle, then the directory, then an empty title. There is
  no `Starting…` placeholder. An empty or failed `pane.info` answer keeps the
  last known facts; only a real answer replaces them, so a set-user-ID program
  on an older daemon cannot blank the header.
- **Progress.** Only OSC 9;4 report progress. `indeterminate` is a small
  native spinner; `normal` with a percent is a small circular determinate
  indicator; `paused` dims it; `error` adds an accessible description and no
  new colour. A pane that reports progress is polled at 0.5 s until it stops.
  The output-rate heuristic (`PaneActivityState`, `isBusy`, `onBusyChange`)
  is removed, so a redrawing program such as `top` never looks busy.
- **Controls.** Each header control is a 22 pt circle (`height / 2`), with no
  fill at rest. Hover and press blend the card's live paper toward
  `labelColor` by 6% and 10% (stronger with Increase Contrast), so the fill
  follows light, dark, themes and the tone change without a fixed colour. The
  pointer is re-read after layout, key-window changes and actions, so a
  relayout cannot leave a stuck fill. On a window's only pane, Close stays
  visible but disabled and dimmed.

This gives up the header's daVinci identity mark and the "something is
running" heuristic. Revisit if programs commonly report progress that needs a
different shape, or if AppKit gains a public circular determinate control.

## D44 — Failures are toasts; an empty window closes

**Accepted.** The owner asked for failures to read as notifications instead of
covering the window, and for the last pane to end its window. Apple HIG prefers
a non-modal indicator with an action over an alert for a connection problem,
and a document window closes when its document closes.

- Every window-level connecting, disconnect, failure and control-error state
  is a toast in the content's bottom trailing corner. The pane area always
  shows the panes.
- The toast grows with its text between `Toast.minWidth` (320) and
  `Toast.maxWidth` (480), so a real host name is not cut; the full text stays
  in the tooltip and VoiceOver.
- One toast per cause per window, stacked upward. A control failure stays until
  closed or the next success. Reconnect runs the existing start path.
- Closing the last session closes the window; the app keeps running with no
  window and a Dock click opens a new one. There is no empty-session page.

This gives up the full-window failure page as a target surface. A failure can
be missed when the user is looking elsewhere; the announcement and the machine
state carry it. Revisit if a failure needs a decision that a toast cannot hold.

**About and menu.** The owner asked for a clean About window and one Settings
item. The About window is a small native window with the generic icon, the
name, the bundle version, the daemon's version when it reports one, and one
`Star on GitHub` button that opens `AppLinks.repository`; the marketing
paragraph, licence line and copy action are gone. Apple HIG places Settings…
with Command-comma directly after About and Check for Updates, so the app menu
carries one plain item and the per-pane Settings commands stay in the shortcut
catalogue. The quick-connect panel keeps the system overlay material and a
native search field, with one reserved row for the hint so its height cannot
change on the first keystroke. Starring needs a signed-in GitHub session, so
the button opens the repository page rather than claiming a one-click star.

## D45 — One pane gap on every edge and between panes

**Accepted.** The owner asked for the gap between stacked panes to match the gap between side-by-side panes, and for both to match the gap between a pane and the window border.

- **One value.** `Space.paneGap` (6) is the gap from the window edge to a pane card on all four sides and the gap between two cards. `Space.paneInset` aliases it. The split view's `dividerThickness` is the only source of an internal gap; the card fills its slot on internal edges, so no second inset is reserved there.
- **Top edge.** The top-row card top is the token, not a value derived from AppKit's window buttons. The header row is still measured from the buttons: its centre is `B.midY − Space.paneGap` and its height follows. The buttons keep their AppKit placement and stay inside the first card; the header grows or shrinks around their measured centre instead of moving the outer gap. The offscreen non-key fixture that used to make a 42 pt header now resolves to the token's 40 pt, while the live window keeps its 40 pt header.
- **Fractional drags.** A divider position snaps to the backing pixel, so a pointer drag or a window resize in view points renders the 6 pt gap as 6 device pixels at 1× and 12 at 2×. The model ratio follows the snapped divider.
- **Evidence.** A design render check measures the four window edges and both divider directions from the bitmap for the 1-, 2- and 4-pane windows in light and dark at 1× and 2×, and fails an edge that differs from `Space.paneGap` by more than 0.5 pt.

This gives up the old equal button inset inside the first card when AppKit's frame resolves one point above the token; the window edge is the standard, and the buttons remain fully inside the header row. Revisit if AppKit exposes a public window-button layout guide that can keep both the gap and equal inner insets.

## D47 — Pane cards use a controlled behind-window material

**Accepted.** The owner asked for one card edge on every side, real
translucency, and a pane tone that stays the same when the window is not key.
The system glass could not meet all three: its specular edge appears on the top
and bottom edges only, two bright lines make a stacked gap read wider than a
side-by-side one, and its paper washes toward white when the window resigns
key. Panes therefore use `NSVisualEffectView` with
`Glass.paneFallbackMaterial` (`.underWindowBackground`), blending
`.behindWindow` and state `.active`, on every macOS release. The card paints one
paper layer at `Surface.paneGlassTint` above it. This is the pre-26 fallback
promoted to the one pane material; floating overlays still use
`NSGlassEffectView` through `GlassSurface`.

- **Edges.** The material draws no rim, so the first pixel inside the card has
  the one paper tone on all four sides. The gap stays `Space.paneGap` (6), the
  card frame and `Radius.pane` are unchanged.
- **Translucency.** The tint returns from the 0.72 used with system glass to
  the measured 0.80, and the 14% dark step on the pane paper is removed. The
  paper is `Tone.panePaper` again, so the terminal, the colour query and the
  card report one tone. Over a black and a white test backdrop the default text
  keeps 13.2:1 and 7.1:1 in dark and 9.2:1 and 13.8:1 in light; the fills shift
  by about 51 levels, so the backdrop shows through.
- **Key state.** The material and the window base are pinned `.active`.
  `NSVisualEffectView` itself measures 58 against 40 in a non-key dark render
  and 228 against 240 in light when its state follows the window; pinning the
  material active keeps the card tone steady. No colour is hardcoded and no
  white is forced.
- **Focus.** `Focus.inactiveDim` returns to 0.2, so the unfocused pane still
  carries the veil and the focused pane remains the quieter, darker one. The
  light and dark steps are unchanged from D42.

This gives up the system glass's dynamic edge on pane cards and spends one
behind-window material per card. Revisit if AppKit exposes a glass state that
keeps one uniform edge and one inactive tone, or if the material's cost shows
up in a budget.

## D49 — General, Server and Developer in native cards

**Accepted.** The owner asked for the Settings pages to match the native
grouped-card layout and to hold only controls that act. The three pages keep
the system `Form`/`Section` cards and supply live state behind every string.

- **General.** One update card draws the app icon at `SettingsStatus.appIcon`
  (32) with a state badge, the live controller title, a relative last-checked
  line read from the persisted date, and one Check Now or Install Update…
  capsule. The launch card keeps Show window on launch and adds Open at login
  through `SMAppService.mainApp`; its description reads the system status on
  a background queue and an approval state adds the system Login Items button.
  The client label and App Icon sections are omitted because the app has no
  such setting or icon choice. The update channel is omitted because the
  build has one signed feed and no beta feed.
- **Server.** A status card reports the live start time as a duration, with a
  help popover for the socket and PID. A Socket row copies the socket, the
  Server Version card reports the installed version and a real compatibility
  state, and Diagnostics opens the log or reveals the socket. Start Server
  uses the same `TerminalDaemonLocator.ensureDaemon` path as the first
  terminal, off the main thread. There is still no stop or restart: stopping
  the daemon ends the owner's sessions.
- **Developer.** Developer Mode, a real "no experimental features" note, the
  configuration file with copy, Open, Reveal in Finder, Reload and its parse
  state, and the local socket as a percent-encoded `unix://` URL.

Every value is live: the update controller, the login item service, the daemon
status file or the settings model. No page adds a config key, so existing
files keep loading unchanged.
## D52 — Themes are galleries per appearance, with custom and imported files

**Accepted.** The owner asked for a real theme chooser: a light gallery and a
dark gallery, custom themes, and an import card, laid out like the system's
Settings. Appearance is one control and belongs beside the other window
settings in Interface; the Themes pane answers only which palette paints each
appearance.

- `theme.light` and `theme.dark` name the theme each appearance uses. Absent
  keys keep Daylight and Midnight, so an existing file changes nothing. A
  rename repaints open panes, updates the `theme.set` declaration the daemon
  answers colour queries from, and survives a relaunch.
- Eight light and eight dark original palettes ship as data. Every foreground
  and normal ANSI entry clears `Tone.minimumTextContrast` against its
  background in the app-shell checks.
- A custom theme is one file in `themes/` beside `config.toml`. The native
  sheet edits the background, foreground, cursor, selection, and the sixteen
  ANSI entries; the gallery card is the live preview. Edit, Duplicate, Reveal
  in Finder and Delete live in the card's context menu, and Delete confirms
  with an `NSAlert`.
- Import accepts our TOML format, a property-list theme file and a plain
  `key = value` palette. The file is untrusted: it is size-limited, every
  colour is validated, and the background's luminance files it under Light or
  Dark. A malformed file gets one alert and no partial theme.
- The gallery uses `SettingsThemes` tokens measured from the owner's target
  frame. The extended-palette switch in that frame is not built: daVinci's
  256-colour cube still uses the engine's conventional values, so the switch
  would be a fake setting.

## D54 — Shortcuts page: catalogue, global keys and custom shortcuts

**Accepted.** The owner asked for a settings page that looks like the target
captures and holds more than the menu can express: 50+ working shortcuts, keys
that work from any app, and shortcuts the user creates. The page keeps the
native grouped form and adds three real layers.

- **Catalogue.** The existing `ShortcutAction` catalogue stays the one list of
  built-in commands. Every action reaches a menu item or a Settings section,
  and the page groups them as Window, App, Sessions, Panes, Terminal, Find and
  Settings to match the target's order. Defaults keep macOS conventions and
  are checked for duplicates.
- **Global keys.** `[global]` in a `shortcuts.toml` beside `config.toml` maps
  Show or Hide daVinci, New Window and Command Palette to chords registered
  with Carbon's public `RegisterEventHotKey`. The API needs no accessibility
  trust and no event tap; registrations are replaced on every change and
  removed at quit. They ship unbound, so the app never claims a system-wide
  chord the user did not record.
- **Custom shortcuts.** `[[custom]]` rows hold a name, a key, a kind and text.
  Send Text goes through the existing paste path, so the daemon still encodes
  it and AGENTS rule 11 holds. Run Command opens the chosen session or split
  and types the command through the login shell. Open URL accepts only http,
  https and mailto; Open File opens an existing path. The file is untrusted:
  bytes, row count, name and text lengths are bounded, unknown fields are
  reported and skipped, duplicate chords are refused, and malformed data keeps
  the valid rows.
- **One namespace.** Catalogue, global and custom chords share the recorder's
  conflict check. Recording a used chord shows "Used by <action>. Replace?"
  with Replace and Cancel; Replace clears the other owner first. ⌘Q, ⌘⇥ and
  ⌘Space are refused with the system reason.

The recorder stays one small `NSButton` inside the system form: 160 x 24
points at `Radius.control`, the system fill for its on/off state, the accent
ring while recording, and a hover clear control. No new `NSView` subclass and
no second search field: the page's field filters rows by name and by typed key,
while ⌘F still focuses the window's search.

This gives up a single flat list and one file for every shortcut. Revisit if a
future protocol can start a program in a new pane directly; Run Command would
then stop typing through the shell.

## D48 — Settings shell derives its tones from the terminal palette

**Accepted.** The owner asked for a Settings window that looks like the native
one, including its dark tone. Every surface in the shell therefore derives from
the effective terminal palette background rather than a fixed chrome colour:
the content base is the palette background darkened by `darkContentBlacken`
(0.50); the sidebar, card, search, field and control tones are token lifts from
that base. Light mirrors the system grouped look from the light palette. One
`SettingsSurface` environment value carries the resolved tones to the sidebar,
the detail column and the component kit, so a theme or appearance change is one
redraw. Increase Contrast is read when a tone resolves and an accessibility
notification bumps the value so SwiftUI reads it again.

- **Measured frame.** The window is `899 × 739` pt, the sidebar `214` pt, the
  search capsule `194 × 27` at 64 pt from the top, rows 32 pt with 31 pt
  selection at 10–204 pt, tiles 20 pt with a 5 pt continuous radius, and the
  first card 64 pt from the window top with 21/20 pt side insets. These are the
  native frame measured at 2×; `docs/design.md` §3 records them.
- **Sidebar.** It keeps an `NSVisualEffectView` behind the content and overlays
  the derived sidebar tone at a token alpha, so it stays translucent and reads
  as the measured dark tone over a dark desktop. The material is pinned
  `.active`, following D47, so the tone does not wash out when the window is
  not key. A one-pixel separator-coloured line sits at the sidebar's trailing
  edge; the old blue edge is gone.
- **Tiles.** Each row's tile is a system category colour's own gradient with a
  white symbol. Interface, Themes and Terminal use the near-black tile with a
  white, multicolour or green symbol. The old flat tiles and the accent-blue
  selection are removed.
- **Kit.** `SettingsKit.swift` supplies `SettingsSection`,
  `SettingsHelpButton`, `SettingsNavigationRow` (with sub-page history),
  `SettingsTilePicker`, `SettingsIconSegmented`, `SettingsCopyButton` and
  `SettingsStatusHeaderRow`; `SettingsNavigationHistory` now stores locations
  so Back and Forward include sub-pages. Later Settings work reuses these
  rather than adding a second style.
- **Search.** The field is an `NSSearchField` without its own bezel inside a
  capsule of the derived search tone, because the system `.searchable` field
  cannot reach the measured frame. It remains the native search control for
  input, delegation and accessibility, and ⌘F focuses it.

This gives up the system sidebar divider and the stock list selection in
exchange for the measured sidebar and one derived palette. Revisit if AppKit
exposes a way to style the split divider or if the grouped form gains a card
background that follows an environment tone.
## D51 — Interface carries the appearance tiles and live pane options

**Accepted.** The owner asked for the Interface page of the native Settings
layout: one Appearance card with the colour scheme and the pane style shown as
picture tiles, then the real pane and window options. Appearance moves from
Themes to Interface and is shown exactly once; Themes keeps only the effective
palette and the two shipped palettes.

- **Tiles.** The two groups use the shell's `SettingsTilePicker` at 112 × 84 pt
  with one `SettingsInterface` divider between them. Their art is SwiftUI drawn
  from `DesignTokens.SettingsInterface`, never an image asset: one blue
  wallpaper, a 40 × 30 mini window in the light, dark or split scheme, and a
  Paper or Glass disc. Reduce Transparency keeps the pane style group visible
  but disabled and names Paper in the footnote.
- **Real keys.** Color scheme writes `appearance`; Pane style writes
  `pane.material`; Tint with theme adds `window.tintWithTheme` (default true,
  neutral system surfaces when off); Pane spacing adds `pane.spacing`
  (`comfortable` is `Space.paneGap`, `compact` is `Space.paneGapCompact`, and
  inset, gap and divider stay one value); Dim amount adds `pane.dimAmount`
  (0 through 0.6, default `Focus.inactiveDim`) behind the Customize panes
  sub-page. Restore window size and position keeps `window.restoreFrames`.
- **Live.** The Settings surface resolves with the tint flag, the workspace
  takes the gap and veil alpha from `AppConfig` on every config change, and a
  drag of the slider saves once on release.
- **Not built.** There is no sessions sidebar in the main window, so a Sidebar
  position or Show sidebar control would be fake; neither is added. Full
  screen is AppKit's native mode, so no switch is added.

## D53 — Terminal settings drive the renderer, not a preview

**Accepted.** The Terminal page gained line height, font style, cursor shape,
force style, blink speed, minimum contrast and Display P3. Each is a real
renderer option with a `config.toml` key, applied to every live pane through
the existing session apply path; none is a preview-only control.

- **Line height.** `terminal.font.lineHeight` is a percentage (−20…100) of the
  face's own ascent + descent + leading, rounded to the backing pixel. Glyphs
  stay centred in the taller cell, and `TerminalPaneView.onMetricsChanged`
  reports the new rows through the one size path, so the daemon sees the grid
  the user sees.
- **Style.** `terminal.font.style` names a face from
  `NSFontManager.availableMembers(ofFontFamily:)`. A named face wins; an empty
  value lets `terminal.font.weight` pick. The Weight field is read-only and
  shows `TerminalFont.cssWeight`, the trait of the face actually drawn.
- **Cursor.** `terminal.cursor.style` is block, bar or underline.
  `terminal.cursor.forceStyle` overrides a program's DECSCUSR request for
  drawing only; the daemon and mirror still parse it and never reply.
  `terminal.cursor.blink` is off, slow, normal or fast, and the old boolean
  still loads as normal/off. Reduce Motion stops the blink.
- **Colours.** `terminal.colors.minimumContrast` lifts a failing cell
  foreground toward legibility in eight bounded steps. `terminal.colors.displayP3`
  interprets theme and program components in Display P3 and tags every drawn
  colour with that space; sRGB remains the default.
- **Costs.** The line height costs one multiply per font application, and the
  contrast pass runs only while the option is on. Both stay off the daemon's
  protocol, so old configs and old daemons keep working.

## D50 — Remote Hosts rows read the live connection and write the agent choice

**Accepted.** The Remote Hosts page shows the saved hosts in `machines.toml`,
one row each, with the drag handle, globe, live status dot and the last real
connection result. The row's status text reuses the toast's failure causes
(network, authentication, host key) instead of a generic "Failed", so the page
and the toast never disagree. Rows reorder by drag and the new order is
rewritten in `machines.toml`; Edit… writes the same file and Remove… asks with
a native `NSAlert`.

- **SSH agent.** `ssh.agent` is `"system"`, `"none"` or `"custom"`, with the
  socket in `ssh.agentSocket`. The app applies the choice to its own
  environment, which every ssh child inherits, so new connections use it
  without a protocol change. The launchd socket is remembered so System can
  restore it. The live footnote runs `ssh-add -l` off the main thread with a
  timeout and keeps only the key count; no key text is read into the UI or a
  log.
- **Not a fake page.** Every row and control drives a real saved host, the
  machine controller or a config key. There is no install-on-other-devices
  card; other devices are reached over SSH, as the product already does.

## D55 — Notifications: toast corners and the activity channels

**Accepted.** The Notifications page now carries the owner's settings: the
toast position, the master activity channels and one sub-page per activity
state. Every control reads and writes a `notifications.*` key that the running
app applies through the config store, so nothing on the page is a placeholder.

- **Toast position.** `notifications.position` names one of six corners
  (bottom right by default). Every in-app toast reads it when it appears: the
  connection and failure toasts anchor and slide from that edge, and their
  stack grows away from it; the undo toast uses the same corner. The picker is
  the page's one custom control: a 112 × 64 pt mini screen with two rows of
  three capsules, measured from the target at 2×, drawn in SwiftUI from the
  system fill tones and the derived Settings surfaces. No `NSView` subclass is
  added.
- **Real states only.** The daemon reports a foreground program's OSC 9;4
  progress through `pane.info`; that is the one live activity source. Working
  is a present report, Failed is a report that asks for the error state, and
  Done is a working report that clears after the ten-second command threshold.
  A bell, an attention request or a non-zero exit status is not reported to the
  app, so there is no state for them; a protocol change would be needed and is
  deliberately out of this page's scope.
- **Channels.** Each state has a system-notification, Dock-badge and sound
  switch, gated by the three master switches; the sound pop-up lists the
  system's sound folder and previews a choice. `ActivityRouting` is a pure
  table, so the state → channel routing is tested without a notification
  centre. The Dock badge counts the panes in badged states and clears when the
  app becomes active; a still-working pane re-adds itself on the next poll.
- **System permission.** Notices are only posted while the app is not active,
  and only after the live `UNUserNotificationCenter` authorisation says yes.
  The page shows the real state and opens System Settings when it is denied;
  the Allow button is the only place that asks.

This gives up a session-row activity indicator: the main window has no session
sidebar, so the sidebar channel has nothing to draw on. Revisit if the window
gains one.

## D56 — Settings shell: one native sidebar, capsule controls and a neutral tint

**Accepted.** The Settings window keeps its measured frame and fixed 214 pt
sidebar but is now resizable and never collapsible; the split's visibility is
constant, the zoom button is active and the panes reflow in the detail column.
The sidebar draws the selection fill only, with no hover fill and no focus
effect, because the system focus ring on the whole column read as a blue band
at both edges.

- **One search field.** The sidebar and the Shortcuts filter both use a native
  `NSSearchField` with `roundedBezel`; the extra SwiftUI magnifier, the capsule
  shape and the unbordered field are gone. The field owns its fill and focus
  look, so the placeholder and caret sit where AppKit puts them.
- **Native controls.** The Settings root sets `.buttonBorderShape(.capsule)`,
  so every bordered button in every pane is a capsule. Switches, pop-ups and
  pickers stay system controls; a two-line row centres the trailing control on
  the row through one kit `ToggleStyle`, never on the title's first line.
  Chevron rows show only the native pressed highlight in the selection tone.
- **Neutral tint.** `Settings.controlTint` (`systemGray`) is applied once at the
  root, so switch tracks, segmented selection, slider fills and keyboard focus
  are graphite rather than accent blue.
- **Tiles.** Every row is a 20 pt continuous squircle. Tinted tiles keep the
  category colour's gradient; near-black tiles add a hairline inner stroke so
  they read on the sidebar, and a per-symbol optical scale keeps every glyph
  the same size.
- **Shortcuts.** The page loses the custom-shortcut section and its sheet.
  Old shortcuts files still load; custom rows are parsed for compatibility but
  no longer registered or run. A recorder owns the chord while it listens: the
  app-wide dispatcher and the global hot keys pass events through, and function
  keys are valid bindings without a modifier.
- **Menu.** On macOS 26 and later the app menu's Settings item carries the
  system gear; macOS 27's automatic image hiding is overridden with the item's
  `preferredImageVisibility`.

Revisit if the system search field's bezel tone moves away from the measured
sidebar fill, or if AppKit gains a public way to tint a control's focus ring.

## D66 — Sidebar glyphs are ink-centred at whole pixels, Terminal and Developer take Apple's icons, and every info button is one control

**Accepted.** The owner's review of the live build asked for every sidebar
glyph to sit centred and read like a native icon, for Terminal to read as a
light prompt on a dark screen, for Developer to show the hammer Apple's
developer tools present, and for every Settings ⓘ to match the larger Remote
Hosts one.

- **Ink centring.** Measured with the inkbox rule on 2× renders at a 40 px
  tile, before → after (dx/dy from the tile centre; after in colour / dark
  icon style): General 25×25 −0.5/+0.5 → 25×24 −0.5/0 and 26×26 0/0; Remote
  Hosts 26×26 0/0 → 26×26 0/0; Interface 29×22 +0.5/+1.0 → 27×21 −0.5/+0.5
  and 28×22 0/0; Terminal 29×22 +0.5/+1.0 → 27×21 −0.5/+0.5 and 28×22 0/0;
  Shortcuts 27×17 −0.5/+0.5 → 28×18 0/0; Notifications 23×26 +0.5/+1.0 →
  23×26 −0.5/0; Developer 27×27 −0.5/+0.5 → 26×25 0/−0.5 and 28×26 0/0.
  Apple's own tiles measure 0.0/0.0. The ink's longer side is now 0.60–0.70
  of the tile, matching Apple's 0.57–0.75.
- **Whole pixels.** Each symbol asks for a point size that is a whole 0.5 pt
  step, and a measured 0.5 pt optical offset (`tileSymbolOffset`) corrects the
  layout box's own lean. At 2× the glyph origin and size then land on whole
  pixels, so the keyboard's key holes stay crisp; at 28 × 18 px the keyboard
  keys render evenly. Never scan pixels at run time to centre a tile.
- **Terminal.** `apple.terminal` (outline) replaces `apple.terminal.fill`.
  The fill drew a white slab with a dark prompt, which the owner rejected.
  The outline draws a light frame and `>_` prompt on the graphite tile, so it
  reads as a dark screen with a light prompt in both icon styles.
- **Developer.** `hammer.fill` replaces `wrench.and.screwdriver.fill`, in the
  blue family: Apple's developer tools present the hammer in blue.
  `Color.settingsTileTeal` is removed.
- **One info button.** `SettingsHelpButton` and `SettingsInfoButton` no
  longer take a size; every Settings ⓘ is `info.circle` at
  `Settings.infoSymbol` (16), `.secondary`, `.borderless`. The Server status
  row's ⓘ moves to the trailing edge, vertically centred, before the Start
  Server button or progress indicator; the Installed row's follows the
  version at the same trailing edge. `Settings.infoSymbolInline` is removed.
  Every ⓘ now has one ink size and one tone, with the row's 12 pt spacing.

Supersedes the icon-set, Terminal and inline-info-button parts of D61.

## D72 — Terminal draws the dark screen's own prompt, Shortcuts takes the Command key, and Interface's glyph gets room

**Accepted.** The owner's review asked for three sidebar tiles to change and
for nothing else in the row to move: Terminal should read as the macOS
Terminal icon, Shortcuts should show the Command key, and Interface's indigo
glyph should sit centred with even space around it.

- **Terminal.** The `apple.terminal` outline drew a window inside the tile.
  The tile is already the near-black squircle with a rim, so it is the screen
  in both icon styles: the dark style's ramp and rim run whatever the window's
  icon style is, and the glyph is `Text(">_")` in the system monospaced face
  at semibold, in the white tile-symbol tone in the colour style and
  `tileDarkGraphiteGlyph` in the dark style. It sits at the upper left the
  way the macOS Terminal icon places its prompt, not on the tile centre.
  `tilePromptLeading` / `tilePromptTop` (3 / 0) place the text frame so the
  visible ink's left and top insets are equal at about a fifth of the tile;
  the top token subtracts the line box's own lead. Measured at 2× (colour /
  dark icon style): before the outline 27×21 and 28×22, centred; after the
  prompt 21×15 at 8/8 px insets and 23×16 at 7/7 px, its centre 1.5 px left
  and 4.5–5 px above the tile centre. The ink is 0.53–0.57 of the tile wide.
- **Shortcuts.** `keyboard.fill` had uneven key holes and the owner asked for
  the Command key. The symbol is `command` in the same grey family, at 14 pt
  rather than 11.5 pt, because the glyph is square and thinner than the
  keyboard. Measured at 2×: before 28×18; after 26×26, exactly on the tile
  centre, 0.65 of the tile.
- **Interface.** The 12 pt split glyph read cramped: 28×22 px in the 40 px
  tile, 6 px at the sides and 9 px above and below. At 10.5 pt the ink is
  24×19 px, 0.60 of the tile, with 8 px at the sides and 10–11 px above and
  below, and its centre on the tile centre horizontally and 0.5 px low.
- **Unchanged.** General, Remote Hosts, Notifications and Developer keep
  their glyphs, sizes, offsets and families; the tile size, radius, ramps,
  rims, row layout and the whole-pixel and ink-centring rules of D66 still
  apply. The Terminal tile stays `accessibilityHidden`, as every tile is.

## D61 — Sidebar icons follow the system icon style, the status fill fits its icon, and both search fields share one height

The owner said the sidebar tiles looked like another app's set and asked for
our own icons in Apple's style. macOS draws its System Settings sidebar in one
of two Icon & widget styles. There is no public API for the choice; System
Settings records it in the global `AppleIconAppearanceTheme` default. The
sidebar now reads that key, re-reads it when the window becomes active, its
appearance changes or `AppleInterfaceThemeChangedNotification` arrives, and
never writes it. A missing key falls back to the colour style. The offscreen
renders force a style through `DAVINCI_ICON_STYLE`, a process-only override.

- **Our set.** Seven filled SF Symbols, one family colour each: General
  `gear` (grey), Remote Hosts `network` (blue), Interface
  `rectangle.split.2x1.fill` (indigo), Terminal `apple.terminal.fill`
  (graphite), Shortcuts `keyboard.fill` (grey), Notifications
  `bell.badge.fill` (red), Developer `wrench.and.screwdriver.fill` (teal).
  The old composed traffic-light window, green prompt, globe, command,
  bell outline and hammer art are gone, along with their tokens.
- **Colour style.** A 20 pt continuous squircle ramps the family colour 18 %
  toward white at the top and 14 % toward black at the bottom, with a 0.5 pt
  white 18 % rim and a white filled glyph. General uses the neutral system
  grey blended 11 % toward black, deliberately deeper than the old silver and
  on the measured #A3A3A8 → #76767B ramp.
- **Dark style.** The system's near-black tile (#202022 to #151617) with a
  white 22 %→6 % rim and the family colour's dark-appearance glyph, because
  the tile is dark in both window appearances. The grey family lifts 55 %
  toward white; the graphite family is white at 92 %.
- **Status row.** The owner's rule is that the fill's left gap equals the gap
  above and below the app icon. `Settings.statusSelectionHeight` is derived as
  the 28 pt icon plus twice the 5 pt inset difference: 38 pt, with the icon
  centred and the 40 pt row unchanged.
- **Search fields.** SwiftUI propagates its environment control size into a
  hosted AppKit control, which overrode the field's own `.large` and left both
  fields at 24/26 pt. The large size is now set on the SwiftUI side too, and
  one token, `searchFieldHeight` (29), serves the sidebar search and the
  Shortcuts filter. The Shortcuts filter spans the card width, draws a 1 pt
  `separatorColor` edge, and tracks editing in its delegate to show a 3 pt
  graphite ring at `filterFocusRingAlpha`; the ring is the same deliberate
  exception as the recorder's, and focus-ring blue never appears. The sidebar
  search stays borderless with no ring. Because the filter is a clear row
  inset to the card edges rather than a section header, it measures one width
  with the cards.
- **Divider.** One 0.5 pt line in `separatorColor` replaces the old
  full-tone rectangle that doubled the split view's line. The line's alpha is
  a measured token, so it lands on the same #1E1E1E tone as the in-card row
  separators over the sidebar, with exactly one bright column in both
  appearances.

## D59 — Settings icons, chevron targets and the Shortcuts recorder are native

**Accepted.** The Settings sidebar tiles, the navigation rows and the
Shortcuts page follow the system's own construction instead of drawing a
compact approximation. Every visual value is a `DesignTokens.Settings` or
`DesignTokens.SettingsShortcuts` token documented in `design.md`.

- **Sidebar tiles.** Each 20 pt continuous squircle has a real vertical
  gradient: a white top highlight and a black bottom shade over the tile's
  system tint, plus a faint hairline. The glyphs are the outline or regular
  variants at 13 pt (about 65 % of the tile), so they read as objects rather
  than filled badges. Interface composes the traffic-light dots and two
  rounded panels, and Terminal composes the green prompt chevron and bar,
  from SwiftUI shapes and SF Symbols. The Developer and Notifications tiles
  blend two system colours for the current appearance rather than carrying a
  fixed steel or red-orange value.
- **Search.** The single native `NSSearchField` uses the large control size,
  which raises its own magnifier to the measured 15–16 pt; the 27 pt sidebar
  and 29 pt filter frames stay the measured sizes.
- **Navigation rows.** The title, detail and leading icon are plain content.
  Only the trailing 24 pt chevron is a button: circular hover and press
  fills, a focus stop, Space and Return activation, and an "Open <title>"
  VoiceOver label. This applies wherever `SettingsNavigationRow` is used.
- **Shortcuts recorder.** The recorder is a 160 × 24 pt rounded rectangle with
  a 6 pt continuous corner (the one intentional exception to the capsule
  rule) and no fixed text inset. While recording it shows the held modifiers
  at its leading edge, a circular clear button at its trailing edge and a
  graphite two-tone ring. An invalid chord adds one inline warning sentence
  under the action title. A chord owned elsewhere opens a window-modal
  `NSAlert`; accepting moves the chord and unbinds the owner, Cancel keeps
  both. The decision lives in `ShortcutConflictResolution` so it is testable
  without the alert.
- **Menu.** The app menu's Settings item uses the spoked `gear` symbol on
  macOS 26 and later.

Revisit if a future SDK changes the large search field's magnifier metric or
adds a public way to style the recorder field without drawing its ring.

## D68 — The configured pane gap is in place from a window's first frame

**Accepted.** A pane's card, never a bare terminal, is the first thing a window
shows. Before this fix `TerminalWindowSession` placed the standalone pane view
straight into the window at the content view's bounds until the daemon's first
layout built a workspace. A cold launch logged the standalone pane at
`(0, 0, 1440 × 844)` and the first card only about 0.1 s later at
`(6, 6, 1428 × 832)`, so the outer inset jumped from 0 to `Space.paneGap`. A new
window showed the same edge-to-edge frame while its daemon answered.

- The standalone pane stays hidden until a workspace card takes it. The window
  shows its base for that turn, so the first pane frame anyone sees already
  carries the card's gap, header and insets. No presentation moves a pane.
- The workspace already receives `paneGap` before `cardStyle` and the window
  buttons' frame before it is unhidden. That order is now tested: a workspace
  laid out with a nil gap and no button frame, then given 6 pt, 2 pt and a
  button frame, keeps every outer inset and divider on the gap in effect and
  ends on the same frames as one given the values before its first layout.
- `TerminalSplitChecks` proves no pane is shown edge to edge before a
  workspace exists and that the first pane appears inside its card.

## D58 — Appearance is one card, Themes is gone, and Terminal matches the target

**Accepted.** The Settings sidebar has no Themes page. There are three
appearances, Auto, Light and Dark, all in the Interface Appearance card, and
theme import is the card's last row. A stored `settings.lastPane = "themes"`
restores to Interface, and the old `shortcut.settings-themes` line is ignored
rather than rejected. The `settings-themes` shortcut action is removed from the
catalogue because the pane it opened no longer exists.

- **Appearance tiles.** Five tiles, measured from the 2x target: 109 × 82 pt,
  10 pt apart, 8 pt captions, 12 pt continuous corners. The vertical divider
  sits in a 14 pt gutter either side. Every caption is present; the selected
  one is semibold. The art stays our own: a blue-indigo wallpaper with a
  centred mini window (Auto splits light and dark) or a Paper or Glass disc,
  at one scale in all five tiles. The ring is 3 pt of `secondaryLabelColor`
  set 3 pt outside the tile.
- **Pane spacing.** The picker is the native segmented control with an icon
  and a title per segment. The Settings root supplies the one neutral graphite
  tint (D56), so the pane sets no tint of its own; on macOS 14 and 15 it is the
  standard segmented control.
- **Import Theme.** The Import… capsule keeps the existing importer and its
  one-alert failure reporting. The imported file lands in the themes folder
  beside `config.toml` and the running app reloads it; `theme.light` and
  `theme.dark` still choose the palettes for the terminal and keep loading
  from old configs, but they are no longer edited in Settings.
- **Terminal.** The Typography card holds the font row, four bottom-aligned
  columns with hairline dividers and the live preview inset in the same card.
  The preview paper is a Settings surface, three levels below the card in dark
  (`SettingsTerminal.previewDarkStep`), while the sample text keeps the
  effective palette. Colors and Cursor keep only controls backed by real keys;
  there is no advanced-font sub-page because the app has no font-feature
  settings to put in one.
## D62 — JetBrains Mono ships in the app bundle

**Accepted.** The terminal font menu offers JetBrains Mono, and macOS does not
ship it, so four static faces (Regular, Bold, Italic, Bold Italic; about 1.1 MB)
are bundled in `Contents/Resources/Fonts` with the SIL Open Font License 1.1
text beside them. The OFL allows redistribution when the license accompanies the
fonts, and `THIRD_PARTY_NOTICES.md` records the 2.304 release and its archive
SHA-256.

`Info.plist` sets `ATSApplicationFontsPath` to `Fonts`, so macOS activates the
faces for the app's own process at launch. There is no system-wide install and
no registration code. `scripts/bundle` copies the files before signing, in both
profiles, and fails if one is missing. The daemon links nothing new and does not
read the files (AGENTS.md rule 7).

## D63 — Terminal typography fields and the font menu

**Accepted.** The four typography boxes are 23 pt tall and have no border at
rest, as the owner asked; Increase Contrast still draws the separator edge so
every field keeps a visible boundary when the system asks for it. The Font style
pop-up keeps the native bezel-less button on a filled box, inset so its title
ink sits 9 pt from the leading edge and its chevron ink 8 pt from the trailing
edge. Values use one 13 pt glyph size and two measured layout gaps, so the ink
gap is 9 pt after the Font size glyph and 7.5 pt after the Weight and Line
height glyphs; the Weight column is exactly its 80 pt box.

The stepper was oversized because SwiftUI's environment control size overrides
the `NSStepper.controlSize` set in `makeNSView`, and the field stretched it to
the full height. The representable now sets `.small` on the SwiftUI side,
re-asserts it in `updateNSView` and gives it AppKit's own fitting frame, so
AppKit draws the compact system stepper (15 × 22 pt in place) flush inside the
field's trailing edge. Nothing is scaled or hand-drawn.

The Choose… button and the system font panel are gone. The row is the same
native menu picker as the cursor rows, fed by `TerminalFontCatalog`: eight
fixed-pitch families always (six shipped with macOS, SF Mono and the bundled
JetBrains Mono), Fira Code and Source Code Pro only when installed, all sorted
by name, and one extra last item after a divider for a configured family outside
the list so no setting is silently replaced. Choosing one writes the family,
clears the style and applies live.

## D69 — The cursor preview draws the terminal's own cursor

**Accepted.** The Terminal pane's Cursor preview used the built-in palette's
accent cursor, a rounded 0.6 × 1.2 em block and fixed 2 pt bar and underline
tokens, so it showed a blue caret the pane never draws. It now draws the live
cursor:

- **One geometry rule.** `TerminalCursorGeometry.rect(for:cell:metrics:)` in
  the TerminalView module owns the cursor rectangle for every shape; the
  renderer's cursor plan and the preview both call it. `isStroked` and
  `placement` live beside it, so a shape cannot drift between the grid and the
  preview. This is a behaviour-preserving extraction; the renderer's plans and
  tests are unchanged.
- **Real metrics and grid.** The preview builds the same `TerminalFont` a pane
  builds from the configured family, face, size, weight and line height, takes
  `TerminalMetrics` at the window's backing scale, and lays the prompt on that
  cell grid with the baseline at `metrics.baselineY`. The prompt sample is
  sixteen cells, so the cursor sits in cell sixteen.
- **Real colour and theme.** The palette is
  `TerminalThemeSelection.palette(for:)`, the configured theme the pane uses,
  not the built-in default. The cursor fill is the theme foreground, or the
  theme cursor when `terminal.cursor.color = "accent"`, which is the renderer's
  rule. A theme selection, appearance or cursor setting change redraws the
  preview.
- **Real blink.** The preview blinks with `TerminalCursorBlinkSpeed.periods`
  and stays steady under Reduce Motion. Only the cursor's drawing changes; the
  row's layout is fixed.

The typography preview reads its text colour from the same configured theme.
The `cursorBarWidth` and `cursorUnderlineHeight` tokens are removed.

## D57 — Settings panes: one small control, two-line paths and a live Developer menu

**Accepted.** The General, Server, Remote Hosts, Notifications and Developer
pages use the shared kit's small controls and the native grouped form, so the
same element measures the same on every page and no pane draws a bezel or a
hover of its own.

- **Small controls.** The info button is a 16 pt `info.circle` in the
  secondary label colour; inline after a subtitle it uses the caption size so
  it never outweighs the sentence. The copy button is a regular bordered
  capsule measuring 36 × 24 pt with a body-sized `doc.on.doc`, and it keeps
  its short checkmark feedback.
- **Path rows.** A path row puts the title on the first line and the path
  beneath it in the caption size with middle truncation and selection, and the
  copy capsule is centred on the trailing edge. Server's socket, Developer's
  config file and local socket and the diagnostics rows all use this shape.
- **Server.** The header shows the live running time with the inline info
  button next to it, not at the far edge. Installed version, compatibility and
  diagnostics follow the same target; "What's New" is a borderless secondary
  button rather than a blue link. The page still never offers a stop or
  restart, because that would end the owner's sessions; it offers Start Server
  only while the daemon is stopped.
- **Remote Hosts.** Connect, Retry and Disconnect are the system's bordered
  capsule, the info button is the shared glyph and the SSH agent picker is the
  same `Picker(.menu)` construction as every other grouped-form pop-up. A long
  host name truncates before the trailing controls.
- **Notifications.** The toast picker keeps its 112 × 64 pt box and continuous
  corner, and its six slots grow to 30 × 16 pt with even gutters. The selected
  slot is a step lighter with a larger checkmark; the row's title block is
  centred against the picker.
- **Developer mode.** `developer.mode` now reads live. While it is on, the app
  installs a Developer menu before Window and the pane shows the
  configuration actions, the loaded state and the local socket; turning it off
  removes the menu and those rows. The menu holds only actions the app already
  performs: reload the configuration, open it, reveal the socket in Finder,
  open the daemon log and copy the socket path. The flag is observed through
  the Settings model, so a hand edit and the switch both apply without a
  relaunch, and the key still round-trips through the config writer.

## D67 — The Pane spacing picker is the large control with the graphite selection

**Accepted.** The Pane spacing picker matches the target's height, selection
colour and icon treatment as closely as AppKit's own segmented control allows.
It supersedes the Pane spacing bullet of D60.

- **Measured.** Live before: a 24 pt track with 6 pt corners and a full-height
  accent-blue selection. Target capture at 2×: a 28 pt track with fully round
  ends, a 24 pt selection inset 2 pt, and white content on a neutral thumb.
  After: AppKit's large automatic control is a 28 pt track. In the grouped
  Settings window this macOS resolves its ends to the system's 7 pt rounded
  corner and its selected bezel to the full 28 pt height. The capsule border
  shape is requested on macOS 26 and later, so the round ends return wherever
  the system honours it; the remaining gap is recorded, not drawn by hand.
- **Size.** `.large` is the system's 28 pt segmented control and matches the
  target's track height. The SwiftUI side also applies `.controlSize(.large)`
  because SwiftUI propagates its environment size to a hosted AppKit control
  and would force `.regular` back after `makeNSView`.
- **Selection.** `selectedSegmentBezelColor` is `DesignTokens.Settings.controlTint`,
  the same graphite the switches get, replacing D60's decision to keep the
  system selection. D60 left the bezel unset because a custom tint flattened
  the glass into an opaque slab; the owner now asks for the switches' colour,
  and the graphite bezel is the intentional control colour. A SwiftUI `.tint`
  never reaches a hosted AppKit control, so the colour is set on the control
  itself. Offscreen renders draw the inactive window and show the system's
  neutral bezel; the property check proves the graphite colour.
- **Icons and spacing.** Each segment's SF Symbol is configured at
  `NSFont.systemFontSize(for: .large)` (13 pt), regular weight and medium
  scale, and drawn with `scaleNone`, so each glyph keeps the control's text
  size instead of being scaled down. After → target at 2×: leading padding
  20 → 24 px, icon width 23 → 28 px, icon-to-title 14 → 10 px,
  title-to-trailing 17 → 21 px. Those gaps are AppKit's own segment layout;
  no padded titles, drawn images or overlay views are used.
- **Row.** The 28 pt control is 3 pt taller than the 25 pt one-line row
  content, so the Pane spacing row absorbs 1.5 pt at each edge
  (`Settings.Segmented.rowCompensation`) and stays at the measured 39 pt row
  height, the same as its neighbours.

## D60 — Interface tiles, segmented control and notification controls match the native form

**Accepted.** The last Interface, Terminal and Notifications controls follow
the native grouped-form measurements instead of the earlier approximations.
Every future control reuses these tokens rather than adding a size.

- **Appearance tiles.** Five 100 × 70 pt tiles in 12 pt continuous corners,
  16 pt apart in a group, with the vertical divider in an 18 pt gutter either
  side. The group label clears the selected ring by 10 pt, the caption follows
  the tile by 8 pt, and the divider spans the whole group. The ring is the
  measured 3 pt of `secondaryLabelColor` set 3 pt outside the tile, so its
  corners stay concentric. Every caption is present; the Dark caption had lost
  its width to the tile's flexible label and now takes the tile's width. All
  five tiles centre their art at one scale: a 42 × 32 mini window with traffic
  lights and two panes, or a 38 pt Paper or Glass disc, over one deep
  blue-indigo wallpaper shaded toward navy. The wallpaper and art stay
  decorative and fixed in both appearances, like the sidebar tiles.
- **Pane spacing.** The picker is AppKit's own `NSSegmentedControl` with the
  automatic segment style, an icon and a title per segment, and no selected
  bezel colour. The Settings root's graphite tint flattened the macOS 26 glass
  into an opaque slab, so this one control keeps the system selection
  appearance; on macOS 14 and 15 it is the standard segmented control.
- **Menu pop-ups.** No menu picker has a fixed width. Each sizes to its
  content after the row's spacer, so the chevron's trailing edge sits on the
  row's trailing inset, the same x as a switch, for every value. The Cursor
  style and Blink speed rows and every activity Sound row follow this; the
  `cursorPickerWidth` and `soundPickerWidth` tokens are gone.
- **Terminal typography.** Four columns with 1 pt system dividers: a bordered
  Font style pop-up filling 180 pt, then one 80 × 24 pt bordered field each for
  Font size, Weight and Line height. Each field holds a small secondary glyph,
  the value and, where it steps, AppKit's mini `NSStepper` inside its trailing
  edge; the unit sits outside in the secondary label colour. Weight is
  read-only and steps its fill toward the card. Typing commits on Return with
  the existing clamps. The preview keeps our own three monochrome sample lines
  at the configured face, size and line height, on a near-black paper with a
  1 pt `separatorColor` edge at 45% so it reads as an edge, not a frame.
- **Customize panes.** The Dim amount row is the kit's two-line control row
  with the slider centred on the text block, no drawn tick marks and a fixed
  44 pt monospaced value label.
- **Toast position.** The 112 × 64 pt control is a mini window: a continuous
  10 pt corner, a hairline `separatorColor` edge, three muted traffic lights
  and two rows of three 28 × 12 pt toast capsules. Unselected is
  `tertiarySystemFill`, hover one step stronger, and the selection is the
  solid label colour with an inverse checkmark; the change animates with the
  standard spring and holds still under Reduce Motion. Tab focuses, the arrow
  keys move and VoiceOver reads "Toast position, <corner>, selected".
- **Activity glyphs.** The rows use a 24 pt continuous squircle with a vertical
  gradient of the state's system colour (18% toward white at the top, 18%
  toward black at the bottom) and a white 14 pt symbol: `ellipsis` on blue,
  `exclamationmark.triangle.fill` on red and `checkmark` on green.

## D64 — Interface tile spacing, Import Theme removed, a compact toast picker, the Shortcuts empty state and a fixed recorder field

- **Tile spacing.** The selected tile's ring is 6 pt outside the tile, and the
  group label had 1.5 pt of ink clearance above it while the caption had 6 pt
  below it. Both spacings now derive from the ring plus an 8 pt clearance,
  less the label's measured 3 pt and the caption's 3.5 pt ink insets, so the
  visible gaps are 8 pt in both appearances and both selection states. The tiles, their 16 pt gap and the
  group gutter do not move; the section grows by the added height and the
  divider spans it.
- **Import Theme.** The row, its file panel and `ThemeImporter` are gone; the
  Appearance card ends with Tint with theme. `ThemeStore` stays because the
  app still loads theme files from the themes directory, and the default
  config comment no longer points at the removed row.
- **Toast position.** The picker had a 112 × 64 pt frame with 28 × 12 pt
  slots, and a click moved keyboard focus, so SwiftUI drew the system focus
  effect as a blue rectangle in the accent colour. The whole control is
  scaled by 0.844: 96 × 52 pt derived from 24 × 10 pt slots, 5 pt and 10 pt
  gaps, 7 pt and 15 pt insets, an 8.5 pt corner and an 8 pt checkmark. The
  width and height are computed from those parts. Focus is still reachable
  with Tab, but the system effect is disabled and a mouse click no longer
  focuses; keyboard focus brightens the picker's own hairline to the graphite
  control tint instead of drawing an accent ring.
- **Shortcuts empty state.** A non-empty filter with no global match and no
  action match now shows the system's own `ContentUnavailableView.search`,
  centred below the field's hint in a header-only section with no card. It
  disappears as soon as any row matches.
- **Recorder width.** The 160 × 24 pt frame was on the inner recorder alone,
  so the recording overlay's flexible held-modifier text let the field grow
  into the row. The frame now wraps the whole field container; the modifier
  glyphs stay leading-aligned and truncate, and the clear button stays inside
  the trailing edge.

## D70 — An installed symbol face for glyphs the chosen face lacks, and a live font list

**Accepted.** A private-use prompt glyph such as `U+E0B0` drew as a boxed
question mark whenever the terminal face was Menlo or SF Mono, even with a
symbol font installed. `CTFontCreateForString` answers LastResort for those
codepoints, and LastResort is the face that draws the box, so the renderer was
showing the lookup's own answer. CoreText does not map private-use codepoints
into its system cascade by design.

- **Cascade, not a synthetic font.** `CTFontCreateCopyWithAttributes` with a
  `kCTFontCascadeListAttribute` behind the chosen face lets CoreText pick the
  covering face per glyph run. A synthetic font would have to size and place
  every glyph itself, and a user-facing font key would ask the user to solve a
  lookup macOS already has the data for. Family names are not matched, because
  a name would have to be chosen in advance and the installed set varies.
- **How the face is found.** Each probe codepoint becomes a font descriptor
  with `kCTFontCharacterSetAttribute`, and
  `CTFontDescriptorCreateMatchingFontDescriptors` returns the installed faces
  that cover it. The matched PostScript names are intersected across all four
  probes, so a math font that covers one symbol is not chosen. The ranking
  prefers `.traitMonoSpace`, then a face that is neither bold nor italic, then
  the first PostScript name, so the choice is stable. LastResort is excluded.
  The probes are `U+E0B0`, `U+E0A0`, `U+F015` and `U+F179`: private-use
  separators and icons a Powerline or status prompt prints, none mapped by
  macOS. A symbol font covers all four. The answer is bound to the set that
  asked for it: a font made from the matched descriptor reports glyph 0 for
  every other codepoint, so only the chosen PostScript name is kept and the
  cascade descriptor is rebuilt from it. `FontCatalog` rebuilds its face by
  name for the same reason.
- **One face.** The cascade holds at most one face so icon weight and width
  stay consistent across a prompt. The face is added behind the primary face
  for all four roles and for the system face; advancing, ascent, descent and
  leading still come from the primary face, so the grid does not move. Latin
  keeps the selected face, and CJK and emoji keep the system faces CoreText
  already chose.
- **The same rule in the shaped path.** `FontCatalog` resolves a cluster
  through the primary face, the user fallback list, CoreText's cascade, then an
  installed covering face, then LastResort. The cascade and the catalog agree,
  and the catalog's matcher is injectable so a test never depends on the fonts
  installed on the machine.
- **Measured cost on this Mac.** The first descriptor lookup takes about 50 ms
  (49.8 ms measured) and is cached for the process; later calls are free. One
  `CTFontDescriptorCreateMatchingFontDescriptors` call takes 5–27 ms and
  returns the 72–73 faces that cover `U+E0B0`. `CTFontManagerCopyAvailableFontFamilyNames`
  takes 22 ms for 193 families, and filtering all of them with
  `CTFontCreateWithFontDescriptor` plus `.traitMonoSpace` takes 194 ms. The
  cache is invalidated only when the fallback lookup or a font change needs it.
- **Live font list.** The Settings picker no longer reads a `static let` that
  froze at the first visit. The first scan runs off the main thread; later
  visits return the cache. When the app becomes active, the installed family
  names are read again (about 22 ms) and the list is rescanned only when that
  set changed; an unchanged set does not rescan, and a changed one also
  invalidates the fallback lookup.

## D65 — Vouch-gated pull requests, actionable issues and Discussions for ideas

**Accepted.** daVinci now accepts pull requests only from vouched accounts.
Generated code made plausible-looking but low-effort pull requests cheap to
produce, and one maintainer cannot review every one of them. Trust is earned
first: a newcomer opens a Vouch request issue, and a maintainer adds the handle
to `.github/VOUCHED.td` when they agree. The file keeps the plain-text vouch
format so the list stays compatible with the vouch tool (MIT). A handle is one
GitHub login per line, optionally prefixed `github:`, with a leading `-` for a
denounced account and a free-text note after the first space. The bot reads the
list from `main`; maintainers change it by pull request. Repository owners,
members, collaborators and bot accounts are allowed without being listed.
Denounced accounts still may not open issues or pull requests, and the list is
public so other projects can reuse it.

`scripts/vouch` applies the list. The workflow runs it on a 15-minute schedule
and on `workflow_dispatch`, and checks new issues on the `issues` event. It
cannot run on `pull_request_target`: GitHub blocks that event by default in
public repositories since 2026-12-02 and every run here ends in
`startup_failure` (#392). A plain `pull_request` run from a fork gets a
read-only token, so it cannot close the pull request. A schedule runs from
`main` with a normal token, never checks out pull request code, and only acts
on numeric IDs and logins read back from the API. The workflow uses the pinned
first-party checkout action and the repository token with `contents: read`,
`issues: write` and `pull-requests: write`; it uses no third-party action and no
other secret. The policy starts at 2026-12-14T00:00:00Z. Pull requests opened
before that time are skipped and never touched. Vouching is a one-line pull
request to `.github/VOUCHED.td`, so it follows the same review and `check` gate
as any other change. A comment command such as a maintainer typing `!vouch`
would need a GitHub App token and a ruleset bypass, because `main` requires a
pull request and a passing `check`. That design is deliberately not built.

The issue tracker now holds only work that is understood and ready to start.
Bug reports qualify when the template is complete; things to discuss live in
Discussions. Ideas go to the Ideas category and are turned into issues once
agreed, and questions go to Q&A because an issue is not a support channel.
`blank_issues_enabled` stays false, the issue chooser links to both categories,
and the feature-request template is removed so the tracker has one path to a
planned change. The code of conduct file is removed as well: a project with one
maintainer had a process it could not run. `CONTRIBUTING.md` now carries the
conduct that matters in practice, and the review section keeps only the
security-reporting pointer.

## D71 — Missing glyphs are resolved per cluster, not by four probe codepoints

**Accepted.** Supersedes the "How the face is found" and "One face" parts of
D70. D70 chose one installed face by intersecting the faces that cover
`U+E0B0`, `U+E0A0`, `U+F015` and `U+F179`, and cascaded only that face. Any
character the chosen face lacked still drew LastResort, and a symbol font
without all four probes was never used. On the maintainer's Mac (576 installed
faces, Menlo primary) 551 private-use and symbol codepoints that some
installed face covers still drew as a boxed question mark.

- **Per cluster, at draw time.** The CoreText renderer shapes a run as before.
  Only when a glyph run comes back as LastResort does it ask
  `TerminalFallbackFonts` for an installed face covering each cluster in that
  run, set that face on the cluster and shape once more. A line with no
  LastResort run is drawn from the first shape.
- **The lookup names nothing.** A cluster's required scalars (variation
  selectors, joiners and combining marks are left to CoreText) become a
  `kCTFontCharacterSetAttribute` query; the ranking is D70's (monospaced, then
  neither bold nor italic, then the first PostScript name) and LastResort and
  hidden system faces are excluded. The font is rebuilt from the PostScript
  name, as #589 found it must be. Bold and italic runs take the face's styled
  member when it has one.
- **Cost.** Monospaced faces found earlier are tried first with
  `CTFontGetGlyphsForCharacters`, so after a symbol font answers once its other
  icons cost no registry query. Answers, including "none", are cached per
  cluster up to 4096 entries and dropped with the face list when the installed
  family set changes. Measured in a fresh process on the maintainer's Mac: the
  first registry query 21–43 ms (once per process), a later registry query
  4–5 ms, another icon from a known face 3–11 µs, a cached cluster under 1 µs.
- **Fit to the cell.** A face found for coverage, and a face CoreText's cascade
  picked for a private-use character, were not chosen for the grid. Their
  clusters are scaled down about the cell's baseline origin when the advance
  or ink is wider than the cells the engine gave the character. On this Mac
  CoreText draws `U+F02A2` from the proportional Meslo Nerd Font with ink
  13.3 pt wide in a 9.5 pt cell. Emoji and CJK from CoreText's cascade are not
  private use and keep their current drawing.
- **No cascade attribute.** `TerminalFont` no longer carries a cascade list,
  so faces and metrics are again exactly the chosen family's.
- **Revisit** if a user fallback list is added to the CoreText renderer, or if
  two-cell Nerd Font icons followed by a space should grow into the blank cell.

## D72 — A glyph that fills its face's line box fills the cell

**Accepted.** Powerline separators and caps drawn from Meslo Nerd Font behind
Menlo showed the next segment's background as square corners around the
triangle. The glyph was drawn at its face's size on Menlo's baseline: Meslo's
line box at 12 pt is 18.66 pt (ascent 13.48, descent 5.17) and the separator's
ink runs from -5.27 to 13.58, while the cell is 14.0 pt. The same mismatch
appeared with a Nerd Font as the terminal face whenever
`terminal.font.lineHeight` or rounding made the cell taller than the face's
line.

- **The rule reads the outline, not a list.** A glyph whose ink reaches its
  advance on both sides and its face's descent and ascent fills that face's
  line box; its font drew it to join the cells around it. The renderer maps
  that box onto the cells the engine gave the character, per axis. Ink the
  font drew past the box to hide seams keeps the same fraction and overlaps
  the neighbour by it. Half a device pixel absorbs rounding in the outlines.
  No codepoint, block or family is named. Letters, digits, punctuation, CJK
  and emoji never reach all four edges; a check shapes them in Menlo and the
  system face and confirms none is mapped.
- **A borrowed face keeps its own proportions.** For the glyphs D71 already
  fits (installed fallback and private-use glyphs from a face other than the
  terminal's), the face's line box is scaled to the cell's height when it is
  taller, never up, and centred in the cell the way the cell centres the
  terminal face's own line. Icons keep the size and position their face gave
  them relative to its line; the 17.75 pt branch icon no longer bleeds into
  the rows above and below a 14 pt row.
- **Cost.** One `CTFontGetBoundingRectsForGlyphs` call per glyph run; per-glyph
  tests run only when the run's union reaches both the ascent and the
  descent.
- **Revisit** if a terminal face ships line-box glyphs that are meant to be
  drawn at their natural size inside a taller cell.
## D73 — The renderer draws each cell where the engine put it

**Accepted.** `CoreTextTerminalRenderer` joined a run's cell texts into one
string and, when the run held a wide character, guessed each character's
width again with `TerminalCellWidth`, a table of East Asian and emoji ranges.
A disagreement with the engine, such as any wide character outside the table,
newer Unicode or a width the engine decided some other way, fell back to an
even share and placed later glyphs in the wrong cells. The engine is the only
authority on widths (D1, D2), so the renderer no longer has an opinion.

- `TerminalTextRun.cells` keeps each engine cell's text and width in order.
  The renderer maps every UTF-16 offset to the cell and span its engine cell
  occupies, so joined text that shapes into one grapheme still draws from the
  cell the engine chose.
- `TerminalCellWidth` and the width guess are deleted. A check widens a narrow
  letter to two cells and confirms the next glyph draws in the third cell;
  on `a072d50` it drew in the second.

## D74 — Box glyphs come from the font, and decorations from font metrics

**Accepted.** The renderer still substituted its own drawing for what the
program printed and the font designed. `TerminalBoxDrawing` intercepted every
character in `U+2500–U+259F` and drew a 160-entry vector table instead of the
font's glyph, and underline, hyperlink underline and strikethrough used fixed
fractions of the cell height (0.08, 0.06 and 0.05).

- **Box glyphs.** Every character is now drawn from the face the lookup chose,
  including box-drawing and block characters. The font's own outlines decide
  the line position, weight and corner radius. The line-box rule from D72
  still maps a glyph that fills its face's line box onto the cell, so a
  vertical border joins the rows above and below at any
  `terminal.font.lineHeight`. `TerminalBoxDrawing` and its arm table are
  deleted. A face whose box glyphs do not reach the cell edge now shows its
  own gap; that is the font's design, and a user who wants seamless blocks
  chooses a face that draws them that way.
- **Decorations.** `FontDecorationMetrics` reads the underline position and
  thickness from CoreText, and the strikeout position and thickness from the
  face's OS/2 table scaled by its `head` units-per-em. On Menlo 12 pt that is
  an underline top at -0.762 pt with 0.527 pt thickness, and a strikeout top
  at 3.105 pt with 0.598 pt thickness; the old rectangles put the underline
  1.71 pt below the baseline at 0.84 pt and the strikeout at 4.17 pt. A face
  without an OS/2 strikeout metric falls back to half its x-height with the
  underline's thickness. A line is never thinner than one device pixel.
- **Not touched.** Cursor shape, bar width, hollow-block inset and image
  placeholder are daVinci's own chrome, not program output, and stay design
  values. The shaped renderer's procedural tables are unused by the app; a
  follow-up removes them with their goldens.

## D75 — Faces and weights come from the family's own fonts

**Accepted.** The terminal font settings still held their own opinion of a
family. Weight was three names (Light, Regular, Medium) mapped to AppKit
weights and PostScript suffixes such as `-Light`, so most families could not
change weight at all and Settings showed it read-only. The style pop-up
dropped faces that shared a style name, which moved every later choice onto
the wrong face, and the preview drew a font by name instead of the faces a
pane builds. The font menu was a curated list of ten families.

- `TerminalFontFaces` asks CoreText for the family's fixed-pitch faces and
  reads each one's weight from its `wght` variation, then its axis default,
  then OS/2 `usWeightClass`. A variable face also reports its `wght` axis.
- `terminal.font.weight` is a CSS weight from 1 to 1000; empty keeps the
  face's own. With no style and no weight, the family's CSS normal (400)
  face draws. Faces are chosen with CSS Fonts 4 font matching; a weight
  inside a variable face's axis draws at exactly that weight. Bold is the
  family face at the CSS "bolder" weight; italic is the italic face nearest
  the regular weight; CoreText's trait copy is used only when the family has
  no such face. The old names read as 300, 400 and 500.
- Settings lists every installed fixed-pitch family, the family's faces by
  PostScript name, and the weights the faces publish plus each hundred along
  a variable axis. The preview draws with the pane's own faces.
- The system monospaced family has no public name. Its menu label stays
  "SF Mono"; the setting stores the empty family, and its faces are read the
  same way as any other.

## D76 — Agents use the person's actions, and Ask uses the person's own model

**Accepted.** daVinci is built for agents as well as people. Anything a person can do in the app, an agent can do through the same named actions. A person can ask for something in words and have it done at once. The plan is [agents](agents.md), Milestone F in [phases](phases.md).

- **One action path.** `ShortcutAction` becomes the single registry behind menus, shortcuts, ⌘K, the CLI, MCP and Ask. Settings are exposed as a schema generated from the config loader. A parity check in CI keeps agent paths from falling behind.
- **The app serves its own state on its own Unix socket.** Relaying app calls through the daemon was rejected: the daemon would wait on a client (rule 4), and a remote daemon could reach local app actions (rule 12). AppleScript and App Intents may come later as wrappers over the same registry.
- **MCP over stdio.** `davinci mcp` offers a small, grouped tool set whose enums are generated from the registries. There's no network listener (rule 7).
- **Consent comes from the person, never from text.** Effect classes decide what's free, what needs a grant and what needs a confirmation. Model output and the text it reads are untrusted (rule 8).
- **The person's own model, with no provider of ours.**
  - Codex app-server is the first adapter, with OpenAI's Sign in with ChatGPT for open-source, locally hosted apps, an API key, or a local model.
  - Claude is reached through the person's own Claude Code session using `davinci mcp`, or through an API key.
  - daVinci doesn't hold or route Claude plan credentials, because Anthropic's terms don't allow third-party apps to. Starting a signed-in `claude` as Ask's brain waits for Anthropic's written answer.
- **Speech is on-device only,** and the microphone is open only while the talk key is held.

**Reason.** Agents now do much of a developer's terminal work, and a person asking in words is faster than finding a menu. Exposing structured state and real actions is faster, cheaper and more exact than letting a model look at screenshots and click. Using the person's own subscriptions keeps daVinci free, with no accounts and no relay, as [Never](phases.md#never) requires.

**Consequence.**
- Every new user-facing action, setting or piece of state needs an agent path in the same change.
- The protocol gains app-endpoint and subscription calls, in their own PR.
- The daemon gains a child that isn't on a PTY, for the brain adapter.
- Privacy and the security review gain an opt-in path that sends a request to the person's chosen provider.

**Revisit** when a provider's terms change, or when on-device models can serve Ask without a provider.

## D77 — Compact panes are one surface split by a hairline

**Accepted.** `pane.spacing = compact` still drew each pane as a separate
rounded card with a 2 pt backdrop gap. On the same paper the gap read as
nothing, so nothing marked where one pane ended and the next began. Compact
now reads as one surface cut by one hairline, while comfortable keeps its
rounded cards and one 6 pt gap unchanged.

- **Flush panes.** `Space.paneGapCompact` becomes 0: compact cards have no
  outer inset and no gap between them. The split view still reserves one
  device pixel between its children, and that pixel is the divider itself,
  so no backdrop shows between cards.
- **One hairline.** `Line.compactDivider` is one device pixel, drawn by the
  split view's own thin divider (`drawDivider(in:)` with `dividerColor`) in
  the dynamic `NSColor.separatorColor`. It is never re-alpha'd; the view
  redraws when the effective appearance changes, so light, dark and
  Increase Contrast resolve again. The divider position snaps to the
  backing pixel at 1× and 2×, after a resize and at every drag step.
- **Hit area.** AppKit's thin divider already proposes a 5 pt effective
  drag rect around the drawn frame, at least as wide as the old 2 pt compact
  gap's rect. No additional effective rect is added.
- **Corners.** The simplest of the two candidates: compact cards are square
  (corner radius 0) and the window's own rounded corner clips their outer
  corners; inner corners meet the line edge to edge. No second container is
  introduced and no backdrop sliver can appear at an inner corner. Compact
  cards draw no separate edge, including with Increase Contrast, so the
  split view's one line is never doubled.
- **Not changed.** Comfortable spacing, focus shading and veil, headers,
  controls, terminal text, fonts and cursor stay as they were.

**Reason.** The owner asked for compact panes to be "isolated, but separated
by a thin line" instead of looking like separate cards on the same paper.
AppKit's thin split divider already supplies that pattern and its drag
handling.

**Revisit** if AppKit exposes a public way to set the thin divider's drawn
width or hit area without overriding the split view, or if the window corner
clip can no longer supply the outer corner.
## D78 — Pane cards show their edge at rest

**Accepted.** In comfortable spacing the owner could not read pane cards against
the window backdrop, especially in dark mode: the only hairline appeared with
Increase Contrast, and in light the system separator landed almost on the
window base. Every comfortable pane card now draws one hairline
at rest on its clipped continuous-corner layer, and Increase Contrast draws a
stronger one. Compact spacing is unchanged: its split view draws the one divider
between flush panes, so the card draws no edge there.

- **Edge.** `Line.paneEdge` (0.5 pt) in `Line.paneEdgeColor`: `separatorColor`
  in dark, and in light `separatorColor` blended 10% toward `labelColor`
  (`Line.paneEdgeLightLabelBlend`) so the edge clears both the paper and the
  window base. It is a `layer.borderWidth` on the card layer inside
  `DesignTokens.applyPaneEdge`, so it follows the continuous corner exactly.
- **Increase Contrast.** `Line.paneEdgeIncreaseContrast` (1 pt) in
  `Line.paneEdgeIncreaseContrastColor`, `separatorColor` blended 25% toward
  `labelColor` (`Line.paneEdgeIncreaseContrastLabelBlend`). Measured 2 px wide
  at 2× and about 65/55 levels from paper/backdrop in dark and 72/46 in light.
- **Backdrop.** The measured card-to-base step is 8–10 levels in dark and 22–27
  in light, above the two-level floor, so `Surface.window` and `Surface.pane`
  keep their tones. The hairline separates the card without retuning the paper
  or the focus step.
- **Evidence.** `davinci-app-test --design` renders three panes in Glass and
  Paper, dark and light at 1× and 2×. At rest the measured edge is `#333333`
  in dark Glass against `#1D1D1D` paper and `#262626` backdrop (22 and 13
  levels), `#CFCFCF` in light Glass against `#FAFAFA` and `#E4E4E4` (43 and 19),
  and in Paper `#323232` / `#D1D1D1` against `#1C1C1C` / `#FDFDFD` and the same
  base. The render check fails if a card's edge disappears or is not distinct
  from both the paper and the backdrop, and checks that a compact card draws no
  edge.
- **Focus.** `Surface.paneFocused`, `Focus.shade`, `Focus.inactiveDim` and
  `Focus.veil` are untouched; `focusShadeProblems` and `focusToneProblems` pass
  unchanged.

This gives up the quiet rimless card from D47 at rest, in exchange for a card
whose edge is readable against the backdrop in both appearances. Revisit if a
future system separator token clears both the paper and the window base without
the light blend, or if AppKit exposes a native card edge.

## D79 — Pane cards show a quiet glass rim

**Accepted.** The owner asked for comfortable pane cards whose edge reads as
a quiet glass rim: visible against the backdrop, but never a bright outline,
in dark and light. D78's single flat hairline read as a bright line lighter
than the paper. Each comfortable card now composes an inner glow, a top-lit
rim highlight and a darker outer line inside its clipped continuous-corner
layer, in Glass and Paper, dark and light, at 1× and 2×.

- **System glass first.** `NSGlassEffectView` was tried for the Glass card.
  Its header exposes no pinned-active state, so the paper dims when the window
  resigns key; the behind-window `NSVisualEffectView` with
  `Glass.paneFallbackMaterial` stays pinned `.active` and keeps one tone
  (non-key renders agree within 2 levels). Panes therefore keep that
  material on every release and compose the rim from layers for both
  materials.
- **Bands.** From the card edge inward: a `Glass.paneOuterLineWidth` (1 pt)
  outer line in `Glass.paneOuterLine` (`Surface.window` darkened by
  `Glass.paneOuterLineShadeDark` / `Light`); a `Glass.paneRimWidth` (1 pt) rim
  highlight in `Glass.paneRimTop` / `paneRimBottom` / `paneRimSide`, a white
  overlay in dark and a near-white tone in light that fades to the side tone
  around the corner; and a `Glass.paneGlowDepth` (5 pt) `CAGradientLayer`
  inner glow in `Glass.paneGlowTop` / `paneGlowBottom` / `paneGlowSide`,
  stronger at the top than the bottom and sides and fading to transparent
  inward. The outer line is the card layer's border; the glow and the masked
  rim gradient are layers inside the card. `DesignTokens.applyPaneEdge` calls
  the one `WorkspacePaneRimRenderer` recipe that the standalone fallback
  mirrors.
- **Measured.** In the 3-pane render at 2×, dark Glass gives paper `#1D1D1D`
  (29), glow 54 top / 49 bottom / 48 sides, rim 86 top / 80 bottom / 54 sides,
  outer `#181818` (24) against `#262626` (38) backdrop; dark Paper gives paper
  28, glow 53/48/47, rim 85/80/53. Light Glass gives paper `#FAFAFA` (250),
  glow 253/252/252, rim 254/254/251, outer `#DBDBDB` (219) against `#E4E4E4`
  (228); light Paper gives focused paper 253, glow and top/bottom rim 254,
  sides 251. 1× agrees within 2 levels.
- **Checks.** The render check fails if the rim vanishes, if its step above
  the paper exceeds `Glass.paneRimMaximumStepDark` / `Light`, if the top and
  bottom are not stronger than the sides, or if the outer line is not darker
  than the backdrop; it samples all four sides in Paper and Glass, dark and
  light, at 1× and 2×.
- **Increase Contrast and compact.** Increase Contrast replaces the rim with
  the plain 1 pt `Line.paneEdgeIncreaseContrast` edge in
  `Line.paneEdgeIncreaseContrastColor` (measured 65/55 levels from paper and
  backdrop in dark, 72/46 in light). Compact cards draw no rim and no edge:
  the split view's one `Line.compactDivider` hairline remains their only
  separation.
- **Focus.** `Surface.paneFocused`, `Focus.shade`, `Focus.inactiveDim` and
  `Focus.veil` are untouched; `focusShadeProblems` and `focusToneProblems` pass
  unchanged, and both focus states share the one rim.

**Reason.** A top-lit rim and soft inner glow read as glass while staying
quiet against the paper; a flat, uniform hairline could not. The rims are
token-driven card layers, so appearance, light and dark resolve again without
a fixed colour.

**Revisit** if AppKit exposes a public glass state that pins the tone active
and gives a top-lit rim, so the system view can replace the layer recipe.

## D80 — Pane cards use the system Liquid Glass

**Accepted.** The owner called the hand-drawn rim from #648 a hardcoded shadow
that looked very bad and asked for Apple's default Liquid Glass behaviour
instead. This overrides two earlier rules: the steady-tone rule for non-key
windows (design rule 4, rule 8 and the Panes recipe) and D79's quiet-rim
layer recipe. The owner accepts the system's default Liquid Glass appearance,
including how the system draws glass in a non-key window.

- **System glass.** On macOS 26 and later a comfortable Glass card's surface
  is `NSGlassEffectView` through `GlassSurface.makePane`: the header and body
  are its `contentView`, `cornerRadius` is the card radius, the style is
  `.clear` in dark and `.regular` in light, and `tintColor` is the card's
  paper at `Glass.paneTintAlpha` (0.58). The card does not clip the glass view
  with its layer, so the system edge light just outside the glass frame stays
  visible; the focus veil follows the same radius. The card adds no layer,
  gradient, rim, highlight, shadow or border; AppKit draws the glass and its
  edge. No `NSGlassEffectContainerView` is installed: the header says its
  default spacing of zero only batches similar glass views and avoids merging,
  so the cards stay independent surfaces in the split tree. Compact cards keep
  the behind-window material with no edge, so the split view's one divider is
  never doubled.
- **Style and tone.** In the live key-window capture on macOS 27, `.regular`
  in dark adds a bright frost that renders the card lighter than the base,
  and `.clear` in light saturates to white; `.clear` in dark and `.regular` in
  light keep the paper tint darker than the base. With
  `Glass.paneTintAlpha` 0.58, the dark key window measures backdrop 40,
  unfocused 29 and focused 27 (72.5% and 67.5%, inside the target's 66–76% of
  33–38 against 50); dark non-key is 22/21 against 40; light non-key is
  221/220 against 246; light key is 255 against 232, where the system glass
  saturates to white. The left edge shows the system outer line (13 on the
  dark base, 171 on the light non-key base), and the dark top edge is top-lit
  116, 78, 45 over the first 1.5 pt. The tint keeps the default text at
  12.0:1 dark and 11.0:1 light over the token base; the pre-26 fallback keeps
  the 0.90 tint and its 7:1 floor over black and white test backdrops.
- **Focus.** System glass flattens small tint-colour differences, so the
  focused card's `tintColor` also raises its alpha by
  `Glass.paneFocusTintAlphaStep` (0.03). Both styles darken as the tint alpha
  rises, so the focused card measures 1–2 levels darker in the dark key and
  non-key captures and in the light non-key capture; in the light key capture
  both cards saturate to white and focus reads through the focused title ink.
  `Surface.paneFocused`, `Focus.shade`, `Focus.inactiveDim` and `Focus.veil`
  are unchanged; `focusShadeProblems` and `focusToneProblems` pass.
- **Below macOS 26 and Paper.** Keep the behind-window `NSVisualEffectView`
  with `Glass.paneFallbackMaterial` pinned `.active`, plus at most one plain
  `separatorColor` hairline (`Line.paneEdge`, 0.5 pt) on the clipped
  continuous-corner card layer. Paper, Reduce Transparency and Increase
  Contrast use opaque paper with the same one hairline; Increase Contrast
  widens it to `Line.paneEdgeIncreaseContrast` (1 pt) in
  `Line.paneEdgeIncreaseContrastColor`. No gradient, glow or second line.
  Compact cards draw no edge.
- **Removed.** `WorkspacePaneRimStyle`, `WorkspacePaneRimRenderer`, the inner
  glow, rim and outer-line layers, and every `Glass.paneGlow*`,
  `Glass.paneRim*` and `Glass.paneOuterLine*` token and design text. The
  render checks that measured those bands are replaced by plain-hairline and
  system-glass surface checks.
- **Non-key window.** `NSGlassEffectView` has no pinned-active state, so the
  card's tone follows the system's own non-key treatment. That is accepted by
  owner decision; the fallback material below macOS 26 stays pinned active.

**Reason.** The target edge is AppKit's Liquid Glass edge: thin, top-lit, soft
on the sides and drawn by the system. Composing a glow, highlight and outer
line by hand produced the wide bright band the owner rejected, and the tint's
alpha now sets the card-to-backdrop relation without a drawn layer.

**Revisit** if AppKit exposes a public way to pin system glass active while
keeping its edge, or if the system glass look changes in a future release.

## D81 — Deeper dark, lighter light, a 3 % focus step

**Accepted.** The owner said the focused and unfocused panes look almost the
same, and asked for dark mode about 10 % deeper, light about 10 % lighter, and
a focus step of about 3 % in both appearances, mirrored (issue #651). This
overrides the 1 % step from #635 while keeping the system Liquid Glass cards
from D80.

- **Darker dark.** `Tone.darkSurfaceBlend` moves from 0.05 to 0.15, so
  `Tone.panePaper` and `Surface.window` both step 15 % from their semantic
  system tone toward black. `Surface.pane` follows `Tone.panePaper`, and the
  glass and Paper cards take the darker paper through their existing tokens
  with no drawn layer.
- **Lighter light.** `Surface.window`'s light branch keeps its
  selected-content grey base and lifts `windowLightLift` from 0.22 to 0.32, so
  the gap moves 10 % of the way from that grey toward the system paper. The
  pane paper, the accent and the label colours stay put.
- **Focus step, dark.** `Focus.shadeDark` moves from 0.01 to 0.13, so the
  focused paper renders 3 sRGB levels deeper than the unfocused paper (22
  against 25 in the fallback Glass render; 21 against 25 in Paper). The
  unfocused veil keeps only `Focus.veilDarkShare` (0.20) of its alpha in dark,
  so it still moves with `pane.dimAmount` without lifting the unfocused paper
  back toward the old tone.
- **Focus step, light — mirrored.** The light model is flipped from #635:
  `Focus.shadeLight` is 0 and `Surface.paneFocused` is the clean system paper,
  while the unfocused panes carry `Focus.veil` (the window base tone) at
  `Focus.inactiveDim` (0.35). The focused paper is the brightest and the
  unfocused panes are 7 levels greyer in the Glass render (8 in Paper), so
  light reads as "focused = brightest", the mirror of dark's "focused =
  deepest".
- **Measured in the offscreen render (`davinci-app-test --design`, three
  panes, fallback path).** Dark: before base 38, unfocused 30, focused 29;
  after base 34, unfocused 25, focused 22 (step 3). Light: before base 228,
  unfocused 252, focused 250; after base 231, unfocused 246, focused 253
  (step 7; Paper 247 against 255, step 8). The token gap/pane/focused values
  are dark 34/25/21 (before 38/28/28) and light 231/255/255 (before
  228/255/253). The rendered Glass tint over black and white keeps the
  default text at 13.4:1 and 10.5:1 in dark and 10.2:1 and 11.7:1 in light;
  the 0.58 system glass tint keeps it at 12.3:1 dark and 11.1:1 light over
  the token base.
- **Checks.** `focusShadeProblems` is retargeted to the mirrored model: the
  dark focused paper is strictly darker, the light focused paper is never
  darker, and both keep their tokens. `focusToneProblems` requires a 2–3
  level deeper focused fill in dark and a 6–8 level brighter focused fill in
  light, with the dark title ink at least 10 levels brighter and the light
  unfocused title at less contrast. A new Increase Contrast check confirms
  the focus step stays at least as strong when Paper is forced, and the
  tone-range checks follow the measured 34/25 dark and 231 light values. The
  contrast check is unchanged and still passes; ANSI entries keep AA on the
  deeper dark paper.
- **Unchanged.** `Glass.paneTintAlpha` (0.58), `Glass.paneFocusTintAlphaStep`
  (0.03), the system glass style, compact spacing, the compact divider,
  headers, controls, fonts, cursor, window corner, title-bar buttons and the
  Settings pages.

**Reason.** The owner wants a visibly deeper dark surface, a lighter light
gap and a focus step that reads at a glance without losing the quiet Apple
style. Dark keeps the focused pane deepest by shading its own paper; light
mirrors it by keeping the focused paper clean and greying the unfocused panes
through the window-base veil. Keeping the dark veil at a share of the dim
amount leaves the dim setting live while letting the darker paper render about
10 % deeper and the paper shade own the dark focus step.

**Revisit** if the owner finds the 3-level dark step too strong or too weak,
or if the light veil should become a separate unfocused-paper token instead of
the dim amount default.

## D82 — Light glass panes separate like dark; softer focus step; darker gap

**Accepted.** The owner asked for light-mode panes to separate and show focus
like dark mode mirrored, for the grey corner wedges to go, and for the dark
tones to move in step (issue #655, #656): focused pane 1–2 levels darker than
unfocused, gap 1–2 levels above unfocused instead of greyish, header control
glyphs darker, and the glass tint 10 % more translucent. This refines D80 and
D81 without replacing the system Liquid Glass surface or the focus model.

- **Root cause of the light break.** On macOS 26 and later a comfortable card
  is `NSGlassEffectView`. With `style = .regular` in light the system drew a
  bright frosted fill and a light halo extending past the card bounds. The
  halo of each card crossed the 6 pt gap, so neighbouring halos covered the
  window backdrop; only where the rounded corners curved away did the backdrop
  show through, as grey wedges. Offscreen renders never see the system glass,
  so they showed the intended fallback gap and veil while the live window
  showed neither. Measured on the live key-window composite of three panes
  (`davinci-app-test --design`, bundled own-window capture): before, light
  focused 255, unfocused 247, gap 246, and corner notches 10–16 levels below
  the gap; dark unfocused 29, focused 27, gap 40, control glyphs peaking at 83.
  Switching the card to `style = .clear` in light removed the halo and brought
  every corner notch to the gap within 0 levels.
- **System glass in both appearances.** `GlassSurface.makePane` now uses
  `.clear` in dark and light. The paper tint at `Glass.paneTintAlpha` carries
  the card tone; there is no regular-glass frost or halo. `Surface.window` in
  dark steps 12 % toward black through its own `Tone.darkGapBlend` (previously
  the gap shared `Tone.darkSurfaceBlend` 15 %); in light `windowLightLift`
  rises from 32 % to 66 %, landing the token gap at 243 against the white paper.
- **Window base tint.** The gap on the live window is the behind-window
  window-base material, not the `Surface.window` fill the offscreen render
  paints; changing the token alone left the live gap at 40 dark / 246 light.
  `Surface.windowBaseAlpha` (0.15) now composites the material over the
  window's `Surface.window` background, so the gap takes the measured token
  tone while keeping a little wallpaper tint. Measured live: dark gap 36
  against 34 unfocused and 32 focused; light gap 244 against 252 unfocused and
  255 focused; every corner matches the gap.
- **Focus step.** `Focus.shadeDark` falls from 0.13 to 0.02 and
  `Focus.inactiveDim` from 0.35 to 0.30. With the glass tint step the live dark
  focused pane is 2 levels deeper than the unfocused pane (at most 2, never 3),
  and the light focused pane is 3 levels brighter (the unfocused pane greyer),
  both inside the requested mirrors. The offscreen fallback render lands at a
  1-level dark step and a 3-level light step; `focusShadeProblems` and the
  retargeted `focusToneProblems` cover both.
- **Tint alpha.** `Surface.paneGlassTint` falls from 0.90 to 0.80 and the
  standalone `WorkspaceChrome` fallback `paneGlassTintAlpha` from 0.5 to 0.45,
  10 % more translucent. `Glass.paneTintAlpha` fell from 0.58 to 0.49 so the
  live clear glass lands on the measured tones. Text stays above 7:1 over the
  black and white fallback backdrops (13.4:1 and 7.3:1 dark, 8.6:1 and 11.7:1
  light) and against the token base (12.2:1 dark, 11.3:1 light).
- **Header controls.** At rest the pane header control glyph is
  `secondaryLabelColor` (measured peak 155 on the live dark composite) instead
  of `tertiaryLabelColor` (83 before). Hover and press stay `labelColor`, and a
  disabled Close stays `quaternaryLabelColor`.
- **Live-composite check.** `LiveGlassChecks` runs in `davinci-app-test
  --design`. Because an unbundled command-line binary cannot hold a key
  window, it launches the same test binary once as a tiny temporary app bundle
  through LaunchServices, captures the process's own window with the
  CoreGraphics window capture API (no Screen Recording permission), writes
  `live-composite-dark.png` and `live-composite-light.png`, and fails when the
  gap equals the unfocused paper, the focus step is 0, a corner pixel between
  cards differs from the gap by more than 2 levels, or a measured tone leaves
  its target. Where no window server or active GUI session exists it prints a
  skip with the reason.
- **Unchanged.** `Focus.shadeLight` stays 0, compact spacing and its divider,
  header layout and control sizes, fonts, cursor, window corner radius,
  title-bar buttons, Settings and the Glass/Paper choice stay as they were.

**Reason.** The light break was a live system-glass compositing problem that
offscreen renders could not see: regular glass's light halo covered the gap
and left corner notches. Clear glass in both appearances with the paper tint,
a gap token that actually reaches the live window base, and a smaller focus
step give both appearances the same separation and focus model.

**Revisit** if AppKit exposes a public clear-light variant without its halo
change, if the window base material tone moves on a future macOS release, or
if the owner wants the gap darker or lighter than 1–2 levels from the
unfocused paper in dark and 7–9 in light.
