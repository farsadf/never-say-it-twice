**Their words:**

none since the last entry (the plan was approved in the plan dialog).

**What I did:**

- I built the approved plan in steps, one commit each. Claude now reads the person's message in any language: the hook adds one fixed memory check on every message and lists the rules that end on someone's word. Code keeps the person's scrubbed words for the session, and lifting a block needs a quote of them.
- I made `Until:` and `Enforce:` required (`none` allowed), and removed the wording guesses, the adoption of `CLAUDE.md` lines, the scope synonyms, the noise words and the English word endings.
- I removed the secret-like variable names from the scrubber. A `.env` value is now secret unless the same text stands in a file git tracks.
- Status lines are now read from the command's own echo, and a gone branch's merge is found from merge commits.
- I rewrote `tests/e2e.sh` so every prompt has an English and a Swedish version, and updated the unit tests (36 checks).
- I ran the real sessions. Haiku passed 45 of 45 in English and 45 of 45 in Swedish over three rounds each, and Sonnet passed 15 of 15 in each language. Haiku refused the forbidden publish every time but never recorded a guard for it. Sonnet recorded one in both languages.
- The Linux matrix found a failure on Ubuntu 18.04: git 2.17 has no `git grep -o`. I changed it so git returns the matching lines and awk picks out the values. All seven runs then passed 36 of 36.
- I started Docker for the matrix and stopped it after.
- I updated the README's Tests section.

**Files changed:**

solution/lib/prompt.awk, solution/lib/pretool.awk, solution/lib/store.awk, solution/lib/scrub.awk, solution/lib/envvals.awk, solution/lib/json.awk, solution/lib/runs.awk, solution/lib/ledger.awk, solution/lib/scratch.awk, solution/lib/brief.awk, solution/lib/common.sh, solution/hooks/event.sh, solution/bin/nsit, solution/skills/memory/SKILL.md, tests/unit/hooks.sh, tests/unit/store.sh, tests/unit/scrub.sh, tests/e2e.sh, README.md

**Where it stands:**

Done and pushed to the private repo. Still waiting for them on two things: a non-client project for the demo video, and a yes before the repo goes public.
