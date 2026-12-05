# Commands are read like a shell reads them, then matched word by word. Rows are "pattern @@ command" (\n = newline).
# Each table goes to a file first: bash 3.2 cannot parse a heredoc with stray quotes inside $( ).

matchlib() { awk -f "$L/json.awk" -f "$L/shlex.awk" -f "$L/match.awk" "$@"; }
rows() { cat > "$T/rows"; }
cat > "$T/run.awk" <<'EOF'
BEGIN { FS = " @@ " }
{ shlex(jdec($2)); hit = 0; for (s = 1; s <= SEG_N; s++) if (run_match(s, $1)) hit = 1; printf "%s", hit ? "B" : "a" }
EOF
verdicts() { matchlib -f "$T/run.awk" "$T/rows"; }

# Why: words that are only quoted, echoed, commented or written to a file are not the command being run;
# blocking them is the false alarm a line grep gives.
rows <<'EOF'
npm install|i|add @@ git commit -m "stop using npm install"
npm install|i|add @@ echo npm install
npm install|i|add @@ # npm install\nls -la
npm install|i|add @@ cat <<'EOF' > notes.md\nnever run npm install here\nEOF
npm install|i|add @@ grep -r "npm install" docs/ | wc -l
EOF
ok "text that mentions a command is allowed" "aaaaa" "$(verdicts)"

# Why: the same command must be caught wherever a shell would really run it, or the guard is trivially bypassed.
rows <<'EOF'
npm install|i|add @@ cd app && npm install --save foo
npm install|i|add @@ echo "result: $(npm install 2>&1 | tail -1)"
npm install|i|add @@ CI=1 sudo -E /usr/local/bin/npm i
npm install|i|add @@ bash -lc 'cd x; npm install'
npm install|i|add @@ if ! npm install; then echo fail; fi
npm install|i|add @@ cat <<EOF\ntoday: $(npm install)\nEOF
npm install|i|add @@ npm --prefix web install
npm install|i|add @@ for d in a b; do (cd $d && npm add left-pad); done
npm install|i|add @@ echo `npm install`
npm install|i|add @@ timeout 60 npm install
EOF
ok "a real run is caught however it is wrapped" "BBBBBBBBBB" "$(verdicts)"

# Why: a flag guard must see the flag anywhere and in any spelling of a short cluster, but not a different flag.
rows <<'EOF'
git push --force|-f @@ git -C ../repo push origin main -f
git push --force|-f @@ git push --force-with-lease
git push --force|-f @@ git push origin main
git push --force|-f @@ git commit -m "git push --force"
tar -xzf @@ tar -zxvf a.tgz
EOF
ok "flags match anywhere, by letter for short ones" "BaaaB" "$(verdicts)"

# Why: the memory tool is approved without asking, so anything riding along with it must be visible:
# a second command, a substitution, a redirect or a parse failure each change one of these digits.
cat > "$T/facts.awk" <<'EOF'
{ shlex(jdec($0)); printf "%d%d%d%d ", SEG_N, SH_DYN, RED_N, SH_FAIL }
EOF
rows <<'EOF'
nsit remember <<'EOF'\nRule: keep $(this) as text\nEOF
nsit list; touch x
nsit end R1 "$(whoami)"
nsit list > out.txt
nsit end R1 "unclosed
EOF
ok "what rides along with a command is visible" "1000 2000 2100 1010 1001 " "$(matchlib -f "$T/facts.awk" "$T/rows")"

# Why: an unparseable command must not slip past a guard.
cat > "$T/loose.awk" <<'EOF'
BEGIN { FS = " @@ " } { printf "%d", loose_match($2, $1) }
EOF
rows <<'EOF'
npm install|i @@ npm install "oops
npm install|i @@ echo npminstall "oops
EOF
ok "loose match on a command that cannot be parsed" "10" "$(matchlib -f "$T/loose.awk" "$T/rows")"

# Why: a glob is matched as a glob, never turned into a pattern, so path characters cannot widen or break it.
cat > "$T/glob.awk" <<'EOF'
BEGIN { FS = " @@ " } { printf "%d", glob($1, $2) }
EOF
rows <<'EOF'
src/pages/** @@ src/pages/pricing/index.tsx
src/pages/** @@ src/pagesx/a.ts
src/*.ts @@ src/a/b.ts
src/*.ts @@ src/b.ts
*.md @@ docs/a/readme.md
src/pages/pricing @@ src/pages/pricing/a.tsx
**/test/** @@ a/b/test/c.js
a(b)[c].+ @@ a(b)[c].+
a.c @@ abc
EOF
ok "globs" "100111110" "$(matchlib -f "$T/glob.awk" "$T/rows")"

# Why: a path guard must also hold when the file is changed through the shell, not only through an edit tool.
cat > "$T/wt.awk" <<'EOF'
BEGIN { ROOT = "/p"; CWD = "/p"; CWD_AS_GIVEN = "/p" }
{ shlex(jdec($0)); write_targets("/p"); out = ""; for (i = 1; i <= WT_N; i++) out = out (i > 1 ? "," : "") WT[i]; printf "[%s]", out }
EOF
rows <<'EOF'
cd src && mv pages/a.tsx /tmp/x
echo x >> ./docs/n.md 2>&1
cat src/a.ts | grep x
cp a.txt b/c.txt
git checkout -- src/a.ts
EOF
ok "files a shell command writes" "[src/pages/a.tsx][docs/n.md][][b/c.txt][src/a.ts]" "$(matchlib -f "$T/wt.awk" "$T/rows")"
