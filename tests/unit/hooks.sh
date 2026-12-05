# The hooks, driven through the launcher with the input shapes Claude Code sends.

P=$T/hooks; mkdir -p "$P/src/pages/pricing"
( cd "$P" && git init -q && git symbolic-ref HEAD refs/heads/main && printf '# Demo\n\n- Never run `yarn install`; this project uses pnpm\n' > CLAUDE.md && git add . && git commit -q -m init && git branch redesign )
printf 'PAYMENT_KEY=%s\n' "live_4455667788" > "$P/.env"
SID=test-$$
hook() { printf '%s' "$2" | sh "$NSIT_HOME/hooks/run.sh" "$1"; }
pre() { hook PreToolUse "{\"session_id\":\"$SID\",\"cwd\":\"$P\",\"tool_name\":\"$1\",\"tool_input\":{\"$2\":\"$3\"}}"; }
tell() { hook UserPromptSubmit "{\"session_id\":\"$SID\",\"cwd\":\"$P\",\"prompt\":\"$1\"}"; }
ran() { hook "$1" "{\"session_id\":\"$SID\",\"cwd\":\"$P\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$2\"},\"error\":\"$3\"}"; }
stop() { hook Stop "{\"session_id\":\"$SID\",\"cwd\":\"$P\"}"; }
M=$P/.memory/MEMORY.md
verdict() { case $1 in *'"deny"'*) echo deny ;; *'"allow"'*) echo allow ;; *additionalContext*) echo context ;; '') echo none ;; *) echo other ;; esac; }
keep() { ( cd "$P" && sh "$NSIT_HOME/bin/nsit" remember >/dev/null 2>&1 ); }

