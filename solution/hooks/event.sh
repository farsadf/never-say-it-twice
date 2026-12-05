#!/bin/sh
# The work behind each hook event. run.sh calls this and guards what it prints.
# Hook input is never written anywhere; only scrubbed one-line notes go to the session's scratch folder.
. "$NSIT_HOME/lib/common.sh"
event=$1
input=$(cat)
NL='
'

fields=$(printf '%s' "$input" | json_fields)
{ IFS= read -r sid; IFS= read -r cwd; IFS= read -r agent; IFS= read -r tool; IFS= read -r src; } <<EOF
$(printf '%s\n' "$fields" | awk -f "$L/json.awk" -f "$L/pick.awk")
EOF
[ -d "$cwd" ] || cwd=$PWD

NSIT_ROOT=$(find_root "$cwd"); NSIT_STORE=$NSIT_ROOT/.memory; M=$NSIT_STORE/MEMORY.md
NSIT_SCRATCH=$(scratch_dir "$sid"); NSIT_BIN=$NSIT_HOME/bin/nsit; NSIT_AGENT=${agent:-main}
NSIT_CWD=$(cd "$cwd" && pwd -P); NSIT_CWD_AS_GIVEN=$cwd; NSIT_EVENT=$event; NSIT_ENVFILES=$(env_files)
export NSIT_ROOT NSIT_STORE NSIT_SCRATCH NSIT_BIN NSIT_AGENT NSIT_CWD NSIT_CWD_AS_GIVEN NSIT_EVENT NSIT_ENVFILES

lib() { awk -f "$L/json.awk" -f "$L/scrub.awk" -f "$L/shlex.awk" -f "$L/match.awk" -f "$L/ledger.awk" -f "$L/scratch.awk" -f "$L/$1" ${2:+"$2"}; }
say() { awk -f "$L/json.awk" -f "$L/emit.awk"; }            # stdin: text for the session's context

# Housekeeping on what is kept: scrub it at rest, drop duplicate lines, adopt enforceable lines of CLAUDE.md.
# Leaves no empty folder behind in a project that has nothing kept.
tidy() { with_lock store tidy </dev/null; rmdir "$NSIT_STORE" 2>/dev/null; [ -f "$M" ] && ensure_pointer; }

# The end of a turn: keep what the agent was pointed to and did not record itself. Never blocks, prints nothing.
settle() {
    P=$NSIT_SCRATCH/pending
    if [ -s "$P" ]; then
        did=$NL$(cat "$NSIT_SCRATCH/recorded" 2>/dev/null)$NL; all=$NL$(cat "$P")$NL
        case $all in *[Mm]erge*) NSIT_BRANCHES=$(branch_info); export NSIT_BRANCHES ;; esac
        while IFS="$TAB" read -r verb rest; do
            case $did in *"$NL$verb$NL"*) continue ;; esac
            case $verb in
                learn)
                    failed=${rest#Failed: }
                    case $all in *"${NL}unlearn$TAB${failed%%"$TAB"*}$NL"*) continue ;; esac     # it worked unchanged later
                    printf '%s\n' "$rest" | tr '\t' '\n' | with_lock store add ;;
                remember) printf '%s\n' "$rest" | tr '\t' '\n' | with_lock store add ;;
                end) with_lock store end "${rest%%"$TAB"*}" "${rest#*"$TAB"}" </dev/null ;;
            esac
        done < "$P" >/dev/null
    fi
    rm -f "$P" "$NSIT_SCRATCH/recorded"
    tidy >/dev/null
}

case $event in
    SessionStart)
        [ -x "$NSIT_BIN" ] || chmod +x "$NSIT_BIN" 2>/dev/null         # a copy that lost its mode bits
        case $src in startup|clear) new=new ;; *) new="" ;; esac
        notices=$(expire $new; repath; tidy)
        NSIT_MODE=brief NSIT_NOTICES=$notices lib brief.awk "$M" | say ;;

    SubagentStart)
        [ -f "$M" ] && NSIT_MODE=sub lib brief.awk "$M" | say ;;

    UserPromptSubmit)
        rm -f "$NSIT_SCRATCH/recorded"
        res=$(printf '%s\n' "$fields" | lib prompt.awk)
        printf '%s\n' "$res" | while read -r verb id; do
            [ "$verb" = BLOCK ] && with_lock store level "$id" block </dev/null >/dev/null
        done
        printf '%s\n' "${res%%"$NL"*}" ;;

    PreToolUse)
        [ -f "$M" ] || case $input in *nsit*|*CLAUDE*|*.claude/rules*) ;; *) exit 0 ;; esac
        NSIT_CHECKED=""; export NSIT_CHECKED
        for try in 1 2 3; do
            res=$(printf '%s\n' "$fields" | lib pretool.awk)
            case $res in *"${NL}CHECK "*) ;; *) break ;; esac
            # The answer hangs on an entry with an end condition. If the condition has come true the entry ends
            # here and now, and the call is judged again without it.
            id=${res##*"${NL}CHECK "}; id=${id%%"$NL"*}
            IFS="$TAB" read -r eid eday euntil <<EOF
$(awk -f "$L/json.awk" -f "$L/ledger.awk" -f "$L/untils.awk" "$M" | NSIT_ID=$id awk -F'\t' '$1 == ENVIRON["NSIT_ID"]')
EOF
            if ev=$(until_met "$euntil" "$eday"); then with_lock store end "$id" "$ev" </dev/null >/dev/null
            else NSIT_CHECKED="$NSIT_CHECKED $id"; fi
        done
        case $res in *"${NL}BREACH "*) id=${res##*"${NL}BREACH "}; with_lock store breach "${id%%"$NL"*}" </dev/null >/dev/null ;; esac
        printf '%s\n' "${res%%"$NL"*}" ;;

    PostToolUse|PostToolUseFailure)
        printf '%s\n' "$fields" | lib runs.awk ;;

    Stop)
        settle ;;

    SessionEnd)
        settle
        case $NSIT_SCRATCH in */nsit-*/*) rm -f "$NSIT_SCRATCH"/* 2>/dev/null; rmdir "$NSIT_SCRATCH" 2>/dev/null ;; esac ;;
esac
exit 0
