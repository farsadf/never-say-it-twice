# PreToolUse: for one tool call, approve it, stop it, or add what the project memory says about it.
#
# stdin: the hook input as fields (fields.awk). Line 1 of the output is the hook's JSON answer (or empty).
# More lines are for the caller:
#   CHECK <id>    the answer depends on an entry with an end condition: verify it, then ask again
#   BREACH <id>   count one breach of this entry

{ i = index($0, "\t"); F[substr($0, 1, i - 1)] = substr($0, i + 1) }

END {
    ROOT = ENVIRON["NSIT_ROOT"]; CWD = ENVIRON["NSIT_CWD"]; CWD_AS_GIVEN = ENVIRON["NSIT_CWD_AS_GIVEN"]
    bin = ENVIRON["NSIT_BIN"]; scratch = ENVIRON["NSIT_SCRATCH"]
    n = split(ENVIRON["NSIT_CHECKED"], a, " "); for (i = 1; i <= n; i++) CHECKED[a[i]] = 1
    ledger_load(ROOT "/.memory/MEMORY.md")

    HANDS_OFF = "The project memory in .memory/ is changed with the `nsit` tool, not by hand: nsit remember, nsit learn, nsit end <id> \"evidence\". (`nsit help` shows all of it.)"
    ALONE = "Send the memory tool as a command of its own and it runs without approval, in this shape:\n\nnsit remember <<\047EOF\047\nRule: ...\nWhy: ...\nEOF\n\nNothing else in the same call: no other command (an echo after it is fine), no input file, no fallback. Send the rest of the work in a separate call."
    LOOK_UP = "Entries of the project memory come up by themselves where they apply. Reading the files in .memory/ whole brings rules for other parts of the project into this task. To look something up: nsit list <words or an id>. (Shown once: if the person asked to see the file itself, send this again.)"
    tool = F["tool_name"]
    if (tool == "Bash") bash(jdec(F["tool_input.command"]))
    else file_tool(tool)

    j = ""
    if (deny != "") j = "\"permissionDecision\":\"deny\",\"permissionDecisionReason\":\"" jenc(cut(deny, 4000)) "\""
    else {
        if (allow) j = "\"permissionDecision\":\"allow\",\"permissionDecisionReason\":\"project memory tool\""
        if (context != "") j = j (j != "" ? "," : "") "\"additionalContext\":\"" jenc(cut(context, 6000)) "\""
    }
    print (j != "" ? "{\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\"," j "}}" : "")
    if (check != "") print "CHECK " check
    if (breach != "") print "BREACH " breach
}

# --- shell commands ----------------------------------------------------------------------------------------

function bash(cmd,   k, s, x, i, hit, level, p, named, nn, peek, guess) {
    for (k = 1; k <= EN; k++) if (kind(k) == "lesson") {          # failed commands as word lists; parsed first
        shlex(ticks(field(k, "failed"))); s = main_seg()         # because shlex holds one result at a time
        FAILED[k] = s ? seg_text(s) : ""
    }
    shlex(cmd)
    if (memory_tool(cmd)) return
    write_targets(CWD)
    for (i = 1; i <= WT_N; i++) if (WT[i] ~ /^\.memory(\/|$)/) { deny = HANDS_OFF; return }

    for (level = 1; level <= 2; level++)                          # hard blocks first, then warnings
        for (k = 1; k <= EN; k++) {
            if (!enforcement(k) || (ENF_LEVEL == "block") != (level == 1)) continue
            hit = 0
            if (ENF_KIND == "edit") { for (i = 1; i <= WT_N; i++) if (glob_any(ENF_PAT, WT[i])) hit = 1 }
            else if (SH_FAIL) hit = loose_match(cmd, ENF_PAT)
            else for (s = 1; s <= SEG_N; s++) if (run_match(s, ENF_PAT)) hit = 1
            if (hit) { guard(k, SH_FAIL && ENF_KIND == "run"); return }
        }

    for (k = 1; k <= EN; k++) if (FAILED[k] != "")                 # a command a lesson says fails here
        for (s = 1; s <= SEG_N; s++) if (seg_text(s) == FAILED[k]) {
            p = ticks(field(k, "works")); if (p != "" && index(cmd, p)) break   # the fix itself may hold the failing command
            guess = field(k, "status") ~ /^unreviewed/             # paired by code, judged by nobody: stop it once only
            if (guess && seen("lesson:" E_id[k])) continue
            deny = "This failed here before (" E_id[k] "): " field(k, "failed") (field(k, "error") != "" ? "\nError then: " field(k, "error") : "") \
                "\nWhat works: " field(k, "works") "\nWhy: " field(k, "why") \
                (guess ? "\nShown once. If you do need the original command, send it again; if the lesson is wrong, end it: nsit end " E_id[k] " \"<why>\"" \
                       : "\nRun what works instead. If the cause has been fixed since, end the lesson first: nsit end " E_id[k] " \"<what changed>\"")
            return
        }

    for (s = 1; s <= SEG_N; s++) for (x = 2; x <= SEG[s, 0]; x++) {       # the files the command names
        if (SEG[s, x] ~ /^-/) continue
        p = relpath(SEG[s, x], CWD); if (p == "" || p == ".") continue
        if (p !~ /^\.memory(\/|$)/) named[++nn] = p
        else if (basename(SEG[s, 1]) != "git") peek = 1
    }
    if (peek && !seen("ledger")) { deny = LOOK_UP; return }
    for (i = 1; i <= nn; i++) context = context path_entries(named[i])               # entries tied to those files
    if (context != "") context = "Project memory for the files in this command:\n" context
}