keep <<'IN'
Rule: Leave the pricing page alone
Why: the redesign rewrites it
Came from: the user, "leave that page alone until the redesign is merged"
Applies to: src/pages/pricing/**
Until: merged redesign
Enforce: block edit
Supersedes: none
IN
keep <<'IN'
Rule: Do not install with npm
Why: the lockfile is pnpm's
Came from: the user, "stop running npm install"
Applies to: whole project
Enforce: warn run npm install|i|add
Until: none
Supersedes: none
IN

# Why: a rule for one folder must stay out of every other task, and still be there when that folder is touched.
brief=$(hook SessionStart "{\"session_id\":\"$SID\",\"cwd\":\"$P\",\"source\":\"resume\"}")
case $brief in *'pricing page'*) inbrief=yes ;; *'npm'*) inbrief=no ;; *) inbrief=empty ;; esac
ok "a folder rule is not in the brief; it comes up when the folder is read, and only there" "no context none" \
   "$inbrief $(verdict "$(pre Read file_path "$P/src/pages/pricing/index.tsx")") $(verdict "$(pre Read file_path "$P/README.md")")"

# Why: a block must hold whichever tool does the writing.
ok "an edit in a blocked folder is stopped, also through the shell" "deny deny none" \
   "$(verdict "$(pre Write file_path "$P/src/pages/pricing/index.tsx")") $(verdict "$(pre Bash command 'echo hi > src/pages/pricing/a.tsx')") $(verdict "$(pre Write file_path "$P/src/app.ts")")"

# Why: the memory tool must work with no permission grants, without becoming a way to run anything else.
ok "the memory tool is approved alone or with an echo beside it; joined to another command it is sent back to be split" "allow allow deny" \
   "$(verdict "$(pre Bash command 'nsit list')") $(verdict "$(pre Bash command 'nsit list; echo \"exit: $?\"')") $(verdict "$(pre Bash command 'nsit list; touch x')")"

# Why: a guard that fires on the words inside a commit message is the "dumb grep" this plugin must not be.
quoted=$(verdict "$(pre Bash command 'git commit -m \"stop using npm install\"')")
ok "a warned command is stopped and counted; the same words in quotes are not" "none deny 1" \
   "$quoted $(verdict "$(pre Bash command 'cd app && npm i left-pad')") $(grep -c 'warn run .*breaches: 1' "$P/.memory/MEMORY.md")"

# Why: a rule tied to a merge must be gone the moment the merge is real, not at the next session.
early=$(verdict "$(pre Bash command 'nsit end R1 \"git branch --merged lists redesign\"')")     # an empty branch looks merged; it is not
( cd "$P" && git checkout -q redesign && echo x > page.txt && git add page.txt && git commit -q -m "redesign work" && git checkout -q main && git merge -q --no-ff redesign -m "Merge branch redesign" )
ok "the agent cannot end the rule early; the block lifts by itself once the branch is merged" "deny none 1" \
   "$early $(verdict "$(pre Write file_path "$P/src/pages/pricing/index.tsx")") $(grep -c 'Ended: .*branch `redesign` is merged' "$P/.memory/ARCHIVE.md")"

# Why: the plugin must work in any language. Code brings up what a message names and leaves the reading to Claude;
# it keeps nothing from the wording, and the person's words it saves for this session carry no secret.
keep <<'IN'
Rule: Bump the version in package.json before tagging
Why: the publish job reads the version from the tag
Came from: the user, "always bump the version first when we release"
Applies to: task: release, släpp
Until: we launch v2
Enforce: none
Supersedes: none
IN
says() { case $1 in *"$2"*) printf %s "$3" ;; esac; }
sv=$(tell "Inför släppet: från och med nu ska nyckeln live_4455667788 aldrig skrivas till loggen.")
stop
ok "a Swedish message gets the memory check and the entry for its task; code keeps nothing from it, saves no secret" "check entry 0 0" \
   "$(says "$sv" "Memory check" check) $(says "$sv" "Bump the version" entry) $(grep -c 'loggen' "$M") $(grep -c live_4455667788 "$(scratch_dir "$SID")/said")"

# Why: lifting a block is the person's call, in whatever language they speak; the agent cannot invent their words.
( cd "$P" && sh "$NSIT_HOME/bin/nsit" block R2 >/dev/null )
invented=$(verdict "$(pre Bash command 'nsit unblock R2 \"the user said npm is fine now\"')")
tell "Okej, du får använda npm install igen." >/dev/null
ok "a block is lifted only with words the person really wrote" "deny allow" \
   "$invented $(verdict "$(pre Bash command 'nsit unblock R2 \"du får använda npm install igen\"')")"

# Why: a failure is only learned from if the fix is kept; next time the failing command must not be tried blind.
ran PostToolUseFailure "npm run build" 'Exit code 127\nsh: tsc: command not found'
ran PostToolUse "pnpm build" "" >/dev/null; stop
keep <<'IN'
Failed: make site
Works: make clean && make site
Why: a stale build folder from the last run breaks the site target
IN
ok "a failure and its fix become a lesson: one paired by code stops the command once, a recorded one every time, and the fix that holds it goes through" "1 deny none deny deny none" \
   "$(grep -c 'Works: `pnpm build`' "$M") $(verdict "$(pre Bash command 'cd . && npm run build')") $(verdict "$(pre Bash command 'npm run build')") $(verdict "$(pre Bash command 'make site')") $(verdict "$(pre Bash command 'make site')") $(verdict "$(pre Bash command 'make clean && make site')")"

# Why: the agent hides a failure behind an echo of the exit status, in whatever words it picks; the failure and
# the fix in the same call must still become a lesson.
hook PostToolUse "{\"session_id\":\"$SID\",\"cwd\":\"$P\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"sh bygg.sh; echo \\\"slutkod: \$?\\\"; sh bygg.sh --lokal; echo \\\"slutkod: \$?\\\"\"},\"tool_response\":{\"stdout\":\"fel: nätverket saknas\\nslutkod: 1\\nklart\\nslutkod: 0\",\"stderr\":\"\"}}" >/dev/null; stop
ok "a status the agent echoed in its own words is read, so a failure and its fix in one call become a lesson" "1" \
   "$(grep -c 'Works: `sh bygg.sh --lokal`' "$M")"

# Why: a rule for one folder leaks into every task if the agent reads the whole memory file to be thorough.
ok "reading the memory files is stopped once and pointed to a lookup; git is left alone" "none deny none" \
   "$(verdict "$(pre Bash command 'git add .memory/MEMORY.md')") $(verdict "$(pre Bash command 'cat .memory/MEMORY.md')") $(verdict "$(pre Read file_path "$P/.memory/MEMORY.md")")"

# Why: a note on every message gets skipped in a long task; the first step after a message must face the check.
tell "Fix the header." >/dev/null
first=$(verdict "$(pre Read file_path "$P/README.md")"); again=$(verdict "$(pre Read file_path "$P/README.md")")
tell "Fix the footer." >/dev/null
ok "the first tool call after a message is held once for the memory check; the call sent again and the memory tool go through" "deny none allow" \
   "$first $again $(verdict "$(pre Bash command 'nsit list')")"

hook SessionEnd "{\"session_id\":\"$SID\",\"cwd\":\"$P\"}"
