import AppKit
import HeedCore
import SwiftUI

/// One screenshot for the docs: what to draw from the fake world, what to type first, and how to frame it.
struct Shot {
    enum Subject {
        /// The main window, with drawn window chrome.
        case window
        /// The standalone Start work panel over a desktop backdrop.
        case panel
        /// The menu bar item, and the menu bar around it.
        case menuBar
        /// The menu bar item's open menu.
        case menu
        /// The Dock icon with its badge.
        case dock
        /// A session's right-click menu, drawn from its entries.
        case sessionMenu(String)
        /// A PR's right-click menu in the PRs view.
        case pullMenu(PullRef)
        /// The right-click menu of a Browse list row, by position (the shot's keys open Browse first).
        case browseMenu(Int)
        /// One of the menu bar's menus (File, Session, PR), drawn from the entries it is built from.
        case appMenu(String)
        /// Sparkle's update window.
        case updatePrompt
        /// A notification banner.
        case banner(title: String, body: String, actions: [String])
        /// The main window with Settings open on a section, in place of the view.
        case settings(SettingsView.Section = .general)
        /// The nudge the shot put up (`model.nudge`), alone: its rows are Settings' native controls, drawn through
        /// AppKit like Settings, at the dialog's own height.
        case nudge
    }

    /// Output path under docs/images/shots, without extension: `sessions/anatomy`.
    let id: String
    var subject: Subject = .window
    /// Draw the window's chrome (corners, traffic lights). Off for pages that frame shots themselves.
    var chrome = true
    var size = CGSize(width: 1440, height: 900)
    /// A goal to open on (by id) before the keys, so a shot never depends on where the list's cursor lands.
    var goal: String?
    /// Keys typed into the fake world first, in vim notation.
    var keys = ""
    /// Browse's Worktrees tab, opened before the keys: on all checkouts, or on the repo the rail lists first.
    var worktrees: Worktrees?
    /// More keys, each typed once what the ones before started has finished (a goal made, then sharpened).
    var then: [String] = []
    /// Crop to this region (with padding) instead of the whole frame.
    var crop: ShotRegion?
    var cropPadding: CGFloat = 16
    /// Regions kept bright and outlined; the rest is dimmed.
    var highlight: [ShotRegion] = []
    /// Which one of a repeated element the regions name (`ShotMode.item`): a section's title, a setting's key.
    var item: String?
    /// Anything keys cannot reach (a state to set up), run before the keys.
    var prepare: (@MainActor (AppModel) -> Void)?
    /// The fake world drawn (`Fixtures.named`): `main`, or `empty` for what a first launch shows.
    var fixture = "main"
    /// A fit check (`fit/`): after drawing, no named region may reach past the window (`ShotRunner.overflow`).
    var audit = false

    enum Worktrees {
        case all
        case firstRepo
    }
}

/// `HEED_SHOTS=<dir>`: renders every shot (or those whose id starts with `HEED_SHOTS_ONLY`) offscreen from the fake
/// world, writes `<dir>/<id>.png` at 2x, and quits. `mise run shots` runs it into docs/images/shots.
@MainActor
enum ShotRunner {
    /// The instant every shot is taken at, so ages and dates never move.
    static let instant = ISO8601DateFormatter().date(from: "2026-10-13T09:41:00+02:00")!

    /// `HEED_SHOTS_GLASS=1`: render simulated glass over a stand-in desktop (see `run`). Never set by `mise run shots`.
    static var glassRequested: Bool { ProcessInfo.processInfo.environment["HEED_SHOTS_GLASS"] == "1" }

    static var requested: Bool { ProcessInfo.processInfo.environment["HEED_SHOTS"] != nil }

