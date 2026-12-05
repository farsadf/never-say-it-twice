#!/bin/sh
# Runs every tests/unit/*.sh in this shell. Usage: sh tests/run.sh   (or: dash tests/run.sh)
# A test calls:  ok "name" "expected" "actual"     Exit status is non-zero if any test fails.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
NSIT_HOME=$ROOT/solution; export NSIT_HOME
. "$NSIT_HOME/lib/common.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/nsit-test.XXXXXX") || exit 2
trap 'rm -rf "$T"' EXIT
NL='
'
TAB=$(printf '\t')
GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t      # for the scratch git projects
export GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
pass=0; fail=0
ok() {
    if [ "$2" = "$3" ]; then pass=$((pass + 1)); else
        fail=$((fail + 1)); printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    fi
}
for f in "$ROOT"/tests/unit/*.sh; do . "$f"; done
printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
