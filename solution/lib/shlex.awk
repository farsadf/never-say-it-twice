# Reads a shell command line the way a shell would split it, without running anything.
#
#   shlex(cmd) fills:
#     SEG_N              number of commands found, including those inside $(..), backticks, <(..), sh -c and eval
#     SEG[s, 0]          word count of command s
#     SEG[s, 1..]        its words with quoting removed, starting at the program (keywords, VAR=x and wrappers dropped)
#     SEG_BARE[s]        1 when nothing was dropped in front of the program
#     RED_N, RED_OP[r], RED_FILE[r], RED_SEG[r]   redirections and the command they belong to
#     SH_FAIL            1 when the text could not be parsed (unclosed quote, too long)
#     SH_DYN             1 when anything is expanded at run time ($x, $(..), backticks)
#
# Heredoc bodies are skipped line by line and never read as commands. A character loop is fine here:
# a command is short, and the loop never sees file content.

BEGIN {
    SQ = "\047"
    _n = split("if then else elif fi do done while until for case esac in ! { } time command exec nohup builtin", _a, " ")
    for (_i = 1; _i <= _n; _i++) SH_SKIP[_a[_i]] = 1
    _n = split("sudo env nice xargs timeout", _a, " ")
    for (_i = 1; _i <= _n; _i++) SH_WRAP[_a[_i]] = 1
    _n = split("sh bash zsh dash ksh", _a, " ")
    for (_i = 1; _i <= _n; _i++) SH_SHELL[_a[_i]] = 1
    _n = split("cd ls cat grep egrep fgrep rg find test [ head tail wc which stat file echo printf diff true false sleep pwd rm mkdir rmdir cp mv touch chmod chown sed awk sort uniq cut tr tee xargs kill export source . set unset read type less more nl column date basename dirname", _a, " ")
    for (_i = 1; _i <= _n; _i++) SH_DULL[_a[_i]] = 1
}

function shlex(cmd,   q) {
    SEG_N = 0; RED_N = 0; SH_FAIL = 0; SH_DYN = 0; sx_qn = 0
    if (length(cmd) > 200000) { SH_FAIL = 1; return }
    sx_q[++sx_qn] = cmd
    for (q = 1; q <= sx_qn && q <= 64; q++) sx_scan(sx_q[q])
    if (sx_qn > 64) SH_FAIL = 1                                   # more nesting than is read: treat as unparsed
}

function basename(p,   n, a) { n = split(p, a, "/"); return a[n] }

# The command that carries a line's purpose: the last one that is not plumbing (cd, tail, grep, ...), or 0.
function main_seg(   s) {
    for (s = SEG_N; s >= 1; s--) if (SEG[s, 0] > 0 && !(basename(SEG[s, 1]) in SH_DULL)) return s
    return 0
}

# Command s written out again, or "" if one of its words would need quoting.
function seg_plain(s,   x, t) {
    t = ""
    for (x = 1; x <= SEG[s, 0]; x++) { if (SEG[s, x] ~ /[^A-Za-z0-9_@%+=:,.\/-]/) return ""; t = t (x > 1 ? " " : "") SEG[s, x] }
    return t
}

# Index of the quote that closes a double-quoted string starting after position i - 1, or 0.
function sx_close_dq(s, i,   n, c, j) {
    n = length(s)
    while (i <= n) {
        c = substr(s, i, 1)
        if (c == "\\") { i += 2; continue }
        if (c == "\"") return i
        if (c == "$" && substr(s, i + 1, 1) == "(") { j = sx_close_paren(s, i + 2); if (!j) return 0; i = j + 1; continue }
        i++
    }
    return 0
}

# Index of the ")" that closes a "$(" whose body starts at i, or 0. Quotes and nesting are honoured.
function sx_close_paren(s, i,   n, c, depth, j) {
    n = length(s); depth = 1
    while (i <= n) {
        c = substr(s, i, 1)
        if (c == "\\") { i += 2; continue }
        if (c == SQ) { j = index(substr(s, i + 1), SQ); if (!j) return 0; i += j + 1; continue }
        if (c == "\"") { j = sx_close_dq(s, i + 1); if (!j) return 0; i = j + 1; continue }
        if (c == "(") depth++
        else if (c == ")" && --depth == 0) return i
        i++
    }
    return 0
}

