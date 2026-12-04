import Foundation

public extension GitHub {
    /// A review comment on lines of a pull request's diff, posted as you: `gh api` on the pull request's comments,
    /// anchored to the head commit it was written against. Returns the comment's URL when gh says it.
    @discardableResult
    static func postReviewComment(
        _ ref: PullRef, path: String, span: ReviewCommentSpan, body: String, caller: String
    ) async throws -> String? {
        let head = try await gh(
            ["api", "repos/\(ref.repo.slug)/pulls/\(ref.number)", "--jq", ".head.sha"],
            operation: "GET pull request", timeout: .seconds(30), caller: caller
        )
        let sha = head.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard head.succeeded, !sha.isEmpty else { throw Failure(description: explain(head)) }
        let arguments = reviewCommentArguments(ref, head: sha, path: path, span: span, body: body)
        let result = try await gh(
            arguments, operation: "POST pull request comment", write: true,
            // The comment's text is not kept in the call log.
            shown: arguments.map { $0.hasPrefix("body=") ? "body=…" : $0 },
            timeout: .seconds(30), caller: caller
        )
        guard result.succeeded else { throw Failure(description: explain(result)) }
        return htmlURL(result.stdout)
    }

    /// The `gh api` call for a review comment: one line, or `start_line` to `line` on one side.
    static func reviewCommentArguments(
        _ ref: PullRef, head: String, path: String, span: ReviewCommentSpan, body: String
    ) -> [String] {
        var arguments = [
            "api", "-X", "POST", "repos/\(ref.repo.slug)/pulls/\(ref.number)/comments",
            "-f", "body=\(body)", "-f", "commit_id=\(head)", "-f", "path=\(path)",
            "-F", "line=\(span.end)", "-f", "side=\(span.side.rawValue)",
        ]
        if span.isRange {
            arguments += ["-F", "start_line=\(span.start)", "-f", "start_side=\(span.side.rawValue)"]
        }
        return arguments
    }

    private static func htmlURL(_ json: String) -> String? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return object["html_url"] as? String
    }
}
