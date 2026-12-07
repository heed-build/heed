import Foundation

public extension PeerSession {
    /// A session as the control socket describes it, without the folder it runs in.
    init(_ session: ControlSession) {
        self.init(
            id: session.id, title: session.title, agent: session.agent, state: session.state, reason: session.reason,
            needsYou: session.needsYou, group: session.group, repo: session.repo, branch: session.branch,
            host: session.host, activity: session.activity, lastActivity: session.lastActivity
        )
    }
}

public extension PeerAsk {
    /// An ask as a peer sees it: the lowest level that may answer it comes from the agent's own word for the call.
    init(_ ask: PermissionAsk) {
        self.init(
            id: ask.id, session: ask.session, tool: ask.tool, title: ask.title, subject: PermissionAsk.cap(ask.subject),
            needs: ask.peerNeed.level, answerable: ask.peerAnswerable, askedAt: ask.askedAt
        )
    }
}
