# Turns JSON tokens (one per line, see json_fields in common.sh) into "key.path<TAB>value", one line per leaf.
# A value is found by where it sits in the structure, so text inside a string can never pass for a key.
# String values keep their JSON escapes (so a field is always one line); jdec() in json.awk decodes them.
BEGIN { FS = "\001"; d = 0 }
$0 == "{" || $0 == "[" { d++; obj[d] = ($0 == "{"); key[d] = obj[d] ? "" : 0; want_key = obj[d]; next }
$0 == "}" || $0 == "]" { d--; want_key = 0; next }
$0 == "," { if (obj[d]) want_key = 1; else key[d]++; next }
$0 == ":" { next }
want_key { key[d] = substr($0, 2, length($0) - 2); want_key = 0; next }
{
    p = key[1]; for (i = 2; i <= d; i++) p = p "." key[i]
    v = $0; if (substr(v, 1, 1) == "\"") v = substr(v, 2, length(v) - 2)
    print p "\t" v
}
