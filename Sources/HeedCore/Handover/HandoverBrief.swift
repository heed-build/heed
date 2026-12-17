import Foundation

/// A pull request the work has, as the brief names it.
public struct HandoverPull: Equatable, Sendable {
    public var ref: PullRef
    public var title: String?
    /// `open`, `merged`, `closed`, when known.
    public var state: String?

    public init(_ ref: PullRef, title: String? = nil, state: String? = nil) {
        self.ref = ref
        self.title = title
        self.state = state
    }
}

/// Everything heed knows locally about a session, for `HandoverBrief`. Plain values, read by the app off the main actor
/// (git, the transcript) and handed over whole, so the brief itself does no IO.
public struct HandoverInput: Sendable {
    /// The agent that stops, and the one that takes over.
    public var from: String
    public var to: String
    public var title: String
    /// What the session was started on: your own words, unless the work came from outside (`taskIsExternal`).
    public var task: String
    public var taskIsExternal = false
    /// What you typed in the picker.
    public var note = ""
    public var branch = ""
    public var directory: String?
    /// A chat has no branch or git.
    public var isChat = false
    /// What the agent said last, when heed has it (its turn end).
    public var lastMessage: String?
    public var transcript: TranscriptDigest?
    /// Why there is no transcript, for the brief to say so (`TranscriptLocator.note`).
    public var transcriptNote: String?
    public var git: GitFacts?
    public var pulls: [HandoverPull] = []
    public var goal: String?
    public var plan: [String] = []
    /// The limit the agent stopped on, when heed saw one.
    public var stall: LimitSignal?
    /// What heed recorded on the session's timeline, newest last (`started`, `PR opened`, …).
    public var timeline: [String] = []
    /// The repo's `start_instructions`, as Start work and a handoff give them.
    public var instructions = ""

    public init(from: String, to: String, title: String, task: String) {
        self.from = from
        self.to = to
        self.title = title
        self.task = task
    }
}

/// The brief a new agent is started on when a session's work is handed over: compact markdown, built only from what
/// heed knows on this Mac, within a size cap. Everything an agent or a repo wrote (messages, tool arguments, commit
/// subjects, file names, PR titles, the limit's own words) is other people's text, so it is fenced (`Prompt`); the
/// instruction, your task and your note are plain.
public enum HandoverBrief {
    /// The most characters the brief sends, fences included. The variable sections shrink to fit; the instruction and
    /// the task do not.
    public static let cap = 7500

    /// The brief, shrunk until it fits `cap`.
    public static func build(_ input: HandoverInput, cap: Int = HandoverBrief.cap) -> Prompt {
        var scale = 1.0
        var prompt = render(input, scale: scale)
        while prompt.text.count > cap, scale > 0.08 {
            scale *= 0.75
            prompt = render(input, scale: scale)
        }
        // What is left over is the fixed part and the task: cut the end (fences add to what is counted) until it fits.
        var keep = cap - 300
        while prompt.text.count > cap, keep > 200 {
            prompt = render(input, scale: scale).prefixed(
                keep, mark: "\n\n(cut here: the brief is capped; read the old session's transcript)"
            )
            keep -= 150
        }
        return prompt
    }

    // MARK: Rendering

    private static func render(_ input: HandoverInput, scale: Double) -> Prompt {
        func limit(_ base: Int) -> Int { max(Int(Double(base) * scale), 60) }
        var out: Prompt = ""
        out += head(input)
        out += taskSection(input)
        out += noteSection(input)
        out += stallSection(input, limit: limit)
        out += doneSection(input, scale: scale, limit: limit)
        out += gitSection(input, scale: scale, limit: limit)
        out += pullsSection(input, limit: limit)
        out += goalSection(input, limit: limit)
        out += instructionsSection(input)
        out += pointers(input)
        return out
    }

    private static func head(_ input: HandoverInput) -> Prompt {
        var lines: Prompt = "# Handover from \(name: input.from) to \(name: input.to)\n\n"
        lines += "You are taking over work from \(name: input.from), which could not carry on. "
        lines += "Heed wrote this brief from what it knows on this Mac. Verify the git state before continuing, "
        lines += "do not redo finished work, and ask if the brief and the repo disagree.\n\n"
        if !input.isChat, !input.branch.isEmpty {
            lines += "You are in the same worktree \(name: input.from) used, on branch `\(name: input.branch)`: "
            lines += "its uncommitted changes are still there.\n"
        } else if let directory = input.directory {
            lines += "You are in the folder \(name: input.from) used (\(name: directory)): its files are as it left them.\n"
        }
        return lines
    }

