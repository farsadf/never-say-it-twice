**Their words:**

For "a project with no client code for the demo video, by Tuesday", let's do it on [removed], this is owned by me, but let's make sure nothing sensitive comes out of it. It has a good number of tasks inside of the MD file in the root of the project, select an easy one, follow worker-base-prompt-v2.md (it's located in the root of that project as well) and try implementing it and documenting it around and record a video accordingly.

**What I did:**

- I read the challenge's video rules: up to 3 minutes, screen recording only, on a project of your own, showing something being caught, what the plugin kept and where it went.
- I read the person's task list and worker prompt in their own project and picked a small open dashboard task: a bar that looks like it is still loading when a key has no requests should show a clear empty state instead.
- I made a separate git worktree and branch for it off the dashboard's main branch, and installed its dependencies there. Its existing tests pass.
- I added the plugin's files to that repo's local git exclude for now, so they do not end up in the person's commits.
- I installed the VHS terminal recorder and ttyd with Homebrew. VHS films only a terminal, so nothing else on the person's screen can get into the video.
- I did dry runs to check the start screen. It shows no email or account details. I also worked out how to tell from the screen when a turn has ended.
- I started recording session 1: Claude, with only the plugin loaded, does the task under the worker prompt, and the person gives it one rule with a branch as its end condition.

**Files changed:**

none in this repo (the work log entry only). Outside it: a new worktree and branch in the person's dashboard repo, and three lines in that repo's local git exclude.

**Where it stands:**

Not finished: session 1 is recording. Still to do: the second session, where the rule should be caught; checking the frames for anything sensitive; editing the video down to 3 minutes; and documenting the task.
