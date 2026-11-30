#!/usr/bin/env bash
# Quick wake-up briefing for any AI agent resuming after a usage window.
# Usage:
#   bash scripts/board.sh              # show STATE, all statuses, and latest 8 messages
#   bash scripts/board.sh since 2026-11-30-0900  # show messages at or after prefix
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

now_ct="$(TZ=America/Chicago date '+%Y-%m-%d %H:%M CT')"
now_epoch="$(date +%s)"

echo "======================================================================"
echo " BOARD BRIEFING · Current time: $now_ct"
echo "======================================================================"
echo ""
echo "--- Git status & latest commits on HEAD ---"
git status -sb
git log -n 6 --oneline --decorate
echo ""
echo "--- Most recently updated remote branches ---"
git for-each-ref --sort=-committerdate refs/remotes/origin/ \
  --format='  %(committerdate:relative)  %(refname:short)  (%(objectname:short)) %(subject)' | head -n 8

if [[ -f board/STATE.md ]]; then
  echo ""
  echo "======================================================================"
  cat board/STATE.md
fi

echo ""
echo "======================================================================"
echo " AGENT STATUS FILES (2h lease while ACTIVE; soft/stealable if PAUSED or >2h old)"
echo "======================================================================"
for f in board/status/*.md; do
  [[ -f "$f" ]] || continue
  last_commit_epoch="$(git log -1 --format=%ct -- "$f" 2>/dev/null || echo 0)"
  age_note="uncommitted"
  if [[ "$last_commit_epoch" -gt 0 ]]; then
    mins=$(( (now_epoch - last_commit_epoch) / 60 ))
    hrs=$(( mins / 60 ))
    rem=$(( mins % 60 ))
    if [[ "$mins" -ge 120 ]]; then
      age_note="last commit ${hrs}h ${rem}m ago [LEASE EXPIRED >2h]"
    else
      age_note="last commit ${hrs}h ${rem}m ago [within 2h window]"
    fi
  fi
  echo ""
  echo ">>> $f ($age_note) <<<"
  cat "$f"
done

echo ""
echo "======================================================================"
if [[ "${1:-}" == "since" && -n "${2:-}" ]]; then
  cutoff="$2"
  echo " MESSAGES SINCE $cutoff"
  echo "======================================================================"
  for f in board/messages/*.md; do
    [[ -f "$f" ]] || continue
    base="${f##*/}"
    if [[ "$base" > "$cutoff" || "$base" == "$cutoff"* ]]; then
      echo ""
      echo "=== $base ==="
      cat "$f"
    fi
  done
else
  echo " LATEST 6 BOARD MESSAGES (use 'bash scripts/board.sh since YYYY-MM-DD-HHMM' for more)"
  echo "======================================================================"
  ls -1 board/messages/*.md 2>/dev/null | tail -n 6 | while read -r f; do
    echo ""
    echo "=== ${f##*/} ==="
    cat "$f"
  done
fi
