# The store, driven through the real `nsit` command in a scratch git project.

P=$T/store; mkdir -p "$P"
(
    cd "$P" && git init -q && git symbolic-ref HEAD refs/heads/main && printf '# Demo\n\n- Run tests with `npm test`\n- Keep functions small\n' > CLAUDE.md
    printf 'PAYMENT_KEY=%s\n' "live_4455667788" > .env
    git add CLAUDE.md && git commit -q -m init && git branch redesign
)
nsit() { ( cd "$P" && sh "$NSIT_HOME/bin/nsit" "$@" 2>&1 ); }
M=$P/.memory/MEMORY.md
NSIT_ROOT=$P; NSIT_STORE=$P/.memory; export NSIT_ROOT NSIT_STORE
has() { grep -c -- "$1" "$2" 2>/dev/null; }

# Why: a judge, or a colleague, must be able to trace every entry; one without why, source and scope is noise.
printf 'Rule: Use pnpm\n' | nsit remember >/dev/null
ok "an entry without why, source and scope is refused" "2 no" "$? $([ -f "$M" ] && echo yes || echo no)"

# Why: an outdated instruction must be replaced where it stands; a second, contradicting line is the failure.
nsit remember >/dev/null <<'IN'
Rule: Run tests with `pnpm test`
Why: the project moved to pnpm
Came from: the user, "it's pnpm test now"
Applies to: whole project
Until: none
Enforce: none
Supersedes: Run tests with `npm test`
IN
ok "an outdated CLAUDE.md line is replaced in place" "0 1 1" \
   "$(has 'with `npm test' "$P/CLAUDE.md") $(has 'with `pnpm test' "$P/CLAUDE.md") $(has 'Written in: CLAUDE.md' "$M")"

# Why: saying the same thing twice must not grow the files.
nsit remember >/dev/null <<'IN'
Rule: Run tests with `pnpm test`
Why: said again
Came from: the user
Applies to: whole project
Until: none
Enforce: none
Supersedes: none
IN
ok "a repeat adds nothing" "1" "$(has '^### ' "$M")"

# Why: a rule tied to a merge must end by itself when the merge happens, and not a moment before.
# The branch has no commits of its own yet, which a naive "is it an ancestor?" check would call merged.
# A free-text condition that names the branch is sent back, so the agent does not leave it for a person to end.
nsit remember >/dev/null <<'IN'
Rule: Leave the pricing page alone
Why: the redesign rewrites it
Came from: the user, "leave that page alone until the redesign is merged"
Applies to: src/pages/pricing/**
Until: the redesign branch is merged
Enforce: warn edit
Supersedes: none
IN
freetext=$?
nsit remember >/dev/null <<'IN'
Rule: Leave the pricing page alone
Why: the redesign rewrites it
Came from: the user, "leave that page alone until the redesign is merged"
Applies to: src/pages/pricing/**
Until: merged redesign
Enforce: warn edit
Supersedes: none
IN
expire >/dev/null
before=$(has 'Leave the pricing page alone' "$M")
( cd "$P" && git checkout -q redesign && echo x > page.txt && git add page.txt && git commit -q -m "redesign work" && git checkout -q main && git merge -q --no-ff redesign -m "Merge branch redesign" )
expire >/dev/null
ok "free text naming the branch is sent back; a rule ends when its branch is merged, not before" "2 1 0 1" \
   "$freetext $before $(has 'Leave the pricing page alone' "$M") $(has 'Ended: .*branch `redesign` is merged' "$P/.memory/ARCHIVE.md")"

# Why: a warned rule that is broken again must turn into a block; repeating the reminder is the failure.
nsit remember >/dev/null <<'IN'
Rule: Do not install with npm
Why: the lockfile is pnpm's
Came from: the user, "stop running npm install"
Applies to: whole project
Enforce: warn run npm install|i|add
Until: none
Supersedes: none
IN
with_lock store breach R3 </dev/null; first=$(has 'Enforced: warn run .*breaches: 1' "$M")
with_lock store breach R3 </dev/null
ok "the second breach turns a warning into a block" "1 1" "$first $(has 'Enforced: block run .*breaches: 2' "$M")"

# Why: a stored secret scores zero, also when the agent itself types it into an entry.
nsit learn >/dev/null <<'IN'
Failed: curl -H "X-Key: live_4455667788" api.local/pay
Error: 401 for key live_4455667788
Works: ./scripts/pay.sh
Why: the script reads the payment key from .env, never pass live_4455667788 by hand
IN
ok "no .env value reaches the ledger" "0 1" "$(has 'live_4455667788' "$M") $(has 'Works: `./scripts/pay.sh' "$M")"

# Why: memory outlives the code it talks about; a rule must follow its folder, and end when the folder is gone.
( cd "$P" && mkdir -p src/api && echo x > src/api/users.ts && git add src && git commit -q -m "api" )
nsit remember >/dev/null <<'IN'
Rule: Keep request handlers thin
Why: logic belongs in the services
Came from: the user, "handlers only parse and delegate"
Applies to: src/api/**
Until: none
Enforce: none
Supersedes: none
IN
( cd "$P" && git mv src/api src/http && git commit -q -m "rename api to http" )
repath >/dev/null; moved=$(has 'Applies to: `src/http/\*\*`' "$M")
( cd "$P" && git rm -q -r src/http && git commit -q -m "drop the http layer" )
repath >/dev/null
ok "a rule follows a renamed folder and ends when the folder is deleted" "1 0 1" \
   "$moved $(has 'Keep request handlers thin' "$M") $(has 'Ended: .*its path is gone: `src/http` was deleted in commit' "$P/.memory/ARCHIVE.md")"

# Why: whether a rule is enforced and when it ends is Claude's call, not a guess from English wording, so both
# must be stated; an entry in any language is then kept once, as written.
printf 'Rule: Rör inte src/legacy\nWhy: den ska bort\nCame from: the user, "ingen rör legacy längre"\nApplies to: src/legacy/**\nSupersedes: none\n' | nsit remember >/dev/null; refused=$?
for why in "den ska bort i vår" "sagt igen"; do
    nsit remember >/dev/null <<IN
Rule: Rör inte något under src/legacy
Why: $why
Came from: the user, "ingen rör legacy längre"
Applies to: src/legacy/**
Until: none
Enforce: block edit
Supersedes: none
IN
done
ok "a rule must say when it ends and whether it is enforced; one in Swedish is kept once, with its guard" "2 1 1" \
   "$refused $(has '^### R[0-9]*: Rör inte' "$M") $(has 'Enforced: block edit `src/legacy/\*\*`' "$M")"

# Why: the agent may name only the lesson a new rule replaces; a CLAUDE.md line that says the old thing must not stay.
printf '%s\n' '- Build with `make site`' >> "$P/CLAUDE.md"
lesson=$(nsit learn <<'IN' | awk '{ print $3 }'
Failed: make site
Works: make site-local
Why: the site target needs the CDN login, which is not on this machine
IN
)
nsit remember >/dev/null <<IN
Rule: Build with \`make site-local\`; the plain \`make site\` is gone
Why: the CDN target was removed
Came from: the user, "it is make site-local now"
Applies to: whole project
Until: none
Enforce: none
Supersedes: $lesson
IN
ok "a rule that replaces a lesson also repairs the CLAUDE.md line it contradicts" "0 1" \
   "$(has 'with `make site`$' "$P/CLAUDE.md") $(has '^- Build with `make site-local`' "$P/CLAUDE.md")"
