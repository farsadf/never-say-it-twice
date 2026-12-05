# The ledger (.memory/MEMORY.md) as data. It is plain Markdown:
#
#   ## Rules                      a section
#   ### R3: Leave the page alone  an entry: R rule, D decision, L lesson
#   - Why: ...                    its fields
#
# Lines this file does not understand are kept exactly as they are, so hand edits survive.

function ledger_load(file,   line, i, n, a) {
    LN = 0
    while ((getline line < file) > 0) { sub(/\r$/, "", line); LL[++LN] = line }
    close(file)
    if (LN == 0) {
        n = split("# Project memory||Rules, decisions and lessons agreed in this project. Each entry says why, where it came from and where it applies. Kept by the never-say-it-twice plugin. Hand edits are fine: lines it does not recognise are left alone.||## Rules||## Decisions||## Lessons", a, "|")
        for (i = 1; i <= n; i++) LL[++LN] = a[i]
    }
    ledger_index()
}

function ledger_index(   i, line, sec, in_entry, c, label) {
    EN = 0; sec = ""; in_entry = 0
    for (i = 1; i <= LN; i++) {
        line = LL[i]
        if (line ~ /^## /) { sec = tolower(trim(substr(line, 4))); SEC_LINE[sec] = i; in_entry = 0; continue }
        if (line ~ /^### [A-Z][0-9]+: /) {
            EN++; in_entry = 1; c = index(line, ":")
            E_id[EN] = substr(line, 5, c - 5); E_title[EN] = trim(substr(line, c + 1))
            E_start[EN] = i; E_end[EN] = i; BY_ID[E_id[EN]] = EN
            continue
        }
        if (line ~ /^#/) { in_entry = 0; continue }
        if (!in_entry || line ~ /^[ \t]*$/) continue
        E_end[EN] = i
        if (line ~ /^- [A-Za-z][A-Za-z ]*: /) {
            c = index(line, ": "); label = tolower(substr(line, 3, c - 3))
            EF[EN, label] = substr(line, c + 2); EL[EN, label] = i
        }
    }
}

function field(k, label) { return ((k, label) in EF) ? EF[k, label] : "" }

function kind(k,   p) { p = substr(E_id[k], 1, 1); return p == "L" ? "lesson" : (p == "D" ? "decision" : "rule") }

# The backticked parts of a value, comma-separated.
function ticks(v,   n, a, i, out) {
    n = split(v, a, "`"); out = ""
    for (i = 2; i <= n; i += 2) out = out (out == "" ? "" : ",") a[i]
    return out
}

# Where entry k applies: "all", "paths" (globs in SCOPE_ARG) or "task" (words in SCOPE_ARG).
function scope(k,   v) {
    v = field(k, "applies to"); SCOPE_ARG = ""
    if (tolower(v) ~ /^task:/) { SCOPE_ARG = substr(v, 6); return "task" }
    if (index(v, "`")) { SCOPE_ARG = ticks(v); return "paths" }
    return "all"
}

# How entry k is enforced: sets ENF_LEVEL ("block", "warn" or ""), ENF_KIND ("run" or "edit"), ENF_PAT, ENF_BREACHES.
function enforcement(k,   v, a) {
    v = field(k, "enforced"); ENF_LEVEL = ""; ENF_KIND = ""; ENF_PAT = ""; ENF_BREACHES = 0
    split(v, a, " ")
    if (a[1] != "block" && a[1] != "warn") return 0
    ENF_LEVEL = a[1]; ENF_KIND = a[2]; ENF_PAT = ticks(v)
    if (match(v, /breaches: [0-9]+/)) ENF_BREACHES = substr(v, RSTART + 10, RLENGTH - 10) + 0
    return 1
}

function enforced_value(level, what, pat, breaches, day) {
    return level " " what " `" pat "`" (breaches ? " (breaches: " breaches ", last " day ")" : "")
}

# --- changes: recorded as DEL[line] and INS[line], applied by ledger_text() -------------------------------

function ledger_set(k, Label, value,   label, at) {
    label = tolower(Label)
    if ((k, label) in EL) LL[EL[k, label]] = "- " Label ": " value
    else { at = E_end[k]; INS[at] = ((at in INS) ? INS[at] "\n" : "") "- " Label ": " value }
    EF[k, label] = value
}

function ledger_drop(k,   i) { for (i = E_start[k]; i <= E_end[k]; i++) DEL[i] = 1 }

function entry_text(k,   i, out) {
    out = ""
    for (i = E_start[k]; i <= E_end[k]; i++) out = out LL[i] "\n"
    return out
}

# Add entry text at the end of a section (created if a hand edit removed it).
function ledger_add(sec, text,   s, at, key) {
    key = tolower(sec)
    if (!(key in SEC_LINE)) { INS[LN] = ((LN in INS) ? INS[LN] "\n" : "") "## " sec "\n\n" text; return }
    at = LN
    for (s in SEC_LINE) if (SEC_LINE[s] > SEC_LINE[key] && SEC_LINE[s] - 1 < at) at = SEC_LINE[s] - 1
    INS[at] = ((at in INS) ? INS[at] "\n" : "") "\n" text
}

# The ledger as text again. Runs of blank lines collapse and every heading gets one blank line before it.
function ledger_text(   i, n, a, j, m, O, out, blank) {
    m = 0
    for (i = 1; i <= LN; i++) {
        if (!(i in DEL)) O[++m] = LL[i]
        if (i in INS) { n = split(INS[i], a, "\n"); for (j = 1; j <= n; j++) O[++m] = a[j] }
    }
    out = ""; blank = 1
    for (i = 1; i <= m; i++) {
        if (O[i] ~ /^[ \t]*$/) { if (!blank) out = out "\n"; blank = 1; continue }
        if (O[i] ~ /^#/ && !blank) out = out "\n"
        out = out O[i] "\n"; blank = 0
    }
    sub(/\n+$/, "\n", out)
    return out
}

# Next free id for a prefix (R, D or L). Ids in the archive are never reused.
function next_id(prefix, archive,   k, n, max, line) {
    max = 0
    for (k = 1; k <= EN; k++) if (substr(E_id[k], 1, 1) == prefix) { n = substr(E_id[k], 2) + 0; if (n > max) max = n }
    while ((getline line < archive) > 0)
        if (line ~ /^### [A-Z][0-9]+: / && substr(line, 5, 1) == prefix) { n = substr(line, 6) + 0; if (n > max) max = n }
    close(archive)
    return prefix (max + 1)
}

# One line that tells an entry: what, why, until when, how it is enforced, and where it came from.
function tell(k,   s) {
    s = "- " E_id[k] ": " E_title[k]
    if (field(k, "why") != "") s = s " Why: " field(k, "why")
    if (field(k, "until") != "") s = s " Until: " field(k, "until") "."
    if (enforcement(k)) s = s " [" (ENF_LEVEL == "block" ? "blocked" : "guarded") ": " ENF_KIND " `" ENF_PAT "`]"
    if (field(k, "status") ~ /^unreviewed/) s = s " [unreviewed]"
    if (field(k, "came from") != "") s = s " (from: " cut(field(k, "came from"), 200) ")"
    return cut(s, 700)
}

# Can code tell whether this end condition has come true? ("session" ends with the session, also by code.)
function checkable(u) { return u ~ /^(merged|tag|date|exists|gone) / }
