import Foundation
@testable import HeedCore

/// A stand-in `gh` that answers by what it is asked, not by the order of the calls: the first rule whose `match` is
/// found in the arguments (joined by spaces) answers, and a call no rule matches exits 99 with a message, so a test
/// that asks something it did not plan for fails loudly. Every call's arguments are kept, one line each.
///
///     let gh = try ScriptedGh(rules: [.init(match: "repo list elastic", stderr: "...", code: 1)])
///     await GitHub.$executable.withValue(gh.path) { ... }
struct ScriptedGh {
    struct Rule {
        var match: String
        var stdout = ""
        var stderr = ""
        var code = 0
    }

    let dir: URL

    init(rules: [Rule]) throws {
        dir = try Scratch.folder("heed-scripted-gh")
        for (index, rule) in rules.enumerated() {
            try rule.match.write(to: file("\(index).match"), atomically: true, encoding: .utf8)
            try rule.stdout.write(to: file("\(index).out"), atomically: true, encoding: .utf8)
            try rule.stderr.write(to: file("\(index).err"), atomically: true, encoding: .utf8)
            try String(rule.code).write(to: file("\(index).code"), atomically: true, encoding: .utf8)
        }
        let script = file("gh")
        try """
        #!/bin/sh
        d='\(dir.path)'
        all="$*"
        printf '%s' "$all" | tr '\\n' ' ' >> "$d/calls"; echo >> "$d/calls"
        i=0
        while [ -f "$d/$i.match" ]; do
          if printf '%s' "$all" | grep -qF -- "$(cat "$d/$i.match")"; then
            cat "$d/$i.out"
            cat "$d/$i.err" >&2
            exit "$(cat "$d/$i.code")"
          fi
          i=$((i + 1))
        done
        echo "no rule for: $all" >&2
        exit 99
        """.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    }

    private func file(_ name: String) -> URL { dir.appendingPathComponent(name) }

    var path: String { file("gh").path }

    /// Each call's arguments, in the order asked.
    var calls: [String] {
        ((try? String(contentsOf: file("calls"), encoding: .utf8)) ?? "")
            .split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    }

    func count(_ part: String) -> Int { calls.count { $0.contains(part) } }
}
