#!/usr/bin/env bash
# The Swift Testing suite, built without the app. HeedCore has no dependencies and the tests only read the app's
# sources as text, so the test product needs neither HeedApp, MLX (Cmlx and its Metal shaders), Sparkle nor GhosttyKit:
# building only HeedPackageTests keeps all of them out of the compile. `mise run check` compiles the app.
#
#   scripts/test.sh [--skip-build] [swift test arguments, e.g. --filter AttentionTests]
set -euo pipefail
cd "$(dirname "$0")/.."

build=1
args=()
for arg in "$@"; do
  if [ "$arg" = "--skip-build" ]; then build=0; else args+=("$arg"); fi
done

if [ "$build" = 1 ]; then
  scripts/slot.sh swift build --product HeedPackageTests
fi
# A test over the budget (10 s) fails the run, because a synchronous one holds a cooperative thread and starves the rest
# on a 2-CPU runner (scripts/slow-tests.sh, AGENTS.md "A slow test"). It reads the event stream. Left alone, Swift
# Testing starts every test at once and each one waits for a thread, so on a 2-CPU runner 98% of the suite shows over 10 s
# between its events. The run is therefore capped at two tests in flight per core (HEED_TEST_WIDTH overrides), which
# keeps the durations about right and costs a few seconds; what is still over the budget runs again alone, one test at
# a time, and only a test slow alone fails. A failing run still gets its slow tests named.
export SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH="${HEED_TEST_WIDTH:-$(( $(sysctl -n hw.ncpu) * 2 ))}"
events=".build/test-events.jsonl"
again=".build/test-events-slow.jsonl"
rm -f "$events" "$again"
status=0
# ${args[@]+...}: an empty array is an unbound variable under `set -u` on macOS's bash 3.2.
swift test --skip-build --quiet --event-stream-output-path "$events" ${args[@]+"${args[@]}"} || status=$?
if [ -f "$events" ]; then
  suspects=()
  while IFS= read -r name; do
    [ -z "$name" ] || suspects+=(--filter "$name")
  done < <(scripts/slow-tests.sh --candidates "$events" scripts/slow-tests.allow)
  if [ "${#suspects[@]}" -gt 0 ]; then
    echo "test: $(( ${#suspects[@]} / 2 )) tests took over the budget under load; running them again, one at a time"
    swift test --skip-build --quiet --no-parallel --event-stream-output-path "$again" "${suspects[@]}" >/dev/null 2>&1 || true
    events="$again"
  fi
  scripts/slow-tests.sh "$events" scripts/slow-tests.allow || { [ "$status" != 0 ] || status=1; }
fi
exit "$status"
