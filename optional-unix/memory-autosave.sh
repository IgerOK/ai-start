#!/usr/bin/env bash
# memory-autosave.sh — спасательный коммит несохранённой памяти (справочная
# Unix-утилита). На Windows не требуется: агент читает/пишет файлы напрямую.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
if git rev-parse --verify HEAD >/dev/null 2>&1; then
  git add -A .project-memory/
  git diff --cached --quiet && exit 0
  git commit -m "память: автосохранение $(date +%Y-%m-%dT%H:%M:%S)" -- .project-memory/
else
  git add -A .project-memory/
  git commit -m "память: первое автосохранение" -- .project-memory/
fi
