#!/bin/bash
# Runs a command under a wall-clock limit (macOS has no `timeout`):
#
#   scripts/limited.sh <seconds> <command...>
#
# The command's own exit status is passed through (128+n for a signal). At the limit the command and everything under it
# is killed (TERM, then KILL three seconds later) and the exit status is 124. Descendants that left the process group
# (swiftpm-testing-helper does) are found through their parents, so none is left running to hold a CI runner.
set -euo pipefail

if [ "$#" -lt 2 ]; then
    echo "usage: $0 <seconds> <command...>" >&2
    exit 2
fi
exec perl -e '
    my $limit = shift; my $pid = fork();
    die "fork: $!" unless defined $pid;
    if (!$pid) { setpgrp(0, 0); exec @ARGV or die "exec: $!"; }
    my $hung = 0;
    sub tree {
        my %kids;
        for (`ps -axo pid=,ppid=`) { my ($p, $pp) = split; push @{$kids{$pp}}, $p; }
        my @all = ($_[0]);
        for (my $i = 0; $i < @all; $i++) { push @all, @{$kids{$all[$i]} || []}; }
        return reverse @all;
    }
    $SIG{ALRM} = sub { $hung = 1; my @t = tree($pid); kill "TERM", -$pid, @t; sleep 3; kill "KILL", -$pid, @t; };
    alarm $limit;
    waitpid($pid, 0);
    exit 124 if $hung;
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
' "$@"
