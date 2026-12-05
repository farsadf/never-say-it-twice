# The store, driven through the real `nsit` command in a scratch git project.

P=$T/store; mkdir -p "$P"
GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
(
    cd "$P" && git init -q -b main && printf '# Demo\n\n- Run tests with `npm test`\n- Keep functions small\n' > CLAUDE.md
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
Supersedes: none
IN
ok "a repeat adds nothing" "1" "$(has '^### ' "$M")"

# Why: a rule tied to a merge must end by itself when the merge happens, and not a moment before.
# The branch has no commits of its own yet, which a naive "is it an ancestor?" check would call merged.
nsit remember >/dev/null <<'IN'
Rule: Leave the pricing page alone
Why: the redesign rewrites it
Came from: the user, "leave that page alone until the redesign is merged"
Applies to: src/pages/pricing/**
Until: the redesign is merged
Enforce: warn edit
Supersedes: none
IN
expire >/dev/null
before=$(has 'Leave the pricing page alone' "$M")
( cd "$P" && git checkout -q redesign && echo x > page.txt && git add page.txt && git commit -q -m "redesign work" && git checkout -q main && git merge -q --no-ff redesign -m "Merge branch redesign" )
expire >/dev/null
ok "a rule ends when its branch is merged, not before" "1 0 1" \
   "$before $(has 'Leave the pricing page alone' "$M") $(has 'Ended: .*branch `redesign` is merged' "$P/.memory/ARCHIVE.md")"

# Why: a warned rule that is broken again must turn into a block; repeating the reminder is the failure.
nsit remember >/dev/null <<'IN'
Rule: Do not install with npm
Why: the lockfile is pnpm's
Came from: the user, "stop running npm install"
Applies to: whole project
Enforce: warn run npm install|i|add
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
