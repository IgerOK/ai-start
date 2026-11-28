# AGENTS.md — Protocol L0 (ai-start)

This file is the universal protocol for **any** AI agent (Agnes Code, Claude,
Gemini, Copilot, local models, ...) working in a project that contains a
`.project-memory/` folder.

## Roles and layers

- **L0 (this repo):** the protocol + empty templates. Versioned in git,
  changed rarely. Never holds project-specific state.
- **L1 (`.in-progress.md`):** scratch notes of the current session, written
  continuously, marker `status: open` → `closed`. Crash safety.
- **L2 (TASK / QUESTIONS / CONTEXT / DECISIONS / SESSIONS):** the live state
  of the **current project**, kept compact (active parts ≤ ~60 lines each).
  Versioned together with the project's code.

## On session start (in this exact order)

1. Read `.project-memory/AGENTS.md` (this protocol).
2. Read `.project-memory/TASK.md` — what to do right now, next concrete step,
   blockers.
3. Read `.project-memory/QUESTIONS.md` — open questions and rejected
   alternatives.
4. Read `.project-memory/CONTEXT.md` — what the project is, how to run it,
   where it stands.
5. Read the last 3 entries of `.project-memory/SESSIONS.md`.
6. If `.in-progress.md` exists and has `status: open` — the previous session
   died mid-work. Recover its notes into SESSIONS.md as a recovery entry,
   tell the user what was recovered, and wait for confirmation.
7. Give a short status summary: "Project X — task Y, open questions Z,
   continuing?" and **wait for confirmation before new actions.**

## During work (update by events, not by messages)

- Significant step done → update `TASK.md` (status, next step).
- Decision made → add to `DECISIONS.md` (what, why, rejected alternatives,
  constraints) and update `TASK.md`.
- Question opened/closed → update `QUESTIONS.md`.
- Project context changed → update `CONTEXT.md`.
- Always keep notes fresh in `.in-progress.md` so a crash loses nothing.

## On session end

1. Append a record to `SESSIONS.md` (append-only; never edit old records):

   ```
   ## YYYY-MM-DD — Session title
   - Request: what was asked.
   - Done: what was done.
   - Verified: what was checked and the result.
   - Not done / limitations: what remains.
   - Next: the next step.
   ```
2. Update `CONTEXT.md` (current state, next steps).
3. Set `.in-progress.md` to `status: closed` (or delete it).
4. Optional rotation: if SESSIONS.md has more than 8 records, move the oldest
   to `archive/YYYY-MM.md`.

The user does nothing at session end — saying "done" or closing the chat is
enough. The agent completes the closing work itself.

## Rules

- Keep L2 files compact; move finished context to the journal, never delete.
- Never store secrets (API keys, passwords, tokens) in memory files.
- Memory files are plain Markdown: human-readable, diffable, git-versioned.
- If the project has no git, still keep working with the files; advise the
  user to init git so memory is versioned with the code.
- Optional Unix helpers (bash `memory-autosave.sh`, pre-commit hook) exist in
  the L0 repo for reference. On Windows they are NOT required — the agent
  reads and writes the files directly.