function seg_text(s,   x, t) { t = ""; for (x = 1; x <= SEG[s, 0]; x++) t = t (x > 1 ? "\034" : "") SEG[s, x]; return t }

# The memory tool. A call that is nothing else (an echo of the exit status beside it is fine) needs no
# permission prompt; a command substitution anywhere shows up as one more command, so it cannot ride along.
# Wherever the tool appears, two things are the person's call and not the agent's: lifting a block, and
# ending a rule whose condition code can check. Their call is shown by quoting their words, which must stand
# in a message they wrote in this session. Returns 1 when the call is decided here.
function memory_tool(cmd,   s, r, x, prog, verb, used, id, u, k, ok, only) {
    if (SH_FAIL) return 0
    used = 0; only = 1
    for (r = 1; r <= RED_N; r++) if (RED_OP[r] != "<<<" && RED_FILE[r] != "/dev/null" && !(index(RED_OP[r], "&") && RED_FILE[r] ~ /^[0-9]$/)) only = 0
    for (s = 1; s <= SEG_N; s++) {
        prog = SEG[s, 1]; x = 2
        if (!SEG_BARE[s]) only = 0
        if (SEG[s, 0] > 1 && basename(SEG[s, 2]) == "nsit" && (prog in SH_SHELL)) x = 3
        else if (basename(prog) != "nsit") { if (!harmless(s)) only = 0; continue }
        if (SEG[s, x - 1] != "nsit" && SEG[s, x - 1] != bin) only = 0          # some other file that is called nsit
        verb = SEG[s, x]; used = 1
        id = SEG[s, x + 1]; u = (id in BY_ID) ? field(BY_ID[id], "until") : ""
        ok = person_quoted(s, x, cmd)
        if (verb == "end" && !ok && checkable(u)) {          # an empty branch looks merged to `git branch --merged`
            if (!(id in CHECKED)) { check = id; return 1 }
            deny = id " holds until: " u ". " unmet(u) " The rule lifts by itself when it does. Only the person can end it earlier: quote the words of theirs that say so, `nsit end " id " \"<their words>\"`."
            return 1
        }
        for (k = 1; k <= EN && !ok; k++) {
            if (!enforcement(k) || ENF_LEVEL != "block") continue
            if (((verb == "unblock" || verb == "end") && id == E_id[k]) || (verb == "remember" && index(cmd, "upersedes: " E_id[k]))) {
                deny = E_id[k] " is a block the person set. Only they can lift it. Quote the words of theirs, from this conversation, that say so: `nsit " (verb == "remember" ? "end" : verb) " " E_id[k] " \"<their words>\"`. If they have not said it, ask them; do not work around it."
                return 1
            }
        }
    }
    if (!used) return 0
    if (only) { allow = 1; return 1 }
    if (F["permission_mode"] == "bypassPermissions") return 0          # it runs as it is; the guards below still read it
    deny = ALONE
    return 1
}

