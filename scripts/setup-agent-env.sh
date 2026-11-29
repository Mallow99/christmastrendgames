#!/usr/bin/env bash
# Sets up the Roblox toolchain and vendors agent skills/docs for this repo.
# Safe to re-run. Written for Linux and macOS; not yet run end to end, so
# fix and commit it if a step fails. See docs/TOOLS.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR="$ROOT/.agents/vendor"
mkdir -p "$VENDOR"

echo "== Rokit =="
if ! command -v rokit >/dev/null 2>&1; then
  # Official installer from github.com/rojo-rbx/rokit (read it first if unsure).
  curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
  export PATH="$HOME/.rokit/bin:$PATH"
fi

cd "$ROOT"
if [ -f rokit.toml ]; then
  rokit install
else
  rokit init || true
  for tool in rojo-rbx/rojo UpliftGames/wally Kampfkarren/selene JohnnyMorganz/StyLua JohnnyMorganz/luau-lsp lune-org/lune; do
    rokit add "$tool" || echo "WARN: could not add $tool"
  done
fi

echo "== Vendored skills and docs (git-ignored) =="
clone() {
  local repo="$1" dest="$VENDOR/$2"
  if [ -d "$dest/.git" ]; then
    git -C "$dest" pull --ff-only --depth 1 || true
  else
    git clone --depth 1 "https://github.com/$repo" "$dest" || echo "WARN: could not clone $repo"
  fi
}
clone EL4CTEO/roblox-skills roblox-skills
clone TabooHarmony/roblox-brain roblox-brain
clone Frxctured/roblox-vfxmith roblox-vfxmith
clone Roblox/creator-docs creator-docs

if [ -f wally.toml ]; then
  echo "== Wally packages =="
  wally install || echo "WARN: wally install failed"
fi

echo "== Versions =="
for bin in rojo wally selene stylua luau-lsp lune; do
  printf '%-9s ' "$bin"; ("$bin" --version 2>/dev/null || echo "missing") | head -1
done
echo "Done. Agents without native skills: read SKILL.md files under .agents/vendor/."