    private static func taskSection(_ input: HandoverInput) -> Prompt {
        let task = input.task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty else { return "" }
        var out: Prompt = "\n## The task\n\n"
        let kept = cut(task, 1600, mark: "… (cut: the full prompt is in the old session)")
        out += input.taskIsExternal ? Prompt(transcript(kept)) : Prompt.owner(kept)
        return out + "\n"
    }

    private static func noteSection(_ input: HandoverInput) -> Prompt {
        let note = input.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else { return "" }
        return "\n## A note from the owner\n\n" + Prompt.owner(cut(note, 900, mark: "…")) + "\n"
    }

    private static func stallSection(_ input: HandoverInput, limit: (Int) -> Int) -> Prompt {
        guard let stall = input.stall else { return "" }
        var out: Prompt = "\n## Why \(name: input.from) stopped\n\n"
        switch stall.kind {
        case .usage: out += "It ran out of its usage limit"
        case .quota: out += "It ran out of credit or quota"
        case .rate: out += "It was rate limited"
        }
        if let resets = stall.resetsAt { out += " (it resets around \(name: AgentUsage.clock(resets)))" }
        out += ". It said:\n\n"
        out += Prompt(transcript(cut(stall.line, limit(300), mark: "…"))) + "\n"
        return out
    }

    private static func doneSection(_ input: HandoverInput, scale: Double, limit: (Int) -> Int) -> Prompt {
        var out: Prompt = "\n## What \(name: input.from) did\n\n"
        guard let digest = input.transcript, !digest.isEmpty else {
            out += "Heed has no readable history of \(name: input.from)'s session"
            if let why = input.transcriptNote { out += " (" + Prompt.owner(why) + ")" }
            out += ". "
            if let last = input.lastMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !last.isEmpty {
                out += "Its last message was:\n\n" + Prompt(transcript(cut(last, limit(1500), mark: "…"))) + "\n"
            } else {
                out += "Read git (below) for what is done.\n"
            }
            return out
        }
        if digest.tailOnly { out += "(Only the end of the transcript was read.)\n\n" }
        if let last = digest.lastAssistant ?? input.lastMessage {
            out += "Its last message:\n\n" + Prompt(transcript(cut(last, limit(1500), mark: "…"))) + "\n\n"
        }
        let earlier = digest.turns.dropLast(digest.turns.last?.role == .assistant ? 1 : 0)
        if !earlier.isEmpty {
            out += "The turns before it:\n\n"
            let shown = earlier.suffix(max(Int(5 * scale), 1))
            let lines = shown.map { turn -> String in
                (turn.role == .user ? "you: " : "\(input.from): ") + cut(oneLine(turn.text), limit(280), mark: "…")
            }
            out += Prompt(transcript(lines.joined(separator: "\n"))) + "\n\n"
        }
        if !digest.recentTools.isEmpty {
            let total = digest.toolTotals.reduce(0) { $0 + $1.count }
            out += "Its last tool calls (of \(total) read):\n\n"
            let calls = digest.recentTools.suffix(max(Int(10 * scale), 3)).map { cut($0, 140, mark: "…") }
            out += Prompt(transcript(calls.joined(separator: "\n"))) + "\n\n"
        }
        if !digest.filesTouched.isEmpty {
            out += "Files it wrote or edited:\n\n"
            let files = digest.filesTouched.suffix(max(Int(12 * scale), 3))
            out += Prompt(transcript(files.joined(separator: "\n"))) + "\n\n"
        }
        if let error = digest.endedOnError, input.stall == nil {
            out += "The transcript ends on this error:\n\n" + Prompt(transcript(cut(
                error,
                limit(300),
                mark: "…"
            ))) + "\n"
        }
        return out
    }

