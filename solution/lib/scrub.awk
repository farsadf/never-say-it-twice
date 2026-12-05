# The one place where text is cleaned of secrets before it is kept. Nothing reaches disk without passing scrub().
#
#   scrub_init()  loads the values to hide: the values in the project's .env files (NSIT_ENVFILES, one path
#                 per line) that are not also in a tracked file. They live in memory only.
#   scrub(text)   returns text with those values and anything secret-shaped replaced by REDACTED.
#
# Lengths are checked in code: awk dialects disagree on {n,m}. Known values are compared as literal text.

BEGIN { REDACTED = "[secret removed]" }

function scrub_init(   n, files, i, f, line, v, P) {
    SECRET_N = 0
    n = split(ENVIRON["NSIT_PUBLIC"], P, "\n"); for (i = 1; i <= n; i++) PUBLIC[P[i]] = 1
    n = split(ENVIRON["NSIT_ENVFILES"], files, "\n")
    for (i = 1; i <= n; i++) {
        f = files[i]; if (f == "") continue
        while ((getline line < f) > 0) if ((v = env_value(line)) != "") secret_add(v)
        close(f)
    }
}

# The value set on one line of a .env file, or "".
function env_value(line,   eq) {
    sub(/\r$/, "", line); sub(/^[ \t]*(export[ \t]+)?/, "", line)
    eq = index(line, "="); if (eq < 2 || line ~ /^#/) return ""
    line = trim(substr(line, eq + 1))
    if (line ~ /^".*"$/ || line ~ /^'.*'$/) line = substr(line, 2, length(line) - 2); else sub(/[ \t]+#.*$/, "", line)
    return line
}

# A .env value is a secret unless the same text stands in a file git tracks (NSIT_PUBLIC, see env_setup in
# common.sh): a port or a mode name is in the project's own files, a password is not. Outside git, where that
# cannot be asked, a value counts when it is long and not a plain word or number.
function secret_add(v,   classes, i) {
    if (length(v) < 4 || v in SECRET_SEEN || v in PUBLIC) return
    if (ENVIRON["NSIT_TRACKED"] == "") {
        classes = (v ~ /[a-z]/) + (v ~ /[A-Z]/) + (v ~ /[0-9]/) + (v ~ /[^A-Za-z0-9]/)
        if (length(v) < 8 || classes < 2) return
    }
    SECRET_SEEN[v] = 1
    for (i = ++SECRET_N; i > 1 && length(SECRET[i - 1]) < length(v); i--) SECRET[i] = SECRET[i - 1]    # longest first
    SECRET[i] = v
}

function scrub(s,   i, n, lines, out) {
    for (i = 1; i <= SECRET_N; i++) if (index(s, SECRET[i])) s = replace(s, SECRET[i], REDACTED)
    s = scrub_pem(s)
    n = split(s, lines, "\n"); out = ""
    for (i = 1; i <= n; i++) out = out (i > 1 ? "\n" : "") scrub_line(lines[i])
    return out
}

# Private key blocks, also when they span lines.
function scrub_pem(s,   a, b, e, rest) {
    while ((a = index(s, "-----BEGIN ")) > 0) {
        rest = substr(s, a)
        b = index(rest, "KEY-----")
        if (!b || b > 60) return s
        e = index(rest, "-----END ")
        if (e) { rest = substr(rest, e); b = index(rest, "KEY-----"); rest = b ? substr(rest, b + 8) : "" } else rest = ""
        s = substr(s, 1, a - 1) REDACTED rest
    }
    return s
}

function scrub_line(s,   out, m, tok) {
    # credentials inside a URL: the user and password that stand before the host
    out = ""
    while (match(s, /[A-Za-z][A-Za-z0-9+.-]*:\/\/[^\/ \t@:"'`]+:[^\/ \t@"'`]+@/)) {
        m = substr(s, RSTART, RLENGTH)
        out = out substr(s, 1, RSTART - 1) substr(m, 1, index(m, "//") + 1) REDACTED "@"; s = substr(s, RSTART + RLENGTH)
    }
    s = out s

    # Bearer tokens
    out = ""
    while (match(s, /[Bb]earer[ \t]+[A-Za-z0-9._~+\/=-]+/)) {
        m = substr(s, RSTART, RLENGTH)
        out = out substr(s, 1, RSTART - 1) (RLENGTH >= 27 ? substr(m, 1, 6) " " REDACTED : m); s = substr(s, RSTART + RLENGTH)
    }
    s = out s

    # single tokens: known key shapes and long random-looking strings
    out = ""
    while (match(s, /[A-Za-z0-9_+\/=~-]+/)) {
        tok = substr(s, RSTART, RLENGTH)
        out = out substr(s, 1, RSTART - 1) (secret_token(tok) ? REDACTED : tok); s = substr(s, RSTART + RLENGTH)
    }
    return out s
}

function secret_token(t,   n, digits) {
    n = length(t)
    if (n < 15) return 0
    if (t ~ /^xox[abprs]-/) return 1
    if (n < 20) return 0
    if (t ~ /^(sk|rk|pk)[-_]/ || t ~ /^gh[pousr]_/ || t ~ /^github_pat_/ || t ~ /^glpat-/ || t ~ /^npm_/ || t ~ /^hf_/ || t ~ /^AIza/ || t ~ /^eyJ/) return 1
    if (n == 20 && t ~ /^A[KS]IA[0-9A-Z]+$/) return 1
    if (n >= 48 && (t ~ /^[0-9a-f]+$/ || t ~ /^[0-9A-F]+$/)) return 1
    digits = gsub(/[0-9]/, "&", t)                      # long, mixed case, several digits: random-looking
    return (n >= 32 && digits >= 2 && index(t, "/") == 0 && t ~ /[a-z]/ && t ~ /[A-Z]/)
}
