/// The three hints at the foot of the Start work dialog, beside its INSERT or NORMAL pill. Keys are shown here always:
/// a dialog is about its keys.
public enum StartWorkFoot {
    public static func hints(editing: Bool) -> [StatusHint] {
        editing
            ? [StatusHint("⇥", "next field"), StatusHint("⌘↩", "start"), StatusHint("⎋", "stop typing")]
            : [StatusHint("j k", "field · h l choose"), StatusHint("⌘↩", "start"), StatusHint("⎋", "cancel")]
    }

    /// The mode pill's text.
    public static func pill(editing: Bool) -> String { editing ? "INSERT" : "NORMAL" }
}
