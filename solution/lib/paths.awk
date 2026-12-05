# Lists the paths that entries are tied to: "id<TAB>path" for every glob in "Applies to", wildcards cut off.
# The ledger file is the argument.
BEGIN {
    ledger_load(ARGV[1])
    for (k = 1; k <= EN; k++) if (scope(k) == "paths") {
        n = split(SCOPE_ARG, a, ",")
        for (i = 1; i <= n; i++) { p = trim(a[i]); sub(/[*?].*$/, "", p); sub(/\/$/, "", p); if (p != "") print E_id[k] "\t" p }
    }
    exit
}
