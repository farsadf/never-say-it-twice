#!/bin/sh
# One entry point for every hook event: sh run.sh <Event>, hook input on stdin.
# Prints one JSON object or nothing and always exits 0. A broken memory must never break the session.
NSIT_HOME=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd) || exit 0
export NSIT_HOME
command -v awk >/dev/null 2>&1 || exit 0
out=$(sh "$NSIT_HOME/hooks/event.sh" "$1" 2>/dev/null)
case $out in '{'*'}') printf '%s\n' "$out" ;; esac
exit 0
