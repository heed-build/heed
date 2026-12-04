import HeedCore
import SwiftUI

/// The in-app reader for a PR (design/screens/Reader.png).
struct ReaderView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let ref = model.reader {
            let detail = model.pullDetails[ref.description]
            GeometryReader { geometry in
                HStack(spacing: 0) {
                    ListScroll {
                        VStack(alignment: .leading, spacing: 14) {
                            header(ref, detail)
                            Theme.line.frame(height: 1).padding(.vertical, 4)
                            if let conversation = model.conversation(ref.repo, ref.number) {
                                ThreadConversationView(
                                    conversation: conversation, seenAt: nil
                                ) {
                                    if let detail { review(ref, detail) }
                                }
                            } else if let detail {
                                card {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("\(detail.author ?? "someone") opened this").font(Theme.ui(12))
                                            .foregroundStyle(Theme.fg3)
                                        Text(detail.body.isEmpty ? "(no description)" : detail.body.display)
                                            .font(Theme.ui(13))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                review(ref, detail)
                            }
                            if detail == nil {
                                Text("Fetching \(ref)…").foregroundStyle(Theme.fg3)
                            }
                        }
                        .padding(24)
                    }
                    if geometry.size.width >= 1000 { side(ref, detail) }
                }
                .background(Theme.bg)
            }
        }
    }

    private func header(_ ref: PullRef, _ detail: PullDetail?) -> some View {
        let conversation = model.conversation(ref.repo, ref.number)
        return ThreadHeader(
            repo: ref.repo, kind: .pr, number: ref.number,
            title: conversation?.title ?? detail?.title.display ?? model.github.pull(ref)?.title ?? "",
            author: conversation?.author?.login ?? detail?.author, openedAt: conversation?.createdAt,
            chips: chips(ref, detail, conversation),
            actions: [
                .init(command: "feedback.session", label: "New session", scope: "pr"),
                .init(command: "pr.session", label: "Its session", scope: "pr"),
                .init(command: "open.browser", label: "GitHub", scope: "pr"),
                .init(command: "jump.back", label: "Back", scope: "pr"),
            ]
        )
    }

    /// The PR's state, checks, size, mergeability and review, as the header's chips.
    private func chips(
        _ ref: PullRef, _ detail: PullDetail?, _ conversation: ThreadConversation?
    ) -> [ThreadHeader.Chip] {
        let pull = model.github.pull(ref)
        var chips: [ThreadHeader.Chip] = []
        let state = conversation?.stateText ?? pull.map { $0.isDraft ? "draft" : $0.state.rawValue.lowercased(
        ) } ?? "open"
        chips.append(.init(
            text: state,
            tint: state == "open" ? Theme.done : state == "merged" ? Theme.ask
                : state == "closed" ? Theme.err : Theme.fg2
        ))
        if let checks = detail?.checks ?? pull?.checks, checks.total > 0 {
            chips.append(.init(
                text: "checks \(checks.passed)/\(checks.total)",
                tint: checks.failed > 0 ? Theme.err : checks.pending > 0 ? Theme.block : Theme.done
            ))
        }
        if let detail {
            chips.append(.init(text: "\(detail.headBranch) → \(detail.baseBranch)"))
            chips.append(.init(text: "+\(detail.additions) −\(detail.deletions) · \(detail.commitCount) commits"))
            if detail.mergeable == "CONFLICTING" { chips.append(.init(text: "conflicts", tint: Theme.err)) }
            switch detail.reviewDecision {
            case "CHANGES_REQUESTED": chips.append(.init(text: "changes requested", tint: Theme.err))
            case "APPROVED": chips.append(.init(text: "approved", tint: Theme.done))
            case "REVIEW_REQUIRED": chips.append(.init(text: "review required", tint: Theme.block))
            default: break
            }
        }
        return chips + (conversation?.labels ?? []).map { ThreadHeader.Chip(text: $0) }
    }

    /// What only a PR has, between its description and its conversation: the unresolved review threads with their
    /// code, and the failing checks. Sending a thread to the agent happens in the diff, where the line is.
    @ViewBuilder private func review(_: PullRef, _ detail: PullDetail) -> some View {
        ForEach(detail.threads.filter { !$0.isResolved }) { thread in
            threadCard(thread)
        }
        ForEach(detail.failingChecks, id: \.name) { check in
            card {
                HStack(spacing: 8) {
                    Text("\(check.name) failed").foregroundStyle(Theme.err)
                    Text(check.summary.display).font(Theme.mono(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                }
                .font(Theme.ui(12.5))
            }
        }
    }

    private func threadCard(_ thread: ReviewThread) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("@\(thread.author)").fontWeight(.medium)
                Text("commented on").foregroundStyle(Theme.fg3)
                Text(thread.location).font(Theme.mono(12))
                Spacer()
            }
            .font(Theme.ui(12.5))
            .padding(12)
            if !thread.diff.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(thread.diff.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(Theme.mono(11.5))
                            .foregroundStyle(line.hasPrefix("-") ? Theme.err : line.hasPrefix("+") ? Theme.done : Theme
                                .fg2)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 2)
                            .background(line.hasPrefix("-") ? Theme.err.opacity(0.12)
                                : line.hasPrefix("+") ? Theme.done.opacity(0.12) : .clear)
                    }
                }
                .padding(.vertical, 6)
                .background(Theme.pane)
            }
            Text(thread.body.display).font(Theme.ui(13)).padding(12).fixedSize(horizontal: false, vertical: true)
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }

    private func side(_ ref: PullRef, _ detail: PullDetail?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Linked")
            if let session = model.sessions.first(where: { $0.trackedPRs.contains(ref) }) {
                HStack(spacing: 8) {
                    StateGlyph(state: session.state.state)
                    Text(session.branch).font(Theme.mono(12))
                }
            }
            ForEach(detail?.closes ?? [], id: \.self) { issue in
                HStack(spacing: 6) {
                    RepoChip(repo: issue.repo)
                    Text(verbatim: "closes #\(issue.number)").font(Theme.mono(12))
                }
            }
            SectionHeader(title: "Reviewers")
            ForEach(detail?.latestReviews ?? [], id: \.author) { review in
                Text("@\(review.author) · \(review.state.lowercased().replacingOccurrences(of: "_", with: " "))")
                    .font(Theme.ui(12.5))
                    .foregroundStyle(Theme.fg2)
            }
            SectionHeader(title: "Checks")
            if let checks = detail?.checks ?? model.github.pull(ref)?.checks {
                Text("\(checks.passed) passed · \(checks.failed) failed · \(checks.pending) pending")
                    .font(Theme.ui(12.5))
                    .foregroundStyle(checks.failed > 0 ? Theme.err : Theme.fg2)
            }
            let mentions = model.suggestedLinks(for: ref)
            if !mentions.isEmpty {
                // PRs that link here but are not this session's own: someone else's, or older than the session.
                SectionHeader(title: "Also mentions it")
                ForEach(mentions, id: \.ref) { mention in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(mention.ref.repo.name)#\(mention.ref.number) \(mention.title)")
                            .font(Theme.ui(12)).lineLimit(1)
                        Text(verbatim: "@\(mention.author ?? "ghost") · :pr.track \(mention.ref.url)")
                            .font(Theme.mono(10.5)).foregroundStyle(Theme.fg3).lineLimit(1).textSelection(.enabled)
                    }
                }
            }
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                keyRow("feedback.session", "start a new session from this PR")
                keyRow("open.browser", "open on GitHub")
                keyRow("pr.session", "jump to its session")
            }
        }
        .padding(20)
        .frame(width: 320)
        .background(Theme.bg2)
        .overlay(alignment: .leading) { Theme.line.frame(width: 1) }
    }

    private func keyRow(_ command: String, _ text: String) -> some View {
        KeyHint(command, scope: "pr", spacing: 10, label: text, color: Theme.fg2)
    }
}
