---
name: resume
description: Reconstruct project context at the start of a session on Amazon_Stat_Learn from the local state file and committed docs, then confirm the exact next action. Use when the user says "continue the project", "resume", "where were we", or at the start of substantive work when state.md exists.
---

# Resume the project

Goal: a brand-new session with zero context recovers where the work stands and
the exact next action without the user re-explaining the previous conversation.

## Steps

1. **Read local state** `.opencode/local/state.md` (relative to repo root). If
   it is missing, say so, reconstruct from `AGENTS.md`, `README.md`,
   `docs/decisions.md`, and `git log`/`git status`, and create it after
   confirming with the user.
2. **Read shared docs** named by `AGENTS.md`: `AGENTS.md`, `README.md`,
   `CONTRIBUTING.md`, `docs/decisions.md`. Open any specific files listed under
   "Relevant files" in `state.md`.
3. **Check repo reality** (cheaply, without changing anything): current branch,
   `git status --short`, recent `git log --oneline`, and whether files named in
   `state.md` actually exist. Note contradictions between `state.md` and the
   repo — the repo wins; mark suspicious state claims as unverified.
4. **Report a concise summary** to the user:
   - objective,
   - verified done (what was actually checked),
   - unverified / in progress / blockers / open questions,
   - the proposed next action from `state.md` (or a corrected one if state is
     stale or contradicted),
   - relevant commands/files.
5. **Confirm before substantive work.** Ask the user to confirm the next action
   if anything is ambiguous, blocked, or contradicts the repo. If the user
   simply says "continue the project" and the recorded next action is
   unblocked and consistent with the repo, proceed with it (following
   `AGENTS.md` and `docs/decisions.md`).

## Rules

- `state.md` is local/personal and gitignored — never commit it.
- Do not invent progress, files, or results. Verify a claim (e.g. file exists,
  test ran, PR merged) before repeating it as done; if unverified, say so.
- Do not run the checkpoint procedure here unless the user asks for it or a
  natural stopping point is reached.