    private static func gitSection(_ input: HandoverInput, scale: Double, limit: (Int) -> Int) -> Prompt {
        guard !input.isChat, let git = input.git else { return "" }
        var out: Prompt = "\n## Git state\n\n"
        out += "Branch `\(name: git.branch)`"
        if git.detached { out += " (detached HEAD)" }
        if let base = git
            .base { out += ", \(git.commitCount) commit\(git.commitCount == 1 ? "" : "s") ahead of `\(name: base)`" }
        if let upstream = git.upstream {
            out += "; against `\(name: upstream)`: \(git.ahead) ahead, \(git.behind) behind"
        } else {
            out += "; no upstream (nothing pushed from it)"
        }
        out += ".\n\n"
        if git.isClean {
            out += "The working tree is clean.\n\n"
        } else {
            out += "\(git.changedCount) changed and \(git.untrackedCount) untracked file\(git.untrackedCount == 1 ? "" : "s") "
            out += "not committed (git status --short):\n\n"
            let status = Array((git.changed + git.untracked).prefix(max(Int(25 * scale), 4)))
            let more = git.changedCount + git.untrackedCount - status.count
            var text = status.joined(separator: "\n")
            if more > 0 { text += "\n… and \(more) more" }
            out += Prompt(ExternalText(text, source: .diff, author: .unknown)) + "\n\n"
        }
        if !git.diffStat.isEmpty {
            out += "Diff against HEAD (git diff --stat):\n\n"
            let stat = git.diffStat.count > 12
                ? Array(git.diffStat.prefix(10)) + ["…"] + [git.diffStat.last ?? ""] : git.diffStat
            out += Prompt(ExternalText(
                cut(stat.joined(separator: "\n"), limit(1200), mark: "…"),
                source: .diff,
                author: .unknown
            )) + "\n\n"
        }
        if !git.commits.isEmpty {
            out += git.base.map { "Commits on the branch since `\(name: $0)`:\n\n" } ?? "The last commits:\n\n"
            let commits = git.commits.prefix(max(Int(10 * scale), 3)).map { cut($0, 120, mark: "…") }
            out += Prompt(ExternalText(
                commits.joined(separator: "\n"),
                source: .commitMessage,
                author: .unknown
            )) + "\n"
        }
        return out
    }

    private static func pullsSection(_ input: HandoverInput, limit: (Int) -> Int) -> Prompt {
        guard !input.pulls.isEmpty else { return "" }
        var out: Prompt = "\n## Pull requests\n\n"
        for pull in input.pulls.prefix(5) {
            out += "- \(name: pull.ref.url)"
            if let state = pull.state { out += " (\(name: state))" }
            if let title = pull.title, !title.isEmpty {
                out += ": " + Prompt(ExternalText(
                    cut(oneLine(title), limit(120), mark: "…"),
                    source: .pullTitle,
                    author: .unknown
                ))
            }
            out += "\n"
        }
        return out
    }

    private static func goalSection(_ input: HandoverInput, limit: (Int) -> Int) -> Prompt {
        guard input.goal != nil || !input.plan.isEmpty else { return "" }
        var out: Prompt = "\n## The goal\n\n"
        if let goal = input
            .goal { out += "This work is part of the goal “" + Prompt.owner(cut(goal, 160, mark: "…")) + "”.\n" }
        if !input.plan.isEmpty {
            out += "Its plan, as heed has it:\n\n"
            let items = input.plan.prefix(12).map { "- " + cut(oneLine($0), limit(140), mark: "…") }
            out += Prompt(transcript(items.joined(separator: "\n"))) + "\n"
        }
        return out
    }

    private static func instructionsSection(_ input: HandoverInput) -> Prompt {
        let text = input.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        return "\n## This repo's start instructions\n\n" + Prompt.owner(cut(text, 700, mark: "…")) + "\n"
    }

    private static func pointers(_ input: HandoverInput) -> Prompt {
        var out: Prompt = "\n## Where to look\n\n"
        if let path = input.transcript?.path {
            out += "- The full transcript of \(name: input.from)'s session, if you need more than this brief: "
            out += "`\(name: path)` (JSON lines; read it, do not paste it back).\n"
        }
        if !input.isChat {
            let base = input.git?.base.map { "git log \($0)..HEAD" } ?? "git log"
            out += "- `git status`, `\(name: base)` and `git diff` show what is done and what is not.\n"
        }
        out += "- If this brief and the repo disagree, trust the repo and say so.\n"
        return out
    }

    // MARK: Helpers

    private static func transcript(_ text: String) -> ExternalText {
        ExternalText(text, source: .transcript, author: .unknown)
    }

    /// `text` cut to `limit` characters, `mark` after when cut.
    static func cut(_ text: String, _ limit: Int, mark: String) -> String {
        text.count > limit ? String(text.prefix(limit)) + mark : text
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
