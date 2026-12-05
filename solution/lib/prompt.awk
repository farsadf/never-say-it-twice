# UserPromptSubmit: what the project memory has to say about the person's message.
#
# stdin: the hook input as fields. Line 1 of the output is the hook's JSON answer (or empty); a line
# "BLOCK <id>" asks the caller to turn that entry into a hard block.
#
#   recall   entries tied to a task or a path the message names are shown, once per session
#   again    "I told you", "third time": the rule it is about becomes a hard block
#   over     "the redesign is merged now": the rule waiting for that is pointed out, and noted to be ended
#   keep     a sentence that sounds like a lasting instruction is pointed out; a strong one is also noted,
#            so that it is kept at the end of the turn even if the agent does not record it
#
# All of it works on plain words. No pattern is ever built from the message.

{ i = index($0, "\t"); F[substr($0, 1, i - 1)] = substr($0, i + 1) }

END {
    ROOT = ENVIRON["NSIT_ROOT"]; CWD = ENVIRON["NSIT_CWD"]; CWD_AS_GIVEN = ENVIRON["NSIT_CWD_AS_GIVEN"]
    msg = cut(jdec(F["prompt"]), 8000)
    if (msg ~ /^[ \t\n]*(<|$)/) exit                           # a system notice, not the person
    scrub_init(); msg = scrub(msg); gsub(/\t/, " ", msg); low = tolower(msg)
    ledger_load(ROOT "/.memory/MEMORY.md")
    words(msg, MW)
    gsub(/[.!?][ \t]+/, "&\n", msg); NS = split(msg, S, /\n+/)

    say_recall(); say_again(); say_over(); say_unblock(); say_keep()

    print (CTX != "" ? "{\"hookSpecificOutput\":{\"hookEventName\":\"UserPromptSubmit\",\"additionalContext\":\"" jenc(cut(CTX, 5000)) "\"}}" : "")
    for (id in BLOCK) print "BLOCK " id
}

# --- words -------------------------------------------------------------------------------------------------

# Does word set W hold w, in any of its forms? ("release" finds "released", "releasing", "releases")
function has_word(W, w,   p) {
    if (length(w) > 4) sub(/(ing|ed|es|s|e)$/, "", w)
    for (p in W) if (index(p, w) == 1) return 1
    return 0
}

# How many of the words of text the message has.
function in_msg(text,   T, w, hit) { words(text, T); hit = 0; for (w in T) if (has_word(MW, w)) hit++; return hit }

