import Foundation

public extension Fixtures {
    /// Terminal themes for shots (`HEED_SHOTS_TERMINAL=<name>`): what a Ghostty theme does to the surface, the text and
    /// the 16, so a pane beside the terminal can be seen following it.
    static func terminalTheme(named name: String) -> TerminalColors? {
        switch name {
        case "dracula":
            TerminalColors(
                background: "282a36", foreground: "f8f8f2",
                ansi: [
                    "21222c",
                    "ff5555",
                    "50fa7b",
                    "f1fa8c",
                    "bd93f9",
                    "ff79c6",
                    "8be9fd",
                    "f8f8f2",
                    "6272a4",
                    "ff6e6e",
                    "69ff94",
                    "ffffa5",
                    "d6acff",
                    "ff92df",
                    "a4ffff",
                    "ffffff",
                ],
                selection: "44475a"
            )
        case "solarized-light":
            TerminalColors(
                background: "fdf6e3", foreground: "657b83",
                ansi: [
                    "073642",
                    "dc322f",
                    "859900",
                    "b58900",
                    "268bd2",
                    "d33682",
                    "2aa198",
                    "eee8d5",
                    "002b36",
                    "cb4b16",
                    "586e75",
                    "657b83",
                    "839496",
                    "6c71c4",
                    "93a1a1",
                    "fdf6e3",
                ],
                selection: "eee8d5"
            )
        default: nil
        }
    }
}