    static func run() async {
        let environment = ProcessInfo.processInfo.environment
        let directory = URL(fileURLWithPath: environment["HEED_SHOTS"] ?? "shots")
        let only = environment["HEED_SHOTS_ONLY"] ?? ""
        ShotMode.active = true
        NSApp.appearance = ShotMode.appearance
        // The terminal beside the panes, for what follows it (the plan pane): the scheme of the shot, or the named
        // theme.
        TerminalTheme.shared.windowDark = !ShotMode.light
        if let name = environment["HEED_SHOTS_TERMINAL"] {
            TerminalTheme.shared.live = Fixtures.terminalTheme(named: name)
        }
        // Frosted light: an offscreen render has no desktop for a material to sample, so light shots draw the Reduce
        // Transparency solids. Dark shots never read this.
        // HEED_SHOTS_GLASS=1 (never in docs generation) draws the glass paths and simulates what only the window
        // server draws, over a stand-in desktop: see SimGlass.swift.
        if glassRequested { FrostedState.shared.force(.glass) } else { FrostedState.shared.force(.reduceTransparency) }
        HeedContext.pinProcess {
            $0.pinnedNow = instant
            // The fake world lives in /Users/you: paths split at its roots, as they would on a real Mac.
            $0.home = "/Users/you"
            $0.chatsRoot = "/Users/you/Library/Application Support/Heed/chats"
            $0.newSessionID = { "6f1c2a90-4b7d-4e3a-9c15-2d8e7f0a3b64" }
            // A brief shown in a shot fences other people's text with a random id; pinned, it reads the same each run.
            $0.fenceNonce = "5a07f4ce"
        }
        NSTimeZone.default = TimeZone(identifier: "Europe/Amsterdam")!
        var written = 0
        // HEED_SHOTS_ONLY is a comma separated list of prefixes; one ending in `$` names a single shot.
        let wanted = only.split(separator: ",").map(String.init)
        for shot in Shots.all where wanted.isEmpty || wanted.contains(where: {
            $0.hasSuffix("$") ? shot.id == String($0.dropLast()) : shot.id.hasPrefix($0)
        }) {
            do {
                try await render(shot, into: directory)
                written += 1
                print("shot \(shot.id)")
            } catch {
                print("shot \(shot.id) FAILED: \(error)")
            }
        }
        print("shots: \(written) written to \(directory.path)")
        if overflowing > 0 { print("OVERFLOW: \(overflowing) shots have a region wider than the window") }
        // HEED_DOCS: the generated reference pages too.
        if let docs = environment["HEED_DOCS"] {
            let root = URL(fileURLWithPath: docs)
            try? DocsReference.keys().write(
                to: root.appendingPathComponent("keyboard/reference.md"),
                atomically: true,
                encoding: .utf8
            )
            try? DocsReference.config().write(
                to: root.appendingPathComponent("configuration/reference.md"),
                atomically: true,
                encoding: .utf8
            )
            print("references written to \(root.path)")
        }
    }

    /// Shots whose audit found a region wider than the window.
    static var overflowing = 0

