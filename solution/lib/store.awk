# Every change to the store. NSIT_OP says which; the caller holds the lock and moves the ".new" files into place.
#
#   add      keep a rule, decision or lesson given as "Label: value" lines on stdin
#   end      NSIT_ID has ended (NSIT_NOTE is the evidence): move it to the archive
#   level    set how NSIT_ID is enforced: NSIT_NOTE is "block", "warn" or "off"
#   breach   NSIT_ID was broken once more; a warned rule becomes a block on its second breach
#   rename   the path NSIT_ID is now NSIT_NOTE: follow it in the ledger and in CLAUDE.md
#   tidy     scrub what is already on disk; drop exact duplicate bullet lines from CLAUDE.md
#
# Prints what happened, for the caller to show. Exit 2: refused, nothing written.

BEGIN {
    op = ENVIRON["NSIT_OP"]; id = ENVIRON["NSIT_ID"]; note = ENVIRON["NSIT_NOTE"]; today = ENVIRON["NSIT_TODAY"]
    root = ENVIRON["NSIT_ROOT"]; store = root "/.memory"
    ledger = store "/MEMORY.md"; archive = store "/ARCHIVE.md"; claude = root "/CLAUDE.md"
    n = split("rule|decision|why|came from|applies to|until|enforce|supersedes|failed|error|works|status", a, "|")
    for (i = 1; i <= n; i++) KNOWN[a[i]] = 1
    scrub_init(); ledger_load(ledger); claude_load()
    ledger_was = ledger_text(); rc = 0
    if (op == "end") end_entry(id, note)
    else if (op == "level") set_level(id, note)
    else if (op == "breach") breach(id)
    else if (op == "rename") rename_path(id, note)
    else if (op == "tidy") tidy()
    if (op != "add") { finish(); exit rc }
}

# add: a line that does not start with a known label continues the value before it.
{
    line = $0; sub(/\r$/, "", line)
    c = index(line, ":"); label = c ? tolower(trim(substr(line, 1, c - 1))) : ""
    if (label in KNOWN) { cur = label; IN[cur] = trim(substr(line, c + 1)) }
    else if (cur != "" && trim(line) != "") IN[cur] = IN[cur] " " trim(line)
}

END { if (op == "add") { add(); finish() } exit rc }

function refuse(msg) { print "Not kept: " msg; rc = 2 }

function finish() {
    if (rc != 0) return
    if (ledger_text() != ledger_was) { printf "%s", ledger_text() > (ledger ".new"); close(ledger ".new") }
    if (arch_add != "") {
        while ((getline line < archive) > 0) arch_old = arch_old line "\n"
        close(archive)
        if (arch_old == "") arch_old = "# Archive\n\nEntries that ended, were replaced or were retired, with the date and the evidence.\n"
        printf "%s\n%s", arch_old, arch_add > (archive ".new"); close(archive ".new")
    }
    if (claude_changed) { for (i = 1; i <= CN; i++) if (!(i in CDEL)) print CL[i] > (claude ".new"); close(claude ".new") }
}

# --- add ---------------------------------------------------------------------------------------------------

