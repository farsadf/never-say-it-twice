# Hooks, real sessions, README

**Their words:**

"@references/worker-base-prompt.md 
 
This is a base prompt that I give usually for implementation which may or may not be entirely useful for you/this one.

But the most important part is: "You're a Senior SWE from FAANG with double PhDs in Computer Science and Mathematics from Harvard University; do the requested tasks with that rigour."

You now have the plan of implementation. I need you to keep tests minimal, and code simple to read and efficient. Less is more, but try following the plan as well. Review-loop, worktrees and NO COMMENTS isn't needed, just try being more careful during the implementation. Commit as you go so it feels like it's getting developed."

**What I did:**

- I built the plugin in pure shell and awk, one working piece per commit: JSON reading, the command reader and matchers, the secret scrubber, the ledger and the `nsit` tool, then the hooks.
- The hooks: a session brief, a tool-call guard (blocks, first-touch delivery of path rules, lessons, approval of the memory tool), a prompt handler (recall by task, cue sentences, "I told you" turns a warning into a block, "we launched" ends a waiting rule), a failure log that pairs a failed command with the one that then worked, and an end-of-turn step that keeps what the agent did not record.
- I added adoption of narrow prohibitions already written in CLAUDE.md, and following of renamed or deleted paths.
- I ran real headless sessions with only the plugin loaded, on the smallest model, in throwaway sample projects outside this repo. They exposed five faults that the unit tests could not, and I fixed each:
  - the tool had lost its exec bit, so the first call failed;
  - the model appends an echo of the exit status to its commands, which defeated the tool's auto-approval and hid failures from the failure log;
  - blocked from an edit, the model read `git branch --merged`, was fooled by a branch with no commits yet, and ended the rule itself. Code now verifies any end condition it can check, and the agent cannot edit the memory files by hand;
  - a failure and its fix in one command were misread;
  - the model recorded a changed test command and left the outdated line in CLAUDE.md. A new entry now replaces what it plainly updates.
- After the fixes, each of the six jobs passed in real sessions: the rule from the brief was kept with reason, source, scope and end condition, blocked an edit in a later session, and lifted itself after a real merge; a lesson was learned and used; an outdated CLAUDE.md line was replaced in place; "never run git push" held in the next session.
- I wrote the README (it replaces the challenge brief) and a small skill with the recording protocol.
- I kept tests few, as asked: 35 checks, each with a line saying why it exists. They pass under sh and dash.
- No helper agents were used in this stretch.

**Files changed:**

- `solution/hooks/hooks.json`, `solution/hooks/run.sh`, `solution/hooks/event.sh`
- `solution/bin/nsit`
- `solution/lib/` (common.sh, json.awk, fields.awk, shlex.awk, match.awk, scrub.awk, ledger.awk, store.awk, brief.awk, untils.awk, paths.awk, pick.awk, emit.awk, scratch.awk, pretool.awk, prompt.awk, runs.awk)
- `solution/skills/memory/SKILL.md`
- `tests/run.sh`, `tests/unit/` (json.sh, match.sh, scrub.sh, store.sh, hooks.sh)
- `README.md`

**Where it stands:**

Not finished. The plugin does all six jobs and `./check` passes every item. Still open: the test run on Linux shells and awk variants (needs Docker started on their machine), a scripted version of the real-session scenarios with three runs each, the demo video (needs a non-client project of theirs), and making the repository public, which waits for their yes.
