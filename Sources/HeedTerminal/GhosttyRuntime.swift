import AppKit
import GhosttyKit
import HeedCore

/// The one libghostty app instance. Owns the Ghostty config and the runtime callbacks; surfaces are created from it.
///
/// libghostty calls `wakeup` from its own threads when it has work; we answer with a tick on the main thread. Every
/// other callback arrives on the main thread during a tick. Rendering happens on Ghostty's renderer thread, so none
/// of this blocks the UI.
@MainActor
public final class GhosttyRuntime {
    public static let shared = GhosttyRuntime()

    let app: ghostty_app_t?
    /// The views libghostty's callbacks may name, by the token held in each surface's `userdata`. A callback hops to
    /// the main actor before it looks the view up, and the view may have closed in between: the lookup then finds
    /// nothing, where a raw pointer would have been dangling.
    let views = LiveObjects<GhosttySurfaceView>()

    /// The size in points terminals made from now on start at; 0 leaves the config's (`font-size = 12`).
    public static var fontSize = 0.0
    /// Whether panes are drawn in the dark scheme; set (`setAppearance`) before the first surface opens.
    private static var isDark = true
    /// Whether panes sit on Zen's flat field (`zen.quiet`): the pane background is the window's pure black or white.
    private static var zenField = false
    private static var started = false
    private var tickScheduled = false

    /// What the terminals draw with now, read back from the config Ghostty finalised (the user's theme included), and
    /// told to `onColorsChanged` each time it changes. Nil before the first pane.
    public private(set) static var colors: TerminalColors?
    public static var onColorsChanged: (() -> Void)?

    /// The width of one cell in points, as the newest surface measured it (`cell_width_px` over the backing scale):
    /// the font's real advance rounded to whole pixels, which is what a 120 column terminal is made of. Nil before the
    /// first surface has a size. Zen sizes its terminal column from it.
    public private(set) static var cellWidth: Double?
    public static var onCellWidthChanged: ((Double) -> Void)?

    static func report(cellWidth width: Double) {
        guard width > 0, width != cellWidth else { return }
        cellWidth = width
        onCellWidthChanged?(width)
    }

    /// Called when a surface's process ends and Ghostty asks to close it (`processAlive` false), or the user closed it.
    public var onSurfaceClosed: ((GhosttySurfaceView, _ processAlive: Bool) -> Void)?

    private init() {
        if ghostty_init(UInt(CommandLine.argc), CommandLine.unsafeArgv) != GHOSTTY_SUCCESS {
            NSLog("heed: ghostty_init failed")
        }
        Self.started = true
        var runtime = Self.runtimeConfig()
        if let config = Self.buildConfig() {
            app = withUnsafeMutablePointer(to: &runtime) { ghostty_app_new($0, config) }
            // ghostty_app_new clones the config (src/apprt/embedded.zig `App.init`), so ours is ours to free.
            ghostty_config_free(config)
        } else {
            app = nil
        }
        if app == nil { NSLog("heed: ghostty_app_new failed") }
    }

    /// The user's own Ghostty config applies, then Heed's pane look on top so panes match the window.
    private static func buildConfig() -> ghostty_config_t? {
        guard let config = ghostty_config_new() else { return nil }
        ghostty_config_load_default_files(config)
        if let overrides = writeOverrides() { ghostty_config_load_file(config, overrides) }
        ghostty_config_finalize(config)
        publishColors(of: config)
        return config
    }

    /// The surface, text, 16 colours and selection of a finalised config, as the terminal will draw them.
    private static func publishColors(of config: ghostty_config_t) {
        func color(_ key: String) -> String? {
            var value = ghostty_config_color_s()
            guard ghostty_config_get(config, &value, key, UInt(key.utf8.count)) else { return nil }
            return String(format: "%02x%02x%02x", value.r, value.g, value.b)
        }
        guard let background = color("background"), let foreground = color("foreground") else { return }
        var palette = ghostty_config_palette_s()
        guard ghostty_config_get(config, &palette, "palette", 7) else { return }
        let ansi = withUnsafeBytes(of: &palette.colors) { raw -> [String] in
            let colors = raw.bindMemory(to: ghostty_config_color_s.self)
            return (0 ..< 16).map { String(format: "%02x%02x%02x", colors[$0].r, colors[$0].g, colors[$0].b) }
        }
        let selection = color("selection-background")
            ?? TerminalPalette.blend(foreground, over: background, opacity: 0.18)
        let read = TerminalColors(background: background, foreground: foreground, ansi: ansi, selection: selection)
        guard read != colors else { return }
        colors = read
        onColorsChanged?()
    }

