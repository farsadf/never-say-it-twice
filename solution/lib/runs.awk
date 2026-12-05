# PostToolUse and PostToolUseFailure for Bash: learn from what went wrong.
#
# A failed command is noted with its key error line. When a later command works where that one failed (the
# same program with nothing taken away, or another program with one of the same arguments), the pair is
# pointed out to the agent and noted as pending, so the lesson is kept even if the agent does not record it.
# A command that fails and later works unchanged teaches nothing about the command, and is dropped.
#
# Agents often echo the status after a command ("npm test; echo exit=$?"), which hides a failure from the
# tool and can put a failure and its fix into one call. Those status lines are read here, one per command.
#
# stdin: the hook input as fields. Output: the hook's JSON answer, or nothing.


{ i = index($0, "\t"); F[substr($0, 1, i - 1)] = substr($0, i + 1) }

END {
    # What the memory tool answered says whether the agent did record something. An attempt that failed is no record.
    out = jdec(F["tool_response.stdout"])
    while (match(out, /ept as [RDL][0-9]/)) { jot("recorded", substr(out, RSTART + 7, 1) == "L" ? "learn" : "remember"); out = substr(out, RSTART + RLENGTH) }

    cmd = jdec(F["tool_input.command"]); if (cmd == "" || length(cmd) > 4000 || index(cmd, "/bin/nsit")) exit
    shlex(cmd); if (SH_FAIL) exit
    failed = (ENVIRON["NSIT_EVENT"] == "PostToolUseFailure")
    text = failed ? jdec(F["error"]) : jdec(F["tool_response.stdout"]) "\n" jdec(F["tool_response.stderr"])
    if (F["is_interrupt"] == "true" || F["tool_response.interrupted"] == "true" || index(text, "project memory")) exit
    if (length(text) > 20000) { rest = substr(text, length(text) - 9999); text = substr(text, 1, 10000) substr(rest, index(rest, "\n")) }
    scrub_init(); full = cut(scrub(oneline(cmd)), 300)

    # The commands of this call that echo their status, and the status lines of the output, in order.
    cn = 0; last = 0
    for (s = 1; s <= SEG_N; s++) {
        p = basename(SEG[s, 1])
        if (p == "echo" && status_echo(s)) { if (last) CMD[++cn] = plain(last); last = 0 }
        else if (SEG[s, 0] > 0 && !(p in SH_DULL) && p != "nsit") last = s
    }
    nl = split(text, LINE, "\n"); sn = 0; from = 1
    for (i = 1; i <= nl; i++) if (is_status(LINE[i])) { BAD[++sn] = (STATUS_N + 0 != 0); ERR[sn] = key_error(from, i - 1); from = i + 1 }

    if (cn == 0 || cn != sn) {                                    # no status echoes, or they cannot be told apart:
        s = main_seg(); if (!s || basename(SEG[s, 1]) == "nsit") exit      # the call is one command with one outcome
        for (i = 1; i <= sn; i++) if (BAD[i]) failed = 1
        cn = 1; CMD[1] = plain(s); BAD[1] = failed; ERR[1] = key_error(1, nl); WORKS[1] = purpose()
    }
    for (c = 1; c <= cn; c++) {
        if (!BAD[c]) worked(CMD[c], WORKS[c] != "" ? WORKS[c] : CMD[c])
        else if (ERR[c] != "") jot("runs", "F\t" CMD[c] "\t" ERR[c])
    }
    if (CTX != "") print "{\"hookSpecificOutput\":{\"hookEventName\":\"PostToolUse\",\"additionalContext\":\"" jenc(CTX) "\"}}"
}

# Command s as text; the whole line if one of its words would need quoting.
function plain(s,   t) { t = seg_plain(s); return t != "" ? scrub(t) : full }

# The line without its plumbing: every command that is not cat, echo, tail and the like (cd stays), joined by &&.
function purpose(   s, p, t, out) {
    out = ""
    for (s = 1; s <= SEG_N; s++) {
        p = basename(SEG[s, 1]); if (SEG[s, 0] == 0 || ((p in SH_DULL) && p != "cd")) continue
        t = seg_plain(s); if (t == "") return full
        out = out (out == "" ? "" : " && ") t
    }
    return cut(scrub(out), 300)
}