# Queue every $(..) and backtick body found in a piece of text that the shell would expand.
function sx_substitutions(t,   u, p, j) {
    if (index(t, "$") || index(t, "`")) SH_DYN = 1
    u = t
    while ((p = index(t, "$(")) > 0) {
        j = sx_close_paren(t, p + 2); if (!j) break
        sx_q[++sx_qn] = substr(t, p + 2, j - p - 2); t = substr(t, j + 1)
    }
    while ((p = index(u, "`")) > 0) {
        u = substr(u, p + 1); j = index(u, "`"); if (!j) break
        sx_q[++sx_qn] = substr(u, 1, j - 1); u = substr(u, j + 1)
    }
}

function sx_endword() {
    if (!sx_inw) return
    if (sx_redir != "") { RED_OP[++RED_N] = sx_redir; RED_FILE[RED_N] = sx_w; RED_SEG[RED_N] = SEG_N + 1; sx_redir = "" }
    else sx_word[++sx_nw] = sx_w
    sx_w = ""; sx_inw = 0
}

# Close the current command: drop what stands in front of the program, store it, and queue nested command text.
function sx_endseg(   k, again, x, b, line) {
    sx_endword()
    k = 1; again = 1
    while (again && k <= sx_nw) {
        again = 0
        if (sx_word[k] in SH_SKIP) { k++; again = 1 }
        else if (sx_word[k] in SH_WRAP) {
            k++; again = 1
            while (k <= sx_nw && (sx_word[k] ~ /^-/ || sx_word[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || sx_word[k] ~ /^[0-9]+[smhd]?$/)) k++
        }
        else if (sx_word[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { k++; again = 1 }
    }
    if (k <= sx_nw) {
        SEG_N++; SEG_BARE[SEG_N] = (k == 1); SEG[SEG_N, 0] = sx_nw - k + 1
        for (x = k; x <= sx_nw; x++) SEG[SEG_N, x - k + 1] = sx_word[x]
        b = basename(sx_word[k])
        if (b in SH_SHELL) { for (x = k + 1; x < sx_nw; x++) if (sx_word[x] ~ /^-[A-Za-z]*c$/) { sx_q[++sx_qn] = sx_word[x + 1]; break } }
        if (b == "eval") { line = ""; for (x = k + 1; x <= sx_nw; x++) line = line " " sx_word[x]; sx_q[++sx_qn] = line }
    }
    sx_nw = 0
}

# Skip the bodies of the heredocs opened on the line that just ended; returns the index after them.
function sx_heredocs(s, i,   h, j, line, n) {
    n = length(s)
    for (h = 1; h <= sx_hn; h++) while (i <= n) {
        j = index(substr(s, i), "\n")
        if (j) { line = substr(s, i, j - 1); i += j } else { line = substr(s, i); i = n + 1 }
        if (sx_htabs[h]) sub(/^\t+/, "", line)
        if (line == sx_hdelim[h]) break
        if (!sx_hquoted[h]) sx_substitutions(line)
    }
    sx_hn = 0
    return i
}

function sx_scan(s,   n, i, c, c2, j, q, t) {
    n = length(s); i = 1; sx_nw = 0; sx_w = ""; sx_inw = 0; sx_redir = ""; sx_hn = 0
    while (i <= n) {
        c = substr(s, i, 1); c2 = substr(s, i + 1, 1)

        if (c == "\\") { if (c2 != "\n") { sx_w = sx_w c2; sx_inw = 1 } i += 2; continue }

        if (c == SQ) {
            j = index(substr(s, i + 1), SQ); if (!j) { SH_FAIL = 1; break }
            sx_w = sx_w substr(s, i + 1, j - 1); sx_inw = 1; i += j + 1; continue
        }

        if (c == "\"") {
            j = sx_close_dq(s, i + 1); if (!j) { SH_FAIL = 1; break }
            t = substr(s, i + 1, j - i - 1)
            sx_substitutions(t)
            if (index(t, "\\")) { t = replace(t, "\\\"", "\""); t = replace(t, "\\$", "$"); t = replace(t, "\\`", "`") }
            sx_w = sx_w t; sx_inw = 1; i = j + 1; continue
        }

        if (c == "$" && c2 == SQ) {                                   # $'..': kept as written
            j = i + 2; while (j <= n && substr(s, j, 1) != SQ) j += (substr(s, j, 1) == "\\") ? 2 : 1
            if (j > n) { SH_FAIL = 1; break }
            sx_w = sx_w substr(s, i + 2, j - i - 2); sx_inw = 1; i = j + 1; continue
        }

        if (c == "$" && c2 == "(") {
            SH_DYN = 1
            if (substr(s, i + 2, 1) == "(") {                         # $(( arithmetic ))
                j = index(substr(s, i + 3), "))"); if (!j) { SH_FAIL = 1; break }
                sx_w = sx_w "$((..))"; sx_inw = 1; i += j + 4; continue
            }
            j = sx_close_paren(s, i + 2); if (!j) { SH_FAIL = 1; break }
            sx_q[++sx_qn] = substr(s, i + 2, j - i - 2); sx_w = sx_w "$(..)"; sx_inw = 1; i = j + 1; continue
        }

        if (c == "`") {
            SH_DYN = 1
            j = index(substr(s, i + 1), "`"); if (!j) { SH_FAIL = 1; break }
            sx_q[++sx_qn] = substr(s, i + 1, j - 1); sx_w = sx_w "$(..)"; sx_inw = 1; i += j + 1; continue
        }

        if (c == "$") SH_DYN = 1
        if (c == "#" && !sx_inw) { j = index(substr(s, i), "\n"); if (!j) break; i += j - 1; continue }
        if (c == " " || c == "\t") { sx_endword(); i++; continue }
        if (c == "\n") { sx_endseg(); i++; if (sx_hn > 0) i = sx_heredocs(s, i); continue }
        if (c == ";") { sx_endseg(); i++; continue }
        if (c == "&") {
            if (c2 == ">") { sx_endword(); sx_redir = "&>"; i += 2; continue }
            sx_endseg(); i += (c2 == "&") ? 2 : 1; continue
        }
        if (c == "|") { sx_endseg(); i += (c2 == "|" || c2 == "&") ? 2 : 1; continue }
        if (c == "(" || c == ")") { sx_endseg(); i++; continue }

        if (c == "<" || c == ">") {
            if (sx_inw && sx_w ~ /^[0-9]+$/) { sx_w = ""; sx_inw = 0 } else sx_endword()     # "2>" : the 2 is not a word
            if (c2 == "(") {                                          # <(..) and >(..)
                SH_DYN = 1
                j = sx_close_paren(s, i + 2); if (!j) { SH_FAIL = 1; break }
                sx_q[++sx_qn] = substr(s, i + 2, j - i - 2); sx_w = "<(..)"; sx_inw = 1; i = j + 1; continue
            }
            if (c == "<" && c2 == "<") {
                if (substr(s, i + 2, 1) == "<") { sx_redir = "<<<"; i += 3; continue }
                i += 2; sx_hn++; sx_htabs[sx_hn] = 0; sx_hquoted[sx_hn] = 0; t = ""
                if (substr(s, i, 1) == "-") { sx_htabs[sx_hn] = 1; i++ }
                while (substr(s, i, 1) == " " || substr(s, i, 1) == "\t") i++
                while (i <= n) {                                      # the delimiter word; any quoting makes the body literal
                    q = substr(s, i, 1)
                    if (q == SQ || q == "\"") { sx_hquoted[sx_hn] = 1; i++; continue }
                    if (q == "\\") { sx_hquoted[sx_hn] = 1; t = t substr(s, i + 1, 1); i += 2; continue }
                    if (q ~ /[ \t\n;&|<>()]/) break
                    t = t q; i++
                }
                sx_hdelim[sx_hn] = t; continue
            }
            i++; sx_redir = c
            if (c == ">" && c2 == ">") { sx_redir = ">>"; i++ }
            else if (c2 == "&") { sx_redir = c "&"; i++ }
            else if (c2 == "|") i++
            continue
        }

        sx_w = sx_w c; sx_inw = 1; i++
    }
    sx_endseg()
}
