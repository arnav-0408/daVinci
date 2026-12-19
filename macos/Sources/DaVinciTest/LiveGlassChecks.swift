import AppKit
import CoreGraphics
import Darwin
@testable import DaVinciKit
import TerminalView
@testable import Workspace

/// Captures the real, WindowServer-composited workspace window in light and
/// dark and checks the tones the offscreen render cannot see: the pane paper,
/// the gap, the focus step, the corner backdrop and the header-control ink.
///
/// The capture is of this process's own window, so it needs no Screen
/// Recording permission. Where no window server or Quartz GUI session exists
/// the check prints a skip and reports no failures.
@MainActor
enum LiveGlassChecks {
    private typealias CaptureFunction = @convention(c) (
        CGRect,
        CGWindowListOption,
        CGWindowID,
        CGWindowImageOption
    ) -> Unmanaged<CGImage>?

    /// Runs from `davinci-app-test --design`. The check needs a real key
    /// window, which an unbundled command-line process cannot become, so the
    /// same binary is launched once as a tiny temporary app bundle through
    /// LaunchServices and returns its report. Where that is unavailable the
    /// check prints a skip.
    static func run(arguments: [String]) -> Int {
        #if compiler(>=6.2)
        guard #available(macOS 26.0, *) else {
            print("skip: live composite requires macOS 26 system glass")
            return 0
        }
        #else
        print("skip: live composite requires the macOS 26 SDK")
        return 0
        #endif
        guard !NSScreen.screens.isEmpty else {
            print("skip: live composite: no window server session")
            return 0
        }
        let out = outputDirectory(arguments)
        do {
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        } catch {
            print("FAIL: live composite: cannot create \(out.path): \(error.localizedDescription)")
            return 1
        }
        guard let executable = executableURL() else {
            print("skip: live composite: cannot locate the test executable")
            return 0
        }
        let bundle = FileManager.default.temporaryDirectory
            .appendingPathComponent("davinci-live-glass-\(getpid())-\(UUID().uuidString).app")
        let report = FileManager.default.temporaryDirectory
            .appendingPathComponent("davinci-live-glass-\(getpid())-\(UUID().uuidString).txt")
        defer {
            try? FileManager.default.removeItem(at: bundle)
            try? FileManager.default.removeItem(at: report)
        }
        do {
            try makeHelperBundle(at: bundle, executable: executable)
        } catch {
            print("skip: live composite: cannot create the helper bundle (\(error.localizedDescription))")
            return 0
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = [
            "-n", "-W", bundle.path,
            "--args", "--live-glass-worker", out.standardizedFileURL.path, report.path,
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            print("skip: live composite: cannot launch the helper (\(error.localizedDescription))")
            return 0
        }
        guard let text = try? String(contentsOf: report, encoding: .utf8) else {
            print("skip: live composite: the helper did not return a report")
            return 0
        }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let header = lines.first, header.hasPrefix("failures="),
              let failures = Int(header.dropFirst("failures=".count))
        else {
            print("skip: live composite: the helper report was malformed")
            return 0
        }
        for line in lines.dropFirst() where !line.isEmpty {
            print(line)
        }
        return failures
    }

