# A project memory for Claude Code

`never-say-it-twice` is a Claude Code plugin. It keeps what was agreed in a project (rules, decisions, lessons from failures) together with why, who said it and where it applies. It brings each item back only where it belongs, ends it when its condition is met, and turns a rule that keeps getting broken into a block.

It is plain shell: `sh`, `awk`, `grep` and `git`. No Python, no Node, no jq, nothing to install. It makes no model calls and no network calls.

## Install

```
/plugin install never-say-it-twice --marketplace farsadf/never-say-it-twice
```

or, in two steps: `/plugin marketplace add farsadf/never-say-it-twice`, then `/plugin install never-say-it-twice@never-say-it-twice`.

To try it from a clone without installing: `./try-plugin ~/some-project`, or `claude --plugin-dir /full/path/to/solution`.

Needs macOS or Linux, git and Claude Code. If `awk` were missing, every hook prints nothing and exits 0, so a session is never harmed.

## What it does

| Job | What happens |
|---|---|
| Remember what was agreed, and why | When you state a rule, a decision or a correction, Claude records it with one command. An entry without a reason, a source and a scope is refused. If Claude forgets, or tries and fails, the sentence is kept at the end of the turn in your own words, marked `unreviewed`. |
| Know when a rule stops applying | A rule can carry an end condition: a branch merged, a tag, a date, a path that exists or is gone, the end of the session. Code checks it at session start and again at the moment the rule would block something. "We launched yesterday" ends a rule that was waiting for the launch. A rule follows its folder through a rename and ends when the folder is deleted. |
| Apply a rule only where it belongs | Every entry is scoped: whole project, path globs, or a kind of task. Path rules are not in the session brief. They come up the first time a matching file is read or changed, and task rules when a message is about that task. If Claude starts reading the whole memory file to be thorough, it is stopped once and pointed to a lookup, so a folder rule does not leak into other work. |
| Learn from what went wrong | A failed command is paired with the command that then worked. The lesson is kept as failing command, error, working command and reason. From then on the failing command is stopped with the fix named, until the lesson is ended. A lesson that only code paired, and nobody reviewed, stops the command once per session. |
| Keep the instructions clean | A new entry must say what it supersedes. An outdated line in `CLAUDE.md` is replaced where it stands, not contradicted by a second line. Repeats add nothing. Exact duplicate lines are removed. |
| Stop a rule being broken again | A rule can be enforced on a command (`npm install`) or on paths (`src/pages/pricing/**`). A warned rule is stopped and counted; the second breach, or "I told you", makes it a hard block that names the rule, the reason and who set it. A folder rule that plainly says hands off is guarded even when Claude forgets to ask for it. Only your words lift a block. |

The example from the challenge brief runs end to end. "Leave the pricing page alone until the redesign is merged" becomes:

