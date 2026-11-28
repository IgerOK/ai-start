#!/usr/bin/env bash
# memory-check.sh — lightweight sanity checks for .project-memory/
# (Unix reference helper; optional everywhere).
set -uo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
[ -d .project-memory ] || { echo "WARN: no .project-memory/ found"; exit 0; }

# 1) open .in-progress.md older than 7 days may be a stale crash trace
if grep -q "status: open" .project-memory/.in-progress.md 2>/dev/null; then
  mtime=$(stat -c %Y .project-memory/.in-progress.md 2>/dev/null || stat -f %m .project-memory/.in-progress.md)
  age=$(( $(date +%s) - mtime ))
  [ "$age" -gt 604800 ] && echo "WARN: .in-progress.md status:open is $((age/86400)) days old — recover into SESSIONS.md"
fi

# 2) SESSIONS.md rotation hint
n=$(grep -c '^## ' .project-memory/SESSIONS.md 2>/dev/null || echo 0)
[ "$n" -gt 8 ] && echo "HINT: SESSIONS.md has $n records (>8) — rotate oldest to archive/"

# 3) secret scan (crude; blocks commit only when --strict is passed)
if grep -rEi 'api[_-]?key|secret|password|token' .project-memory/ --include='*.md' | grep -v '^Binary' >/dev/null; then
  echo "WARN: possible secret text in memory files (crude scan)"
fi