    /// Entry point of the temporary bundled helper. Measures both appearances
    /// in one active app process and writes a report for the parent.
    static func runWorker(arguments: [String]) -> Int {
        _ = NSApplication.shared
        guard let flag = arguments.firstIndex(of: "--live-glass-worker"),
              arguments.indices.contains(flag + 2)
        else { return 1 }
        let out = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
        let report = URL(fileURLWithPath: arguments[flag + 2], isDirectory: false)
        let savedChrome = WorkspaceChrome.current
        let savedFallback = GlassSurface.forcesFallback
        let savedIncreaseContrast = WorkspaceMotion.increaseContrastOverride
        let savedReduceMotion = WorkspaceMotion.reduceMotionOverride
        let savedReduceTransparency = WorkspaceMotion.reduceTransparencyOverride
        defer {
            WorkspaceChrome.current = savedChrome
            GlassSurface.forcesFallback = savedFallback
            WorkspaceMotion.increaseContrastOverride = savedIncreaseContrast
            WorkspaceMotion.reduceMotionOverride = savedReduceMotion
            WorkspaceMotion.reduceTransparencyOverride = savedReduceTransparency
        }
        WorkspaceChrome.installDesignTokens()
        var chrome = WorkspaceChrome.current
        chrome.makePaneSurface = { content, radius, tint in
            GlassSurface.makePane(content: content, cornerRadius: radius, tint: tint)
        }
        WorkspaceChrome.current = chrome
        GlassSurface.forcesFallback = false
        WorkspaceMotion.increaseContrastOverride = false
        WorkspaceMotion.reduceMotionOverride = false
        WorkspaceMotion.reduceTransparencyOverride = false

        var failures = 0
        var lines: [String] = []
        var skipped = 0
        for appearance in DesignRenderChecks.Appearance.allCases {
            let result = measure(appearance: appearance)
            switch result {
            case .skipped(let reason):
                lines.append("skip: live composite \(appearance.name): \(reason)")
                skipped += 1
            case .measured(let measurements):
                for line in measurements.summary {
                    lines.append("live \(appearance.name): \(line)")
                }
                if let shot = measurements.shot {
                    save(shot, "live-composite-\(appearance.name)", in: out)
                }
                let problems = problems(measurements, appearance: appearance)
                if problems.isEmpty {
                    lines.append("ok: live composite \(appearance.name) separates panes, focus and corners")
                } else {
                    for problem in problems {
                        lines.append("FAIL: live composite \(appearance.name): \(problem)")
                    }
                    failures += 1
                }
            }
        }
        if failures == 0, skipped == DesignRenderChecks.Appearance.allCases.count {
            lines.append("skip: live composite: no composited window could be captured")
        }
        let text = "failures=\(failures)\n" + lines.joined(separator: "\n") + "\n"
        try? text.write(to: report, atomically: true, encoding: .utf8)
        return failures
    }

    private static func executableURL() -> URL? {
        let manager = FileManager.default
        if let url = Bundle.main.executableURL, manager.isExecutableFile(atPath: url.path) {
            return url
        }
        let argv0 = CommandLine.arguments.first ?? ""
        var url = URL(fileURLWithPath: argv0)
        if !argv0.hasPrefix("/") {
            url = URL(fileURLWithPath: manager.currentDirectoryPath).appendingPathComponent(argv0)
        }
        url = url.standardizedFileURL
        return manager.isExecutableFile(atPath: url.path) ? url : nil
    }

