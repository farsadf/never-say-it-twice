# The one place where text is cleaned of secrets before it is kept. Nothing reaches disk without passing scrub().
#
#   scrub_init()  loads the values to hide: every value in the project's .env files (NSIT_ENVFILES, one path
#                 per line) and secret-named environment variables. They live in memory only.
#   scrub(text)   returns text with those values and anything secret-shaped replaced by REDACTED.
#
# Lengths are checked in code: awk dialects disagree on {n,m}. Known values are compared as literal text.

BEGIN { REDACTED = "[secret removed]" }

function scrub_init(   n, files, i, f, line, eq, k, v) {
    SECRET_N = 0
    n = split(ENVIRON["NSIT_ENVFILES"], files, "\n")
    for (i = 1; i <= n; i++) {
        f = files[i]; if (f == "") continue
        while ((getline line < f) > 0) {
            sub(/\r$/, "", line); sub(/^[ \t]*(export[ \t]+)?/, "", line)
            eq = index(line, "="); if (eq < 2 || line ~ /^#/) continue
            k = substr(line, 1, eq - 1); v = trim(substr(line, eq + 1))
            if (v ~ /^".*"$/ || v ~ /^'.*'$/) v = substr(v, 2, length(v) - 2); else sub(/[ \t]+#.*$/, "", v)
            secret_add(k, v)
        }
        close(f)
    }
    for (k in ENVIRON) if (secret_name(k)) secret_add(k, ENVIRON[k])
}

function secret_name(k) {
    k = tolower(k)
    return k ~ /passw|passphrase|(^|_)pass(_|$)|secret|token|api_?key|apikey|access_?key|private_?key|credential|dsn/
}

# Keep a value if its name says secret, or if it is long and not a plain word or number.
function secret_add(k, v,   classes, i, j) {
    if (length(v) < 4 || v in SECRET_SEEN) return
    classes = (v ~ /[a-z]/) + (v ~ /[A-Z]/) + (v ~ /[0-9]/) + (v ~ /[^A-Za-z0-9]/)
    if (!secret_name(k) && (length(v) < 8 || classes < 2)) return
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

function scrub_line(s,   out, head, m, name, val, tok) {
    # credentials inside a URL: the user and password that stand before the host
    out = ""
    while (match(s, /[A-Za-z][A-Za-z0-9+.-]*:\/\/[^\/ \t@:"'`]+:[^\/ \t@"'`]+@/)) {
        m = substr(s, RSTART, RLENGTH)
        out = out substr(s, 1, RSTART - 1) substr(m, 1, index(m, "//") + 1) REDACTED "@"; s = substr(s, RSTART + RLENGTH)
    }
    s = out s

    # name = value, name: value and "the password is value", when the name says secret
    out = ""
    while (match(s, /["'`]?[ \t]*([=:]|[ \t]is[ \t])[ \t]*["'`]?[^ \t"'`,;)]+/)) {
        head = substr(s, 1, RSTART - 1); m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        name = head; sub(/^.*[^A-Za-z0-9_.-]/, "", name)
        val = m; sub(/^["'`]?[ \t]*([=:]|[ \t]is[ \t])[ \t]*["'`]?/, "", val)
        if (secret_name(name) && index(val, "[secret") != 1 && ((val ~ /[0-9]/ && length(val) >= 6) || length(val) >= 12))
            m = substr(m, 1, length(m) - length(val)) REDACTED
        out = out head m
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
