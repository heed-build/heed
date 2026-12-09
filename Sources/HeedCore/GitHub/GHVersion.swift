import Foundation
import Synchronization

/// A tool's version as `--version` prints it, to compare against what a feature needs.
public struct ToolVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public var major: Int
    public var minor: Int
    public var patch: Int

    public init(_ major: Int, _ minor: Int, _ patch: Int = 0) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public static func < (lhs: ToolVersion, rhs: ToolVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }

    public var description: String { "\(major).\(minor).\(patch)" }

    /// The first `1.2` or `1.2.3` in what a tool printed (`gh version 2.96.0 (2026-07-02)` → 2.96.0); nil when there is
    /// none. A date after the version is never read as one.
    public static func parse(_ output: String) -> ToolVersion? {
        guard let range = output.range(of: #"\d+\.\d+(\.\d+)?"#, options: .regularExpression) else { return nil }
        let numbers = output[range].split(separator: ".").compactMap { Int($0) }
        guard numbers.count >= 2 else { return nil }
        return ToolVersion(numbers[0], numbers[1], numbers.count > 2 ? numbers[2] : 0)
    }
}

/// A gh feature heed uses that older gh lacks, and the release that added it (from gh's release notes).
public enum GHFeature: CaseIterable, Sendable {
    /// `gh pr edit --add-reviewer @copilot`
    case copilotReviewer
    /// `gh pr update-branch`
    case updateBranch
    /// `gh pr merge --match-head-commit`
    case matchHeadCommit
    /// `gh pr merge --disable-auto` (with `--auto`, which arrived in 1.6)
    case disableAuto
    /// `gh run view --job <id> --log-failed`
    case failedLog

    public var minimum: ToolVersion {
        switch self {
        case .copilotReviewer: ToolVersion(2, 87, 0)
        case .updateBranch: ToolVersion(2, 53, 0)
        case .matchHeadCommit: ToolVersion(2, 13, 0)
        case .disableAuto: ToolVersion(2, 0, 0)
        case .failedLog: ToolVersion(1, 9, 0)
        }
    }

    /// What it is called in a sentence.
    public var title: String {
        switch self {
        case .copilotReviewer: "asking Copilot for a review"
        case .updateBranch: "updating a pull request's branch"
        case .matchHeadCommit: "merging only the commit that was checked"
        case .disableAuto: "turning auto-merge off"
        case .failedLog: "reading a failed job's log"
        }
    }

    /// The feature the gh command line `arguments` (with `pr`/`run` first) uses, if it is one of these.
    public static func needed(by arguments: [String]) -> GHFeature? {
        if arguments.contains("--match-head-commit") { return .matchHeadCommit }
        if arguments.contains("--disable-auto") { return .disableAuto }
        if arguments.first == "pr", arguments.dropFirst().first == "update-branch" { return .updateBranch }
        if arguments.contains("--log-failed") { return .failedLog }
        if let flag = arguments.firstIndex(of: "--add-reviewer"), arguments.indices.contains(flag + 1),
           arguments[flag + 1].lowercased().contains("@copilot") { return .copilotReviewer }
        return nil
    }

    /// The plain sentence for a gh that is too old: what it cannot do, and how to fix that.
    public func tooOld(_ have: ToolVersion) -> String {
        "gh \(have) is too old for \(title) (it needs \(minimum)): upgrade with brew upgrade gh"
    }
}

/// gh's own version, asked once and kept, only when something that needs a newer gh has failed: never at startup.
public final class GHVersion: Sendable {
    public static let shared = GHVersion()
    /// Per gh that was asked (its path), so a stand-in in a test is its own gh.
    private let known = Mutex<[String: ToolVersion]>([:])

    public init() {}

    func current() async -> ToolVersion? {
        let which = GitHub.executable
        if let known = known.withLock({ $0[which] }) { return known }
        guard let result = try? await GitHub.gh(
            ["--version"], operation: "gh --version", timeout: .seconds(10), caller: "gh.version"
        ), result.succeeded, let version = ToolVersion.parse(result.stdout) else { return nil }
        known.withLock { $0[which] = version }
        return version
    }

    /// The sentence to show instead of gh's own error when `arguments` use a feature this gh is too old for, else nil.
    func explainFailure(of arguments: [String]) async -> String? {
        guard let feature = GHFeature.needed(by: arguments), let have = await current(), have < feature.minimum
        else { return nil }
        return feature.tooOld(have)
    }
}
