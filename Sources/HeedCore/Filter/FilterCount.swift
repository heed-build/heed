import Foundation

/// The count in a list's filter field. The sessions rail shows none until you type: the header already says how many
/// there are, and a number beside an empty field is noise. While text or a `field:value` is typed it reads "2 of 9".
public enum FilterCount {
    /// What the field shows for the sessions rail: nil when nothing is typed.
    public static func sessions(text: String, matches: Int, total: Int) -> String? {
        text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : "\(matches) of \(total)"
    }
}
