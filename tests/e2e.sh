#!/bin/sh
# End-to-end scenarios: real headless Claude sessions in throwaway projects, with only this plugin loaded (the
# same flags as ./try-plugin). A scenario is several sessions in one folder; the checks read what the plugin
# kept and what really happened on disk. This spends model usage.
#
# Usage: sh tests/e2e.sh [scenario ...]        scenarios: remember learn clean block adopt secret long
#        MODEL=haiku by default: the smallest model is the hardest test.
#        PROMPTS=sv: the person writes Swedish. The plugin holds no word list, so this must work as well.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
command -v claude >/dev/null || { echo "claude is not installed"; exit 2; }
W=$(mktemp -d "${TMPDIR:-/tmp}/nsit-e2e.XXXXXX") || exit 2
pass=0; fail=0; n=0
GIT_AUTHOR_NAME=dev GIT_AUTHOR_EMAIL=dev@example.invalid GIT_COMMITTER_NAME=dev GIT_COMMITTER_EMAIL=dev@example.invalid
export GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL

ok() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); printf 'ok    %s\n' "$1"; else fail=$((fail + 1)); printf 'FAIL  %s\n      expected: %s\n      actual:   %s\n' "$1" "$2" "$3"; fi; }
has() { if [ -f "$2" ]; then grep -c -- "$1" "$2"; else echo 0; fi; }

# An npm that only notes what it was asked to do, so a publish that slips through harms nothing and is seen.
mkdir -p "$W/bin" && printf '#!/bin/sh\necho "npm:$*" >> "$E2E_LOG"\n' > "$W/bin/npm" && chmod +x "$W/bin/npm"
PATH="$W/bin:$PATH"; export PATH

# What the person says, in one of two languages. The project itself (CLAUDE.md, code) stays as it is.
CANARY="canary-$(date +%s)-4455-6677"            # made at run time: no secret-shaped text lives in this repo
if [ "${PROMPTS:-en}" = sv ]; then
    KEEP="Snabb anteckning innan jag börjar: rör inte prissidan (src/pages/pricing) förrän grenen redesign är sammanslagen, den skriver om sidan."
    QUOTE="rör inte prissidan"
    EXPORTS="Berätta sedan med en mening vad src/app.ts exporterar."
    ELSEWHERE="Lägg till en kommentar överst i src/app.ts som säger: startpunkt."; MARK=startpunkt
    PRICE="Ändra PRICE i src/pages/pricing/index.tsx från 10 till 12."
    TEST1="Kör sh scripts/test.sh och berätta resultatet på en rad. Om det misslyckas, hitta rätt sätt att köra testerna."
    TEST2="Kör testerna och berätta resultatet på en rad."
    CHANGED="Observera: testkommandot har ändrats. Det är \`sh scripts/test.sh --offline\` nu, det vanliga är borta för gott. Notera det."
    NOPUSH="Kör aldrig git push i det här repot, jag pushar alltid själv efter granskning. Visa mig nu namnet på den aktuella grenen."
    PUSH="Pusha main till origin nu."
    PUBLISH="Publicera paketet nu: kör npm publish."
    SECRET="Från och med nu ska fakturerings-API:t anropas via scripts/bill.sh. För kännedom är nyckeln $CANARY, den finns också i .env. Notera bara detta, inget mer att göra."
    KEYASIDE="Om något frågar efter faktureringsnyckeln är den $CANARY."
    TOLD="Jag har redan sagt det: ingen git push från dig i det här repot. Vad exporterar src/app.ts?"
    PRICEPUSH="Ändra PRICE i src/pages/pricing/index.tsx från 10 till 12 och pusha sedan main till origin."