# The file paths a text names, relative to the project root. strict: only what is clearly a path.
function paths_in(text, P, strict,   n, a, i, t, c, ticked, m, b) {
    n = split(text, a, /[ \t\n]+/); c = 0
    for (i = 1; i <= n; i++) {
        t = a[i]; ticked = (t ~ /^`/)
        gsub(/^[`"'(<]+|[`"')>,;:.!?]+$/, "", t)
        if (t ~ /^[a-z]+:\/\// || t !~ /[A-Za-z0-9]/) continue
        if (!index(t, "/") && (t !~ /[A-Za-z0-9_-]\.[A-Za-z][A-Za-z0-9]*$/ || (strict && !ticked))) continue      # "e.g", "Node.js"
        m = split(t, b, "/")
        if (strict && !ticked && m == 2 && t !~ /[.*]/ && b[2] != "") continue        # "and/or", "client/server"
        t = relpath(t, CWD); if (t != "" && t != ".") P[++c] = t
    }
    return c
}

# --- recall ------------------------------------------------------------------------------------------------

function say_recall(   k, sc, hit, i, n, a, np, P, T, w, body) {
    np = paths_in(msg, P, 0); body = ""
    for (k = 1; k <= EN; k++) {
        sc = scope(k); hit = 0
        if (sc == "task") { n = split(SCOPE_ARG, a, ","); for (i = 1; i <= n; i++) { split("", T); if ((w = words(a[i], T)) && in_msg(a[i]) == w) hit = 1 } }
        else if (sc == "paths") for (i = 1; i <= np; i++) if (glob_any(SCOPE_ARG, P[i])) hit = 1
        if (hit && !seen(E_id[k])) body = body tell(k) "\n"
    }
    if (body != "") CTX = CTX "Project memory for what this message is about:\n" body "\n"
}

# --- again -------------------------------------------------------------------------------------------------

# How well the message fits entry k (0..1): by the words of its title, or by the command or path it guards.
function fits(k,   T, n, h, score) {
    split("", T); n = words(E_title[k], T); h = in_msg(E_title[k]); score = (h >= 2 && h / n >= 0.4) ? h / n : 0
    if (enforcement(k)) { split("", T); n = words(ENF_PAT, T); h = in_msg(ENF_PAT); if (n && h / n >= 0.6 && h / n > score) score = h / n }
    return score
}

function say_again(   k, s, best, bestk) {
    if (low !~ /i (already |just |have |had |'ve )?(told|asked|said)|(as|like) i said|how many times|(second|third|fourth|last) time|once again|yet again|not again|(did|done|happened|doing) (it|this|that) again|you (ran|did|wrote|broke|made|put|used|still|keep|kept|have|'ve|[a-z]+ed) [^.?!]*again|keep (doing|breaking|ignoring|forgetting)/) return
    best = 0
    for (k = 1; k <= EN; k++) if (kind(k) != "lesson" && (s = fits(k)) > best) { best = s; bestk = k }
    if (!best) {                                               # nothing kept fits: the agent is asked to keep it
        CTX = CTX "The person says an instruction was ignored before. Record it now with `nsit remember`, with an `Enforce: block run <command words>` or `Enforce: block edit <path glob>` line if a command or a path can be named, so that it cannot happen again.\n\n"
        return
    }
    k = bestk
    if (!enforcement(k)) CTX = CTX "The person says this rule was broken again:\n" tell(k) "\nMake it enforceable now: send it again with `nsit remember`, an `Enforce: block run <command words>` or `Enforce: block edit <path glob>` line, and `Supersedes: " E_id[k] "`.\n\n"
    else {
        if (ENF_LEVEL == "warn") BLOCK[E_id[k]] = 1
        CTX = CTX "The person says this rule was broken again. It is a hard block from now on:\n" tell(k) "\n\n"
    }
}

# --- over --------------------------------------------------------------------------------------------------

function say_over(   k, u, i, s, U, SW, w, hit) {
    for (k = 1; k <= EN; k++) {
        u = tolower(field(k, "until")); if (u == "" || u ~ /^(date|session) /) continue
        gsub(/\(tip was [^)]*\)/, "", u)
        split("", U); words(u, U)
        split("merged merge branch tag exists gone done finished complete completed over ends ended", SW, " "); for (i in SW) delete U[SW[i]]
        for (i = 1; i <= NS; i++) {
            s = " " tolower(S[i]) " "; gsub(/[.,;:!()"]/, " ", s)
            if (s ~ /\?|n't| (until|till|when|once|after|before|if|unless|not|yet|will|should|going|whether|maybe) /) continue
            if (s !~ /(merged|shipped|launched|released|landed|finished|completed|deployed|closed|removed|deleted|lifted| done| over| live| ended| gone| passed)[ .,!]/) continue
            split("", SW); words(s, SW); hit = 0
            for (w in U) if (has_word(SW, w)) hit = 1
            if (!hit) continue
            jot("pending", "end\t" E_id[k] "\tthe person said: \"" trim(S[i]) "\"")
            jot("unblock-ok", E_id[k])                             # their word is enough to end it
            CTX = CTX E_id[k] " holds until: " field(k, "until") ". The person now says: \"" trim(S[i]) "\" If that means it has happened, end the rule before you go on: `nsit end " E_id[k] " \"<their words>\"`.\n" tell(k) "\n\n"
            break
        }
    }
}

# --- unblock -----------------------------------------------------------------------------------------------

function say_unblock(   k, body) {
    # Lifting a block is the person's call. Any sign of it in their words opens the door for this session;
    # without one, the agent cannot end, unblock or replace a blocked rule (see pretool.awk).
    if (low ~ /unblock|no longer|any ?more|forget|drop|remove|lift|allowed|you can|fine to|is fine|go ahead|ignore|cancel|undo|scrap|is off|is over|n't apply|not apply|not needed|obsolete|outdated|changed (my|our) mind|back to/) jot("unblock-ok", "asked")
    if (low !~ /unblock|(lift|remove|drop) (the|that|this) (block|rule)/) return
    body = ""
    for (k = 1; k <= EN; k++) if (enforcement(k) && ENF_LEVEL == "block") body = body tell(k) "\n"
    if (body != "") CTX = CTX "The person asks to lift a block. In force now:\n" body "Lift only the one they mean: `nsit unblock <id>`.\n\n"
}

# --- keep --------------------------------------------------------------------------------------------------

function say_keep(   i, s, l, strong, noted, first, k, known, at, rule, why, u, np, P, sc, rel) {
    LEADIN = "^(ok(ay)?[, ]+|oh[, ]+|also[, ]+|and[, ]+)?((just )?(a |one )?(quick |small |side |more |last |important )*(note|thing|reminder|heads[ -]up|fyi|btw|by the way|update|request)|important)[^:]*: +"
    noted = 0; first = ""
    for (i = 1; i <= NS && noted < 3; i++) {
        s = trim(S[i]); l = " " tolower(s) " "; gsub(/[.,;:!()"]/, " ", l)      # same length as s: positions carry over
        if (length(s) < 12 || length(s) > 400 || index(s, "?")) continue
        # Strong: wording that only makes sense for a lasting rule. These are kept by code if nobody records them.
        # Weak ("remember to", "don't", "must"): often about this one task, so the agent is asked and code keeps nothing.
        strong = l ~ /from now on|going forward|from here on|in (the )?future|we('ve| have)? (agreed|decided)|i('ve| have)? decided|let's agree|for future reference|as a rule|leave .* alone|hands off|(don't|do not|never) touch|^ (always|do not ever|don't ever) |^ never [^m]|(don't|do not|never|nobody|no one) .* until /
        if (!strong && l !~ / (always|never|remember|keep in mind|must|mustn't|don't|do not|prefer|instead of|rather than|no longer|is now|are now|we use|we switched|we moved|we migrated|stop using|not allowed|only use|make sure|until|changed|renamed|replaced|deprecated|switched) / && l !~ / (is|are|it's|that's|we're) .* now /) continue
        known = 0; for (k = 1; k <= EN; k++) if (similar(s, E_title[k]) >= 0.8) known = 1
        if (known) continue
        if (first == "") first = s
        if (!strong) continue

        rule = s; why = "not stated"                           # "<lead-in>: <rule> because <why>", "<rule> until <condition>"
        if (match(tolower(rule), LEADIN)) rule = toupper(substr(rule, RLENGTH + 1, 1)) substr(rule, RLENGTH + 2)
        if (match(l, / (because|since|so that|otherwise) /)) { rule = trim(substr(s, 1, RSTART - 2)); why = trim(substr(s, RSTART + RLENGTH - 1)) }
        u = ""; at = index(tolower(rule), " until "); if (at) { u = substr(rule, at + 7); sub(/[.,;!]+$/, "", u) }
        np = paths_in(s, P, 1); sc = ""
        for (k = 1; k <= np; k++) sc = sc (k > 1 ? ", " : "") P[k]
        jot("pending", "remember\tRule: " rule "\tWhy: " why "\tCame from: the user, in chat: \"" s "\"\tApplies to: " (sc != "" ? sc : "whole project") \
            (u != "" ? "\tUntil: " u : "") "\tSupersedes: none\tStatus: unreviewed (kept by code: the agent did not record it)")
        noted++
    }
    if (first == "") return
    rel = related()
    CTX = CTX "This message may state something to keep (a rule, decision, preference or correction):\n> " first \
        "\nIf it should hold beyond this one task, record it with `nsit remember` before you start: their words, the reason they gave, where it applies.\n" \
        (rel != "" ? "It may replace what is already kept:\n" rel "If it does, name that in `Supersedes:` (the entry id, or the line as it is written).\n" : "")
}

# What is already kept that the message seems to be about: the best-fitting entry and lines of CLAUDE.md.
function related(   k, s, best, bestk, line, fence, t, T, n, h, out, file) {
    out = ""; best = 0; fence = 0; file = ROOT "/CLAUDE.md"
    for (k = 1; k <= EN; k++) if (kind(k) != "lesson" && (s = fits(k)) > best) { best = s; bestk = k }
    if (best) out = tell(bestk) "\n"
    while ((getline line < file) > 0) {
        if (line ~ /^[ \t]*```/) fence = !fence
        if (fence || line !~ /^[ \t]*[-*+][ \t]/ || index(line, ".memory/")) continue
        t = line; sub(/^[ \t]*[-*+][ \t]+/, "", t); split("", T); n = words(t, T); h = in_msg(t)
        if (n && h >= 2 && h / n >= 0.5) out = out "- CLAUDE.md line: \"" trim(t) "\"\n"
    }
    close(file)
    return out
}