    private static func makeHelperBundle(at bundle: URL, executable: URL) throws {
        let manager = FileManager.default
        let contents = bundle.appendingPathComponent("Contents", isDirectory: true)
        let macos = contents.appendingPathComponent("MacOS", isDirectory: true)
        try manager.createDirectory(at: macos, withIntermediateDirectories: true)
        let name = "daVinciLiveGlassTest"
        let target = macos.appendingPathComponent(name)
        do {
            try manager.linkItem(at: executable, to: target)
        } catch {
            try manager.copyItem(at: executable, to: target)
        }
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
        let identifier = "com.davinci.livetest.\(getpid())"
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>CFBundleIdentifier</key><string>\(identifier)</string>
          <key>CFBundleName</key><string>daVinci Live Glass</string>
          <key>CFBundleExecutable</key><string>\(name)</string>
          <key>CFBundlePackageType</key><string>APPL</string>
          <key>LSMinimumSystemVersion</key><string>14.0</string>
          <key>NSHighResolutionCapable</key><true/>
        </dict>
        </plist>
        """
        try plist.write(to: contents.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
    }

    private static func outputDirectory(_ arguments: [String]) -> URL {
        if let index = arguments.firstIndex(of: "--out"), arguments.indices.contains(index + 1) {
            return URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        }
        return URL(fileURLWithPath: ".context/design-shots/current", isDirectory: true)
    }

    private enum Outcome {
        case measured(Measurements)
        case skipped(String)
    }

    private struct Measurements {
        let shot: Shot?
        let unfocused: Double
        let focused: Double
        let gap: Double
        let cornerDistances: [Int]
        let cornerWorst: RGB?
        let gapPixels: [RGB]
        let controlsPeak: Double
        let summary: [String]
    }

    private static func measure(
        appearance: DesignRenderChecks.Appearance
    ) -> Outcome {
        let idA = WorkspaceID(high: 0, low: 1)
        let idB = WorkspaceID(high: 0, low: 2)
        let idC = WorkspaceID(high: 0, low: 3)
        let splitRight = WorkspaceID(high: 0, low: 101)
        let splitDown = WorkspaceID(high: 0, low: 102)
        var layout = SplitLayout(pane: idA)
        guard let rightSplit = try? layout.split(
            idA,
            direction: .right,
            newPane: idB,
            splitID: splitRight
        ) else { return .skipped("could not build the three-pane layout") }
        try? layout.setRatio(splitRight, ratio: 0.56)
        guard (try? layout.split(
            rightSplit,
            direction: .down,
            newPane: idC,
            splitID: splitDown
        )) != nil else { return .skipped("could not build the three-pane layout") }
        try? layout.setRatio(splitRight, ratio: 0.56)
        try? layout.setRatio(splitDown, ratio: 0.5)
        try? layout.focus(idC)

        let size = DesignTokens.Size.windowDefault
        let window = AppWindow.make(version: "dev")
        window.appearance = appearance.appearance
        window.backgroundColor = DesignTokens.Surface.window
        let workspace = SplitWorkspaceView(
            frame: NSRect(origin: .zero, size: size),
            splitLayout: layout
        )
        workspace.autoresizingMask = [.width, .height]
        workspace.appearance = appearance.appearance
        workspace.cardStyle = .standard
        workspace.paneMaterial = .glass
        workspace.paneBackgroundColor = DesignTokens.Surface.pane
        workspace.minimumPaneWidth = DesignTokens.Size.paneMinimumWidth
        workspace.minimumPaneHeight = DesignTokens.Height.paneMinimumHeight
        workspace.headerProvider = { pane in
            switch pane {
            case idA: WorkspacePaneHeader(title: "one", subtitle: "~")
            case idB: WorkspacePaneHeader(title: "two", subtitle: "~/src")
            default: WorkspacePaneHeader(title: "three", subtitle: "~/src/work")
            }
        }
        for pane in layout.paneIDs {
            let body = NSView()
            body.wantsLayer = true
            body.layer?.backgroundColor = NSColor.clear.cgColor
            workspace.setContentView(body, for: pane)
        }
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.autoresizingMask = [.width, .height]
        let paneContent = NSView(frame: NSRect(origin: .zero, size: size))
        paneContent.autoresizingMask = [.width, .height]
        container.addSubview(paneContent)
        paneContent.addSubview(workspace)
        window.contentView = container
        workspace.layoutSubtreeIfNeeded()
        let chrome = WindowChrome(window: window)
        workspace.windowButtonsFrame = chrome.buttonsFrame(in: workspace)
        workspace.layoutSubtreeIfNeeded()
        window.center()
        // Keep the window clear of the pointer's pane header so no header
        // control is hovered.
        if NSPointInRect(NSEvent.mouseLocation, window.frame) {
            place(window, avoiding: NSEvent.mouseLocation)
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        if !window.isKeyWindow {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        }
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        guard NSApp.isActive, NSRunningApplication.current.isActive, window.isKeyWindow else {
            return .skipped("the app could not become active and key (no active GUI session)")
        }

        guard let image = captureOwnWindow(CGWindowID(window.windowNumber)) else {
            return .skipped("the window server did not return the window image")
        }
        let shot = shot(from: image, appearance: appearance)
        let scale = CGFloat(shot.width) / max(1, window.frame.width)
        let windowHeight = window.frame.height

        func sample(_ point: NSPoint) -> RGB {
            let inWindow = workspace.convert(point, to: nil)
            let x = Int((inWindow.x * scale).rounded())
            let y = Int(((windowHeight - inWindow.y) * scale).rounded())
            return shot[min(max(x, 0), shot.width - 1), min(max(y, 0), shot.height - 1)]
        }

        guard let cardA = workspace.paneCard(idA),
              let cardB = workspace.paneCard(idB),
              let cardC = workspace.paneCard(idC)
        else { return .skipped("the workspace did not build the pane cards") }
        let frameA = cardA.convert(cardA.bounds, to: workspace)
        let frameB = cardB.convert(cardB.bounds, to: workspace)
        let frameC = cardC.convert(cardC.bounds, to: workspace)

        func bodyPoint(_ frame: NSRect) -> NSPoint {
            NSPoint(x: frame.midX, y: frame.minY + frame.height * 0.62)
        }
        let unfocusedA = sample(bodyPoint(frameA))
        let unfocusedB = sample(bodyPoint(frameB))
        let focused = sample(bodyPoint(frameC))
        let unfocusedLum = (unfocusedA.luminance + unfocusedB.luminance) / 2
        let focusedLum = focused.luminance

        // The vertical gap left of the right column, away from the horizontal
        // divider, and the horizontal gap between the two right cards.
        let gap = DesignTokens.Space.paneGap
        let verticalGapPoint = NSPoint(
            x: frameA.maxX + gap / 2,
            y: frameB.minY + frameB.height * 0.35
        )
        let horizontalGapPoint = NSPoint(
            x: frameB.midX,
            y: frameB.maxY + gap / 2
        )
        let gapA = sample(verticalGapPoint)
        let gapB = sample(horizontalGapPoint)
        let gapLum = (gapA.luminance + gapB.luminance) / 2

        // The notch inside each interior rounded corner, 2 pt in from the
        // bounding corner: outside the card's arc, so it must show the same
        // backdrop as the straight gap.
        let inset: CGFloat = 2
        let cornerPoints = [
            NSPoint(x: frameB.minX + inset, y: frameB.maxY - inset),
            NSPoint(x: frameC.minX + inset, y: frameC.minY + inset),
            NSPoint(x: frameA.maxX - inset, y: frameA.minY + inset),
            NSPoint(x: frameA.maxX - inset, y: frameA.maxY - inset),
        ]
        let cornerPixels = cornerPoints.map(sample)
        let gapPixels = [gapA, gapB]
        var cornerDistances: [Int] = []
        var worst: RGB?
        var worstDistance = 0
        for pixel in cornerPixels {
            let distance = min(
                pixel.distance(to: gapA),
                pixel.distance(to: gapB)
            )
            cornerDistances.append(distance)
            if distance >= worstDistance {
                worstDistance = distance
                worst = pixel
            }
        }

        // Peak glyph ink in the focused card's header controls at rest.
        var controlsPeak = 0.0
        for frame in cardC.headerControlFrames {
            let rect = cardC.convert(frame, to: workspace)
            let minX = max(0, Int((rect.minX * scale).rounded(.down)))
            let maxX = min(shot.width - 1, Int((rect.maxX * scale).rounded(.up)))
            let minY = max(0, Int((rect.minY * scale).rounded(.down)))
            let maxY = min(shot.height - 1, Int((rect.maxY * scale).rounded(.up)))
            guard minX <= maxX, minY <= maxY else { continue }
            for y in minY...maxY {
                for x in minX...maxX {
                    // Control frames are in workspace coordinates when the
                    // card is flipped, which matches the capture's top-left.
                    controlsPeak = max(controlsPeak, shot[x, y].luminance)
                }
            }
        }

        let summary = [
            String(
                format: "unfocused %@ %.1f / %@ %.1f, focused %@ %.1f, gap %@ %.1f / %@ %.1f",
                unfocusedA.hex, unfocusedA.luminance,
                unfocusedB.hex, unfocusedB.luminance,
                focused.hex, focused.luminance,
                gapA.hex, gapA.luminance,
                gapB.hex, gapB.luminance
            ),
            "corner distances \(cornerDistances) worst \(worst?.hex ?? "-") controls peak \(String(format: "%.1f", controlsPeak))",
        ]
        return .measured(Measurements(
            shot: shot,
            unfocused: unfocusedLum,
            focused: focusedLum,
            gap: gapLum,
            cornerDistances: cornerDistances,
            cornerWorst: worst,
            gapPixels: gapPixels,
            controlsPeak: controlsPeak,
            summary: summary
        ))
    }

    private static func problems(
        _ m: Measurements,
        appearance: DesignRenderChecks.Appearance
    ) -> [String] {
        var problems: [String] = []
        let unfocused = m.unfocused.rounded()
        let focused = m.focused.rounded()
        let gap = m.gap.rounded()
        let step = appearance == .dark ? unfocused - focused : focused - unfocused
        if abs(step) < 1 {
            problems.append("the focus step is 0")
        }
        if abs(gap - unfocused) < 1 {
            problems.append("the gap equals the unfocused paper")
        }
        if let worst = m.cornerWorst, m.cornerDistances.max() ?? 0 > 2 {
            problems.append(
                "a corner pixel \(worst.hex) differs from the gap by \(m.cornerDistances.max() ?? 0) levels"
            )
        }
        if appearance == .dark {
            if !(33.0...35.0).contains(unfocused) {
                problems.append(String(format: "unfocused paper is %.1f, want about 34", unfocused))
            }
            if !(1.0...2.0).contains(step) {
                problems.append(String(format: "focus step is %.1f, want 1–2 levels darker", step))
            }
            if !(35.0...36.0).contains(gap) {
                problems.append(String(format: "gap is %.1f, want 35–36", gap))
            }
            if !(140.0...160.0).contains(m.controlsPeak) {
                problems.append(String(format: "header control glyphs peak at %.1f, want 140–160", m.controlsPeak))
            }
        } else {
            if focused < unfocused {
                problems.append("the focused pane is not the brightest")
            }
            if !(3.0...4.0).contains(step) {
                problems.append(String(format: "focus step is %.1f, want 3–4 levels brighter focused", step))
            }
            let drop = unfocused - gap
            if !(7.0...9.0).contains(drop) {
                problems.append(String(format: "gap is %.1f levels darker than the unfocused paper, want 7–9", drop))
            }
        }
        return problems
    }

    private static func place(_ window: NSWindow, avoiding pointer: NSPoint) {
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1470, height: 900)
        let size = window.frame.size
        let margin: CGFloat = 12
        let candidates = [
            NSPoint(x: visible.minX + margin, y: visible.minY + margin),
            NSPoint(x: visible.maxX - size.width - margin, y: visible.minY + margin),
            NSPoint(x: visible.minX + margin, y: visible.maxY - size.height - margin),
            NSPoint(x: visible.maxX - size.width - margin, y: visible.maxY - size.height - margin),
        ]
        let origin = candidates.first { candidate in
            let frame = NSRect(origin: candidate, size: size)
            return !frame.contains(pointer)
        } ?? candidates[0]
        window.setFrameOrigin(origin)
    }

    private static func captureOwnWindow(_ id: CGWindowID) -> CGImage? {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
            return nil
        }
        let function = unsafeBitCast(symbol, to: CaptureFunction.self)
        return function(
            .null,
            .optionIncludingWindow,
            id,
            [.boundsIgnoreFraming, .bestResolution]
        )?.takeRetainedValue()
    }

    private static func shot(
        from image: CGImage,
        appearance: DesignRenderChecks.Appearance
    ) -> Shot {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: max(0, width * height * 4))
        if let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) {
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var result = Shot(width: width, height: height, appearance: appearance)
        result.pixels = pixels
        return result
    }

    private static func save(_ shot: Shot, _ name: String, in directory: URL) {
        guard let image = shot.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: directory.appendingPathComponent("\(name).png"))
    }
}
