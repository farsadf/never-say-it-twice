#!/bin/sh
# Runs the unit tests under every shell and awk the plugin may meet: the ones on this machine, and Linux
# containers for dash with mawk (new and old), ash with busybox awk, and gawk.
# Usage: sh tests/matrix.sh        (the containers need Docker running; they are skipped if it is not)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
rc=0
run() {
    label=$1; shift
    if out=$("$@" 2>&1); then printf '%-28s %s\n' "$label" "$(printf '%s\n' "$out" | tail -n 1)"
    else rc=1; printf '%-28s FAILED\n%s\n' "$label" "$out"; fi
}
box() { run "$1" docker run --rm -v "$ROOT:/repo:ro" "$2" sh -c "$3 && cd /repo && sh tests/run.sh"; }

for s in sh dash bash; do
    command -v "$s" >/dev/null && run "here: $s" "$s" "$ROOT/tests/run.sh"
done
if docker info >/dev/null 2>&1; then
    apt="apt-get -qq update >/dev/null && apt-get -qq install -y"
    box "debian: dash, mawk"       debian:stable-slim "$apt git >/dev/null"
    box "ubuntu 18.04: mawk 1.3.3" ubuntu:18.04       "$apt git >/dev/null"
    box "alpine: ash, busybox awk" alpine:3           "apk add -q git"
    box "debian: gawk"             debian:stable-slim "$apt git gawk >/dev/null"
else
    echo "Docker is not running: the Linux containers were skipped."
fi
exit $rc