    /// The regions that reach past the window's edges (half a point of rounding allowed): what a fit check reports.
    static func overflow(of rects: [ShotRegion: CGRect], in size: CGSize) -> [String] {
        rects.filter { $0.value.maxX > size.width + 0.5 || $0.value.minX < -0.5 }
            .sorted { $0.key.rawValue < $1.key.rawValue }
            .map {
                "\($0.key.rawValue) x \(Int($0.value.minX.rounded()))...\(Int($0.value.maxX.rounded())) in \(Int(size.width))"
            }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func render(_ shot: Shot, into directory: URL) async throws {
        ShotMode.item = shot.item
        let model = AppModel(domain: Fixtures.named(shot.fixture) ?? Fixtures.main, isFixture: true)
        ShotPeek.reset()
        shot.prepare?(model)
        if let goal = shot.goal { model.openGoalFixture(goal) }
        switch shot.worktrees {
        case .all?: model.showWorktrees(of: nil)
        case .firstRepo?: model.showWorktrees(of: model.sortedRepos.first?.repo)
        case nil: break
        }
        for stroke in (try? KeyNotation.parse(shot.keys)) ?? [] {
            _ = model.handle(stroke)
        }
        // Let whatever the keys started (tasks on the main actor) finish.
        await model.recallPending?.value
        try? await Task.sleep(for: .milliseconds(150))
        for keys in shot.then {
            for stroke in (try? KeyNotation.parse(keys)) ?? [] {
                _ = model.handle(stroke)
            }
            try? await Task.sleep(for: .milliseconds(150))
        }

        // Settings is all native controls, which ImageRenderer cannot draw: render it through AppKit instead, in a
        // window that is never shown.
        if case let .settings(section) = shot.subject {
            model.settingsShownPage = section
            model.settingsPage = section
            model.settingsShown = true
            // Only a shot that crops or highlights needs the regions' frames; the others are drawn bare, as they were.
            guard shot.crop != nil || !shot.highlight.isEmpty else {
                let bare = WindowChrome { MainWindow() }.environment(model).environment(
                    \.colorScheme,
                    ShotMode.colorScheme
                )
                try await write(hostedImage(bare, size: shot.size, settle: true), shot: shot, into: directory)
                return
            }
            let frames = ShotFrames()
            let view = ShotFrame(highlight: shot.highlight, frames: frames) { WindowChrome { MainWindow() } }
                .environment(model).environment(\.colorScheme, ShotMode.colorScheme)
            var image = try await hostedImage(view, size: shot.size, settle: true)
            if let crop = shot.crop { image = try cropped(image, to: crop, frames: frames, shot: shot) }
            try write(image, shot: shot, into: directory)
            return
        }
        if case .nudge = shot.subject, let nudge = model.nudge {
            let card = NudgeCard(nudge: nudge, cap: 2000).frame(width: 640).padding(24).background(Theme.bg)
                .environment(model).environment(\.colorScheme, ShotMode.colorScheme)
            try await write(fittedImage(card, width: 688), shot: shot, into: directory)
            return
        }
        let frames = ShotFrames()
        let plain = ShotFrame(highlight: shot.highlight, frames: frames) {
            subject(shot, model: model)
        }
        .frame(width: shot.size.width, height: shot.size.height)
        .environment(model)
        .environment(\.colorScheme, ShotMode.colorScheme)
        // Simulated glass (HEED_SHOTS_GLASS=1): the window over a generated stand-in desktop, see SimGlass.swift.
        let margin = glassRequested ? desktopMargin(shot) : 0
        capturedMargin = margin
        let canvas = CGSize(width: shot.size.width + margin * 2, height: shot.size.height + margin * 2)
        let view = Group {
            if glassRequested {
                ZStack {
                    StandInDesktop(dark: !ShotMode.light).frame(width: canvas.width, height: canvas.height)
                    if margin > 0 {
                        // The window's shadow, only outside it (the glass is translucent: a shadow under it would
                        // show).
                        RoundedRectangle(cornerRadius: 10).fill(Color.black)
                            .frame(width: shot.size.width, height: shot.size.height)
                            .shadow(color: .black.opacity(0.42), radius: 36, y: 22)
                            .compositingGroup()
                            .mask {
                                ZStack {
                                    Rectangle()
                                    RoundedRectangle(cornerRadius: 10)
                                        .frame(width: shot.size.width, height: shot.size.height)
                                        .blendMode(.destinationOut)
                                }
                                .compositingGroup()
                            }
                    }
                    plain
                }
                .environment(
                    \.simDesktop,
                    SimDesktop(dark: !ShotMode.light, size: canvas, origin: CGPoint(x: -margin, y: -margin))
                )
                .frame(width: canvas.width, height: canvas.height)
            } else {
                plain
            }
        }

        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(canvas)
        var drawn = rasterize(renderer)
        // ImageRenderer cannot draw a web view: a pass asks for the readers' pages it shows, ThreadSnapshots renders
        // them in a real web view offscreen, and the next pass draws those pictures (twice more at most, for pages
        // that only show once the pictures above them have their height).
        for _ in 0 ..< 3 {
            guard await ThreadSnapshots.shared.render() else { break }
            let again = ImageRenderer(content: view)
            again.proposedSize = ProposedViewSize(canvas)
            drawn = rasterize(again)
        }
        guard var image = drawn else { throw Failure(description: "nothing rendered") }
        if shot.audit {
            let out = overflow(of: frames.rects, in: shot.size)
            for line in out {
                print("OVERFLOW \(shot.id) \(line)")
            }
            overflowing += out.isEmpty ? 0 : 1
        }
        if let crop = shot.crop { image = try cropped(image, to: crop, frames: frames, shot: shot) }
        try write(image, shot: shot, into: directory)
    }

    /// `image` (drawn at 2x) cut to `region`'s frame, with the shot's padding.
    private static func cropped(_ image: CGImage, to region: ShotRegion, frames: ShotFrames, shot: Shot) throws
        -> CGImage
    {
        guard let rect = frames.rects[region] else { throw Failure(description: "region \(region) not on screen") }
        let padded = rect.insetBy(dx: -shot.cropPadding, dy: -shot.cropPadding)
            .intersection(CGRect(origin: .zero, size: shot.size))
        let origin = capturedMargin
        let pixels = CGRect(
            x: (padded.minX + origin) * 2, y: (padded.minY + origin) * 2, width: padded.width * 2,
            height: padded.height * 2
        )
        guard let cut = image.cropping(to: pixels.integral) else { throw Failure(description: "crop failed") }
        return cut
    }

    /// Draws at 2x into a bitmap of our own, with glyphs on whole pixels: CoreText's subpixel glyph cache otherwise
    /// makes a shot's text differ by a bit or two depending on what the process drew before it.
    private static func rasterize(_ renderer: ImageRenderer<some View>) -> CGImage? {
        var image: CGImage?
        renderer.render(rasterizationScale: 2) { rendered, draw in
            guard let context = CGContext(
                data: nil, width: Int(rendered.width * 2), height: Int(rendered.height * 2), bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.scaleBy(x: 2, y: 2)
            context.setShouldSubpixelPositionFonts(false)
            context.setShouldSubpixelQuantizeFonts(false)
            draw(context)
            image = context.makeImage()
        }
        return image
    }

    /// Desktop shown around the window in a glass shot: the hero only (`HEED_SHOTS_DESKTOP` overrides, in points).
    private static func desktopMargin(_ shot: Shot) -> CGFloat {
        if let text = ProcessInfo.processInfo.environment["HEED_SHOTS_DESKTOP"], let value = Double(text) {
            return CGFloat(value)
        }
        return shot.id == "landing/main" ? 72 : 0
    }

    /// The margin a glass capture has around the window (points), which a crop adds to its offsets.
    private static var capturedMargin: CGFloat = 0

    private static func hostedImage(_ view: some View, size: CGSize, settle: Bool) async throws -> CGImage {
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = ShotMode.appearance
        window.contentView = hosting
        // Laid out around a turn of the run loop: the regions' frames arrive after the first layout.
        hosting.layoutSubtreeIfNeeded()
        // Only a cropped shot needs them; waiting also makes the scrollers show, which the full shots never had.
        if settle {
            try? await Task.sleep(for: .milliseconds(50))
            hosting.layoutSubtreeIfNeeded()
        }
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            throw Failure(description: "no bitmap")
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        guard let image = rep.cgImage else { throw Failure(description: "no image") }
        return image
    }

    /// The same at the height the view wants for `width`.
    private static func fittedImage(_ view: some View, width: CGFloat) async throws -> CGImage {
        // Laid out twice around a turn of the run loop: a capped scroll learns its content's height from
        // the first.
        let hosting = NSHostingView(rootView: view.frame(width: width))
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: 4000)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = ShotMode.appearance
        window.contentView = hosting
        for _ in 0 ..< 3 {
            hosting.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(50))
        }
        hosting.setFrameSize(NSSize(width: width, height: ceil(hosting.fittingSize.height)))
        window.setContentSize(hosting.frame.size)
        hosting.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(50))
        hosting.layoutSubtreeIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            throw Failure(description: "no bitmap")
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        guard let image = rep.cgImage else { throw Failure(description: "no image") }
        return image
    }

    private static func write(_ image: CGImage, shot: Shot, into directory: URL) throws {
        let url = directory.appendingPathComponent(shot.id + ".png")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let rep = NSBitmapImageRep(cgImage: image)
        guard let png = rep.representation(using: .png, properties: [:]) else { throw Failure(description: "no png") }
        try png.write(to: url)
    }

    @ViewBuilder
    private static func subject(_ shot: Shot, model: AppModel) -> some View {
        switch shot.subject {
        case .window where shot.chrome: WindowChrome { MainWindow() }
        case .window: MainWindow()
        case .panel: PanelBackdrop { StartWorkView(standalone: true) }
        case .menuBar: MenuBarMock()
        case .menu: MenuMock()
        case .dock: DockMock()
        case let .sessionMenu(id): ContextMenuMock(entries: model.sessionMenu(id))
        case let .pullMenu(ref): ContextMenuMock(entries: model.pullMenu(ref, place: .prs))
        case let .browseMenu(index): ContextMenuMock(entries: model.browseMenu(index))
        case .updatePrompt: UpdatePromptMock()
        case let .appMenu(title):
            ContextMenuMock(
                entries: MenuBar.menus(model.menuBarFacts()).first { $0.title == title }?.entries ?? [], menuBar: true
            )
        case let .banner(title, body, actions): NotificationBannerMock(title: title, body_: body, actions: actions)
        case .settings, .nudge: EmptyView()
        }
    }
}

