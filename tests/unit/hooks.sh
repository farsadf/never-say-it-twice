# The hooks, driven through the launcher with the input shapes Claude Code sends.

P=$T/hooks; mkdir -p "$P/src/pages/pricing"
( cd "$P" && git init -q -b main && echo '# Demo' > CLAUDE.md && git add . && git commit -q -m init && git branch redesign )
SID=test-$$
hook() { printf '%s' "$2" | sh "$NSIT_HOME/hooks/run.sh" "$1"; }
pre() { hook PreToolUse "{\"session_id\":\"$SID\",\"cwd\":\"$P\",\"tool_name\":\"$1\",\"tool_input\":{\"$2\":\"$3\"}}"; }
verdict() { case $1 in *'"deny"'*) echo deny ;; *'"allow"'*) echo allow ;; *additionalContext*) echo context ;; '') echo none ;; *) echo other ;; esac; }
keep() { ( cd "$P" && sh "$NSIT_HOME/bin/nsit" remember >/dev/null 2>&1 ); }

keep <<'IN'
Rule: Leave the pricing page alone
Why: the redesign rewrites it
Came from: the user, "leave that page alone until the redesign is merged"
Applies to: src/pages/pricing/**
Until: the redesign is merged
Enforce: block edit
Supersedes: none
IN
keep <<'IN'
Rule: Do not install with npm
Why: the lockfile is pnpm's
Came from: the user, "stop running npm install"
Applies to: whole project
Enforce: warn run npm install|i|add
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
ok "only a lone nsit call is approved" "allow none" \
   "$(verdict "$(pre Bash command 'nsit list')") $(verdict "$(pre Bash command 'nsit list; touch x')")"

# Why: a guard that fires on the words inside a commit message is the "dumb grep" this plugin must not be.
quoted=$(verdict "$(pre Bash command 'git commit -m \"stop using npm install\"')")
ok "a warned command is stopped and counted; the same words in quotes are not" "none deny 1" \
   "$quoted $(verdict "$(pre Bash command 'cd app && npm i left-pad')") $(grep -c 'warn run .*breaches: 1' "$P/.memory/MEMORY.md")"

# Why: a rule tied to a merge must be gone the moment the merge is real, not at the next session.
( cd "$P" && git checkout -q redesign && echo x > page.txt && git add page.txt && git commit -q -m "redesign work" && git checkout -q main && git merge -q --no-ff redesign -m "Merge branch redesign" )
ok "the block lifts by itself once the branch is merged" "none 1" \
   "$(verdict "$(pre Write file_path "$P/src/pages/pricing/index.tsx")") $(grep -c 'Ended: .*branch `redesign` is merged' "$P/.memory/ARCHIVE.md")"

hook SessionEnd "{\"session_id\":\"$SID\",\"cwd\":\"$P\"}"
