/// Handing a session's work to a different agent in a new session (`Handover`): its commands. `Commands.all` takes them
/// in; `gE` (the Sessions scope) opens the picker. The picker's own keys (j k, ↩, p, y, ⇥ to the note, ⎋) belong to
/// the dialog, as the import pickers' do.
public enum HandoverKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "session.handover",
            "hand the session's work to a different agent: a new session in the same worktree, started on a brief of "
                + "what is done; the old one stays, marked handed over (no argument: pick the agent and write a note)",
            .move, arguments: "[agent] [note…]"
        ),
        .init(
            "session.handover.preview",
            "read the handover brief as it would be sent, before sending it (read-only, copyable)", .move,
            arguments: "[agent]"
        ),
        .init(
            "session.handover.copy",
            "copy the handover brief to the clipboard, to paste into any other tool", .move, arguments: "[agent]"
        ),
    ]
}
