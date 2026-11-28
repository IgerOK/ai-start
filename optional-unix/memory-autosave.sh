#!/usr/bin/env bash
# memory-autosave.sh — rescue commit of unsaved memory (Unix reference helper).
# Not required on Windows: the agent reads/writes the files directly.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
if git rev-parse --verify HEAD >/dev/null 2>&1; then
  git add -A .project-memory/
  git diff --cached --quiet && exit 0
  git commit -m "memory: autosave $(date +%Y-%m-%dT%H:%M:%S)" -- .project-memory/
else
  git add -A .project-memory/
  git commit -m "memory: initial autosave" -- .project-memory/
fi
