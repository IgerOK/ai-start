# ai-start

**One "zero" memory layer for any AI coding agent.** A folder of plain
Markdown notes that any agent reads at session start and updates as it works,
so a new chat never starts from scratch. No APIs, no databases, no
install — just text files in git.

Agent-agnostic: Agnes Code, Claude, Gemini, Copilot, local models, …

## Two layers

| Layer | Content | Where it lives |
|---|---|---|
| **L0** | This repo: protocol (`AGENTS.md`) + empty templates | One shared repo, rarely changed |
| **L2** | Live project state (`TASK`, `CONTEXT`, `DECISIONS`, …) | Inside each project's `.project-memory/`, versioned with the code |

Never mix L0 and L2 in one repo: L0 stays empty; each project gets its own
state folder.

## How to use

1. In your project, ask any agent:

   ```
   Read the protocol at https://github.com/IgerOK/ai-start/raw/main/AGENTS.md
   and instantiate .project-memory/ in this project from the templates at
   https://github.com/IgerOK/ai-start/tree/main/.project-memory.
   Then work according to the protocol.
   ```

2. The agent copies the template files into `.project-memory/`, fills them
   with the real project state, and follows the protocol (read at start,
   update on events, journal at end).
3. Commit `.project-memory/` with your code. Memory is versioned, diffable,
   and recoverable.

## Repository layout

```
AGENTS.md                  # L0 protocol (the single source of truth)
.project-memory/           # empty templates to copy into a project
  TASK.md                  # what to do right now + next step
  QUESTIONS.md             # open questions, rejected alternatives
  CONTEXT.md               # what the project is, how to run it
  DECISIONS.md             # decisions with reasons
  SESSIONS.md              # append-only session journal
  .in-progress.md          # L1 scratch, crash safety (status: open/closed)
  archive/                 # rotated old session records
README.md                  # user memo
optional-unix/             # reference helpers, NOT required on Windows
  memory-autosave.sh       # rescue commit of unsaved memory
  memory-check.sh          # sanity checks (stale files, secrets)
  pre-commit               # git hook that runs memory-check.sh
```

## Windows note

On Windows the agent simply reads/writes the Markdown files directly — the
bash helpers are optional and can be ignored. Git remains the source of truth
for history.

## License

MIT — use it, fork it, rename it.