function add(   k, what, title, prefix, sec, missing, why, from, applies, until, enf, sup, best, bestk, s, old, newid, text, said, at, attext) {
    for (k in IN) IN[k] = trim(scrub(IN[k]))
    what = ("failed" in IN || "works" in IN) ? "lesson" : (("decision" in IN) ? "decision" : "rule")
    why = IN["why"]; from = IN["came from"]; applies = IN["applies to"]; sup = IN["supersedes"]

    if (what == "lesson") {
        gsub(/`/, "", IN["failed"]); gsub(/`/, "", IN["works"])
        if (IN["failed"] == "") missing = missing " Failed:"
        if (IN["works"] == "") missing = missing " Works:"
        title = "`" IN["failed"] "` fails here; use `" IN["works"] "`"
        if (from == "") from = "this session: the command failed, then the fix worked"
        if (applies == "") applies = "whole project"
        if (sup == "") sup = "none"
    } else {
        title = IN[what]
        if (title == "") missing = missing " Rule: (or Decision:)"
        if (from == "") missing = missing " Came from:"
        if (applies == "") missing = missing " Applies to:"
        if (sup == "") missing = missing " Supersedes:"
    }
    if (why == "") missing = missing " Why:"
    if (missing != "") return refuse("these lines are missing:" missing ". An entry must say why, where it came from and where it applies.")

    applies = norm_scope(applies)
    if (applies == "?") return refuse("Applies to: must be `whole project`, one or more path globs (src/api/**, docs/*.md), or `task: word, word`.")
    # "... until the redesign is merged": the end condition is in the words even when no Until line was given.
    if (IN["until"] == "" && what != "lesson" && (s = index(tolower(title " | " from), " until "))) {
        IN["until"] = substr(title " | " from, s + 7); sub(/[.,;:"|)].*$/, "", IN["until"])
    }
    until = norm_until(IN["until"]); if (rc) return
    enf = norm_enforce(IN["enforce"], applies); if (rc) return
    if (enf == "" && what == "rule" && (s = narrow_guard(title)) != "") enf = norm_enforce("warn " s, applies)
    if (enf == "" && what == "rule" && applies ~ /^`/ && hands_off(title)) enf = norm_enforce("warn edit", applies)
    if (from ~ /^["\047]/) from = "the user, in chat: " from                # a bare quote: say whose words they are
    if (from !~ /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) from = from " (recorded " today ")"
    title = cut(title, 240)

    # What it replaces: an entry id, an entry's wording, or a line in CLAUDE.md.
    old = 0; at = 0; best = 0
    if (tolower(sup) != "none") {
        if (sup in BY_ID) old = BY_ID[sup]
        else for (k = 1; k <= EN; k++) if ((length(sup) >= 8 && index(tolower(E_title[k]), tolower(sup))) || similar(sup, E_title[k]) >= 0.8) { old = k; break }
        if (!old && (at = claude_find(sup))) attext = sup
    } else {
        # Same thing again, or a clash with what is already kept?
        for (k = 1; k <= EN; k++) {
            if (what == "lesson") s = (kind(k) == "lesson" && ticks(field(k, "failed")) == IN["failed"]) ? 1 : 0
            else s = (kind(k) == "lesson") ? 0 : similar(title, E_title[k])
            if (s > best) { best = s; bestk = k }
        }
        if (best >= 0.8 && !clash(title, E_title[bestk])) {
            print "Already kept as " E_id[bestk] ": \"" E_title[bestk] "\". Nothing added. To change it, send it again with `Supersedes: " E_id[bestk] "`."
            return
        }
    }
    # Not named (or the name matched nothing), but plainly an update of something kept: it replaces that. A block
    # is never replaced this way; that takes the person's word (see pretool.awk).
    if (!old && !at && what != "lesson")
        for (k = 1; k <= EN && !old; k++) if (kind(k) != "lesson" && updates(title, E_title[k]) && !(enforcement(k) && ENF_LEVEL == "block")) old = k
    # The line of CLAUDE.md to repair: where the replaced entry is written, or a line the new text plainly updates,
    # also when the agent named only an entry (a lesson, say) and left the instruction file contradicting it.
    if (old && field(old, "written in") != "" && (at = claude_find(E_title[old]))) attext = E_title[old]
    if (!at && what != "lesson")
        for (k = 1; k <= CN && !at; k++) if (bullet(k) != "" && updates(title, bullet(k))) { at = k; attext = bullet(k) }
    if (!old && !at && best >= 0.5) return refuse("it is close to " E_id[bestk] ": \"" E_title[bestk] "\". If it replaces that entry, send it again with `Supersedes: " E_id[bestk] "`. If both hold, word this one so the difference is clear.")
    if (!old && !at && tolower(sup) != "none") said = " Nothing matched the Supersedes text, so nothing was replaced."

    prefix = (what == "lesson") ? "L" : (what == "decision" ? "D" : "R")
    sec = (what == "lesson") ? "Lessons" : (what == "decision" ? "Decisions" : "Rules")
    newid = next_id(prefix, archive)

    text = "### " newid ": " title "\n"
    if (what == "lesson") {
        text = text "- Failed: `" IN["failed"] "`\n"
        if (IN["error"] != "") text = text "- Error: " cut(IN["error"], 200) "\n"
        text = text "- Works: `" IN["works"] "`\n"
    }
    text = text "- Why: " why "\n- Came from: " from "\n- Applies to: " applies "\n"
    if (until != "") text = text "- Until: " until "\n"
    if (enf != "") text = text "- Enforced: " enf "\n"
    if (old) {
        text = text "- Supersedes: " E_id[old] " (archived " today ")\n"
        arch_add = arch_add entry_text(old) "- Ended: " today ", replaced by " newid "\n"
        ledger_drop(old)
    }
    if (at) {
        if (!old) text = text "- Supersedes: CLAUDE.md line \"" cut(trim(CL[at]), 160) "\"\n"
        claude_put(at, attext, title)
        text = text "- Written in: CLAUDE.md\n"
    }
    if (IN["status"] != "") text = text "- Status: " IN["status"] "\n"
    ledger_add(sec, text)

    print "Kept as " newid " in .memory/MEMORY.md." (enf != "" ? " Guard: " enf "." : "") (old ? " It replaces " E_id[old] ", now in the archive." : "") (at ? " The line in CLAUDE.md was replaced in place." : "") said
}

# A prohibition narrow enough to enforce as written: "Never run `npm install`", "Do not edit `src/gen/**`; it
# is generated". Returns "run <words>" or "edit <glob>", or "" when the sentence says more than that (a
# condition, a qualifier after the literal): a guard must never be wider than the rule it stands for.
function narrow_guard(text,   a, b, head, lit, rest) {
    a = index(text, "`"); if (!a) return ""
    head = tolower(substr(text, 1, a - 1)); rest = substr(text, a + 1)
    b = index(rest, "`"); if (!b) return ""
    lit = trim(substr(rest, 1, b - 1)); rest = substr(rest, b + 1)
    if (lit == "" || lit ~ /^-/ || rest !~ /^[ \t]*($|[.,;:(]|until )/) return ""
    GUARD_REST = rest; sub(/^[ \t.,;:(]+/, "", GUARD_REST); sub(/[ \t.)]+$/, "", GUARD_REST)        # what the sentence adds after the literal
    if ((" " tolower(text) " ") ~ / (unless|except|if|when|before|after|without|while|only|again) /) return ""
    if (head ~ /^(never|do not|don't|dont|stop|avoid)( ever)? (run|running|use|using|execute|call|invoke)( the)?( command)? *$/) return "run " lit
    if (lit !~ /[ \t]/ && head ~ /^(never|do not|don't|dont|stop|avoid)( ever)? (edit|editing|touch|touching|modify|modifying|change|changing|write to|delete|remove)( (the|any|anything|files?|in|under|inside|folder|directory))* *$/) return "edit " lit
    return ""
}

# Does a rule for certain paths say "do not change them", whole and without a condition? ("Leave the pricing
# page alone", "Do not edit anything under src/gen".) Then its paths are guarded even with no Enforce line.
# "Do not change the public API in src/api" is not that: it forbids one kind of change, not every edit.
function hands_off(text,   t, w) {
    t = " " tolower(text) " "; gsub(/[(),;:!?"]|\. /, " ", t)
    if (t ~ / (unless|except|if|when|before|after|without|while|only) /) return 0
    if (t ~ / (leave|keep) .* (alone|untouched|as is|as it is) / || t ~ / (hands off|off limits|off-limits|frozen|read-only) /) return 1
    if (!sub(/^ (please )?(never|do not|don't|dont) (ever )?(edit|touch|modify|change|alter|rewrite|refactor) /, " ", t)) return 0
    sub(/^ (anything|any files?|any code|files|code) /, " ", t); sub(/^ (in|under|inside|within) /, " ", t)
    split(t, w, " ")
    return index(w[1], "/") || index(w[1], "`") || t ~ /^ (the|this|that|any|our) ([^ ]+ )?([^ ]+ )?(page|pages|folder|directory|dir|file|files|module|package|component|screen|section) /
}

# Does a new text update an old one? The same sentence around another literal ("Run tests with `npm test`" ->
# "Run tests with `pnpm test`"), or a text that names the old literal and covers most of the old words.
function updates(new, oldtext,   lit, a, b) {
    lit = ticks(oldtext); if (lit == "" || lit == ticks(new)) return 0
    a = new; b = oldtext; gsub(/`[^`]*`/, " ", a); gsub(/`[^`]*`/, " ", b)
    return similar(a, b) >= 0.8 || (index(new, "`" lit "`") && overlap(oldtext, new) >= 0.6)
}

# Do two alike texts say different things? (a negation on one side only, or different literals or numbers)
function clash(a, b,   na, nb) {
    na = (" " tolower(a) " ") ~ /[ ,](not|never|no|without|stop)[ ,]|n't/; nb = (" " tolower(b) " ") ~ /[ ,](not|never|no|without|stop)[ ,]|n't/
    if (na != nb) return 1
    if (ticks(a) != ticks(b)) return 1
    gsub(/[^0-9]+/, " ", a); gsub(/[^0-9]+/, " ", b)
    return trim(a) != trim(b)
}

function norm_scope(v,   n, a, i, item, out) {
    gsub(/`/, "", v); v = trim(v)
    if (tolower(v) ~ /^(the )?(whole|entire) (project|repo)|^everywhere|^all$|^global/) return "whole project"
    if (tolower(v) ~ /^tasks?:/) return "task: " trim(substr(v, index(v, ":") + 1))
    n = split(v, a, /[ \t]*,[ \t]*/); out = ""
    for (i = 1; i <= n; i++) {
        item = trim(a[i]); if (item == "") continue
        if (item ~ /[ \t]/) return "?"
        if (index(item, root "/") == 1) item = substr(item, length(root) + 2)
        sub(/^\.?\//, "", item)
        out = out (out == "" ? "" : ", ") "`" item "`"
    }
    return out == "" ? "?" : out
}

# "merged <branch>", "tag <name>", "date YYYY-MM-DD", "exists <path>", "gone <path>", "session", or free text
# (free text ends only when someone says so). A branch name is bound to a real branch when exactly one fits.
function norm_until(v,   a, n, w, br) {
    gsub(/`/, "", v); v = trim(v)
    if (v == "") return ""
    n = split(v, a, " "); w = tolower(a[1])
    if (w == "session") return "session (ends when this session does)"
    if (w == "date") { if (a[2] !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) { refuse("Until: date needs YYYY-MM-DD."); return "" } return "date " a[2] }
    if (w == "merged" && n >= 2) { br = find_branch(a[2]); return br != "" ? br : "merged `" a[2] "`" }
    if ((w == "tag" || w == "exists" || w == "gone") && n >= 2) return w " `" a[2] "`"
    if (tolower(v) ~ /merge/ && (br = find_branch(v)) != "") return br
    return v
}

# The one local branch a text names, by full name or by its last part ("feature/redesign" for "redesign"),
# as an Until value. NSIT_BRANCHES has one "name<TAB>tip<TAB>commits ahead" line per branch. The tip is kept
# so that a branch with nothing on it yet does not count as merged.
function find_branch(text,   n, br, i, f, p, c, last, hit, hits) {
    n = split(ENVIRON["NSIT_BRANCHES"], br, "\n"); text = tolower(text); hits = 0
    for (i = 1; i <= n; i++) {
        if (split(br[i], f, "\t") < 3) continue
        c = split(f[1], p, "/"); last = tolower(p[c])
        if (tolower(f[1]) == text) { hit = i; hits = 1; break }
        if (index(text, tolower(f[1])) || (length(last) >= 4 && index(text, last))) { hit = i; hits++ }
    }
    if (hits != 1) return ""
    split(br[hit], f, "\t")
    return "merged `" f[1] "` (tip was " f[2] ", " f[3] " ahead)"
}

# "block run <words>", "block edit [globs]", "warn run <words>", "warn edit [globs]"
function norm_enforce(v, applies,   a, n, pat) {
    gsub(/`/, "", v); v = trim(v)
    if (v == "" || tolower(v) == "no" || tolower(v) == "none") return ""
    n = split(v, a, " "); a[1] = tolower(a[1]); a[2] = tolower(a[2])
    if ((a[1] != "block" && a[1] != "warn") || (a[2] != "run" && a[2] != "edit")) { refuse("Enforce: must be `block run <command words>`, `block edit <path glob>`, `warn run ...` or `warn edit ...`."); return "" }
    pat = v; sub(/^[^ \t]+[ \t]+[^ \t]+[ \t]*/, "", pat)
    if (a[2] == "edit" && pat == "") { pat = ticks(applies); gsub(/,/, ", ", pat) }
    if (pat == "" || (a[2] == "run" && pat ~ /^-/)) { refuse("Enforce: " a[1] " " a[2] " needs " (a[2] == "run" ? "the command words, program first (npm install|i)." : "a path glob, here or in Applies to.")); return "" }
    return enforced_value(a[1], a[2], pat, 0, today)
}

# --- other changes -----------------------------------------------------------------------------------------

function need(id,   line, gone) {
    if (id in BY_ID) return BY_ID[id]
    while ((getline line < archive) > 0) if (index(line, "### " id ": ") == 1) gone = 1
    close(archive)
    refuse(gone ? id " has ended already; it is in .memory/ARCHIVE.md." : "there is no entry " id ".")
    return 0
}

function end_entry(id, why,   k, at) {
    k = need(id); if (!k) return
    arch_add = entry_text(k) "- Ended: " today (why != "" ? ", " scrub(why) : "") "\n"
    if (field(k, "written in") != "" && (at = claude_find(E_title[k]))) claude_put(at, E_title[k], "")
    ledger_drop(k)
    print id " ended and moved to .memory/ARCHIVE.md: " E_title[k]
}

function set_level(id, level,   k) {
    k = need(id); if (!k) return
    if (!enforcement(k)) return refuse(id " has no guard to switch. Send the rule again with an `Enforce:` line and `Supersedes: " id "`.")
    if (level == "off") { ledger_set(k, "Enforced", "no (unblocked " today "; was " ENF_LEVEL " " ENF_KIND " `" ENF_PAT "`)"); print id " is no longer enforced."; return }
    ledger_set(k, "Enforced", enforced_value(level, ENF_KIND, ENF_PAT, ENF_BREACHES, today))
    print id " is now enforced as: " level " " ENF_KIND " `" ENF_PAT "`"
}

function breach(id,   k) {
    k = need(id); if (!k || !enforcement(k)) return
    ENF_BREACHES++
    ledger_set(k, "Enforced", enforced_value((ENF_BREACHES >= 2) ? "block" : ENF_LEVEL, ENF_KIND, ENF_PAT, ENF_BREACHES, today))
}

# A path moved. Where it stands in backticks it is rewritten; the person's quoted words are left as they were.
function rename_path(old, new,   i, n) {
    n = 0
    for (i = 1; i <= LN; i++) if (LL[i] !~ /^- Came from:/) n += swap_path(LL, i, old, new)
    for (i = 1; i <= CN; i++) if (swap_path(CL, i, old, new)) { n++; claude_changed = 1 }
    if (n) print "Followed a rename: `" old "` is now `" new "` (" n " line(s) updated)."
}

function swap_path(A, i, old, new,   s, out, at, c, hit) {
    s = A[i]; out = ""; hit = 0
    while ((at = index(s, "`" old)) > 0) {
        c = substr(s, at + length(old) + 1, 1)
        if (c == "/" || c == "`") { out = out substr(s, 1, at) new; hit = 1 } else out = out substr(s, 1, at + length(old))
        s = substr(s, at + length(old) + 1)
    }
    A[i] = out s
    return hit
}

function tidy(   before, after, i, k, seen, dropped, line, g, known, next_n, pat) {
    before = ledger_text(); after = scrub(before)
    if (after != before) { LN = split(after, LL, "\n"); ledger_index(); print "Removed a secret from .memory/MEMORY.md." }
    before = ""; while ((getline line < archive) > 0) before = before line "\n"
    close(archive); after = scrub(before)
    if (after != before) { printf "%s", after > (archive ".new"); close(archive ".new") }

    dropped = 0; next_n = substr(next_id("R", archive), 2) + 0
    for (i = 1; i <= CN; i++) {
        line = bullet(i); if (length(line) < 10) continue
        if (line in seen) { CDEL[i] = 1; dropped++; claude_changed = 1; continue }
        seen[line] = 1

        # A line that forbids one command or one path outright is enforced from here on. One that was adopted
        # before and has ended since (it is in the archive) stays ended.
        g = narrow_guard(line)
        if (g == "" || length(line) > 240 || index(after, ": " line "\n")) continue
        known = 0; for (k = 1; k <= EN; k++) if (similar(E_title[k], line) >= 0.8) known = 1
        if (known) continue
        pat = substr(g, index(g, " ") + 1)
        ledger_add("Rules", "### R" next_n++ ": " line "\n- Why: " (GUARD_REST != "" ? GUARD_REST : "CLAUDE.md gives no reason") \
            "\n- Came from: CLAUDE.md, a line of the project's own instructions (adopted " today ")\n- Applies to: " (g ~ /^edit/ ? "`" pat "`" : "whole project") \
            "\n- Enforced: " enforced_value("warn", substr(g, 1, index(g, " ") - 1), pat, 0, today) "\n- Written in: CLAUDE.md\n")
        print "Now enforced, from CLAUDE.md: \"" line "\""
    }
    if (dropped) print "Removed " dropped " duplicate line(s) from CLAUDE.md."
}

# --- CLAUDE.md: repaired in place, never appended to here --------------------------------------------------

function claude_load(   line, fence) {
    CN = 0; fence = 0
    while ((getline line < claude) > 0) { CL[++CN] = line; if (line ~ /^[ \t]*```/) fence = !fence; CFENCE[CN] = fence }
    close(claude)
}

# The text of line i of CLAUDE.md if it is a list item outside a code block (and not our own pointer), else "".
function bullet(i,   t) {
    if (CFENCE[i] || (i in CDEL) || CL[i] !~ /^[ \t]*[-*+][ \t]/ || index(CL[i], ".memory/")) return ""
    t = CL[i]; sub(/^[ \t]*[-*+][ \t]+/, "", t)
    return trim(t)
}

function claude_find(text,   i, t) {
    t = text; sub(/^[ \t]*[-*+][ \t]+/, "", t); t = trim(t)
    if (length(t) < 4) return 0
    for (i = 1; i <= CN; i++) if (index(CL[i], t)) return i
    return 0
}

# Replace old text inside line i with new text; an emptied bullet line is dropped.
function claude_put(i, oldtext, newtext,   t, at) {
    t = oldtext; sub(/^[ \t]*[-*+][ \t]+/, "", t); t = trim(t); at = index(CL[i], t)
    if (!at) return
    CL[i] = substr(CL[i], 1, at - 1) newtext substr(CL[i], at + length(t))
    if (CL[i] ~ /^[ \t]*([-*+]|[0-9]+\.)?[ \t]*$/) CDEL[i] = 1
    claude_changed = 1
}
