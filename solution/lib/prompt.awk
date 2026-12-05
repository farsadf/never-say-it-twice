# UserPromptSubmit: what the project memory has to say about the person's message.
#
# Reading the message is left to Claude, in whatever language it is written. Code does what holds in every
# language: it brings up the entries for the paths and task words the message names, adds one fixed memory
# check, and keeps the person's words (scrubbed, for this session only) so that a later claim "the person said
# ..." can be checked against what they really wrote.
#
# stdin: the hook input as fields. Output: the hook's JSON answer, or nothing.

{ i = index($0, "\t"); F[substr($0, 1, i - 1)] = substr($0, i + 1) }

END {
    ROOT = ENVIRON["NSIT_ROOT"]; CWD = ENVIRON["NSIT_CWD"]; CWD_AS_GIVEN = ENVIRON["NSIT_CWD_AS_GIVEN"]
    msg = cut(jdec(F["prompt"]), 8000)
    if (msg ~ /^[ \t\n]*(<|$)/) exit                           # a system notice, not the person
    scrub_init(); msg = scrub(msg)
    jot("said", said_form(msg))
    ledger_load(ROOT "/.memory/MEMORY.md")
    words(msg, MW)

    say_recall(); say_check()

    print "{\"hookSpecificOutput\":{\"hookEventName\":\"UserPromptSubmit\",\"additionalContext\":\"" jenc(cut(CTX, 5000)) "\"}}"
}

# --- words -------------------------------------------------------------------------------------------------

# Does word set W hold w, or a longer or shorter form of it? ("release" finds "released", "släpp" finds
# "släppet"). Forms are told by a shared beginning of at least 4 bytes, so no language's endings are assumed.
function has_word(W, w,   p) {
    if (w in W) return 1
    if (length(w) < 4) return 0
    for (p in W) if (length(p) >= 4 && (index(p, w) == 1 || index(w, p) == 1)) return 1
    return 0
}

# How many of the words of text the message has.
function in_msg(text,   T, w, hit) { words(text, T); hit = 0; for (w in T) if (has_word(MW, w)) hit++; return hit }

# The file paths a text names, relative to the project root.
function paths_in(text, P,   n, a, i, t, c) {
    n = split(text, a, /[ \t\n]+/); c = 0
    for (i = 1; i <= n; i++) {
        t = a[i]; gsub(/^[`"'(<]+|[`"')>,;:.!?]+$/, "", t)
        if (t ~ /^[a-z]+:\/\// || t !~ /[A-Za-z0-9]/) continue
        if (!index(t, "/") && t !~ /[A-Za-z0-9_-]\.[A-Za-z][A-Za-z0-9]*$/) continue
        t = relpath(t, CWD); if (t != "" && t != ".") P[++c] = t
    }
    return c
}

# --- recall ------------------------------------------------------------------------------------------------

function say_recall(   k, sc, hit, i, n, a, np, P, T, w, body) {
    np = paths_in(msg, P); body = ""
    for (k = 1; k <= EN; k++) {
        sc = scope(k); hit = 0
        if (sc == "task") { n = split(SCOPE_ARG, a, ","); for (i = 1; i <= n; i++) { split("", T); if ((w = words(a[i], T)) && in_msg(a[i]) == w) hit = 1 } }
        else if (sc == "paths") for (i = 1; i <= np; i++) if (glob_any(SCOPE_ARG, P[i])) hit = 1
        if (hit && !seen(E_id[k])) body = body tell(k) "\n"
    }
    if (body != "") CTX = CTX "Project memory for what this message is about:\n" body "\n"
}

# --- the memory check --------------------------------------------------------------------------------------

# One fixed note on every message, the same whatever its language. Rules that end on someone's word (an Until
# that code cannot check) are named, so that Claude can tell whether this message is that word.
function say_check(   k, u, waiting, n) {
    waiting = ""; n = 0
    for (k = 1; k <= EN && n < 6; k++) {
        u = field(k, "until"); if (u == "" || checkable(u) || u ~ /^session/) continue
        waiting = waiting "- " E_id[k] ": " E_title[k] " (until: " u ")\n"; n++
    }
    CTX = CTX "Memory check, whatever language the person writes in. Do this first, before any other step of the work, " \
        "however long or busy the message is. Decide if the person, in this message:\n" \
        "- states a rule, decision, preference or correction that should hold beyond this task (a sentence inside a bigger request counts): record it with `nsit remember` now;\n" \
        "- says how something in this project fails and what gets past it (an error and its fix): record it now, with `nsit learn` when it names a failing and a working command, else `nsit remember`;\n" \
        "- says a kept rule was broken again: `nsit block <id>` (find the id with `nsit list <words>`);\n" \
        "- says a rule's condition has come true, or lifts a rule: `nsit end <id> \"<their exact words>\"`.\n" \
        (waiting != "" ? "Rules that end when someone says so:\n" waiting : "") \
        "What you do not record now is gone when this session ends. If none of this applies, do nothing about the memory."
}
