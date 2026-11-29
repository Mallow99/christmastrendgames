#!/usr/bin/env bash
# Restore the pinned toolchain, dependencies and project-local agent references.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
source scripts/agent-env.sh
vendor="$root/.agents/vendor"
mkdir -p "$vendor"

if ! command -v rokit >/dev/null; then
  curl -fsSL https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
fi

# Cloud images can already contain the official releases. Check every pin before reusing them.
check_pins() {
  local bin spec expected actual
  while read -r bin _ spec; do
    [[ "$spec" == *"@"* ]] || continue
    expected="${spec##*@}"
    expected="${expected%\"}"
    actual="$("$bin" --version)" || return 1
    [[ "${actual##* }" == "$expected" ]] || return 1
  done < rokit.toml
}
if [[ ! -x "$vendor/toolchain/bin/rokit" ]] || ! check_pins; then
  rokit trust rojo-rbx/rojo UpliftGames/wally Kampfkarren/selene JohnnyMorganz/StyLua JohnnyMorganz/luau-lsp lune-org/lune
  rokit install
  export PATH="${ROKIT_ROOT:-$HOME/.rokit}/bin:$PATH"
fi
check_pins

clone() {
  local repo="$1" dest="$vendor/${1##*/}"
  if [[ -e "$dest" ]]; then
    local origin
    origin="$(git -C "$dest" remote get-url origin)"
    [[ "${origin%.git}" == "https://github.com/$repo" ]] || { echo "Unexpected origin for $dest" >&2; return 1; }
    git -C "$dest" rev-parse --verify HEAD >/dev/null
  else
    git clone --depth 1 "https://github.com/$repo.git" "$dest"
  fi
}
clone EL4CTEO/roblox-skills
clone TabooHarmony/roblox-brain
clone Frxctured/roblox-vfxmith
clone Roblox/creator-docs

# The main pack owns shared names. The design pack's additional guidance stays available in vendor.
mkdir -p .agents/skills
for skill in "$vendor"/roblox-skills/skills/* "$vendor"/roblox-brain/skills/design/*; do
  [[ -f "$skill/SKILL.md" ]] || continue
  target=".agents/skills/${skill##*/}"
  if [[ ! -e "$target" && ! -L "$target" ]]; then
    ln -s "../vendor/${skill#"$vendor/"}" "$target"
  fi
done

if [[ -f wally.toml ]]; then
  wally install
fi
for bin in rokit rojo wally selene stylua luau-lsp lune; do
  printf '%-10s' "$bin"
  "$bin" --version
done
echo "Setup complete. In a new Bash shell, run: source scripts/agent-env.sh"