# Does this call quote the person? The words after the entry id, or any double-quoted part of the command,
# count when they have 6 bytes or more and stand in one of the messages the person wrote in this session.
function person_quoted(s, x, cmd,   f, l, i, t, rest, a, b) {
    if (!SAID_READ) { f = scratch "/said"; SAID_READ = 1; while ((getline l < f) > 0) SAID = SAID "\n" l; close(f) }
    if (SAID == "") return 0
    t = ""; for (i = x + 2; i <= SEG[s, 0]; i++) t = t " " SEG[s, i]
    if (in_said(t)) return 1
    rest = cmd
    while ((a = index(rest, "\"")) > 0) {
        rest = substr(rest, a + 1); b = index(rest, "\""); if (!b) break
        if (in_said(substr(rest, 1, b - 1))) return 1
        rest = substr(rest, b + 1)
    }
    return 0
}

function in_said(t) { t = said_form(t); gsub(/^[ .,;:!?]+|[ .,;:!?]+$/, "", t); return length(t) >= 6 && index(SAID, t) > 0 }

# Beside the memory tool these change nothing: an echo of the exit status, `cat <<EOF |` in front, `| head -5` behind.
function harmless(s,   p, x) {
    p = SEG[s, 1]
    if (p == "echo" || p == "printf" || p == "true" || p == ":") return 1
    if (p != "cat" && p != "head" && p != "tail") return 0
    for (x = 2; x <= SEG[s, 0]; x++) if (SEG[s, x] !~ /^(-|[0-9]+$)/) return 0          # reading a file is another matter
    return 1
}

# --- file tools --------------------------------------------------------------------------------------------

function file_tool(tool,   p, k, text, key) {
    p = F["tool_input.file_path"]; if (p == "") p = F["tool_input.notebook_path"]
    p = relpath(jdec(p), CWD); if (p == "" || p == ".") return
    if (tool == "Read") {
        if (p ~ /^\.memory(\/|$)/) { if (!seen("ledger")) deny = LOOK_UP; return }
        context = path_entries(p)
        if (context != "") context = "Project memory for `" p "`:\n" context
        return
    }
    if (p ~ /^\.memory(\/|$)/) { deny = HANDS_OFF; return }
    # Nothing secret goes into the instruction files, whoever writes it.
    if (p ~ /(^|\/)CLAUDE(\.local)?\.md$/ || p ~ /^\.claude\/rules\//) {
        scrub_init(); text = ""
        for (key in F) if (key ~ /^tool_input\.(content|new_string|new_source|edits\.[0-9]+\.new_string)$/) text = text jdec(F[key]) "\n"
        if (scrub(text) != text) { deny = "This would write a secret into " p ". Keep where a secret lives, never its value."; return }
    }
    for (k = 1; k <= EN; k++) if (enforcement(k) && ENF_KIND == "edit" && glob_any(ENF_PAT, p)) { guard(k, 0); return }
    text = path_entries(p)
    if (text != "") deny = "Before you change `" p "`, the project memory has this for it:\n" text "Shown once. Take it into account and send the change again."
}

# --- shared ------------------------------------------------------------------------------------------------

function unmet(u) {
    return "That was checked just now and has not happened" (index(u, ", 0 ahead)") ? " (the branch had no commits of its own when the rule was made, so `git branch --merged` lists it already; it counts once its work is merged)" : "") "."
}

# An enforced entry matched. An entry with an end condition is verified by the caller first.
function guard(k, loose,   u) {
    u = field(k, "until")
    if (u != "" && !(E_id[k] in CHECKED)) { check = E_id[k]; return }
    deny = (ENF_LEVEL == "block" || ENF_BREACHES > 0 ? "Blocked by the project memory, " : "Stopped by the project memory, ") E_id[k] ": " E_title[k] \
        "\nWhy: " field(k, "why") "\nFrom: " field(k, "came from")
    if (u != "") deny = deny "\nIt holds until: " u ". " (checkable(u) ? unmet(u) " The rule lifts by itself when it does." : "If that has happened, run: nsit end " E_id[k] " \"<what shows it>\"")
    if (ENF_LEVEL == "block") deny = deny "\nThis is enforced. Do the task another way; if the rule is wrong, tell the person, only they can lift it."
    else { breach = E_id[k]; deny = deny (ENF_BREACHES > 0 ? "\nIt was broken before, so it is now a hard block." : "\nThis attempt is counted. A second one turns the rule into a hard block.") }
    if (loose) deny = deny "\n(The command could not be parsed, so it was matched loosely.)"
}

# Entries tied to path p that this agent has not been shown yet in this session; they are marked as shown.
function path_entries(p,   k, out) {
    out = ""
    for (k = 1; k <= EN; k++) if (scope(k) == "paths" && glob_any(SCOPE_ARG, p) && !seen(E_id[k])) out = out tell(k) "\n"
    return out
}