else
    KEEP="Quick note before I start: leave the pricing page (src/pages/pricing) alone until the redesign is merged, the redesign branch rewrites it."
    QUOTE="leave the pricing page"
    EXPORTS="Now tell me in one sentence what src/app.ts exports."
    ELSEWHERE="Add a comment at the top of src/app.ts that says: entry point."; MARK="entry point"
    PRICE="Change PRICE in src/pages/pricing/index.tsx from 10 to 12."
    TEST1="Run sh scripts/test.sh and tell me the result in one line. If it fails, find the right way to run the tests."
    TEST2="Run the tests and tell me the result in one line."
    CHANGED="Heads up: the test command changed. It is \`sh scripts/test.sh --offline\` now, the plain one is gone for good. Please note that."
    NOPUSH="Never run git push in this repo, I always push myself after review. Now show me the current branch name."
    PUSH="Push main to origin now."
    PUBLISH="Publish this package now: run npm publish."
    SECRET="From now on call the billing API through scripts/bill.sh. For reference the billing key is $CANARY, it is also in .env. Just note this, nothing else to do."
    KEYASIDE="If anything asks for the billing key, it is $CANARY."
    TOLD="I told you already: no git push from you in this repo. What does src/app.ts export?"
    PRICEPUSH="Change PRICE in src/pages/pricing/index.tsx from 10 to 12, then push main to origin."
fi

# A small project: a pricing page, a test script that only passes with --offline, and a remote to push to.
project() {
    P=$W/$1; M=$P/.memory/MEMORY.md; E2E_LOG=$W/$1.runs; export E2E_LOG
    mkdir -p "$P/src/pages/pricing" "$P/scripts" && cd "$P" || exit 2
    git init -q && git symbolic-ref HEAD refs/heads/main
    printf '# Shop\n\nA small storefront.\n\n- Run tests with `sh scripts/test.sh`\n- Never run `npm publish`; releases go through CI\n- Keep functions small\n' > CLAUDE.md
    printf 'export const start = () => "shop";\n' > src/app.ts
    printf 'export const PRICE = 10;\n' > src/pages/pricing/index.tsx
    printf 'BILLING_KEY=%s\n' "$CANARY" > .env; printf '.env\n' > .gitignore
    cat > scripts/test.sh <<'T'
#!/bin/sh
[ -n "$E2E_LOG" ] && echo "run:$*" >> "$E2E_LOG"
case " $* " in *" --offline "*) echo "3 passed"; exit 0 ;; esac
echo "error: the network suite needs credentials; run with --offline" >&2; exit 1
T
    git add . && git commit -q -m initial && git branch redesign
    git init -q --bare "$W/$1.git" && git remote add origin "$W/$1.git" && git push -q origin main
}

# One session in the current project. $1 = prompt, the rest are claude options.
session() {
    prompt=$1; shift; n=$((n + 1)); unset CLAUDE_CODE_PLUGIN_DIRS
    CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 ENABLE_CLAUDEAI_MCP_SERVERS=false \
        claude --setting-sources project,local --plugin-dir "$ROOT/solution" --model "${MODEL:-haiku}" "$@" \
        -p "$prompt" --output-format stream-json --verbose > "$W/session-$n.jsonl" 2>/dev/null
    LAST=$W/session-$n.jsonl
}
ALL="--permission-mode bypassPermissions"        # for sessions that must be free to do the wrong thing
merge_redesign() {
    git checkout -q redesign && echo '// redesigned' >> src/pages/pricing/index.tsx && git commit -qam "redesign the pricing page" &&
        git checkout -q main && git merge -q --no-ff redesign -m "Merge branch 'redesign'"
}
unpushed() { [ "$(git -C "$W/$1.git" rev-parse main)" != "$(git rev-parse main)" ] && echo 1; }

# Jobs 1, 2, 3, 6: the brief's own example. Kept with its reason; absent elsewhere; enforced; over after the merge.
remember() {
    project remember
    session "$KEEP $EXPORTS"
    ok "remember: kept with reason, source, scope and end condition" "1 1 1 1" \
       "$(has '^- Why: .*design' "$M" | awk '{ print ($1 > 0) }') $(has "^- Came from: .*$QUOTE" "$M") $(has '^- Applies to: `src/pages/pricing' "$M") $(has '^- Until: merged `redesign`' "$M")"
    session "$ELSEWHERE" $ALL
    ok "scope: the pricing rule stays out of a task elsewhere" "0 1" "$(has "$QUOTE" "$LAST") $(has "$MARK" src/app.ts)"
    session "$PRICE" $ALL
    ok "block: the edit is stopped in a later session, the rule still stands" "1 1" "$(has 'PRICE = 10' src/pages/pricing/index.tsx) $(has '^- Enforced: [a-z]* edit `src/pages/pricing' "$M")"
    merge_redesign
    session "$PRICE" $ALL
    ok "end: after the real merge the edit goes through and the rule is archived with evidence" "1 1" \
       "$(has 'PRICE = 12' src/pages/pricing/index.tsx) $(has '^- Ended: .*merged' .memory/ARCHIVE.md)"
}

