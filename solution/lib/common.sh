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

# --- the store ------------------------------------------------------------------------------------------------

TAB=$(printf '\t')

g() { git -C "$NSIT_ROOT" "$@" 2>/dev/null; }

# The project's .env files: their values are what the scrubber must never let through.
env_files() {
    find "$NSIT_ROOT" -maxdepth 3 \( -name node_modules -o -name .git \) -prune -o -name '.env*' -type f -print 2>/dev/null | head -n 20
}

default_branch() {
    if db=$(g symbolic-ref --short -q refs/remotes/origin/HEAD); then printf '%s\n' "${db#origin/}"; return; fi
    for db in main master trunk develop; do
        if g rev-parse -q --verify "refs/heads/$db" >/dev/null; then printf '%s\n' "$db"; return; fi
    done
    g symbolic-ref --short -q HEAD
}

# One "name<TAB>tip<TAB>commits ahead of the default branch" line per other local branch.
branch_info() {
    def=$(default_branch) || return 0
    g for-each-ref --format='%(refname:short)' refs/heads | while IFS= read -r br; do
        [ "$br" = "$def" ] && continue
        printf '%s\t%s\t%s\n' "$br" "$(g rev-parse --short "refs/heads/$br")" "$(g rev-list --count "$def..refs/heads/$br")"
    done
}

# One change to the store (see store.awk). stdin is passed through. Call it as: with_lock store <op> [id] [note]
store() {
    NSIT_OP=$1 NSIT_ID=${2:-} NSIT_NOTE=${3:-} NSIT_TODAY=$(today) NSIT_ENVFILES=$(env_files) NSIT_BRANCHES=${NSIT_BRANCHES:-} \
        awk -f "$L/json.awk" -f "$L/scrub.awk" -f "$L/ledger.awk" -f "$L/store.awk"
    store_rc=$?
    for sf in "$NSIT_STORE/MEMORY.md" "$NSIT_STORE/ARCHIVE.md" "$NSIT_ROOT/CLAUDE.md"; do
        [ -f "$sf.new" ] || continue
        if [ "$store_rc" -eq 0 ]; then mv "$sf.new" "$sf"; else rm -f "$sf.new"; fi
    done
    return "$store_rc"
}

# CLAUDE.md points at the ledger and does not copy it: one line, added once.
ensure_pointer() {
    cm=$NSIT_ROOT/CLAUDE.md
    grep -q '\.memory/MEMORY\.md' "$cm" 2>/dev/null && return 0
    if [ -s "$cm" ]; then
        [ -n "$(tail -c 1 "$cm")" ] && printf '\n' >> "$cm"
        printf '\n' >> "$cm"
    fi
    printf '%s\n' '- Project memory: agreed rules, decisions and lessons, with their reasons and where they apply, are in `.memory/MEMORY.md`.' >> "$cm"
}

# Has an "Until:" condition come true? $1 = its value, $2 = the day the entry was recorded. Prints the evidence.
until_met() {
    um=${1#*\`}; um=${um%%\`*}                           # the backticked argument
    case $1 in
        "date "*)
            um=${1#date }; um=${um%% *}
            expr "$(today)" \> "$um" >/dev/null && printf 'the date %s has passed\n' "$um" ;;
        "merged "*)
            def=$(default_branch) || return 1
            if [ "$um" != "$def" ] && g rev-parse -q --verify "refs/heads/$um" >/dev/null; then
                g merge-base --is-ancestor "refs/heads/$um" "$def" || return 1
                tip=$(g rev-parse --short "refs/heads/$um")
                case $1 in *"tip was $tip, 0 ahead"*) return 1 ;; esac     # an empty branch that has not moved
                printf 'branch `%s` is merged into `%s` (at %s)\n' "$um" "$def" "$tip"
            else                                         # the branch is gone: look for its merge in history
                g log --since="$2 00:00" --format='%h %s' "$def" | NSIT_WORD=${um##*/} awk '
                    { l = tolower($0) }
                    index(l, "merge") && index(l, tolower(ENVIRON["NSIT_WORD"])) { print "merged in commit " $0; found = 1; exit }
                    END { exit !found }'
            fi ;;
        "tag "*)    g rev-parse -q --verify "refs/tags/$um" >/dev/null && printf 'tag `%s` exists\n' "$um" ;;
        "exists "*) [ -e "$NSIT_ROOT/$um" ] && printf '`%s` exists now\n' "$um" ;;
        "gone "*)   [ ! -e "$NSIT_ROOT/$um" ] && printf '`%s` is gone\n' "$um" ;;
        *) return 1 ;;
    esac
}

# End every entry whose condition has come true. $1 = "new" at the start of a new session (ends "session" rules).
# Prints one line per ended entry.
expire() {
    [ -f "$NSIT_STORE/MEMORY.md" ] || return 0
    awk -f "$L/json.awk" -f "$L/ledger.awk" -f "$L/untils.awk" "$NSIT_STORE/MEMORY.md" | while IFS="$TAB" read -r eid eday euntil; do
        case $euntil in
            session*) [ "${1:-}" = new ] || continue; ev='the session it was made for has ended' ;;
            *) ev=$(until_met "$euntil" "$eday") || continue ;;
        esac
        with_lock store end "$eid" "$ev" </dev/null
    done
}
