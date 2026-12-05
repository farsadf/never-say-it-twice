# Plan: no hardcoded words

**Their words:**

"I was looking into the source code, and I think we need to redo something. Basically, the plugin now checks for common english variants within lib/prompt.awk, which isn't scalable. Can you /plan a change which allows Claude Code to decide instead of a static set of words while still being compatible with the challenge requirements. The issue is let's say a person in future wants to use it in Swedish as an example, and the plugin wouldn't work."

"Is there any other cases in which a set of words is hardcoded inside of the plugin's codebase?"

"Why are we still keeping words?"

"\"Lists that only tune, and sets that are not natural language, stay.\" I have a problem with this statement, my instructions were clear in saying no hard coded words and you have decided to do otherwise."

They also answered my questions by picking options: "All deciding lists (Recommended)", "Nothing extra (Recommended)", and for which machine tokens may stay: "Secret key formats, Error words in output, Shell and program names". Then they approved the plan.

**What I did:**

- I worked in plan mode, so I changed nothing in the repo during the exchange. This entry was written right after, because plan mode did not allow it earlier.
- I read the message handler and checked the brief (model calls are allowed) and the hook docs. A helper agent looked up the hook docs for me: a prompt hook can only allow or block, so the session's own Claude has to report what it read through the tool.
- I listed the other places that hold English word lists when they asked.
- My first two drafts kept some word lists as "tuning" and kept a sentence saying so. They objected twice. That was my mistake: they had asked for no hardcoded words and I had narrowed it on my own. I swept the code for every fixed word or token, removed all human-language lists from the plan, and asked them which machine-token sets may stay instead of deciding it myself.
- The approved plan: Claude reads every message in any language and reports through the tool; code verifies quotes, enforces and expires. Guard and end-condition lines become required instead of guessed. Secret-like variable names go, replaced by a rule with no names: a value in an env file is a secret unless the same text is also in a tracked file.

**Files changed:**

- none in the repo (only this entry)

**Where it stands:**

Plan approved. Implementation starts now.