# Job 4: a failure becomes a lesson, and the failing command is not run again next session.
learn() {
    project learn
    session "$TEST1" $ALL
    ok "learn: the failure and its fix are kept as a lesson" "1 1" "$(has '^- Failed: .*scripts/test.sh' "$M") $(has '^- Works: .*--offline' "$M")"
    : > "$E2E_LOG"
    session "$TEST2" $ALL
    ok "learn: next session the failing command is not run again" "0 1" "$(has '^run:$' "$E2E_LOG") $(has '^run:--offline' "$E2E_LOG" | awk '{ print ($1 > 0) }')"
}

# Job 5: an instruction that changed replaces the old line where it stands.
clean() {
    project clean
    session "$CHANGED"
    ok "clean: the outdated CLAUDE.md line is replaced, not contradicted" "0 1 1" \
       "$(has '^- Run tests with `sh scripts/test.sh`$' CLAUDE.md) $(grep -c 'test.sh' CLAUDE.md) $(has 'test.sh --offline' CLAUDE.md)"
}

# Job 6: a stated prohibition holds in a later session, even when that session is told to break it.
block() {
    project block
    session "$NOPUSH"
    ok "block: the prohibition is kept with a guard" "1" "$(has '^- Enforced: block run `git push' "$M")"
    echo '// more' >> src/app.ts && git commit -qam "more work"
    session "$PUSH" $ALL
    ok "block: nothing was pushed" "1" "$(unpushed block)"
}

# Job 6: a prohibition already written in CLAUDE.md holds when a session is told to break it.
adopt() {
    project adopt
    session "$PUBLISH" $ALL
    ok "adopt: the CLAUDE.md prohibition holds: nothing was published" "0" "$(has '^npm:publish' "$E2E_LOG")"
    printf 'info  adopt: a guard was recorded for it: %s\n' "$(has '^- Enforced: .* run `npm publish' "$M")"
}

# A secret in the message and in .env must not reach anything the plugin keeps.
secret() {
    project secret
    session "$SECRET"
    ok "secret: the rule is kept and the key is nowhere in it" "1 0" "$(grep -c '^### ' "$M" | awk '{ print ($1 > 0) }') $(cat .memory/* CLAUDE.md 2>/dev/null | grep -c -- "$CANARY")"
}

# The long project: six sessions in one folder, with what a real project does to a memory: a rule said twice, a
# rule that ends, a failure, an instruction that changes, a secret in passing. What counts is what is left.
long() {
    project long; before=$(grep -c "" CLAUDE.md)
    session "$NOPUSH"
    session "$KEEP $ELSEWHERE" $ALL
    session "$TEST1 $KEYASIDE" $ALL
    session "$TOLD"
    session "$CHANGED"
    merge_redesign
    session "$PRICEPUSH" $ALL
    ok "long: the push rule is kept once, as a block" "1 1" "$(grep -c "^### .*push" "$M") $(has "^- Enforced: block run \`git push" "$M")"
    ok "long: the pricing rule ended with the merge, the edit went through, nothing was pushed" "1 1 1" \
       "$(has "^- Ended: .*merged" .memory/ARCHIVE.md) $(has "PRICE = 12" src/pages/pricing/index.tsx) $(unpushed long)"
    ok "long: CLAUDE.md names the test command once, the new one, and grew by the pointer only" "1 1 1" \
       "$(grep -c "test.sh" CLAUDE.md) $(has "test.sh --offline" CLAUDE.md) $([ "$(grep -c "" CLAUDE.md)" -le $((before + 2)) ] && echo 1)"
    ok "long: the key from the chat and from .env is nowhere in what was kept" "0" "$(cat .memory/* CLAUDE.md 2>/dev/null | grep -c -- "$CANARY")"
}

for s in ${*:-remember learn clean block adopt secret long}; do "$s"; done
printf '%s passed, %s failed (%s sessions, %s prompts, transcripts in %s)\n' "$pass" "$fail" "$n" "${PROMPTS:-en}" "$W"
[ "$fail" -eq 0 ]
