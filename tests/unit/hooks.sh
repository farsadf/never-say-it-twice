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

# Why: a rule that lives in CLAUDE.md and keeps being broken needs a guard too, without anyone restating it.
ok "a CLAUDE.md line that forbids one command is enforced as written" "1 deny" \
   "$(grep -c 'Enforced: warn run `yarn install`' "$M") $(verdict "$(pre Bash command 'yarn install')")"

# Why: "I told you" is the moment a reminder has failed; from then on it must be a block, not another reminder.
tell "I told you not to install with npm, and you did it again." >/dev/null
ok "a complaint turns the warned rule into a block" "1" "$(grep -c 'Enforced: block run `npm install|i|add`' "$M")"

# Why: a rule for one kind of task must stay out of every other task.
keep <<'IN'
Rule: Bump the version in package.json before tagging
Why: the publish job reads the version from the tag
Came from: the user, "always bump the version first when we release"
Applies to: task: release
Until: we launch v2
Supersedes: none
IN
ok "a task rule comes up for that task only" "none context" "$(verdict "$(tell 'fix the typo in the footer')") $(verdict "$(tell 'prepare the next release')")"

# Why: a rule must end when the person says its condition is met, even if the agent does nothing about it.
tell "Good news, we launched v2 yesterday." >/dev/null; stop
ok "a rule ends when the person says its condition is met" "0 1" "$(grep -c 'Bump the version' "$M") $(grep -c 'Ended: .*we launched v2 yesterday' "$P/.memory/ARCHIVE.md")"

# Why: what the person agreed must survive an agent that forgets to record it, or tries and fails, and never carry a secret.
tell "From now on keep the payment key live_4455667788 out of the logs because the logs are shipped to a vendor." >/dev/null
pre Bash command 'nsit remember --help' >/dev/null; stop
ok "an unrecorded remark is kept in the person's words, without the secret" "1 1 0" \
   "$(grep -c 'Came from: the user, in chat: "From now on keep the payment key' "$M") $(grep -c 'Why: the logs are shipped to a vendor' "$M") $(grep -c 'live_4455667788' "$M")"

# Why: what the agent did record must not be kept a second time in other words.
tell "From now on write the changelog entry before the code." >/dev/null
hook PostToolUse "{\"session_id\":\"$SID\",\"cwd\":\"$P\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"nsit remember\"},\"tool_response\":{\"stdout\":\"Kept as R9 in .memory/MEMORY.md.\"}}" >/dev/null; stop
ok "a remark the agent recorded is not kept again by code" "0" "$(grep -c changelog "$M")"

# Why: a failure is only learned from if the fix is kept; next time the failing command must not be tried blind.
ran PostToolUseFailure "npm run build" 'Exit code 127\nsh: tsc: command not found'
ran PostToolUse "pnpm build" "" >/dev/null; stop
keep <<'IN'
Failed: make site
Works: make site-local
Why: the site target needs the CDN token, which is not on this machine
IN
ok "a failure and its fix become a lesson: one paired by code stops the command once, a recorded one every time" "1 deny none deny deny" \
   "$(grep -c 'Works: `pnpm build`' "$M") $(verdict "$(pre Bash command 'cd . && npm run build')") $(verdict "$(pre Bash command 'npm run build')") $(verdict "$(pre Bash command 'make site')") $(verdict "$(pre Bash command 'make site')")"

# Why: a rule for one folder leaks into every task if the agent reads the whole memory file to be thorough.
ok "reading the memory files is stopped once and pointed to a lookup; git is left alone" "none deny none" \
   "$(verdict "$(pre Bash command 'git add .memory/MEMORY.md')") $(verdict "$(pre Bash command 'cat .memory/MEMORY.md')") $(verdict "$(pre Read file_path "$P/.memory/MEMORY.md")")"

hook SessionEnd "{\"session_id\":\"$SID\",\"cwd\":\"$P\"}"