/// The window's own chrome, which AppKit draws and an offscreen render does not: rounded corners, the traffic lights.
private struct WindowChrome<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .overlay(alignment: .topLeading) {
                // Where `TitleBarButtons` puts the real ones: on the top bar's centre line, 20 points in.
                HStack(spacing: TitleBarGeometry.buttonPitch - TitleBarGeometry.buttonDiameter) {
                    Circle().fill(Color(hex: 0xFF5F57))
                    Circle().fill(Color(hex: 0xFEBC2E))
                    Circle().fill(Color(hex: 0x28C840))
                }
                .frame(
                    width: TitleBarGeometry.buttonPitch * 2 + TitleBarGeometry.buttonDiameter,
                    height: TitleBarGeometry.buttonDiameter
                )
                .padding(.leading, TitleBarGeometry.buttonLeading)
                .padding(.top, (TitleBarGeometry.barHeight - TitleBarGeometry.buttonDiameter) / 2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.1)))
    }
}

/// A plain desktop behind the floating panel, so it reads as "over another app".
private struct PanelBackdrop<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            // Flat, so the PNG stays small.
            Color(hex: 0x232A33)
            RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x23272E)).frame(width: 900, height: 560)
                .offset(x: -120, y: 120).opacity(0.7)
            content.padding(.top, 60)
        }
    }
}