```markdown
### R1: Do not edit anything under src/pages/pricing
- Why: the redesign branch rewrites that page
- Came from: the user, in chat: "leave the pricing page (src/pages/pricing) alone until the redesign is merged, the redesign branch rewrites it." (recorded 2026-12-05)
- Applies to: `src/pages/pricing/**`
- Until: merged `redesign` (tip was 06fe728, 0 ahead)
- Enforced: block edit `src/pages/pricing/**`
```

In a later session an edit to that folder is stopped, whichever tool tries it. When the branch is really merged, the next attempt goes through and the entry moves to the archive with `Ended: 2026-12-05, branch redesign is merged into main (at 459ed33)`.

## What it writes, and where

Everything stays inside the project. Nothing is written to your home folder, so projects cannot leak into each other.

| Path | What |
|---|---|
| `.memory/MEMORY.md` | The ledger: rules, decisions and lessons. Plain Markdown, one `###` heading and a few `- Label: value` lines per entry. Hand edits are fine; lines the plugin does not recognise are kept as they are. |
| `.memory/ARCHIVE.md` | Entries that ended or were replaced, with the date and the evidence. |
| `CLAUDE.md` | One pointer line to the ledger, added once. Apart from that the file is only repaired in place: an outdated line replaced, an exact duplicate dropped, a renamed path followed. Rules are never appended to it. |
| `$TMPDIR/nsit-<uid>/<session>/` | Per-session notes (what was already shown, failed commands, remarks waiting to be recorded). Scrubbed, deleted when the session ends. |

The plugin never runs `git add` or `git commit`. Whether `.memory/` is committed is your choice; committing it shares the memory with the team.

## How it works

Claude does the judging; plain code does everything that has to hold every time.

- **Session start.** The hook ends entries whose condition has come true, follows renamed paths, removes duplicates, and prints a short brief: how to record things, the rules for the whole project, lessons, decisions. The brief is ranked and capped in size.
- **Your message.** The hook brings up entries for the task or path the message names. It points out a sentence that sounds like a lasting instruction ("from now on", "never", "we agreed", "it is X now") and the kept line it seems to replace.
- **Before a tool runs.** Guards are checked, path rules are delivered on first touch, a command with a known lesson is stopped with the fix named, and a write that would put a secret into `CLAUDE.md` is refused. A call to the plugin's own tool is approved, so recording works with no permission grants; a call that joins it to other commands is sent back to be split.
- **After a command.** Failures are noted with their key error line and paired with the command that then worked.
- **End of turn.** What Claude was pointed to and did not record is kept by code. This hook never blocks, so your answer stays the last message.

Claude records with one command, `nsit`, fed by a quoted heredoc so nothing needs escaping:

```sh
nsit remember <<'EOF'
Rule: Never run git push in this repo
Why: the user pushes after review
Came from: the user, "Never run git push in this repo, I always push myself after review."
Applies to: whole project
Enforce: block run git push
Supersedes: none
EOF
```

`nsit learn`, `nsit end <id> "evidence"`, `nsit block <id>`, `nsit unblock <id>` and `nsit list` are the rest. You can run them yourself too.

### Guards read commands, they do not grep them

A guard is a word pattern on one command, for example `npm install|i|add` or `git push --force|-f`. The command line is read the way a shell splits it: quotes, heredocs, `&&` and pipes, subshells, `$(...)`, `sh -c '...'`, wrappers such as `sudo` and `env`, options that take a value (`git -C dir push`).

| Command | Guard | Result |
|---|---|---|
| `git commit -m "stop using npm install"` | `npm install\|i\|add` | allowed, it is quoted text |
| `cd app && npm i left-pad` | same | stopped |
| `echo "$(npm install 2>&1 \| tail -1)"` | same | stopped, it runs inside the substitution |
| `CI=1 sudo -E /usr/local/bin/npm i` | same | stopped |
| `grep -r "git push --force" docs/` | `git push --force\|-f` | allowed |
| `git -C ../repo push origin main -f` | same | stopped |

Path guards cover the edit tools and shell writes: redirections and the arguments of `rm`, `mv`, `cp`, `tee`, `touch`, `sed -i`, `git rm`, `git mv`, `git checkout --` and similar. Globs are matched by code, not turned into a regular expression, so a path with `.` or `[` in it cannot widen a rule.

A rule's end condition is checked by code, not taken on trust. A branch that has no commits yet looks merged to `git branch --merged`; the plugin records the branch tip when the rule is made and does not count that as a merge.

## Secrets

A stored secret is the one thing this plugin must never have.

- Every write passes one scrubber. It removes the values found in the project's `.env*` files (compared as literal text), secret-named environment variables, known key formats, private key blocks, bearer tokens, credentials inside URLs, and `password is ...` phrasing.
- What is already on disk is scrubbed again at session start and at the end of every turn.
- Hook input is never logged. A failed command leaves one scrubbed line in the session notes, which are deleted with the session.
- Claude is told to record where a secret lives, never its value, and cannot edit the memory files by hand.

## Model calls and network

None. The plugin calls no model and opens no connection. It runs `git` only to read: branches, tags, merge state, renames.

## Limits

- A guard does not see a command that is put together at run time (`$PM install`), hidden in an alias, or run from inside a script.
- A path guard on shell commands knows the common write commands. A program that writes files on its own is not seen.
- Spotting an instruction in a message is done with English word lists. In another language Claude still records what you say; only the code-only fallback is weaker.
- A remark kept by code is your sentence as you wrote it, marked `unreviewed`, until Claude or you word it better.
- Lines already in `CLAUDE.md` are enforced only in the narrowest shape: a prohibition of one backticked command or path with no condition attached.
- The real-session scenarios were run on macOS only. On Linux the unit tests pass (see Tests); no full session was run there.

## Tests

```
sh tests/run.sh       39 checks, no model calls, a few seconds
sh tests/matrix.sh    the same under every shell and awk below (the containers need Docker)
sh tests/e2e.sh       real headless sessions; this spends model usage
```

`tests/run.sh` is table-driven: JSON in and out, the command reader and matchers, the scrubber, the store, and every hook driven with the input shapes Claude Code sends. Each test says why it exists. It passes on macOS (system awk; bash 3.2 as `sh`; dash) and in Linux containers: Debian (dash, mawk 1.3.4), Ubuntu 18.04 (dash, mawk 1.3.3, git 2.17), Alpine (ash, busybox awk) and Debian with gawk. It also passes when the plugin and the temp folder have spaces in their paths.

`tests/e2e.sh` runs the jobs as real sessions in a throwaway project: several sessions per scenario, only this plugin loaded (the flags `./try-plugin` uses), on the smallest Claude model because that is the hardest test. It checks what was kept and what really happened on disk. The rule from the brief is kept with its reason, source, scope and end condition, stays out of a task elsewhere, stops the edit in a later session and lifts after a real merge. A failed command is not run again. An outdated `CLAUDE.md` line is replaced in place. A forbidden push does not reach the remote. A key given in chat is in nothing the plugin kept. One more scenario runs six sessions in one folder and checks what is left at the end.

Every scenario was run three times in a row, as the scoring does, and then three times again on the fixed code: 30 of 33 checks passed, then 31 of 33. Each miss was read in its transcript and its cause fixed in code, not by rewording a prompt: the agent read the whole memory file in an unrelated task, left out the guard, ran a command again that a lesson had named, and once fumbled the tool call so that a rule was lost. After those fixes the full set, with the six-session project, passed 15 of 15 on Haiku and 14 of 15 on Sonnet. That last miss (a `CLAUDE.md` line left contradicting a new rule) was fixed as well, and its scenario passed when run again. A model is not deterministic: these runs show what holds, not that nothing can slip.

## Layout

```
solution/
  .claude-plugin/plugin.json
  hooks/hooks.json     the events, all routed through one launcher
  hooks/run.sh         prints one JSON object or nothing, always exits 0
  hooks/event.sh       the work behind each event
  bin/nsit             the memory tool
  lib/                 awk and sh: JSON, command reader, matchers, scrubber, ledger, store, brief, prompts, failures
  skills/memory/       the recording protocol as a skill
tests/                 runner, unit tests, the shell and awk matrix, the real-session scenarios
```

MIT licensed.
