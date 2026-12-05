# Shared shell helpers. Sourced by hooks/run.sh and bin/nsit after NSIT_HOME (the plugin folder) is set.
# POSIX sh only. User and model text never reaches eval, sh -c or a printf format.

LC_ALL=C; export LC_ALL
L=$NSIT_HOME/lib

# JSON on stdin -> "key.path<TAB>value" lines. grep splits the text into tokens; fields.awk walks them.
json_fields() {
    grep -oE '"([^"\\]|\\.)*"|[][{}:,]|[^][{}:,"[:space:]]+' | awk -f "$L/fields.awk"
}

# Project root for a start folder: the nearest folder that holds .memory/, else the git top level, else the start.
# A session started in a subfolder therefore uses the same store as one started at the top.
find_root() {
    d=$(cd "$1" 2>/dev/null && pwd -P) || d=$1          # physical path, so it compares equal to git's answer
    top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || top=$d
    while [ -n "$d" ] && [ "$d" != / ]; do
        if [ -d "$d/.memory" ]; then printf '%s\n' "$d"; return; fi
        [ "$d" = "$top" ] && break
        d=${d%/*}
    done
    printf '%s\n' "$top"
}

today() { date -u +%Y-%m-%d; }

# Per-session scratch folder (nothing in it outlives the session). $1 = session id, reduced to safe characters.
scratch_dir() {
    sid=$(printf '%s' "$1" | tr -cd 'A-Za-z0-9_-')
    [ -n "$sid" ] || sid=none
    s=${TMPDIR:-/tmp}; s=${s%/}/nsit-$(id -u)/$sid
    ( umask 077; mkdir -p "$s" ) 2>/dev/null
    printf '%s\n' "$s"
}

# Run "$@" while holding the store lock. mkdir is atomic; a lock older than 30 s is taken over.
# Returns 75 without running the command if the lock cannot be had in about 2 s.
with_lock() {
    [ -n "$NSIT_STORE" ] || return 75
    lock=$NSIT_STORE/.lock; tries=0
    mkdir -p "$NSIT_STORE" 2>/dev/null
    until mkdir "$lock" 2>/dev/null; do
        tries=$((tries + 1))
        now=$(date +%s); born=$(cat "$lock/born" 2>/dev/null || echo 0)
        if [ $((now - born)) -gt 30 ]; then unlock; continue; fi
        [ "$tries" -gt 10 ] && return 75
        sleep 0.2 2>/dev/null || sleep 1
    done
    date +%s > "$lock/born"
    "$@"; rc=$?
    unlock
    return $rc
}
unlock() { rm -f "$NSIT_STORE/.lock/born"; rmdir "$NSIT_STORE/.lock" 2>/dev/null; }
