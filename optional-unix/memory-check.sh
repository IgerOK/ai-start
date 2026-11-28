#!/usr/bin/env bash
# memory-check.sh — лёгкие sanity-проверки для .project-memory/
# (справочная Unix-утилита; необязательна везде).
set -uo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
[ -d .project-memory ] || { echo "ПРЕДУПР: не найдена .project-memory/"; exit 0; }

# 1) .in-progress.md со status: open, старше 7 дней, — возможный след обрыва
if grep -q "status: open" .project-memory/.in-progress.md 2>/dev/null; then
  mtime=$(stat -c %Y .project-memory/.in-progress.md 2>/dev/null || stat -f %m .project-memory/.in-progress.md)
  age=$(( $(date +%s) - mtime ))
  [ "$age" -gt 604800 ] && echo "ПРЕДУПР: .in-progress.md со status:open висит $((age/86400)) дн. — восстановить в SESSIONS.md"
fi

# 2) Напоминание о ротации SESSIONS.md
n=$(grep -c '^## ' .project-memory/SESSIONS.md 2>/dev/null || echo 0)
[ "$n" -gt 8 ] && echo "ПОДСКАЗКА: в SESSIONS.md $n записей (>8) — перенести старые в archive/"

# 3) Простой поиск секретов (блокирует коммит только при --strict)
if grep -rEi 'api[_-]?key|secret|password|token' .project-memory/ --include='*.md' | grep -v '^Binary' >/dev/null; then
  echo "ПРЕДУПР: в файлах памяти найден похожий на секрет текст (грубый поиск)"
fi