    /// Pane settings that keep a terminal in step with the design: the pane background, padding and the mono face.
    /// The colours come from `TerminalPalette` (HeedCore): dark keeps Ghostty's own 16, light brings a set that reads
    /// on white.
    static func overrides(dark: Bool) -> String {
        let colors = (zenField ? TerminalPalette.zen(dark: dark) : TerminalPalette.scheme(dark: dark)).ghosttyColors
        return colors + """

        font-family = JetBrains Mono
        font-size = 12
        window-padding-x = 14
        window-padding-y = 10
        window-padding-balance = false
        cursor-style = block
        confirm-close-surface = false
        wait-after-command = false

        \(TerminalLimits.ghosttyConfig)
        """
    }

    private static func writeOverrides() -> String? {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Heed")
        let file = support.appendingPathComponent("ghostty-panes.conf")
        do {
            try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
            try overrides(dark: isDark).write(to: file, atomically: true, encoding: .utf8)
            return file.path
        } catch {
            NSLog("heed: could not write \(file.path): \(error)")
            return nil
        }
    }

    /// Switches every pane between the dark and the light look. Before the first pane opens it only records the
    /// choice, which the config then starts from.
    public static func setAppearance(dark: Bool) {
        guard dark != isDark else { return }
        isDark = dark
        guard started else { return }
        shared.reload(dark: dark)
    }

    /// Zen on or off: every pane's background becomes the flat field, or heed's own pane colour again.
    public static func setZenField(_ on: Bool) {
        guard on != zenField else { return }
        zenField = on
        guard started else { return }
        shared.reload(dark: isDark)
    }

    private func reload(dark: Bool) {
        guard let app else { return }
        guard let fresh = Self.buildConfig() else { return }
        // Each surface derives its own copy from `fresh` while this call runs and the app clones it for itself
        // (`App.updateConfig`, `Surface.updateConfig`), so nothing keeps the pointer after it returns: free it, or
        // every appearance switch leaks a config.
        ghostty_app_update_config(app, fresh)
        ghostty_config_free(fresh)
        ghostty_app_set_color_scheme(app, dark ? GHOSTTY_COLOR_SCHEME_DARK : GHOSTTY_COLOR_SCHEME_LIGHT)
    }

    /// The C callbacks. Built outside the main actor on purpose: closures written in a main-actor context are
    /// main-actor isolated, and Swift checks that at entry, but libghostty calls `wakeup` from its renderer thread.
    private nonisolated static func runtimeConfig() -> ghostty_runtime_config_s {
        ghostty_runtime_config_s(
            userdata: nil,
            supports_selection_clipboard: false,
            wakeup_cb: { _ in GhosttyRuntime.wakeup() },
            action_cb: { _, _, _ in false },
            read_clipboard_cb: { userdata, location, state, mimes, count, _ in
                GhosttyRuntime.readClipboard(userdata, location: location, state: state, mimes: mimes, count: count)
            },
            confirm_read_clipboard_cb: { userdata, _, state, _ in
                // Clipboard reads that need confirmation (OSC 52 from a program) are denied rather than prompted.
                let userdata = RawPointer(userdata), state = RequestState(state)
                MainActor.assumeIsolated {
                    guard let surface = GhosttyRuntime.surface(userdata.value)?.surface else { return }
                    ghostty_surface_deny_clipboard_request(surface, state.value)
                }
            },
            write_clipboard_cb: { _, location, content, count, _ in
                GhosttyRuntime.writeClipboard(location: location, content: content, count: count)
            },
            close_surface_cb: { userdata, processAlive in
                GhosttyRuntime.closeSurface(userdata, processAlive: processAlive)
            }
        )
    }

