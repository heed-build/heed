import Foundation

public extension GitHub {
    /// The orgs the signed-in account belongs to (`gh api user/orgs`, read only), or the words why gh could not say:
    /// an empty list is "you belong to none", never "gh failed".
    static func orgsChecked(caller: String) async -> Result<[String], Failure> {
        do {
            let result = try await gh(
                ["api", "user/orgs", "--jq", ".[].login"], operation: "user orgs", timeout: .seconds(20), caller: caller
            )
            guard result.succeeded else { return .failure(Failure(description: explain(result))) }
            return .success(result.stdout.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty })
        } catch {
            return .failure(Failure(description: "\(error)"))
        }
    }
}
