# PreToolUse: for one tool call, approve it, stop it, or add what the project memory says about it.
#
# stdin: the hook input as fields (fields.awk). Line 1 of the output is the hook's JSON answer (or empty).
# More lines are for the caller:
#   CHECK <id>    the answer depends on an entry with an end condition: verify it, then ask again
#   BREACH <id>   count one breach of this entry

{ i = index($0, "\t"); F[substr($0, 1, i - 1)] = substr($0, i + 1) }

END {
    ROOT = ENVIRON["NSIT_ROOT"]; CWD = ENVIRON["NSIT_CWD"]; CWD_AS_GIVEN = ENVIRON["NSIT_CWD_AS_GIVEN"]
    bin = ENVIRON["NSIT_BIN"]; scratch = ENVIRON["NSIT_SCRATCH"]; agent = ENVIRON["NSIT_AGENT"]
    n = split(ENVIRON["NSIT_CHECKED"], a, " "); for (i = 1; i <= n; i++) CHECKED[a[i]] = 1
    ledger_load(ROOT "/.memory/MEMORY.md")
    while ((getline l < (scratch "/shown")) > 0) SHOWN[l] = 1
    close(scratch "/shown")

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

function bash(cmd,   k, s, x, i, hit, level, p) {
    for (k = 1; k <= EN; k++) if (kind(k) == "lesson") {          # failed commands as word lists; parsed first,
        shlex(ticks(field(k, "failed")))                          # because shlex holds one result at a time
        for (s = SEG_N; s > 1 && SEG[s, 1] == "cd"; s--) ;
        FAILED[k] = SEG_N ? seg_text(s) : ""
    }
    shlex(cmd)
    if (memory_tool()) return
    write_targets(CWD)

    for (level = 1; level <= 2; level++)                          # hard blocks first, then warnings
        for (k = 1; k <= EN; k++) {
            if (!enforcement(k) || (ENF_LEVEL == "block") != (level == 1)) continue
            hit = 0
            if (ENF_KIND == "edit") { for (i = 1; i <= WT_N; i++) if (glob_any(ENF_PAT, WT[i])) hit = 1 }
            else if (SH_FAIL) hit = loose_match(cmd, ENF_PAT)
            else for (s = 1; s <= SEG_N; s++) if (run_match(s, ENF_PAT)) hit = 1
            if (hit) { guard(k, SH_FAIL && ENF_KIND == "run"); return }
        }

    for (k = 1; k <= EN; k++) if (FAILED[k] != "")                 # a command a lesson says fails here: stop it once
        for (s = 1; s <= SEG_N; s++) if (seg_text(s) == FAILED[k] && !seen("lesson:" E_id[k])) {
            deny = "This failed here before (" E_id[k] "): " field(k, "failed") (field(k, "error") != "" ? "\nError then: " field(k, "error") : "") \
                "\nWhat works: " field(k, "works") "\nWhy: " field(k, "why") \
                "\nShown once. If you do need the original command, send it again."
            return
        }

    for (s = 1; s <= SEG_N; s++) for (x = 2; x <= SEG[s, 0]; x++) {       # entries tied to files the command names
        if (SEG[s, x] ~ /^-/) continue
        p = relpath(SEG[s, x], CWD); if (p != "" && p != ".") context = context path_entries(p)
    }
    if (context != "") context = "Project memory for the files in this command:\n" context
}

function seg_text(s,   x, t) { t = ""; for (x = 1; x <= SEG[s, 0]; x++) t = t (x > 1 ? "\034" : "") SEG[s, x]; return t }

# Is this exactly one call of the memory tool, with nothing riding along? Then it needs no permission prompt.
# Lifting a block is the person's call: the tool is refused unless they asked for it in this session.
function memory_tool(   x, verb, k, ok) {
    if (SEG_N != 1 || SH_FAIL || SH_DYN || RED_N > 0 || !SEG_BARE[1]) return 0
    x = 2
    if (SEG[1, 1] == "sh" && SEG[1, 2] == bin) x = 3
    else if (SEG[1, 1] != "nsit" && SEG[1, 1] != bin) return 0
    verb = SEG[1, x]
    if ((verb == "unblock" || verb == "end") && (SEG[1, x + 1] in BY_ID)) {
        k = BY_ID[SEG[1, x + 1]]
        ok = ((getline l < (scratch "/unblock-ok")) > 0); close(scratch "/unblock-ok")
        if (enforcement(k) && ENF_LEVEL == "block" && !ok && (verb == "unblock" || field(k, "until") == "")) {
            deny = E_id[k] " is a block the person set. Only they can lift it: ask them, do not work around it."
            return 1
        }
    }
    allow = 1
    return 1
}

# --- file tools --------------------------------------------------------------------------------------------

function file_tool(tool,   p, k, text, key) {
    p = F["tool_input.file_path"]; if (p == "") p = F["tool_input.notebook_path"]
    p = relpath(jdec(p), CWD); if (p == "" || p == ".") return
    if (tool == "Read") {
        context = path_entries(p)
        if (context != "") context = "Project memory for `" p "`:\n" context
        return
    }
    # Nothing secret goes into the memory or the instruction files, whoever writes it.
    if (p ~ /^\.memory\// || p ~ /(^|\/)CLAUDE(\.local)?\.md$/ || p ~ /^\.claude\/rules\//) {
        scrub_init(); text = ""
        for (key in F) if (key ~ /^tool_input\.(content|new_string|new_source|edits\.[0-9]+\.new_string)$/) text = text jdec(F[key]) "\n"
        if (scrub(text) != text) { deny = "This would write a secret into " p ". Keep where a secret lives, never its value."; return }
    }
    for (k = 1; k <= EN; k++) if (enforcement(k) && ENF_KIND == "edit" && glob_any(ENF_PAT, p)) { guard(k, 0); return }
    text = path_entries(p)
    if (text != "") deny = "Before you change `" p "`, the project memory has this for it:\n" text "Shown once. Take it into account and send the change again."
}

# --- shared ------------------------------------------------------------------------------------------------

# An enforced entry matched. An entry with an end condition is verified by the caller first.
function guard(k, loose,   u) {
    u = field(k, "until")
    if (u != "" && !(E_id[k] in CHECKED)) { check = E_id[k]; return }
    deny = (ENF_LEVEL == "block" || ENF_BREACHES > 0 ? "Blocked by the project memory, " : "Stopped by the project memory, ") E_id[k] ": " E_title[k] \
        "\nWhy: " field(k, "why") "\nFrom: " field(k, "came from")
    if (u != "") deny = deny "\nIt holds until: " u ". If that has happened, run: nsit end " E_id[k] " \"<what shows it>\""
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

# Has this agent been shown this already? Records it as shown either way.
function seen(what,   key) {
    key = agent "\t" what
    if (key in SHOWN) return 1
    SHOWN[key] = 1; print key >> (scratch "/shown"); close(scratch "/shown")
    return 0
}
