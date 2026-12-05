# JSON string helpers and small text helpers shared by every program.
# Everything runs under LC_ALL=C, so a string is a sequence of bytes.

# Body of a JSON string (without the quotes) -> text. One pass, no per-character loop.
function jdec(s,   n, a, i, p, c, out, cp, lo) {
    n = split(s, a, /[\\]/)
    if (n < 2) return s
    out = a[1]
    for (i = 2; i <= n; i++) {
        p = a[i]
        if (p == "") { out = out "\\" a[i + 1]; i++; continue }    # "\\" is one backslash, then plain text
        c = substr(p, 1, 1); p = substr(p, 2)
        if (c == "n") out = out "\n" p
        else if (c == "t") out = out "\t" p
        else if (c == "r") out = out p
        else if (c == "b" || c == "f") out = out " " p
        else if (c == "u") {
            cp = hex(substr(p, 1, 4)); p = substr(p, 5)
            if (cp >= 55296 && cp <= 56319 && p == "" && substr(a[i + 1], 1, 1) == "u") {    # surrogate pair
                lo = hex(substr(a[i + 1], 2, 4))
                if (lo >= 56320 && lo <= 57343) { cp = 65536 + (cp - 55296) * 1024 + lo - 56320; p = substr(a[i + 1], 6); i++ }
            }
            out = out utf8(cp) p
        }
        else out = out c p                                         # \" and \/
    }
    return out
}

function hex(h,   i, v, d) {
    v = 0; h = tolower(h)
    for (i = 1; i <= 4; i++) { d = index("0123456789abcdef", substr(h, i, 1)); if (!d) return 65533; v = v * 16 + d - 1 }
    return v
}

# Code point -> UTF-8 bytes. Control characters other than tab and newline become a space.
function utf8(cp) {
    if (cp < 32) return (cp == 9 || cp == 10) ? sprintf("%c", cp) : " "
    if (cp < 128) return sprintf("%c", cp)
    if (cp < 2048) return sprintf("%c%c", 192 + int(cp / 64), 128 + cp % 64)
    if (cp < 65536) return sprintf("%c%c%c", 224 + int(cp / 4096), 128 + int(cp / 64) % 64, 128 + cp % 64)
    return sprintf("%c%c%c%c", 240 + int(cp / 262144), 128 + int(cp / 4096) % 64, 128 + int(cp / 64) % 64, 128 + cp % 64)
}

# Text -> body of a JSON string.
function jenc(s) {
    s = replace(s, "\\", "\\\\"); s = replace(s, "\"", "\\\"")
    s = replace(s, "\n", "\\n"); s = replace(s, "\t", "\\t"); s = replace(s, "\r", "")
    gsub(/[\001-\037]/, " ", s)
    return s
}

# Literal replace: no pattern, so no character in "from" or "to" is special.
function replace(s, from, to,   out, i, n) {
    n = length(from); out = ""
    while ((i = index(s, from)) > 0) { out = out substr(s, 1, i - 1) to; s = substr(s, i + n) }
    return out s
}

# At most n bytes of s, never ending in the middle of a UTF-8 character.
function cut(s, n,   c) {
    if (length(s) <= n) return s
    while (n > 0) { c = substr(s, n + 1, 1); if (c < "\200" || c > "\277") break; n-- }
    return substr(s, 1, n)
}

function trim(s) { sub(/^[ \t\r]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }

# Lower-case words of s (letters, digits, and bytes of non-ASCII text) into W[word] = 1; returns how many.
function words(s, W,   n, a, i, c) {
    s = tolower(s); gsub(/[^a-z0-9\200-\377]+/, " ", s)
    n = split(s, a, " "); c = 0
    for (i = 1; i <= n; i++) if (length(a[i]) > 2 && !(a[i] in STOP) && !(a[i] in W)) { W[a[i]] = 1; c++ }
    return c
}

# Share of a's words that also appear in b (0..1).
function overlap(a, b,   A, B, w, n, hit) {
    n = words(a, A); words(b, B); hit = 0
    if (n == 0) return 0
    for (w in A) if (w in B) hit++
    return hit / n
}

BEGIN {
    split("the and for that this with from have has are was were not but you your our can will its use using when then than into over them they been should would could about there their what which while also only just some any all", _stop, " ")
    for (_i in _stop) STOP[_stop[_i]] = 1
}

# How alike two short texts are: shared words over all words (0..1).
function similar(a, b,   A, B, w, na, nb, hit) {
    na = words(a, A); nb = words(b, B); hit = 0
    for (w in A) if (w in B) hit++
    return (na + nb - hit) ? hit / (na + nb - hit) : 0
}
