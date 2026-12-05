# Linux container tests on the final commit

**Their words:**

"Run the docker tests."

**What I did:**

- Docker was not running, so I started it. It hung: its Linux VM had no network route, so the daemon never answered. I quit Docker Desktop, started it again, and it came up in seconds.
- I ran `tests/matrix.sh` on the latest commit (f49281a): the unit tests under sh, dash and bash on macOS, and in Linux containers. All seven runs passed, 39 of 39 each: sh, dash and bash on macOS; Debian (dash, mawk); Ubuntu 18.04 (mawk 1.3.3, git 2.17); Alpine (ash, busybox awk); Debian with gawk.
- Their other containers came up with Docker, as before. I did not touch them, and I stopped Docker when the run was done (the first quit request was ignored; `docker desktop stop` worked).
- No code changed. No helper agents were used.

**Files changed:**

- none (only this entry)

**Where it stands:**

Done for this request: the final commit passes the unit tests on every shell and awk in the matrix. The project as a whole is not finished: the demo video and the public flip still wait for them.