extension AppModel {
    /// Now's list with no Autopilot query narrowing it (Running now and Stalled are what the rail opens).
    func showEveryWatchedPR() {
        openAutopilotQuery(nil)
    }
}

extension AppModel {
    /// Backpressure's session with two long-titled PRs: one ready to merge (the `merge now` row), one with many
    /// checks and a request for changes.
    func loadLongPullCards() {
        guard var session = sessions.first(where: { $0.id == "s3" }),
              let ready = github.pulls.first(where: { $0.ref.number == 31 })
        else { return }
        let other = PullRef(repo: ready.ref.repo, number: 663)
        session.trackedPRs = [ready.ref, other]
        commit(.sessionUpserted(session))
        var state = github
        state.pulls = state.pulls.map {
            var pull = $0
            if pull.ref == ready.ref {
                pull.title = "Test that the embedded user agent rules load and every rule file is found"
            }
            return pull
        }
        var second = ready
        second.ref = other
        second.title = "Embedded user agent rules: Test that the embedded user agent rules load from the assembly"
        second.headBranch = "embedded-user-agent-rules"
        second.checks = CheckSummary(passed: 1, pending: 8, skipped: 2)
        second.review = nil
        state.pulls.append(second)
        commit(.githubSynced(state))
        select(sessionID: "s3")
    }
}
