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
# A hung run is a named failure, not a silent one: `swift test --quiet` prints nothing while it runs, so a test that never
# finishes used to hold a CI runner until someone cancelled the job. Each `swift test` below runs under a wall-clock limit
# (scripts/limited.sh; HEED_TEST_LIMIT seconds for the run, 600; HEED_TEST_LIMIT_SLOW for the rerun, 300). At the limit the
# process and everything under it is killed and the tests that started and never ended are named from the event stream: `HANG: Suite/test()`.
report_hang() { # report_hang <events> <what>
  echo "HANG: $2 did not finish within its limit and was killed" >&2
  hung=$(scripts/slow-tests.sh --hung "$1" 2>/dev/null || true)
  if [ -n "$hung" ]; then
    printf '%s\n' "$hung" | while IFS= read -r name; do echo "HANG: $name started and never finished" >&2; done
  else
    echo "HANG: no test was in flight (the run hung before or after its tests; see $1)" >&2
  fi
}

# A test over the budget (10 s) fails the run, because a synchronous one holds a cooperative thread and starves the rest
# on a 2-CPU runner (scripts/slow-tests.sh, AGENTS.md "A slow test"). It reads the event stream. Left alone, Swift
# Testing starts every test at once and each one waits for a thread, so on a 2-CPU runner 98% of the suite shows over 10 s
# between its events. The run is therefore capped at two tests in flight per core (HEED_TEST_WIDTH overrides), which
# keeps the durations about right and costs a few seconds; what is still over the budget runs again alone, one test at
# a time, and only a test slow alone fails. A failing run still gets its slow tests named.
export SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH="${HEED_TEST_WIDTH:-$(( $(sysctl -n hw.ncpu) * 2 ))}"
out="${HEED_TEST_OUT:-.build}"
mkdir -p "$out"
events="$out/test-events.jsonl"
again="$out/test-events-slow.jsonl"
again_log="$out/test-slow.log"
rm -f "$events" "$again" "$again_log"
status=0
# ${args[@]+...}: an empty array is an unbound variable under `set -u` on macOS's bash 3.2.
scripts/limited.sh "${HEED_TEST_LIMIT:-600}" swift test --skip-build --quiet --event-stream-output-path "$events" ${args[@]+"${args[@]}"} || status=$?
if [ "$status" = 124 ]; then
  report_hang "$events" "the test run"
  exit 1
fi
if [ -f "$events" ]; then
  # The slowest first, at most 400: one regex filter, so a loaded runner with thousands of suspects does not build a
  # command line of thousands of arguments. What the cap leaves out is named.
  suspects=$(scripts/slow-tests.sh --candidates "$events" scripts/slow-tests.allow | awk 'NF')
  count=$(printf '%s\n' "$suspects" | awk 'NF' | wc -l | tr -d ' ')
  if [ "$count" -gt 0 ]; then
    if [ "$count" -gt 400 ]; then
      echo "test: $count tests took over the budget under load; running the slowest 400 again, one at a time"
    else
      echo "test: $count tests took over the budget under load; running them again, one at a time"
    fi
    # awk, not head: head closes the pipe early and pipefail turns that into a failed command.
    filter=$(printf '%s\n' "$suspects" | awk 'NR <= 400' | paste -sd '|' -)
    again_status=0
    scripts/limited.sh "${HEED_TEST_LIMIT_SLOW:-300}" swift test --skip-build --quiet --no-parallel --event-stream-output-path "$again" \
      --filter "$filter" >"$again_log" 2>&1 || again_status=$?
    if [ "$again_status" = 124 ]; then
      report_hang "$again" "the rerun of the slow tests"
      tail -n 20 "$again_log" >&2 || true
      exit 1
    fi
    if [ "$again_status" != 0 ]; then
      # The tests themselves are the first run's business; this says what the rerun printed.
      echo "test: the rerun of the slow tests exited $again_status; its output ($again_log), last lines:" >&2
      tail -n 20 "$again_log" >&2 || true
      [ "$status" != 0 ] || status=1
    fi
    [ -f "$again" ] && events="$again"
  fi
  scripts/slow-tests.sh "$events" scripts/slow-tests.allow || { [ "$status" != 0 ] || status=1; }
fi
exit "$status"
