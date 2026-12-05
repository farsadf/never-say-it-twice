# Lists entries that carry an end condition: "id<TAB>day recorded<TAB>Until value". The ledger file is the argument.
BEGIN {
    ledger_load(ARGV[1])
    for (k = 1; k <= EN; k++) {
        u = field(k, "until"); if (u == "") continue
        from = field(k, "came from")
        day = match(from, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) ? substr(from, RSTART, 10) : "1970-01-01"
        print E_id[k] "\t" day "\t" u
    }
    exit
}
