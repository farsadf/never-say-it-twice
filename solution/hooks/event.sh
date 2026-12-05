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
NSIT_CWD=$(cd "$cwd" && pwd -P); NSIT_CWD_AS_GIVEN=$cwd; NSIT_EVENT=$event
export NSIT_ROOT NSIT_STORE NSIT_SCRATCH NSIT_BIN NSIT_AGENT NSIT_CWD NSIT_CWD_AS_GIVEN NSIT_EVENT

lib() { awk -f "$L/json.awk" -f "$L/scrub.awk" -f "$L/shlex.awk" -f "$L/match.awk" -f "$L/ledger.awk" -f "$L/$1" ${2:+"$2"}; }
say() { awk -f "$L/json.awk" -f "$L/emit.awk"; }            # stdin: text for the session's context

case $event in
    SessionStart)
        notices=""
        if [ -f "$M" ]; then
            case $src in startup|clear) new=new ;; *) new="" ;; esac
            notices=$(expire $new; with_lock store tidy </dev/null)
        fi
        NSIT_MODE=brief NSIT_NOTICES=$notices lib brief.awk "$M" | say ;;

    SubagentStart)
        [ -f "$M" ] && NSIT_MODE=sub lib brief.awk "$M" | say ;;

    PreToolUse)
        [ -f "$M" ] || case $input in *nsit*) ;; *) exit 0 ;; esac
        case $input in *.memory/*|*CLAUDE*|*.claude/rules*) NSIT_ENVFILES=$(env_files); export NSIT_ENVFILES ;; esac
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

    SessionEnd)
        case $NSIT_SCRATCH in */nsit-*/*) rm -f "$NSIT_SCRATCH"/* 2>/dev/null; rmdir "$NSIT_SCRATCH" 2>/dev/null ;; esac ;;
esac
exit 0
