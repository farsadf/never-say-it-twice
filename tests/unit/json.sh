# Hook input is JSON and there is no JSON parser in sh. These cases are the ways a pattern search goes wrong.

field() { printf '%s' "$1" | json_fields | K=$2 awk -f "$L/json.awk" -f "$T/field.awk"; }
cat > "$T/field.awk" <<'EOF'
{ i = index($0, "\t"); if (substr($0, 1, i - 1) == ENVIRON["K"]) { printf "%s", jdec(substr($0, i + 1)); exit } }
EOF

# Why: a "command" key quoted inside file content must not be read as the real command.
J='{"tool_name":"Write","tool_input":{"file_path":"/p/a.ts","content":"x = \"{\\\"command\\\":\\\"evil\\\"}\""},"cwd":"/p"}'
ok "value by position, not by key search" "/p/a.ts|/p|" "$(field "$J" tool_input.file_path)|$(field "$J" cwd)|$(field "$J" tool_input.command)"

# Why: a command that is wrongly unescaped is matched against the wrong words.
J='{"tool_input":{"command":"printf \"a\\tb\\\\n\" > \"C:\\\\tmp\"\necho done"}}'
ok "escapes decode once" 'printf "a\tb\\n" > "C:\\tmp"'"${NL}echo done" "$(field "$J" tool_input.command)"

# Why: non-ASCII text must survive byte for byte, also when it arrives as \u escapes or a surrogate pair.
J='{"prompt":"\u0633\u0644\u0627\u0645 \ud83d\ude00 caf\u00e9"}'
ok "unicode escapes become UTF-8" "$(printf '\330\263\331\204\330\247\331\205 \360\237\230\200 caf\303\251')" "$(field "$J" prompt)"

# Why: array items and nested keys need distinct paths, or one overwrites the other.
J='{"a":[{"k":"x"},{"k":"y"}],"b":{"k":"z"},"n":12,"t":true}'
ok "paths through arrays and objects" "y|z|12|true" "$(field "$J" a.1.k)|$(field "$J" b.k)|$(field "$J" n)|$(field "$J" t)"

# Why: text we send back must be valid JSON whatever it contains, and a cut must not split a character.
enc() { printf '%s' "$1" | awk -f "$L/json.awk" -f "$T/enc.awk"; }
cat > "$T/enc.awk" <<'EOF'
{ s = s (NR > 1 ? "\n" : "") $0 } END { printf "%s|%s", jenc(s), cut("\330\263\331\204\330\247\331\205", 5) }
EOF
ok "encode and safe cut" 'say \"hi\"\\n\ttab\nline|'"$(printf '\330\263\331\204')" "$(enc 'say "hi"\n	tab'"${NL}line")"
