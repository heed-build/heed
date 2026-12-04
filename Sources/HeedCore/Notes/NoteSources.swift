import Foundation

/// Where signals come from in the app, read from what already arrives: an agent's hooks (what you typed, what you
/// answered) and a pull request's thread (what you said in a review). Every reader returns your words only.
public enum NoteSources {
    /// A prompt this long or longer is not a habit, it is a document.
    public static let promptLimit = 600

    // MARK: Hooks

    /// The prompt you submitted (`UserPromptSubmit`'s `prompt`), one line. Nil for what is not typed by hand: a
    /// slash command, a tagged message (a channel's or a task's), or nothing.
    public static func prompt(_ input: [String: Any]) -> String? {
        guard let raw = input["prompt"] as? String else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.hasPrefix("/"), !text.hasPrefix("<") else { return nil }
        return NoteWords.line(text, limit: promptLimit)
    }

    /// The answers you gave to a Claude Code question (`PostToolUse` of `AskUserQuestion`): the question as asked and
    /// what you chose or typed. Read from `tool_response.answers` (question to answer), or from the text the tool
    /// returns (`"question"="answer"` pairs).
    public static func answers(_ input: [String: Any]) -> [(question: String, answer: String)] {
        guard input["tool_name"] as? String == "AskUserQuestion" else { return [] }
        let response = input["tool_response"]
        var pairs: [(String, String)] = []
        if let object = response as? [String: Any], let answers = object["answers"] as? [String: Any] {
            pairs = answers.compactMap { key, value in (value as? String).map { (key, $0) } }
        } else if let text = response as? String {
            pairs = quotedPairs(text)
        } else if let object = response as? [String: Any], let text = object["content"] as? String {
            pairs = quotedPairs(text)
        }
        return pairs.sorted { $0.0 < $1.0 }.compactMap { question, answer in
            let (q, a) = (NoteWords.line(question, limit: 300), NoteWords.line(answer, limit: 200))
            return q.isEmpty || a.isEmpty ? nil : (q, a)
        }
    }

    /// `"Which one?"="This one"` pairs in a text.
    static func quotedPairs(_ text: String) -> [(String, String)] {
        let pattern = #""([^"]+)"="([^"]*)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let q = Range(match.range(at: 1), in: text), let a = Range(match.range(at: 2), in: text) else {
                return nil
            }
            return (String(text[q]), String(text[a]))
        }
    }

    // MARK: Reviews

    /// The reviews you wrote on a pull request, as signals: one per review that said something, from your own account
    /// (`viewer`), never what others wrote, nor what you quoted from them. The session is the pull request, so a point
    /// made on three pull requests counts three times, and reading the thread again counts nothing more.
    public static func reviews(in conversation: ThreadConversation, viewer: String?) -> [NoteSignal] {
        guard conversation.kind == .pr, let viewer, !viewer.isEmpty else { return [] }
        return conversation.comments.compactMap { comment in
            guard comment.review != nil, comment.review != "APPROVED" || !plain(comment.bodyHTML).isEmpty,
                  let author = comment.author, !author.isBot,
                  author.login.caseInsensitiveCompare(viewer) == .orderedSame
            else { return nil }
            let text = plain(comment.bodyHTML)
            guard !text.isEmpty else { return nil }
            return NoteSignal.reviewed(
                text, repo: conversation.repo.slug, session: "review:" + conversation.key, at: comment.createdAt
            )
        }
    }

    /// GitHub's rendered HTML as one plain line, without quoted text and code blocks (those are not yours).
    static func plain(_ html: String) -> String {
        var text = html
        for tag in ["blockquote", "pre", "details"] {
            text = text.replacingOccurrences(
                of: "<\(tag)[^>]*>.*?</\(tag)>", with: " ", options: [.regularExpression, .caseInsensitive]
            )
        }
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (entity, char) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'")] {
            text = text.replacingOccurrences(of: entity, with: char)
        }
        return NoteWords.line(text, limit: 300)
    }
}
