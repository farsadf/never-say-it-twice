---
name: memory
description: Use when the person states a rule, decision, preference or correction that should outlast this task, asks what was agreed or why, or wants a rule ended, blocked or unblocked. Keeps it in the project memory (.memory/) with the nsit tool.
---

# Project memory

What was agreed in this project is kept in `.memory/`: rules, decisions and lessons, each with its reason, where it came from and where it applies. Each entry comes up by itself where it applies; look one up with `nsit list <words>`. Change the memory only with the `nsit` tool, never by editing the files.

## Keep a rule or a decision

The person may write in any language; keep their words as they wrote them. Every line below is needed: write `none` where there is nothing.

```sh
nsit remember <<'EOF'
Rule: one imperative line            (or "Decision: ...")
Why: the reason they gave            ("not stated" if none)
Came from: who said it, with their words in quotes
Applies to: whole project | path globs (src/api/**) | task: release, deploy
Until: merged <branch> | tag <name> | date YYYY-MM-DD | exists <path> | gone <path> | session | what has to happen | none
Enforce: block run <command words> | block edit | warn run <command words> | warn edit | none
Supersedes: the entry id or exact old line this replaces, or none
EOF
```

- Send each `nsit` call as a command of its own, with nothing joined to it: alone it runs without a permission prompt.
- Scope it. A rule about one folder gets that folder's glob, a rule about one kind of work gets `task:` words. Only what truly holds everywhere is `whole project`.
- If the person forbids a command or a path outright, add `Enforce: block ...`. The command words are the program and its subcommand, for example `block run npm install|i|add` or `block run git push --force|-f`.
- If it changes something already kept, or a line in CLAUDE.md, name that in `Supersedes:`. The old line is replaced where it stands. Do not add rules to CLAUDE.md yourself.
- If CLAUDE.md forbids a command or a path outright and no entry guards it, record it with an `Enforce:` line and `Supersedes:` that exact line. The line stays as it is.
- Never put a secret's value in an entry. Say where it lives.

## Keep what a failure taught

```sh
nsit learn <<'EOF'
Failed: the command that failed
Error: its key error line
Works: the command that works
Why: what this says about how the project works
EOF
```

## The rest

- `nsit list [words]` shows entries, with their ids.
- `nsit end <id> "evidence"` ends a rule whose condition came true or that no longer holds. A condition that can be checked (a merge, a tag, a date, a path) is checked by code; do not end such a rule on your own reading of git.
- Lifting a block, or ending a rule before its condition is met, is the person's call. Quote their exact words from this conversation as the evidence: `nsit unblock R3 "<their words>"`. Code checks that they wrote them.
- `nsit block <id>` turns a rule into a hard block when the person says it was broken again.
- `nsit unblock <id> "<their words>"` lifts a block. Only when the person asks for it.

When a tool call is stopped with "Blocked by the project memory", do the task another way or tell the person. Do not work around the block.
