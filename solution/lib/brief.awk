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

    out = (mode == "brief") ? howto() : "# Project memory\n"
    section("Blocked: these are enforced, do not try them", "rule", 1)      # blocks first, newest first within each
    section("Rules for the whole project", "rule", 0)
    section("Lessons from earlier failures", "lesson", 0)
    section("Decisions already made", "decision", 0)
    if (scoped) out = out "\n" scoped " more entr" (scoped == 1 ? "y is" : "ies are") " tied to certain files or tasks. " (scoped == 1 ? "It comes" : "Each comes") " up by itself when you touch those files or take on that task, so there is nothing to look up before then.\n"
    if (tasks != "") out = out "Rules for kinds of work (read one with `nsit list <id>` when your work is of that kind, however it was asked): " tasks "\n"
    if (unreviewed) out = out "\nEntries marked [unreviewed] were kept by code because nobody recorded them. They hold. If you can state one better (its reason, its scope), record it with `Supersedes: <id>`.\n"
    if (ENVIRON["NSIT_NOTICES"] != "") out = out "\nSince the last session:\n" ENVIRON["NSIT_NOTICES"] "\n"
    printf "%s", out
    exit
}

function howto(   bin) {
    bin = ENVIRON["NSIT_BIN"]
    return "# Project memory\n" \
        "This project keeps what was agreed, and brings it up where it applies. Follow the entries below: they came from the people working here.\n\n" \
        "When the person states a rule, decision, preference or correction, even in passing and in any language, keep it before you go on. Every line is needed; write `none` where there is nothing:\n\n" \
        "nsit remember <<'EOF'\n" \
        "Rule: one imperative line            (or \"Decision: ...\")\n" \
        "Why: the reason they gave            (\"not stated\" if none)\n" \
        "Came from: who said it, with their words in quotes\n" \
        "Applies to: whole project | path globs (src/api/**) | task: release, deploy\n" \
        "Until: merged <branch> | tag <name> | date YYYY-MM-DD | exists <path> | gone <path> | session | what has to happen | none\n" \
        "Enforce: block run <command words> | block edit | warn run <command words> | warn edit | none\n" \
        "Supersedes: the entry id or exact old line this replaces, or none\n" \
        "EOF\n\n" \
        "- Send each `nsit` call as a command of its own, with nothing joined to it: alone it runs without a permission prompt.\n" \
        "- Use `Enforce: block ...` when they forbid a command or a path outright. Use the checkable `Until:` forms when you can: code then ends the rule by itself.\n" \
        "- If CLAUDE.md forbids a command or path outright and no entry guards it, record it with an `Enforce:` line and `Supersedes:` that exact line; the line stays as it is.\n" \
        "- A command failed and you found what works: `nsit learn` with `Failed:`, `Error:`, `Works:` and `Why:` lines.\n" \
        "- A rule's condition came true, or it no longer holds: `nsit end <id> \"evidence\"`. Lifting a block or ending a rule early is the person's call: quote their exact words as the evidence.\n" \
        "- The person says a rule was broken again: `nsit block <id>`.\n" \
        "- Never put a secret's value in an entry: say where it lives. Do not add rules to CLAUDE.md yourself: `Supersedes:` replaces an outdated line in place.\n" \
        (bin != "" ? "- Only if the shell reports that `nsit` is not found, call it as: sh \"" bin "\"\n" : "")
}

function section(title, what, blocks_only,   k, body, more, is_block) {
    body = ""; more = 0
    for (k = EN; k >= 1; k--) {
        if (kind(k) != what) continue
        is_block = (enforcement(k) && ENF_LEVEL == "block") ? 1 : 0
        if (what == "rule" && is_block != blocks_only) continue
        if (scope(k) != "all") { scoped++; if (scope(k) == "task") tasks = tasks (tasks != "" ? "; " : "") E_id[k] ": " SCOPE_ARG; continue }
        if (field(k, "written in") != "") continue                        # CLAUDE.md already says it
        if (length(out) + length(body) > budget) { more++; continue }
        body = body tell(k) "\n"
        if (field(k, "status") ~ /^unreviewed/) unreviewed++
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