# A command worked. If it failed unchanged before, that failure taught nothing. If it does the job of another
# command that failed, the two become a lesson.
function worked(now, works,   runs, n, l, a, i, RUN, SETTLED) {
    runs = ENVIRON["NSIT_SCRATCH"] "/runs"; n = 0
    while ((getline l < runs) > 0) { RUN[++n] = l; split(l, a, "\t"); if (a[1] == "X") SETTLED[a[2]] = 1 }
    close(runs)
    for (i = n; i >= 1; i--) {                                     # the latest failure first
        split(RUN[i], a, "\t"); if (a[1] != "F") continue
        if (a[2] == now) { if (now in SETTLED) jot("pending", "unlearn\t" now); else jot("runs", "X\t" now); return }
        if ((a[2] in SETTLED) || !stands_in_for(a[2], now)) continue
        jot("runs", "X\t" a[2])
        jot("pending", "learn\tFailed: " a[2] "\tError: " a[3] "\tWorks: " works "\tWhy: not stated (paired by code: the first command failed with this error, then the second worked in the same session)\tStatus: unreviewed (kept by code: the agent did not record it)")
        if (CTX == "") CTX = "Earlier in this session `" a[2] "` failed (" a[3] "). `" works "` worked. If that is how it is done in this project, keep it now so the failure is not repeated:\n\nnsit learn <<'EOF'\nFailed: " a[2] "\nError: " a[3] "\nWorks: " works "\nWhy: what this says about how the project works\nEOF"
        return
    }
}

# The program of command s; its plain arguments (no options, no filler words) go into A.
function command_args(s, A,   x, w) {
    split("", A)
    for (x = 2; x <= SEG[s, 0]; x++) { w = SEG[s, x]; if (w !~ /^-/ && w != "run" && w != "exec" && w != ".") A[w] = 1 }
    return basename(SEG[s, 1])
}

# Does the command that worked do the job of the failed one? The same program with nothing taken away, or
# another program with one of the same arguments.
function stands_in_for(failed, now,   s, prog, ARGS, fprog, FA, w, common, all) {
    shlex(now); s = main_seg(); if (SH_FAIL || !s) return 0
    prog = command_args(s, ARGS)
    shlex(failed); s = main_seg(); if (SH_FAIL || !s) return 0
    fprog = command_args(s, FA); common = 0; all = 1
    for (w in FA) if (w in ARGS) common++; else all = 0
    return (fprog == prog) ? all : common > 0
}

# The line among LINE[from..to] that says what went wrong: the first that names an error, else the last one.
# An echo of the exit status: `echo "exit: $?"`. What it prints around the number is kept, so its lines can be
# told in the output whatever words the agent chose.
function status_echo(s,   x, t, at) {
    t = ""; for (x = 2; x <= SEG[s, 0]; x++) if (t != "" || SEG[s, x] !~ /^-[neE]+$/) t = t (t != "" ? " " : "") SEG[s, x]
    if (!(at = index(t, "$?"))) return 0
    ST_PRE[++STN] = substr(t, 1, at - 1); ST_SUF[STN] = substr(t, at + 2)
    sub(/^[ \t]+/, "", ST_PRE[STN]); sub(/[ \t]+$/, "", ST_SUF[STN])
    return 1
}

function is_status(l,   k, n) {
    l = trim(l)
    for (k = 1; k <= STN; k++) {
        if (index(l, ST_PRE[k]) != 1 || length(l) <= length(ST_PRE[k]) + length(ST_SUF[k])) continue
        if (ST_SUF[k] != "" && substr(l, length(l) - length(ST_SUF[k]) + 1) != ST_SUF[k]) continue
        n = substr(l, length(ST_PRE[k]) + 1, length(l) - length(ST_PRE[k]) - length(ST_SUF[k]))
        if (n ~ /^[0-9]+$/) { STATUS_N = n; return 1 }
    }
    return 0
}

function key_error(from, to,   i, l, last) {
    last = ""
    for (i = from; i <= to; i++) {
        l = trim(LINE[i]); if (l == "" || is_status(l)) continue
        if (tolower(l) ~ /error|not found|no such|cannot|can't|could not|failed|denied|unknown|missing|invalid|unable|enoent|fatal|traceback|exception|refused/) return cut(scrub(l), 160)
        last = l
    }
    return cut(scrub(last), 160)
}
