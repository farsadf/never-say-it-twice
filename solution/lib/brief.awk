# What a session is told about the project memory. The ledger file is the argument; NSIT_MODE picks the view:
#
#   brief    session start: how to use the memory, then what holds for the whole project
#   sub      the same for a subagent, without the how-to
#   list     entries as written, all or those matching NSIT_QUERY (for `nsit list`)
#
# Entries tied to paths or tasks are left out of the brief on purpose. They are brought up when a matching
# file is touched or a matching task is asked for, and nowhere else.

BEGIN {
    mode = ENVIRON["NSIT_MODE"]; query = ENVIRON["NSIT_QUERY"]; budget = 6000
    ledger_load(ARGV[1])
    if (mode == "list") { list_entries(); exit }

    out = (mode == "brief") ? howto() : "# Project memory (from `.memory/MEMORY.md`)\n"
    section("Blocked: these are enforced, do not try them", "rule", 1)      # blocks first, newest first within each
    section("Rules for the whole project", "rule", 0)
    section("Lessons from earlier failures", "lesson", 0)
    section("Decisions already made", "decision", 0)
    if (scoped) out = out "\n" scoped " more entr" (scoped == 1 ? "y is" : "ies are") " tied to certain files or tasks and will be shown when you get there (`nsit list` shows everything).\n"
    if (unreviewed != "") out = out "\nKept by code from the chat, not yet reviewed:\n" unreviewed "If one is right, tidy its wording with `nsit remember` and `Supersedes: <id>`. If it is not a lasting rule: `nsit end <id> \"not a rule\"`.\n"
    if (ENVIRON["NSIT_NOTICES"] != "") out = out "\nSince the last session:\n" ENVIRON["NSIT_NOTICES"] "\n"
    printf "%s", out
    exit
}

function howto(   bin) {
    bin = ENVIRON["NSIT_BIN"]
    return "# Project memory\n" \
        "This project keeps what was agreed in `.memory/MEMORY.md`. Follow the entries below: they came from the people working here.\n\n" \
        "When the person states a rule, decision, preference or correction, even in passing, keep it before you go on:\n\n" \
        "nsit remember <<'EOF'\n" \
        "Rule: one imperative line            (or \"Decision: ...\")\n" \
        "Why: the reason they gave            (\"not stated\" if none)\n" \
        "Came from: who said it, with their words in quotes\n" \
        "Applies to: whole project | path globs (src/api/**) | task: release, deploy\n" \
        "Until: merged <branch> | tag <name> | date YYYY-MM-DD | exists <path> | gone <path> | session   (omit if permanent)\n" \
        "Enforce: block run <command words> | block edit | warn run <command words> | warn edit   (omit for guidance)\n" \
        "Supersedes: the entry id or exact old line this replaces, or none\n" \
        "EOF\n\n" \
        "- A command failed and you found what works: `nsit learn` with `Failed:`, `Error:`, `Works:` and `Why:` lines.\n" \
        "- A rule's condition came true, or it no longer holds: `nsit end <id> \"evidence\"`.\n" \
        "- The person says a rule was broken again: `nsit block <id>`.\n" \
        "- Use `Enforce: block ...` when they forbid something outright. Scope a rule to the paths or task it is about.\n" \
        "- Never put a secret's value in an entry: say where it lives. Do not add rules to CLAUDE.md yourself: `Supersedes:` replaces an outdated line in place.\n" \
        (bin != "" ? "- If `nsit` is not found, call it as: sh \"" bin "\"\n" : "")
}

# One line per entry: what, why, until when, how it is enforced, and where it came from.
function entry_line(k,   s) {
    s = "- " E_id[k] ": " E_title[k]
    if (field(k, "why") != "") s = s " Why: " field(k, "why")
    if (field(k, "until") != "") s = s " Until: " field(k, "until") "."
    if (enforcement(k)) s = s " [" (ENF_LEVEL == "block" ? "blocked" : "guarded") ": " ENF_KIND " `" ENF_PAT "`]"
    if (field(k, "came from") != "") s = s " (from: " cut(field(k, "came from"), 200) ")"
    return cut(s, 700)
}

function section(title, what, blocks_only,   k, body, more, is_block) {
    body = ""; more = 0
    for (k = EN; k >= 1; k--) {
        if (kind(k) != what) continue
        is_block = (enforcement(k) && ENF_LEVEL == "block") ? 1 : 0
        if (what == "rule" && is_block != blocks_only) continue
        if (field(k, "status") ~ /^unreviewed/) { unreviewed = unreviewed entry_line(k) "\n"; continue }
        if (scope(k) != "all") { scoped++; continue }
        if (field(k, "written in") != "") continue                        # CLAUDE.md already says it
        if (length(out) + length(body) > budget) { more++; continue }
        body = body entry_line(k) "\n"
    }
    if (body != "") out = out "\n## " title "\n" body
    if (more) out = out "- (" more " more: `nsit list`)\n"
}

function list_entries(   k, text, any) {
    for (k = 1; k <= EN; k++) {
        text = entry_text(k)
        if (query != "" && index(" " query " ", " " E_id[k] " ") == 0 && overlap(query, text) == 0) continue
        printf "%s\n", text; any = 1
    }
    if (!any) print "No entries" (query != "" ? " match \"" query "\"." : " yet.")
}