    func tick() {
        tickScheduled = false
        if let app { ghostty_app_tick(app) }
    }

    public func setFocus(_ focused: Bool) {
        if let app { ghostty_app_set_focus(app, focused) }
    }

    // MARK: Callbacks (C function pointers: no captures, may arrive off the main thread)

    private nonisolated static func wakeup() {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                let runtime = GhosttyRuntime.shared
                guard !runtime.tickScheduled else { return }
                runtime.tickScheduled = true
                runtime.tick()
            }
        }
    }

    /// The view a callback's `userdata` token names, or nil once it has closed. Main actor only.
    @MainActor static func surface(_ userdata: UnsafeMutableRawPointer?) -> GhosttySurfaceView? {
        guard let userdata else { return nil }
        return shared.views.object(for: UInt(bitPattern: userdata))
    }

    /// Serves plain-text reads (paste) from the general pasteboard; other MIME types are reported unavailable.
    private nonisolated static func readClipboard(
        _ userdata: UnsafeMutableRawPointer?, location: ghostty_clipboard_e, state: UnsafeMutableRawPointer,
        mimes: UnsafePointer<UnsafePointer<CChar>>, count: Int
    ) -> ghostty_clipboard_read_result_e {
        let requested = (0 ..< count).map { String(cString: mimes[$0]) }
        let userdata = RawPointer(userdata), state = RequestState(state)
        return MainActor.assumeIsolated {
            guard location == GHOSTTY_CLIPBOARD_STANDARD, let surface = surface(userdata.value)?.surface else {
                return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
            }
            guard let mime = requested.first(where: { $0.hasPrefix("text/plain") }),
                  let text = NSPasteboard.general.string(forType: .string)
            else { return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE }
            let bytes = Array(text.utf8)
            mime.withCString { mimePointer in
                bytes.withUnsafeBufferPointer { buffer in
                    buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: max(bytes.count, 1)) { data in
                        var content = ghostty_clipboard_content_s(mime: mimePointer, data: data, len: bytes.count)
                        withUnsafePointer(to: &content) { contentPointer in
                            var complete = ghostty_clipboard_complete_s(
                                contents: contentPointer, contents_len: 1, available: nil, available_len: 0,
                                confirmed: false, remember: false
                            )
                            ghostty_surface_complete_clipboard_request(surface, &complete, state.value)
                        }
                    }
                }
            }
            return GHOSTTY_CLIPBOARD_READ_STARTED
        }
    }

    /// Copies the plain-text representation of a write (copy, OSC 52) to the general pasteboard.
    private nonisolated static func writeClipboard(
        location: ghostty_clipboard_e, content: UnsafePointer<ghostty_clipboard_content_s>?, count: Int
    ) {
        guard location == GHOSTTY_CLIPBOARD_STANDARD, let content else { return }
        for index in 0 ..< count {
            let item = content[index]
            guard String(cString: item.mime).hasPrefix("text/plain") else { continue }
            let data = item.data
            let text = String(decoding: UnsafeRawBufferPointer(start: data, count: item.len), as: UTF8.self)
            DispatchQueue.main.async {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            return
        }
    }

    private nonisolated static func closeSurface(_ userdata: UnsafeMutableRawPointer?, processAlive: Bool) {
        let userdata = RawPointer(userdata)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let view = surface(userdata.value) else { return }
                GhosttyRuntime.shared.onSurfaceClosed?(view, processAlive)
            }
        }
    }
}

/// A C pointer handed to the main actor. libghostty's callback pointers are only dereferenced there.
struct RawPointer: @unchecked Sendable {
    let value: UnsafeMutableRawPointer?
    init(_ value: UnsafeMutableRawPointer?) { self.value = value }
}

/// The request token libghostty hands a clipboard callback (non-null in the header), carried to the main actor.
struct RequestState: @unchecked Sendable {
    let value: UnsafeMutableRawPointer
    init(_ value: UnsafeMutableRawPointer) { self.value = value }
}
