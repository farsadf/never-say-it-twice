# Matching without building a regex from anyone's text: path globs, word patterns on a command, write targets.

# --- path globs: "**" spans folders, "*" and "?" stay inside one name --------------------------------------

function glob(pat, s,   P, S, np, ns) {
    sub(/^\.?\//, "", pat); sub(/^\.?\//, "", s)
    if (pat ~ /\/$/) pat = pat "**"
    if (pat == s || index(s, pat "/") == 1) return 1               # the path itself, or anything under a named folder
    if (index(pat, "/") == 0) return glob_name(pat, basename(s))   # "*.md", "package.json": any folder
    np = split(pat, P, "/"); ns = split(s, S, "/")
    return glob_seg(P, np, 1, S, ns, 1)
}

function glob_seg(P, np, i, S, ns, j) {
    while (i <= np) {
        if (P[i] == "**") {
            if (i == np) return 1
            for (; j <= ns; j++) if (glob_seg(P, np, i + 1, S, ns, j)) return 1
            return 0
        }
        if (j > ns || !glob_name(P[i], S[j])) return 0
        i++; j++
    }
    return j > ns
}

function glob_name(p, s,   i, j, star, mark, lp, ls, c) {
    i = 1; j = 1; star = 0; lp = length(p); ls = length(s)
    while (j <= ls) {
        c = substr(p, i, 1)
        if (i <= lp && c == "*") { star = i; mark = j; i++ }
        else if (i <= lp && (c == "?" || c == substr(s, j, 1))) { i++; j++ }
        else if (star) { i = star + 1; mark++; j = mark }
        else return 0
    }
    while (i <= lp && substr(p, i, 1) == "*") i++
    return i > lp
}

# Does path match any glob in a comma-separated list?
function glob_any(globs, s,   n, a, i) {
    n = split(globs, a, /[ \t]*,[ \t]*/)
    for (i = 1; i <= n; i++) if (a[i] != "" && glob(a[i], s)) return 1
    return 0
}

# A path as written by a tool or a command -> path relative to the project root ("" if outside it).
# ROOT is the physical root; CWD_AS_GIVEN and CWD are the session folder as Claude names it and as it really is.
function relpath(p, base,   n, a, i, out, m) {
    if (p == "" || p ~ /^[~$]/) return ""
    if (substr(p, 1, 1) != "/") p = base "/" p
    if (CWD_AS_GIVEN != CWD && index(p, CWD_AS_GIVEN "/") == 1) p = CWD substr(p, length(CWD_AS_GIVEN) + 1)
    n = split(p, a, "/"); m = 0
    for (i = 1; i <= n; i++) {
        if (a[i] == "" || a[i] == ".") continue
        if (a[i] == "..") { if (m > 0) m--; continue }
        out[++m] = a[i]
    }
    p = ""; for (i = 1; i <= m; i++) p = p "/" out[i]
    if (p == ROOT) return "."
    if (index(p, ROOT "/") != 1) return ""
    return substr(p, length(ROOT) + 2)
}

# --- word patterns on one command -------------------------------------------------------------------------
#
# A pattern is words, e.g. "npm install|i|add" or "git push --force|-f":
#   - the words before the first flag are the program and its subcommands, in order;
#     options between them are skipped, including known options that take a value (git -C <dir>);
#   - flag words may stand anywhere after the program; "a|b" lists alternatives; "*" is any word;
#   - short flags compare by letter, so "-zxvf" satisfies "-xzf".

BEGIN {
    _n = split("git:-C git:-c git:--git-dir git:--work-tree npm:--prefix npm:-C pnpm:-C pnpm:--dir pnpm:--filter pnpm:-F yarn:--cwd make:-C make:-f make:-j docker:--context docker:-H docker:-c kubectl:-n kubectl:--namespace kubectl:--context cargo:--manifest-path go:-C", _a, " ")
    for (_i = 1; _i <= _n; _i++) VALOPT[_a[_i]] = 1
}

function alt_match(w, alts,   n, A, y) {
    n = split(alts, A, "|")
    for (y = 1; y <= n; y++) if (A[y] == "*" || A[y] == w) return 1
    return 0
}

function run_match(s, pattern,   m, G, p, a, x, y, alt, na, hit, letters, need, t, prog, nw) {
    m = split(pattern, G, " "); nw = SEG[s, 0]
    if (m == 0 || nw == 0) return 0
    prog = basename(SEG[s, 1])
    if (!alt_match(prog, G[1])) return 0
    p = 2; a = 2
    while (p <= m && substr(G[p], 1, 1) != "-") {                  # subcommand words, in order
        while (a <= nw && substr(SEG[s, a], 1, 1) == "-") { if ((prog ":" SEG[s, a]) in VALOPT) a++; a++ }
        if (a > nw || !alt_match(SEG[s, a], G[p])) return 0
        a++; p++
    }
    letters = ""
    for (x = 2; x <= nw; x++) if (SEG[s, x] ~ /^-[A-Za-z0-9]+$/) letters = letters substr(SEG[s, x], 2)
    for (; p <= m; p++) {                                          # flags, anywhere
        na = split(G[p], alt, "|"); hit = 0
        for (y = 1; y <= na && !hit; y++) {
            if (substr(alt[y], 1, 2) == "--") {
                for (x = 2; x <= nw; x++) if (SEG[s, x] == alt[y] || index(SEG[s, x], alt[y] "=") == 1) hit = 1
            } else {
                need = substr(alt[y], 2); hit = (need != "")
                for (t = 1; t <= length(need); t++) if (index(letters, substr(need, t, 1)) == 0) hit = 0
            }
        }
        if (!hit) return 0
    }
    return 1
}

# When the command could not be parsed: do the pattern's words appear in order as whole words?
# Looser than run_match on purpose; the caller says so in its message.
function loose_match(cmd, pattern,   m, G, i, n, A, y, at, best, len) {
    m = split(pattern, G, " "); cmd = " " cmd " "; gsub(/[^A-Za-z0-9_.\/-]+/, "  ", cmd)
    for (i = 1; i <= m; i++) {
        n = split(G[i], A, "|"); best = 0
        for (y = 1; y <= n; y++) {
            if (A[y] == "*") { best = 1; len = 0; break }
            at = index(cmd, " " A[y] " ")
            if (at && (!best || at < best)) { best = at; len = length(A[y]) + 1 }
        }
        if (!best) return 0
        cmd = substr(cmd, best + len)
    }
    return 1
}

# --- files a command writes -------------------------------------------------------------------------------
#
# write_targets(base) fills WT[1..WT_N] with project-relative paths the parsed command would change:
# redirect targets, and the path arguments of commands that write. "cd dir" moves the base for what follows.

BEGIN {
    _n = split("rm rmdir touch chmod chown truncate tee mv ln install mkdir", _a, " ")
    for (_i = 1; _i <= _n; _i++) WRITES_ALL[_a[_i]] = 1
    _n = split("rm mv restore checkout clean", _a, " ")
    for (_i = 1; _i <= _n; _i++) GIT_WRITES[_a[_i]] = 1
}

function write_targets(base,   s, r, x, nw, prog, w, from, inplace, p) {
    WT_N = 0
    for (s = 1; s <= SEG_N; s++) {
        nw = SEG[s, 0]; prog = basename(SEG[s, 1])
        for (r = 1; r <= RED_N; r++) if (RED_SEG[r] == s && RED_OP[r] ~ /^(>|>>|&>)$/) wt_add(RED_FILE[r], base)
        if (prog == "cd" && nw == 2) { p = SEG[s, 2]; base = (substr(p, 1, 1) == "/") ? p : base "/" p; continue }
        from = 0; inplace = 0
        if (prog in WRITES_ALL) from = 2
        else if (prog == "cp" || prog == "rsync") from = nw                         # the destination
        else if (prog == "git" && nw >= 2) { for (x = 2; x <= nw; x++) if (SEG[s, x] !~ /^-/) break; if (SEG[s, x] in GIT_WRITES) from = x + 1 }
        else if (prog == "sed" || prog == "perl") { for (x = 2; x <= nw; x++) if (SEG[s, x] ~ /^-[A-Za-z]*i/) inplace = 1; if (inplace) from = 2 }
        else if (prog == "dd") { for (x = 2; x <= nw; x++) if (index(SEG[s, x], "of=") == 1) wt_add(substr(SEG[s, x], 4), base) }
        if (from) for (x = from; x <= nw; x++) { w = SEG[s, x]; if (w !~ /^-/) wt_add(w, base) }
    }
}

function wt_add(file, base,   p) { p = relpath(file, base); if (p != "") WT[++WT_N] = p }
