#!/bin/bash
# Fails when a test ran longer than the budget, from the event stream `swift test --event-stream-output-path` writes
# (scripts/test.sh passes it): the time between a test's `testStarted` and `testEnded` events.
#
#   scripts/slow-tests.sh events.jsonl [allowlist]               the verdict: exit 1 when a test is over the budget
#   scripts/slow-tests.sh --candidates events.jsonl [allowlist]  the tests over it, as regexes for `swift test --filter`
#   scripts/slow-tests.sh --hung events.jsonl                    the tests that started and never ended (a hung run)
#
# Swift Testing starts every test at once and each waits for a thread, so on a loaded machine a test that needs 0.3 s
# alone shows 15 s between its events; scripts/test.sh caps the run's width to keep that small, takes the --candidates (what
# is still over the budget), runs just those one at a time and gives that run's events to the verdict. A test that is slow
# alone is slow for real, and a synchronous one holds a cooperative thread that starves the rest on a 2-CPU runner.
#
# HEED_TEST_BUDGET is the budget in seconds (10). The allowlist (scripts/slow-tests.allow) holds one test per line,
# `Suite/test() | why it must be slow`; the reason is required, so a line cannot be added without saying why.
# The verdict always prints the five slowest tests. Exit 2 is bad input. See "A slow test" in AGENTS.md.
set -euo pipefail

candidates=0
if [ "${1-}" = "--hung" ]; then
    [ "$#" -eq 2 ] && [ -f "$2" ] || { echo "usage: $0 --hung events.jsonl" >&2; exit 2; }
    command -v jq >/dev/null || { echo "slow-tests: needs jq" >&2; exit 2; }
    # A test is the id with a position; a suite's has none. A parameterized test starts once and ends once, its cases
    # (testCaseStarted) are not counted. The last line of a killed run may be cut off, so unreadable lines are skipped.
    jq -R -r 'fromjson? | select(.kind == "event") | .payload
        | select(.kind == "testStarted" or .kind == "testEnded")
        | select(.testID | test(":[0-9]+:[0-9]+$"))
        | "\(.kind)\t\(.testID | sub("^[^.]*\\."; "") | sub("/[^/]*:[0-9]+:[0-9]+$"; ""))"' "$2" \
        | awk -F'\t' '$1 == "testStarted" { open[$2]++ } $1 == "testEnded" { open[$2]-- } END { for (n in open) if (open[n] > 0) print n }' \
        | sort
    exit 0
fi
if [ "${1-}" = "--candidates" ]; then
    candidates=1
    shift
fi
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    echo "usage: $0 [--candidates] events.jsonl [allowlist]" >&2
    exit 2
fi
events=$1
allow=${2-}
budget=${HEED_TEST_BUDGET:-10}
[ -f "$events" ] || { echo "slow-tests: no event stream at $events" >&2; exit 2; }
command -v jq >/dev/null || { echo "slow-tests: needs jq (brew install jq; hosted runners have it)" >&2; exit 2; }
case $budget in '' | *[!0-9.]*) echo "slow-tests: HEED_TEST_BUDGET must be seconds, not '$budget'" >&2; exit 2 ;; esac

# One "<seconds>\t<Suite/test()>" line per test. A test id is Module.Suite/test()/File.swift:line:column (a suite's has no
# position); a parameterized test spans from its first case's start (its own start is when it was queued) to its end. A test that never ended
# (a crash or a hang) has no duration here: the run itself reports it.
durations=$(jq -r -n '
    [inputs | select(.kind == "event") | .payload
     | select(.kind == "testStarted" or .kind == "testEnded" or .kind == "testCaseStarted")
     | select(.testID | test(":[0-9]+:[0-9]+$"))
     | {id: .testID, kind: .kind, at: .instant.since1970}]
    | group_by(.id)[]
    | {id: .[0].id,
       start: ((map(select(.kind == "testCaseStarted").at) | min) // (map(select(.kind == "testStarted").at) | min)),
       end: (map(select(.kind == "testEnded").at) | max)}
    | select(.start != null and .end != null)
    | "\((((.end - .start) * 1000) | round) / 1000)\t\(.id | sub("^[^.]*\\."; "") | sub("/[^/]*:[0-9]+:[0-9]+$"; ""))"
' "$events" | sort -rn)

allowed=""
if [ -n "$allow" ] && [ -f "$allow" ]; then
    # `name | reason`, a line without a reason is not an entry; # starts a comment.
    allowed=$(awk -F' [|] ' '/^[^#]/ && NF >= 2 && length($2) > 0 { print $1 }' "$allow")
fi

slow=$(printf '%s\n' "$durations" | awk -F'\t' -v b="$budget" 'NF == 2 && $1 + 0 > b + 0')

if [ "$candidates" = 1 ]; then
    # A regex for each test's name, the allowed ones left out: the parentheses and the dots are literal.
    printf '%s\n' "$slow" | awk -F'\t' -v allowed="$allowed" '
        BEGIN { n = split(allowed, list, "\n"); for (i = 1; i <= n; i++) ok[list[i]] = 1 }
        NF == 2 && !($2 in ok) { name = $2; gsub(/[][().*+?^$|\\{}]/, "\\\\&", name); print name }'
    exit 0
fi

echo "slowest tests:"
# awk reads all of its input (head would close the pipe early and pipefail turns that into a failure).
printf '%s\n' "$durations" | awk -F'\t' 'NF == 2 && ++n <= 5 { printf "  %6.2f s  %s\n", $1, $2 }'
[ -n "$slow" ] || exit 0

verdict=$(printf '%s\n' "$slow" | awk -F'\t' -v allowed="$allowed" -v budget="$budget" '
    BEGIN { n = split(allowed, list, "\n"); for (i = 1; i <= n; i++) ok[list[i]] = 1 }
    NF == 2 && ($2 in ok) { printf "slow but allowed: %s (%.1f s)\n", $2, $1 }
    NF == 2 && !($2 in ok) { printf "SLOW TEST: %s took %.1f s, the budget is %s s\n", $2, $1, budget; bad = 1 }
    END { if (bad) print "@@fail" }')
printf '%s\n' "$verdict" | grep -v '^@@fail$' || true
case $verdict in
*@@fail*)
    echo "A test over the budget starves the others on a 2-CPU runner: make it faster, or allowlist it with a reason in scripts/slow-tests.allow (AGENTS.md, 'A slow test')." >&2
    exit 1
    ;;
esac
exit 0
