---
name: checkpoint
description: Save project memory at a natural stopping point on Amazon_Stat_Learn — update the local state file and record durable decisions in docs/decisions.md. Use when the user says "checkpoint" or before ending a substantive work session, not after every turn.
---

# Checkpoint the project

Run at a natural stopping point or when the user says "checkpoint". Do **not**
rewrite state after every turn. Keep shared durable knowledge committed and
personal/transient progress local.

## Steps

1. **Update `.opencode/local/state.md`** (create parent directories if missing;
   gitignored via `.opencode/local/` in `.gitignore` — never commit it). Keep
   sections:
   - **Current objective** — what we are working toward now.
   - **Verified done** — completed items with how each was verified (command,
     test, merged PR number/commit, file check).
   - **Unverified / in progress** — claims not yet checked or partially done;
     say what would verify them.
   - **Exact next action** — concrete enough for a zero-context session to
     start immediately (script/file, specific change, command to run, expected
     verification).
   - **Blockers / open questions** — pending answers, environment limits, CI
     caveats.
   - **Relevant files and commands** — paths and copy-pasteable commands.
2. **Record durable decisions** in `docs/decisions.md` (append-only): add a new
   numbered entry (next free `DNNN`) with date, decision, and *why*. Only record
   decisions that matter beyond this session; transient progress stays in
   `state.md`. Never rewrite old entries — supersede with a new one instead.
   If a decision is tied to a code/docs change, include it in that branch/PR.
3. **Respect workflow** for any committed edits (`AGENTS.md`): branch from
   `dev`, PR into `dev`, CI passes, squash merge. Do not push directly to `main`
   or `dev`. Confirm `git status` / `git check-ignore -v .opencode/local/state.md`
   shows state is ignored and not staged.
4. **Report** briefly to the user: what changed in `state.md`, any new
   decision entries, and the exact next action.

## Success test

A fresh session told "continue the project" can run the `resume` procedure using
`state.md`, `AGENTS.md`, and `docs/decisions.md`, and recover the next action
without re-explaining the prior conversation.
